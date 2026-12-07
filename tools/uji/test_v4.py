"""Uji end-to-end fitur v4 di browser (Playwright) terhadap PostgreSQL lokal lewat server.py."""
import json, os, subprocess, sys, traceback
from playwright.sync_api import sync_playwright

URL = 'http://127.0.0.1:8791/'
OUT = sys.argv[1] if len(sys.argv) > 1 else '/home/claude/msc-bengkel/tools/uji/shots'
os.makedirs(OUT, exist_ok=True)
FAKE = open(os.path.join(os.path.dirname(__file__), 'fake.js')).read()


def sql(q):
    return subprocess.run(['psql', '-h', '/var/tmp/pgtest', '-p', '5499', '-U', 'postgres', '-d', 'sb', '-Atc', q], capture_output=True, text=True).stdout.strip()


res = []
def ok(c, m): res.append(bool(c)); print(('PASS ' if c else 'FAIL ') + m, flush=True)


def ctx_for(b, email, device=None, extra=None):
    kw = dict(device or {'viewport': {'width': 1280, 'height': 900}})
    c = b.new_context(**kw, accept_downloads=True)
    c.route('**/*', lambda r: r.abort() if not r.request.url.startswith('http://127.0.0.1') else r.continue_())
    c.add_init_script(FAKE)
    c.add_init_script(f"localStorage.setItem('TEST_EMAIL', {json.dumps(email)}); window.print = () => {{}};" + (extra or ''))
    return c


sql("truncate log_keluhan restart identity; update sparepart set tips = null, tips_oleh = null where id = 'P005'")
subprocess.run(['psql', '-h', '/var/tmp/pgtest', '-p', '5499', '-U', 'postgres', '-d', 'sb', '-q', '-f', '/home/claude/msc-bengkel/supabase/04_v4_karyawan_baru.sql'], capture_output=True)

