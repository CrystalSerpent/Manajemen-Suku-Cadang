-- =====================================================================
-- Stok Bengkel: skema database untuk Supabase (versi 2)
-- Jalankan file ini di Supabase > SQL Editor, lalu 02_seed.sql.
-- Aman dijalankan ulang, termasuk di atas versi 1.
-- =====================================================================

-- ---------- Pengguna yang diizinkan masuk ----------------------------
create table if not exists public.pengguna (
  email  text primary key check (email = lower(email)),
  nama   text,
  peran  text not null default 'admin' check (peran in ('pemilik', 'admin')),
  dibuat timestamptz not null default now()
);

create or replace function public.email_saya()
returns text language sql stable
set search_path = public
as $$ select lower(coalesce(auth.jwt() ->> 'email', '')) $$;

create or replace function public.peran_saya()
returns text language sql stable security definer
set search_path = public
as $$ select peran from public.pengguna where email = public.email_saya() $$;

create or replace function public.is_member()
returns boolean language sql stable security definer
set search_path = public
as $$ select public.peran_saya() is not null $$;

create or replace function public.is_pemilik()
returns boolean language sql stable security definer
set search_path = public
as $$ select coalesce(public.peran_saya() = 'pemilik', false) $$;

create or replace function public.profil_saya()
returns json language sql stable security definer
set search_path = public
as $$
  select json_build_object(
    'email', public.email_saya(),
    'peran', public.peran_saya(),
    'nama',  (select nama from public.pengguna where email = public.email_saya())
  )
$$;

-- ---------- Master data ----------------------------------------------
create table if not exists public.kendaraan (
  id          text primary key,
  merek       text not null,
  model       text not null,
  tahun_awal  int  not null check (tahun_awal between 1990 and 2035),
  tahun_akhir int  check (tahun_akhir is null or tahun_akhir >= tahun_awal),
  unique (merek, model)
);

create table if not exists public.sparepart (
  id         text primary key check (id ~ '^[A-Z0-9-]{2,12}$'),
  nama       text not null check (length(trim(nama)) > 0),
  kategori   text not null,
  merek      text not null,
  satuan     text not null default 'pcs',
  harga_beli numeric(12, 0) not null check (harga_beli > 0),
  harga_jual numeric(12, 0) not null check (harga_jual > 0),
  stok       int not null default 0 check (stok >= 0),
  stok_min   int not null default 0 check (stok_min >= 0),
  rak        text not null,
  aktif      boolean not null default true,
  dibuat     timestamptz not null default now()
);
alter table public.sparepart add column if not exists barcode text;
create unique index if not exists sparepart_barcode_uq on public.sparepart (barcode) where barcode is not null;

create table if not exists public.kompatibilitas (
  sparepart_id text not null references public.sparepart (id) on delete cascade,
  kendaraan_id text not null references public.kendaraan (id) on delete cascade,
  primary key (sparepart_id, kendaraan_id)
);

create table if not exists public.supplier (
  id     bigint generated always as identity primary key,
  nama   text not null unique,
  kontak text,
  alamat text
);

-- ---------- Transaksi ------------------------------------------------
-- tipe 'masuk'       : jenis 'Pembelian' atau 'Saldo awal'
-- tipe 'keluar'      : jenis 'Pemakaian' atau 'Penjualan'
-- tipe 'penyesuaian' : jenis 'Penambahan' atau 'Pengurangan' (dengan alasan)
create table if not exists public.transaksi (
  id          text primary key,
  tipe        text not null,
  jenis       text not null,
  tanggal     date not null default current_date,
  waktu       timestamptz not null default now(),
  plat        text,
  supplier_id bigint references public.supplier (id),
  nota        text,
  dibuat_oleh text default public.email_saya()
);
alter table public.transaksi add column if not exists alasan  text;
alter table public.transaksi add column if not exists catatan text;
alter table public.transaksi drop constraint if exists transaksi_tipe_check;
alter table public.transaksi add  constraint transaksi_tipe_check check (tipe in ('masuk', 'keluar', 'penyesuaian'));
alter table public.transaksi drop constraint if exists transaksi_jenis_check;
alter table public.transaksi add  constraint transaksi_jenis_check
  check (jenis in ('Pembelian', 'Saldo awal', 'Pemakaian', 'Penjualan', 'Penambahan', 'Pengurangan'));

