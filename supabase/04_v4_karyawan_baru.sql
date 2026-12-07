-- =====================================================================
-- MSC versi 4: fitur untuk melatih karyawan baru
--   1. Catatan senior (tips) per sparepart
--   2. Log pencarian keluhan: data untuk melatih ulang model Naive Bayes
-- Jalankan SETELAH 01_schema.sql dan 02_seed.sql. Aman dijalankan ulang,
-- tidak menghapus data yang sudah ada.
-- =====================================================================

-- ---------- 1. Catatan senior per part --------------------------------
alter table public.sparepart add column if not exists tips text;
alter table public.sparepart drop constraint if exists sparepart_tips_len;
alter table public.sparepart add constraint sparepart_tips_len check (tips is null or length(tips) <= 500);
alter table public.sparepart add column if not exists tips_oleh  text;
alter table public.sparepart add column if not exists tips_waktu timestamptz;

-- Pemilik dan admin sama-sama boleh menulis tips: yang paling tahu ciri part
-- justru karyawan senior, belum tentu pemilik. Siapa & kapan ikut dicatat.
create or replace function public.simpan_tips(p_id text, p_tips text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_member() then
    raise exception 'Akun ini tidak punya akses.';
  end if;
  if length(coalesce(p_tips, '')) > 500 then
    raise exception 'Catatan maksimal 500 karakter.';
  end if;
  update public.sparepart
     set tips = nullif(trim(p_tips), ''),
         tips_oleh = public.email_saya(),
         tips_waktu = now()
   where id = p_id;
  if not found then
    raise exception 'Sparepart % tidak ditemukan.', p_id;
  end if;
end;
$$;

-- ---------- 2. Log pencarian keluhan ----------------------------------
create table if not exists public.log_keluhan (
  id           bigint generated always as identity primary key,
  waktu        timestamptz not null default now(),
  oleh         text not null default public.email_saya(),
  kendaraan_id text references public.kendaraan (id) on delete set null,
  keluhan      text not null check (length(keluhan) between 3 and 300),
  tebakan      text,                 -- kategori teratas dari Naive Bayes
  yakin        numeric(5, 2),        -- peluang kategori teratas, dalam persen
  kategori_benar text,               -- diisi kalau karyawan memilih kategori lain
  dipilih      text references public.sparepart (id) on delete set null,  -- part yang akhirnya dipilih
  pakai_ai     boolean not null default false
);
create index if not exists log_keluhan_waktu_idx on public.log_keluhan (waktu desc);

alter table public.log_keluhan enable row level security;
grant select, insert on public.log_keluhan to authenticated;
grant update (kategori_benar, dipilih, pakai_ai) on public.log_keluhan to authenticated;

drop policy if exists baca_anggota on public.log_keluhan;
create policy baca_anggota on public.log_keluhan for select to authenticated using (public.is_member());
drop policy if exists tambah_anggota on public.log_keluhan;
create policy tambah_anggota on public.log_keluhan for insert to authenticated
  with check (public.is_member() and oleh = public.email_saya());
drop policy if exists ubah_milik_sendiri on public.log_keluhan;
create policy ubah_milik_sendiri on public.log_keluhan for update to authenticated
  using (public.is_member() and oleh = public.email_saya())
  with check (public.is_member() and oleh = public.email_saya());

-- ---------- hak menjalankan fungsi ------------------------------------
revoke execute on function public.simpan_tips(text, text) from public, anon;
grant execute on function public.simpan_tips(text, text) to authenticated;

-- ---------- contoh catatan senior (hanya kalau masih kosong) ----------
update public.sparepart set tips = v.tips, tips_oleh = 'contoh', tips_waktu = now()
from (values
  ('P004', 'Kampas depan Vario/PCX beda dengan Beat (P005). Cek dulu: Vario 125/150 dan PCX pakai P004.'),
  ('P005', 'Untuk Beat, Scoopy, Genio. Jangan tertukar dengan P004 yang bentuknya mirip tapi lebih panjang.'),
  ('P006', 'Kampas tromol belakang. Sebelum ganti, bersihkan debu tromol dan cek per kampas.'),
  ('P008', 'Busi untuk mesin injeksi Honda/Yamaha 125–160. Supra & Mio karbu pakai P009, jangan tertukar.'),
  ('P010', 'Satu kit: v-belt + roller + slider. Kalau v-belt saja sudah retak tapi roller masih bagus, tawarkan P011/P033 dulu.'),
  ('P011', 'V-belt Beat/Scoopy/Genio. Cek kode di v-belt lama sebelum ambil; v-belt Vario lebih panjang.'),
  ('P015', 'Sebelum ganti aki, cek dulu tegangan pengisian (kiprok). Aki baru bisa cepat soak kalau kiprok rusak.'),
  ('P022', 'Minyak rem DOT 3. Jangan dicampur DOT 5. Kalau minyak rem cepat habis, cek kebocoran di kaliper.')
) as v(id, tips)
where sparepart.id = v.id and sparepart.tips is null;