with sync_playwright() as p:
    b = p.chromium.launch()
    errs = []
    try:
        # ================= WEB: pemilik =================
        c = ctx_for(b, 'pemilik@test.id', extra="localStorage.setItem('msc-mode','web');")
        pg = c.new_page(); pg.on('pageerror', lambda e: errs.append(str(e)))
        pg.goto(URL); pg.wait_for_selector('#screen-app:not([hidden])')
        ok(pg.is_visible('#view-dashboard'), 'web: pemilik masuk ke Dashboard')
        ok(pg.inner_text('.brand b') == 'MSC', 'merek aplikasi MSC')
        ok(pg.is_visible('#keluhan-panel') and 'Belum ada keluhan' in pg.inner_text('#keluhan-body'), 'dashboard: panel data keluhan tampil (kosong)')
        ok(pg.is_visible('#nav a[data-view=cari]'), 'menu Cari part ada di web')

        # ---- Cari part ----
        pg.click('#nav a[data-view=cari]'); pg.wait_for_selector('#view-cari:not([hidden])')
        pg.click('#cari-form button[type=submit]')
        t = pg.inner_text('#cari-form'); ok('Pilih motor' in t and 'Tulis keluhannya' in t, 'validasi: motor & keluhan wajib')
        pg.select_option('#cari-motor', 'beat'); pg.fill('#cari-keluhan', 'Rem belakang bunyi kalo direm')
        pg.click('#cari-form button[type=submit]'); pg.wait_for_selector('#cari-hasil .kat-chip')
        chips = pg.locator('#cari-hasil .kat-chip b').all_inner_texts()
        ok(chips[0] == 'Rem', f'Naive Bayes: kategori teratas Rem ({chips})')
        cards = pg.locator('#cari-hasil .part-card').all_inner_texts()
        ok(any('P006' in x for x in cards) and any('P005' in x for x in cards), 'part Rem yang cocok Beat tampil (P005, P006)')
        ids = pg.eval_on_selector_all('#cari-hasil [data-ambil]', 'els => els.map(e => e.dataset.ambil)')
        ok('P004' not in ids and 'P007' not in ids, f'part Rem yang TIDAK cocok Beat (P004, P007) tidak tampil {ids}')
        ok(any('catatan senior' in x.lower() and 'tromol' in x for x in cards), 'catatan senior tampil di kartu part')
        ok('RAK' in cards[0] and 'B' in cards[0], 'rak tampil besar di kartu')
        pg.wait_for_timeout(600)
        log = sql("select keluhan||'|'||tebakan||'|'||kendaraan_id||'|'||oleh from log_keluhan order by id desc limit 1")
        ok(log == 'Rem belakang bunyi kalo direm|Rem|beat|pemilik@test.id', 'keluhan tersimpan ke log_keluhan: ' + log)
        pg.screenshot(path=OUT + '/01_web_cari.png', full_page=True)

        # koreksi kategori
        pg.click('#cari-hasil .kat-chip >> nth=1'); pg.wait_for_timeout(500)
        k2 = pg.locator('#cari-hasil .kat-chip[aria-pressed=true] b').inner_text()
        ok(sql('select kategori_benar from log_keluhan order by id desc limit 1') == k2, f'pilih kategori lain tercatat sebagai koreksi ({k2})')
        pg.click('#cari-hasil .kat-chip >> nth=0'); pg.wait_for_timeout(400)
        ok(sql('select kategori_benar is null from log_keluhan order by id desc limit 1') == 't', 'kembali ke tebakan model: koreksi dihapus')

        # asisten AI (simulasi edge function)
        pg.click('#btn-ai'); pg.wait_for_selector('#cari-hasil .ai-text')
        calls = pg.evaluate('window.__fnCalls')
        ok(calls and calls[-1]['name'] == 'asisten-part' and calls[-1]['body']['kategori'][0] == 'Rem' and 'P006' in calls[-1]['body']['part_ids'], 'AI: memanggil asisten-part dengan keluhan, kategori & part kandidat')
        ok('Kemungkinan penyebab' in pg.inner_text('#cari-hasil .ai-text') and pg.locator('#cari-hasil .ai-text li').count() >= 2, 'AI: jawaban tampil terformat (poin-poin)')
        pg.wait_for_timeout(400)
        ok(sql('select pakai_ai from log_keluhan order by id desc limit 1') == 't', 'pemakaian AI tercatat')
        pg.evaluate('window.__FN_FAIL = true'); pg.click('#btn-ai'); pg.wait_for_selector('#cari-hasil .ai-text .form-error')
        ok('belum aktif' in pg.inner_text('#cari-hasil .ai-text'), 'AI gagal: pesan ramah, aplikasi tidak rusak')
        pg.evaluate('window.__FN_FAIL = false')

        # cek cocok via scan
        bc4 = sql("select barcode from sparepart where id='P004'"); bc5 = sql("select barcode from sparepart where id='P005'")
        pg.click('#cari-form [data-scan=cek]'); pg.wait_for_selector('#scan-modal:not([hidden])')
        pg.fill('#scan-input', bc4); pg.press('#scan-input', 'Enter'); pg.wait_for_selector('#cari-cek .cek')
        ok('TIDAK cocok' in pg.inner_text('#cari-cek') and 'Vario 125' in pg.inner_text('#cari-cek'), 'scan P004 untuk Beat: TIDAK cocok + daftar motor yang benar')
        pg.click('#cari-form [data-scan=cek]'); pg.fill('#scan-input', bc5); pg.press('#scan-input', 'Enter'); pg.wait_for_timeout(300)
        ok('Cocok untuk Honda BeAT' in pg.inner_text('#cari-cek') or 'Cocok untuk' in pg.inner_text('#cari-cek'), 'scan P005 untuk Beat: cocok ✓')
        pg.screenshot(path=OUT + '/02_web_cek.png')

        # catatan senior
        pg.click('#cari-hasil [data-tips="P005"]'); pg.wait_for_selector('#tips-modal:not([hidden])')
        pg.fill('#tp-text', 'Untuk Beat/Scoopy/Genio. Cek panjang kampas lama dulu.'); pg.click('#tp-save'); pg.wait_for_selector('#tips-modal', state='hidden')
        ok(sql("select tips||'|'||tips_oleh from sparepart where id='P005'") == 'Untuk Beat/Scoopy/Genio. Cek panjang kampas lama dulu.|pemilik@test.id', 'catatan senior tersimpan dengan nama penulis')
        try: pg.wait_for_function("document.querySelector('#cari-hasil').innerText.includes('Cek panjang kampas lama')", timeout=5000); tampil = True
        except Exception: tampil = False
        ok(tampil, 'catatan baru langsung tampil')

        # ambil -> barang keluar -> stok berkurang (alur end-to-end)
        stok0 = int(sql("select stok from sparepart where id='P006'"))
        pg.click('#cari-hasil [data-ambil="P006"]'); pg.wait_for_selector('#view-keluar:not([hidden])')
        ok(pg.locator('#keluar-rows select').first.input_value() == 'P006', 'Ambil: part masuk ke form barang keluar')
        pg.fill('#keluar-plat', 'AB 1234 XY'); pg.click('#keluar-submit'); pg.wait_for_timeout(1200)
        ok(int(sql("select stok from sparepart where id='P006'")) == stok0 - 1, f'stok P006 berkurang {stok0} -> {stok0 - 1}')
        ok(sql("select dipilih from log_keluhan order by id desc limit 1") == 'P006', 'part yang dipilih tercatat di log keluhan')

        # dashboard: data keluhan + CSV
        pg.click('#nav a[data-view=dashboard]'); pg.wait_for_selector('#keluhan-body tr')
        ok('Rem belakang bunyi' in pg.inner_text('#keluhan-body') and 'Kampas Rem Belakang' in pg.inner_text('#keluhan-body'), 'web: pemilik melihat keluhan dari karyawan + part dipilih')
        with pg.expect_download() as d: pg.click('#keluhan-csv')
        path = d.value.path(); csv = open(path, encoding='utf-8-sig').read()
        ok(csv.startswith('"keluhan","kategori"') and 'Rem belakang bunyi' in csv, 'unduh data latih CSV')
        pg.screenshot(path=OUT + '/03_web_dashboard.png', full_page=True)

        # regresi fitur lama
        pg.click('#nav a[data-view=sparepart]'); pg.wait_for_timeout(300)
        ok(pg.locator('#part-body tr').count() == 48 and pg.is_visible('#add-part'), 'sparepart: 48 part, tombol tambah tampil di web')
        pg.click('#nav-laporan'); pg.wait_for_selector('#lap-body .tile', timeout=15000)
        ok('NaN' not in pg.inner_text('#lap-body'), 'laporan pemilik tetap jalan')
        c.close()

        # ================= HP: admin (mode karyawan) =================
        sql("insert into pengguna(email,nama,peran) values ('admin@test.id','Karyawan','admin') on conflict do nothing")
        c = ctx_for(b, 'admin@test.id', device=p.devices['Pixel 7'])
        pg = c.new_page(); pg.on('pageerror', lambda e: errs.append(str(e)))
        pg.goto(URL + '?app=mobile'); pg.wait_for_selector('#screen-app:not([hidden])')
        ok(pg.is_visible('#view-cari'), 'HP: langsung membuka Cari part')
        vis = [a for a in pg.locator('#nav a').all() if a.is_visible()]
        names = [a.inner_text() for a in vis]
        ok(names == ['Cari part', 'Sparepart', 'Barang keluar', 'Riwayat kendaraan'], f'HP: menu ringkas untuk karyawan {names}')
        pg.select_option('#cari-motor', 'vario125'); pg.fill('#cari-keluhan', 'tarikannya berat, gredek pas mulai jalan')
        pg.click('#cari-form button[type=submit]'); pg.wait_for_selector('#cari-hasil .part-card')
        ok(pg.locator('#cari-hasil .kat-chip b').first.inner_text() == 'CVT', 'HP: keluhan gredek -> CVT')
        ok(any('V-Belt Kit' in x for x in pg.locator('#cari-hasil .part-card').all_inner_texts()), 'HP: V-Belt Kit Vario 125 tampil')
        sw = pg.evaluate('document.documentElement.scrollWidth'); ok(sw <= 412, f'HP: tanpa scroll horizontal ({sw})')
        pg.screenshot(path=OUT + '/04_hp_cari.png', full_page=True)
        pg.goto(URL + '#dashboard'); pg.wait_for_selector('#screen-app:not([hidden])')
        ok(pg.is_visible('#view-cari') and pg.is_hidden('#view-dashboard'), 'HP: halaman di luar mode karyawan diarahkan ke Cari part')
        pg.click('#nav a[data-view=sparepart]'); pg.wait_for_timeout(300)
        ok(pg.is_hidden('#add-part') and pg.locator('#part-body [data-edit]').first.is_hidden() and pg.locator('#part-body [data-tips]').first.is_visible(), 'HP: karyawan tidak bisa ubah master part, tapi bisa menulis catatan')
        pg.screenshot(path=OUT + '/05_hp_sparepart.png')
        ok(pg.is_hidden('#nav-laporan'), 'HP/admin: tidak ada akses laporan')
        pg.click('.me-mini [data-mode-switch]'); pg.wait_for_selector('#view-dashboard:not([hidden])')
        ok(pg.is_visible('#nav a[data-view=masuk]'), 'tombol Tampilan lengkap mengembalikan semua menu')
        c.close()

        # ================= akun tidak terdaftar =================
        c = ctx_for(b, 'orang@luar.id'); pg = c.new_page(); pg.goto(URL); pg.wait_for_selector('#screen-denied:not([hidden])')
        ok(True, 'akun tak terdaftar ditolak')
        n = pg.evaluate("window.__STOK_BENGKEL_TEST_CLIENT.from('log_keluhan').select('*').then(r => r.data ? r.data.length : -1)")
        ok(n == 0, 'akun tak terdaftar tidak bisa membaca data keluhan (RLS)')
        c.close()
    except Exception:
        traceback.print_exc(); ok(False, 'exception')
    ok(not errs, 'tanpa error JS: ' + '; '.join(errs[:3]))
    b.close()
print(f'{sum(res)}/{len(res)} lulus')