create table if not exists public.transaksi_detail (
  id           bigint generated always as identity primary key,
  transaksi_id text not null references public.transaksi (id) on delete cascade,
  sparepart_id text not null references public.sparepart (id) on delete restrict,
  jumlah       int not null check (jumlah between 1 and 9999),
  harga        numeric(12, 0) not null check (harga >= 0)
);
-- hpp = harga beli saat transaksi terjadi, untuk menghitung margin.
alter table public.transaksi_detail add column if not exists hpp numeric(12, 0);

create index if not exists transaksi_waktu_idx       on public.transaksi (waktu desc);
create index if not exists transaksi_tanggal_idx     on public.transaksi (tanggal);
create index if not exists transaksi_plat_idx        on public.transaksi (plat);
create index if not exists transaksi_detail_part_idx on public.transaksi_detail (sparepart_id);
create index if not exists transaksi_detail_trx_idx  on public.transaksi_detail (transaksi_id);

create sequence if not exists public.seq_keluar;
create sequence if not exists public.seq_masuk;
create sequence if not exists public.seq_penyesuaian;

-- Perubahan stok per baris detail: masuk +, keluar -, penyesuaian sesuai jenis.
create or replace function public.arah(p_tipe text, p_jenis text)
returns int language sql immutable
as $$ select case when p_tipe = 'keluar' or p_jenis = 'Pengurangan' then -1 else 1 end $$;

-- ---------- Fungsi: simpan barang masuk / keluar ---------------------
create or replace function public.simpan_transaksi(
  p_tipe        text,
  p_jenis       text,
  p_tanggal     date,
  p_plat        text,
  p_supplier_id bigint,
  p_nota        text,
  p_items       jsonb   -- [{"p":"P001","q":2,"h":48000}, ...]; h = harga beli, hanya untuk barang masuk
)
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  v_id    text;
  v_jenis text := p_jenis;
  r       record;
  v_part  public.sparepart%rowtype;
begin
  if not public.is_member() then
    raise exception 'Akses ditolak. Akun ini belum terdaftar.' using errcode = '42501';
  end if;
  if p_tipe not in ('masuk', 'keluar') then
    raise exception 'Jenis transaksi tidak dikenal.';
  end if;
  if p_tipe = 'masuk' then
    v_jenis := 'Pembelian';
    if p_supplier_id is null or not exists (select 1 from public.supplier where id = p_supplier_id) then
      raise exception 'Pilih supplier.';
    end if;
  end if;
  if p_tipe = 'keluar' and v_jenis not in ('Pemakaian', 'Penjualan') then
    raise exception 'Pilih jenis Pemakaian atau Penjualan.';
  end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'Pilih minimal satu sparepart.';
  end if;
  if p_tanggal is null or p_tanggal > current_date + 1 then
    raise exception 'Tanggal transaksi tidak valid.';
  end if;

  v_id := case p_tipe
            when 'keluar' then 'K-' || lpad(nextval('public.seq_keluar')::text, 4, '0')
            else               'M-' || lpad(nextval('public.seq_masuk')::text, 4, '0')
          end;

  insert into public.transaksi (id, tipe, jenis, tanggal, plat, supplier_id, nota)
  values (v_id, p_tipe, v_jenis, p_tanggal,
          nullif(upper(regexp_replace(trim(coalesce(p_plat, '')), '\s+', ' ', 'g')), ''),
          case when p_tipe = 'masuk' then p_supplier_id end,
          nullif(trim(coalesce(p_nota, '')), ''));

  for r in
    select e ->> 'p' as pid,
           sum((e ->> 'q')::int) as q,
           max(nullif(e ->> 'h', '')::numeric) as h
    from jsonb_array_elements(p_items) e
    group by 1
    order by 1
  loop
    if r.q is null or r.q < 1 or r.q > 9999 then
      raise exception 'Jumlah harus antara 1 dan 9.999.';
    end if;

    select * into v_part from public.sparepart where id = r.pid and aktif for update;
    if not found then
      raise exception 'Sparepart % tidak ditemukan atau sudah nonaktif.', r.pid;
    end if;

    if p_tipe = 'keluar' then
      if r.q > v_part.stok then
        raise exception 'Stok % tidak cukup: tersedia % %, diminta %.',
          v_part.nama, v_part.stok, v_part.satuan, r.q;
      end if;
      update public.sparepart set stok = stok - r.q where id = r.pid;
      insert into public.transaksi_detail (transaksi_id, sparepart_id, jumlah, harga, hpp)
      values (v_id, r.pid, r.q, v_part.harga_jual, v_part.harga_beli);
    else
      if r.h is not null and (r.h <= 0 or r.h > 999999999) then
        raise exception 'Harga beli % tidak valid.', v_part.nama;
      end if;
      update public.sparepart
         set stok = stok + r.q,
             harga_beli = coalesce(r.h, harga_beli)
       where id = r.pid;
      insert into public.transaksi_detail (transaksi_id, sparepart_id, jumlah, harga, hpp)
      values (v_id, r.pid, r.q, coalesce(r.h, v_part.harga_beli), coalesce(r.h, v_part.harga_beli));
    end if;
  end loop;

  return v_id;
