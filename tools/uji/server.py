"""Server uji lokal: menyajikan folder web + meniru sebagian kecil API Supabase (PostgREST, RPC,
Edge Function) di atas PostgreSQL lokal, dengan peran `authenticated` dan klaim email seperti Supabase.
Hanya untuk pengujian otomatis; tidak dipakai di produksi."""
import json, secrets, subprocess, sys
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from functools import partial

ROOT, PORT, DB = sys.argv[1], int(sys.argv[2]), sys.argv[3]
PSQL = ['psql', '-h', '/var/tmp/pgtest', '-p', '5499', '-U', 'postgres', '-d', DB, '-At', '-v', 'ON_ERROR_STOP=1', '-q']
TABLES = {'sparepart', 'kendaraan', 'kompatibilitas', 'supplier', 'transaksi', 'pengguna', 'log_keluhan'}


def lit(v):
    tag = '$q' + secrets.token_hex(4) + '$'
    return f"{tag}{v}{tag}"


def ident(s):
    assert s.replace('_', '').isalnum(), s
    return s


def run(email, sql):
    claims = json.dumps({'email': email or ''})
    script = f"set role authenticated;\nselect set_config('request.jwt.claims', {lit(claims)}, false) \\g /dev/null\n{sql};\n"
    r = subprocess.run(PSQL, input=script, capture_output=True, text=True)
    if r.returncode:
        msg = [l for l in r.stderr.splitlines() if l.startswith('psql:') or 'ERROR' in l]
        m = (msg[0] if msg else r.stderr).split('ERROR:', 1)[-1].strip()
        return None, {'message': m}
    out = r.stdout.strip()
    return (json.loads(out) if out else None), None


def where(filters, alias):
    parts = []
    for f in filters or []:
        col = ident(f['col'])
        if f['op'] == 'eq':
            parts.append(f"{alias}.{col}::text = {lit(f['val'])}")
        elif f['op'] == 'in':
            arr = ','.join(lit(v) for v in f['val']) or 'null'
            parts.append(f"{alias}.{col}::text = any(array[{arr}]::text[])")
    return (' where ' + ' and '.join(parts)) if parts else ''


def handle(req):
    k, email = req['kind'], req.get('email')
    if k == 'rpc':
        fn = ident(req['fn'])
        args, _ = run(None, f"select coalesce(json_agg(json_build_object('n', a.n, 't', a.t)), '[]') from (select unnest(p.proargnames) n, unnest(p.proargtypes::regtype[]::text[]) t from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'public' and p.proname = {lit(fn)}) a")
        j = lit(json.dumps(req.get('args') or {}))
        params = []
        for a in args or []:
            n, t = a['n'], a['t']
            if n not in (req.get('args') or {}):
                continue
            if t in ('jsonb', 'json'):
                params.append(f"{n} => ({j}::jsonb -> {lit(n)})::{t}")
            elif t.endswith('[]'):
                params.append(f"{n} => array(select json_array_elements_text({j}::json -> {lit(n)}))::{t}")
            else:
                params.append(f"{n} => ({j}::json ->> {lit(n)})::{t}")
        return run(email, f"select to_json(public.{fn}({', '.join(params)}))")
    if k == 'fn':
        # Tiruan Edge Function asisten-part: cek hak akses sama seperti aslinya, jawaban AI disimulasikan.
        prof, err = run(email, "select to_json(public.profil_saya())")
        if err or not prof or not prof.get('peran'):
            return {'error': 'Akun ini belum diberi akses ke aplikasi bengkel.'}, None
        b = req.get('body') or {}
        ids = b.get('part_ids') or []
        return {'jawaban': f"**Kemungkinan penyebab:** {', '.join(b.get('kategori') or [])}.\n1. Cek dulu kondisi part lama sebelum mengambil part baru.\n2. Part paling mungkin: {ids[0] if ids else '(tidak ada di stok)'}.\n- Jangan lupa tes jalan setelah perbaikan.", 'model': 'simulasi-uji'}, None
    t = ident(req['table']); assert t in TABLES, t
    if k == 'select':
        cols = 'x.*'
        if t == 'transaksi' and 'transaksi_detail' in (req.get('cols') or ''):
            cols += ", (select coalesce(json_agg(json_build_object('sparepart_id', d.sparepart_id, 'jumlah', d.jumlah, 'harga', d.harga) order by d.id), '[]') from public.transaksi_detail d where d.transaksi_id = x.id) as transaksi_detail"
        order = ', '.join(f"x.{ident(o['col'])} {'asc' if o.get('asc', True) else 'desc'}" for o in req.get('order') or [])
        sql = f"select coalesce(json_agg(r), '[]') from (select {cols} from public.{t} x{where(req.get('filters'), 'x')}{' order by ' + order if order else ''}{' limit ' + str(int(req['limit'])) if req.get('limit') else ''}) r"
        return run(email, sql)
    if k == 'insert':
        rows = req['rows'] if isinstance(req['rows'], list) else [req['rows']]
        cols = ', '.join(ident(c) for c in rows[0].keys())
        sql = f"with ins as (insert into public.{t} ({cols}) select {cols} from json_populate_recordset(null::public.{t}, {lit(json.dumps(rows))}::json) returning *) select coalesce(json_agg(ins), '[]') from ins"
        return run(email, sql)
    if k == 'update':
        patch = req['patch']
        sets = ', '.join(f"{ident(c)} = r.{ident(c)}" for c in patch)
        sql = f"with up as (update public.{t} x set {sets} from json_populate_record(null::public.{t}, {lit(json.dumps(patch))}::json) r{where(req.get('filters'), 'x')} returning x.*) select coalesce(json_agg(up), '[]') from up"
        return run(email, sql)
    if k == 'delete':
        sql = f"with del as (delete from public.{t} x{where(req.get('filters'), 'x')} returning x.*) select coalesce(json_agg(del), '[]') from del"
        return run(email, sql)
    raise ValueError(k)


class H(SimpleHTTPRequestHandler):
    def log_message(self, *a): pass

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers['Content-Length'])) or b'{}')
        try:
            data, err = handle(body)
        except Exception as e:  # noqa
            data, err = None, {'message': f'bridge: {e}'}
        out = json.dumps({'data': data, 'error': err}).encode()
        self.send_response(200); self.send_header('Content-Type', 'application/json'); self.send_header('Content-Length', str(len(out))); self.end_headers(); self.wfile.write(out)


ThreadingHTTPServer(('127.0.0.1', PORT), partial(H, directory=ROOT)).serve_forever()