end;
$$;

-- ---------- Fungsi: penyesuaian stok (F-10) --------------------------
-- p_mode 'kurang' : p_nilai = jumlah yang dikurangi (rusak, hilang, ...)
-- p_mode 'opname' : p_nilai = jumlah fisik hasil hitung di rak
create or replace function public.simpan_penyesuaian(
  p_sparepart text,
  p_mode      text,
  p_nilai     int,
  p_alasan    text,
  p_catatan   text
)
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  v_part   public.sparepart%rowtype;
  v_selisih int;
  v_id     text;
begin
  if not public.is_member() then
    raise exception 'Akses ditolak. Akun ini belum terdaftar.' using errcode = '42501';
  end if;
  if p_alasan not in ('Rusak', 'Hilang', 'Selisih opname', 'Lainnya') then
    raise exception 'Pilih alasan penyesuaian.';
  end if;
  if p_alasan = 'Lainnya' and length(trim(coalesce(p_catatan, ''))) = 0 then
    raise exception 'Tulis catatan untuk alasan Lainnya.';
  end if;
  select * into v_part from public.sparepart where id = p_sparepart for update;
  if not found then
    raise exception 'Sparepart % tidak ditemukan.', p_sparepart;
  end if;

  if p_mode = 'kurang' then
    if p_nilai is null or p_nilai < 1 then
      raise exception 'Jumlah yang dikurangi minimal 1.';
    end if;
    if p_nilai > v_part.stok then
      raise exception 'Tidak bisa mengurangi % %: stok sistem hanya %.', p_nilai, v_part.satuan, v_part.stok;
    end if;
    v_selisih := -p_nilai;
  elsif p_mode = 'opname' then
    if p_nilai is null or p_nilai < 0 or p_nilai > 99999 then
      raise exception 'Stok fisik harus 0 atau lebih.';
    end if;
    v_selisih := p_nilai - v_part.stok;
    if v_selisih = 0 then
      raise exception 'Stok fisik sama dengan stok sistem, jadi tidak ada yang perlu disesuaikan.';
    end if;
    if abs(v_selisih) > 9999 then
      raise exception 'Selisih terlalu besar (maksimal 9.999 sekali penyesuaian).';
    end if;
  else
    raise exception 'Mode penyesuaian tidak dikenal.';
  end if;

  v_id := 'S-' || lpad(nextval('public.seq_penyesuaian')::text, 4, '0');
  insert into public.transaksi (id, tipe, jenis, alasan, catatan)
  values (v_id, 'penyesuaian', case when v_selisih > 0 then 'Penambahan' else 'Pengurangan' end,
          p_alasan, nullif(trim(coalesce(p_catatan, '')), ''));
  insert into public.transaksi_detail (transaksi_id, sparepart_id, jumlah, harga, hpp)
  values (v_id, p_sparepart, abs(v_selisih), v_part.harga_beli, v_part.harga_beli);
  update public.sparepart set stok = stok + v_selisih where id = p_sparepart;
  return v_id;
end;
$$;

-- ---------- Fungsi: tambah / ubah sparepart --------------------------
-- Hanya pemilik yang boleh mengubah harga part yang sudah ada.
create or replace function public.simpan_sparepart(
  p_baru  boolean,
  p_data  jsonb,
  p_cocok text[]
)
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  v_id      text := upper(trim(p_data ->> 'id'));
  v_stok    int  := coalesce((p_data ->> 'stok')::int, 0);
  v_barcode text := nullif(trim(coalesce(p_data ->> 'barcode', '')), '');
  v_trx     text;
  v_pemilik boolean := public.is_pemilik();
begin
  if not public.is_member() then
    raise exception 'Akses ditolak. Akun ini belum terdaftar.' using errcode = '42501';
  end if;
  if p_cocok is null or cardinality(p_cocok) = 0 then
    raise exception 'Pilih minimal satu kendaraan yang cocok.';
  end if;
  if v_barcode is not null and exists (select 1 from public.sparepart where barcode = v_barcode and id <> v_id) then
    raise exception 'Barcode % sudah dipakai part lain.', v_barcode;
  end if;

  if p_baru then
    if exists (select 1 from public.sparepart where id = v_id) then
      raise exception 'Kode % sudah dipakai.', v_id;
    end if;
    if v_stok < 0 or v_stok > 9999 then
      raise exception 'Stok awal harus antara 0 dan 9.999.';
    end if;
    insert into public.sparepart (id, nama, kategori, merek, satuan, harga_beli, harga_jual, stok, stok_min, rak, barcode)
    values (v_id, trim(p_data ->> 'nama'), trim(p_data ->> 'kategori'), trim(p_data ->> 'merek'),
            p_data ->> 'satuan', (p_data ->> 'harga_beli')::numeric, (p_data ->> 'harga_jual')::numeric,
            v_stok, (p_data ->> 'stok_min')::int, upper(trim(p_data ->> 'rak')), v_barcode);
    if v_stok > 0 then
      v_trx := 'M-' || lpad(nextval('public.seq_masuk')::text, 4, '0');
      insert into public.transaksi (id, tipe, jenis) values (v_trx, 'masuk', 'Saldo awal');
      insert into public.transaksi_detail (transaksi_id, sparepart_id, jumlah, harga, hpp)
      values (v_trx, v_id, v_stok, (p_data ->> 'harga_beli')::numeric, (p_data ->> 'harga_beli')::numeric);
    end if;
  else
    update public.sparepart
       set nama       = trim(p_data ->> 'nama'),
           kategori   = trim(p_data ->> 'kategori'),
           merek      = trim(p_data ->> 'merek'),
           satuan     = p_data ->> 'satuan',
           harga_beli = case when v_pemilik then (p_data ->> 'harga_beli')::numeric else harga_beli end,
           harga_jual = case when v_pemilik then (p_data ->> 'harga_jual')::numeric else harga_jual end,
           stok_min   = (p_data ->> 'stok_min')::int,
           rak        = upper(trim(p_data ->> 'rak')),
           barcode    = v_barcode
     where id = v_id;
    if not found then
      raise exception 'Sparepart % tidak ditemukan.', v_id;
    end if;
  end if;

  delete from public.kompatibilitas where sparepart_id = v_id;
  insert into public.kompatibilitas (sparepart_id, kendaraan_id)
  select v_id, k from unnest(p_cocok) k
  where exists (select 1 from public.kendaraan where id = k)
  on conflict do nothing;

  return v_id;
end;
$$;

-- Hapus hanya boleh bila part belum pernah dipakai di transaksi selain saldo awal.
create or replace function public.hapus_sparepart(p_id text)
returns void
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_member() then
    raise exception 'Akses ditolak. Akun ini belum terdaftar.' using errcode = '42501';
  end if;
  if exists (
    select 1 from public.transaksi_detail d
    join public.transaksi t on t.id = d.transaksi_id
    where d.sparepart_id = p_id and t.jenis <> 'Saldo awal'
  ) then
    raise exception 'Sparepart ini sudah punya transaksi, jadi tidak bisa dihapus. Nonaktifkan saja.';
  end if;
  delete from public.transaksi_detail d
   using public.transaksi t
   where t.id = d.transaksi_id and t.jenis = 'Saldo awal' and d.sparepart_id = p_id;
  delete from public.transaksi t
   where t.jenis = 'Saldo awal'
     and not exists (select 1 from public.transaksi_detail d where d.transaksi_id = t.id);
  delete from public.sparepart where id = p_id;
end;
$$;

create or replace function public.atur_aktif(p_id text, p_aktif boolean)
returns void
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_member() then
    raise exception 'Akses ditolak. Akun ini belum terdaftar.' using errcode = '42501';
  end if;
  update public.sparepart set aktif = p_aktif where id = p_id;
end;
$$;

-- ---------- Fungsi: kartu stok (F-11) --------------------------------
-- Semua pergerakan satu part, terbaru di atas, dengan saldo setelah tiap transaksi.
create or replace function public.kartu_stok(p_id text)
returns json
language sql stable security definer
set search_path = public
as $$
  with g as (
    select t.id, t.tipe, t.jenis, t.tanggal, t.waktu, t.plat, t.alasan, t.catatan, t.dibuat_oleh,
           s.nama as supplier, d.id as did, d.jumlah, d.harga,
           public.arah(t.tipe, t.jenis) * d.jumlah as delta
    from public.transaksi_detail d
    join public.transaksi t on t.id = d.transaksi_id
    left join public.supplier s on s.id = t.supplier_id
    where d.sparepart_id = p_id and public.is_member()
  ),
  w as (
    select g.*,
           (select stok from public.sparepart where id = p_id)
             - coalesce(sum(delta) over (order by waktu desc, did desc rows between unbounded preceding and 1 preceding), 0) as saldo
    from g
  )
  select coalesce(json_agg(json_build_object(
           'id', id, 'tipe', tipe, 'jenis', jenis, 'tanggal', tanggal, 'waktu', waktu,
           'plat', plat, 'supplier', supplier, 'alasan', alasan, 'catatan', catatan, 'oleh', dibuat_oleh,
           'masuk', case when delta > 0 then delta end,
           'keluar', case when delta < 0 then -delta end,
           'harga', harga, 'saldo', saldo)
         order by waktu desc, did desc), '[]'::json)
  from w
$$;

-- ---------- Fungsi: riwayat per plat nomor (F-14) --------------------
create or replace function public.riwayat_plat(p_plat text)
returns json
language sql stable security definer
set search_path = public
as $$
  select coalesce(json_agg(json_build_object(
           'id', t.id, 'jenis', t.jenis, 'tanggal', t.tanggal, 'waktu', t.waktu, 'plat', t.plat,
           'items', (select json_agg(json_build_object('p', d.sparepart_id, 'nama', p.nama, 'merek', p.merek,
                                                       'kategori', p.kategori, 'q', d.jumlah, 'h', d.harga) order by d.id)
                     from public.transaksi_detail d join public.sparepart p on p.id = d.sparepart_id
                     where d.transaksi_id = t.id))
         order by t.waktu desc), '[]'::json)
  from public.transaksi t
  where public.is_member()
    and t.tipe = 'keluar'
    and length(regexp_replace(coalesce(p_plat, ''), '\s', '', 'g')) >= 3
    and regexp_replace(upper(t.plat), '\s', '', 'g') like '%' || regexp_replace(upper(p_plat), '\s', '', 'g') || '%'
$$;

-- ---------- Fungsi: laporan (F-12), khusus pemilik -------------------
create or replace function public.laporan(p_dari date, p_sampai date)
returns json
language plpgsql stable security definer
set search_path = public
as $$
declare
  v json;
begin
  if not public.is_pemilik() then
    raise exception 'Laporan hanya untuk pemilik.' using errcode = '42501';
  end if;
  if p_dari is null or p_sampai is null or p_dari > p_sampai then
    raise exception 'Periode laporan tidak valid.';
  end if;

  with
  mv as (
    select t.id, t.tipe, t.jenis, t.tanggal, t.supplier_id, d.sparepart_id, d.jumlah, d.harga,
           coalesce(d.hpp, p.harga_beli) as hpp
    from public.transaksi t
    join public.transaksi_detail d on d.transaksi_id = t.id
    join public.sparepart p on p.id = d.sparepart_id
    where t.tanggal between p_dari and p_sampai
  ),
  kel as (select * from mv where tipe = 'keluar'),
  ringkas as (
    select
      coalesce(sum(jumlah * harga) filter (where tipe = 'keluar'), 0)                          as omzet,
      coalesce(sum(jumlah * hpp)   filter (where tipe = 'keluar'), 0)                          as hpp,
      coalesce(sum(jumlah)         filter (where tipe = 'keluar'), 0)                          as unit_keluar,
      count(distinct id)           filter (where tipe = 'keluar')                              as trx_keluar,
      coalesce(sum(jumlah * harga) filter (where tipe = 'keluar' and jenis = 'Pemakaian'), 0) as omzet_pemakaian,
      coalesce(sum(jumlah * harga) filter (where tipe = 'keluar' and jenis = 'Penjualan'), 0) as omzet_penjualan,
      coalesce(sum(jumlah * harga) filter (where jenis = 'Pembelian'), 0)                      as pembelian,
      coalesce(sum(jumlah * hpp)   filter (where jenis = 'Pengurangan'), 0)                    as kerugian_penyesuaian
    from mv
  ),
  bulan as (
    select to_char(date_trunc('month', tanggal), 'YYYY-MM') as bulan,
           sum(jumlah * harga) as omzet, sum(jumlah * (harga - hpp)) as margin, sum(jumlah) as unit
    from kel group by 1
  ),
  laris as (
    select k.sparepart_id as id, p.nama, p.merek, p.satuan,
           sum(k.jumlah) as unit, sum(k.jumlah * k.harga) as omzet, sum(k.jumlah * (k.harga - k.hpp)) as margin
    from kel k join public.sparepart p on p.id = k.sparepart_id
    group by 1, 2, 3, 4
    order by unit desc, omzet desc
    limit 10
  ),
  diam as (
    select p.id, p.nama, p.merek, p.satuan, p.stok, p.stok * p.harga_beli as nilai,
           (select max(t.tanggal) from public.transaksi t join public.transaksi_detail d on d.transaksi_id = t.id
             where d.sparepart_id = p.id and t.tipe = 'keluar') as terakhir_keluar
    from public.sparepart p
    where p.aktif and p.stok > 0
  ),
  kategori as (
    select kategori, count(*) as jenis, sum(stok) as unit, sum(stok * harga_beli) as nilai
    from public.sparepart where aktif group by 1
  ),
  sup as (
    select s.nama, count(distinct m.id) as trx, sum(m.jumlah * m.harga) as total
    from mv m join public.supplier s on s.id = m.supplier_id
    where m.jenis = 'Pembelian'
    group by 1
  )
  select json_build_object(
    'dari', p_dari, 'sampai', p_sampai,
    'ringkasan', (select row_to_json(ringkas) from ringkas),
    'per_bulan', (select coalesce(json_agg(b order by b.bulan), '[]'::json) from bulan b),
    'terlaris', (select coalesce(json_agg(l order by l.unit desc, l.omzet desc), '[]'::json) from laris l),
    'tidak_bergerak', (select coalesce(json_agg(x order by x.nilai desc), '[]'::json) from diam x
                        where x.terakhir_keluar is null or x.terakhir_keluar < current_date - 90),
    'per_kategori', (select coalesce(json_agg(k order by k.nilai desc), '[]'::json) from kategori k),
    'per_supplier', (select coalesce(json_agg(x order by x.total desc), '[]'::json) from sup x)
  ) into v;
  return v;
end;
$$;

-- ---------- Keamanan (Row Level Security) ----------------------------
alter table public.pengguna         enable row level security;
alter table public.kendaraan        enable row level security;
alter table public.sparepart        enable row level security;
alter table public.kompatibilitas   enable row level security;
alter table public.supplier         enable row level security;
alter table public.transaksi        enable row level security;
alter table public.transaksi_detail enable row level security;

revoke all on all tables    in schema public from anon;
revoke all on all sequences in schema public from anon;

revoke all on all tables in schema public from authenticated;
grant select on all tables in schema public to authenticated;
grant insert on public.kendaraan to authenticated;
grant insert, update, delete on public.supplier to authenticated;
grant insert, update, delete on public.pengguna to authenticated;

drop policy if exists baca_anggota on public.kendaraan;
create policy baca_anggota on public.kendaraan        for select to authenticated using (public.is_member());
drop policy if exists tambah_anggota on public.kendaraan;
create policy tambah_anggota on public.kendaraan      for insert to authenticated with check (public.is_member());

drop policy if exists baca_anggota on public.sparepart;
create policy baca_anggota on public.sparepart        for select to authenticated using (public.is_member());

drop policy if exists baca_anggota on public.kompatibilitas;
create policy baca_anggota on public.kompatibilitas   for select to authenticated using (public.is_member());

drop policy if exists baca_anggota on public.supplier;
create policy baca_anggota on public.supplier         for select to authenticated using (public.is_member());
drop policy if exists tambah_anggota on public.supplier;
create policy tambah_anggota on public.supplier       for insert to authenticated with check (public.is_member());
drop policy if exists ubah_anggota on public.supplier;
create policy ubah_anggota on public.supplier         for update to authenticated using (public.is_member()) with check (public.is_member());
drop policy if exists hapus_anggota on public.supplier;
create policy hapus_anggota on public.supplier        for delete to authenticated using (public.is_member());

drop policy if exists baca_anggota on public.transaksi;
create policy baca_anggota on public.transaksi        for select to authenticated using (public.is_member());

drop policy if exists baca_anggota on public.transaksi_detail;
create policy baca_anggota on public.transaksi_detail for select to authenticated using (public.is_member());

drop policy if exists baca_anggota on public.pengguna;
create policy baca_anggota on public.pengguna   for select to authenticated using (public.is_member());
drop policy if exists pemilik_tambah on public.pengguna;
create policy pemilik_tambah on public.pengguna for insert to authenticated with check (public.is_pemilik());
drop policy if exists pemilik_ubah on public.pengguna;
create policy pemilik_ubah on public.pengguna   for update to authenticated
  using (public.is_pemilik() and email <> public.email_saya()) with check (public.is_pemilik());
drop policy if exists pemilik_hapus on public.pengguna;
create policy pemilik_hapus on public.pengguna  for delete to authenticated
  using (public.is_pemilik() and email <> public.email_saya());

revoke execute on all functions in schema public from public, anon;
grant execute on function
  public.profil_saya(),
  public.simpan_transaksi(text, text, date, text, bigint, text, jsonb),
  public.simpan_penyesuaian(text, text, int, text, text),
  public.simpan_sparepart(boolean, jsonb, text[]),
  public.hapus_sparepart(text),
  public.atur_aktif(text, boolean),
  public.kartu_stok(text),
  public.riwayat_plat(text),
  public.laporan(date, date),
  public.arah(text, text),
  public.email_saya(), public.peran_saya(), public.is_member(), public.is_pemilik()
to authenticated;
