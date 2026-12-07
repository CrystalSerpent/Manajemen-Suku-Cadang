-- =====================================================================
-- Stok Bengkel: data contoh + akun pemilik pertama (versi 2)
-- WAJIB: ganti email di bagian paling bawah dengan email Google kamu.
-- Riwayat transaksi 4 bulan dibuat otomatis HANYA jika tabel transaksi
-- masih kosong. Untuk mengulang data contoh, jalankan 03_ulang_data_contoh.sql.
-- =====================================================================

insert into public.kendaraan (id, merek, model, tahun_awal, tahun_akhir) values
  ('beat',     'Honda',  'BeAT',         2016, 2024),
  ('scoopy',   'Honda',  'Scoopy',       2017, 2024),
  ('vario125', 'Honda',  'Vario 125',    2018, 2024),
  ('vario150', 'Honda',  'Vario 150',    2018, 2022),
  ('pcx',      'Honda',  'PCX 160',      2021, 2024),
  ('supra',    'Honda',  'Supra X 125',  2014, 2022),
  ('genio',    'Honda',  'Genio',        2019, null),
  ('nmax',     'Yamaha', 'NMAX 155',     2020, 2024),
  ('aerox',    'Yamaha', 'Aerox 155',    2021, 2024),
  ('mio',      'Yamaha', 'Mio M3 125',   2015, 2023),
  ('satria',   'Suzuki', 'Satria F150',  2016, 2023)
on conflict do nothing;

insert into public.supplier (nama, kontak, alamat) values
  ('CV Sumber Motor Jogja',     '0274 512 330',   'Jl. Magelang Km 5, Sleman'),
  ('Toko Sinar Jaya Sparepart', '0812 2711 4090', 'Jl. Parangtritis 88, Bantul'),
  ('UD Maju Motor',             '0274 889 120',   'Jl. Wonosari Km 7, Bantul')
on conflict do nothing;

-- Data part + parameter simulasi (pop = rata-rata unit terjual per hari,
-- henti = berhenti laku sejak n hari lalu, untuk contoh part tidak bergerak).
drop table if exists seed_part;
create temp table seed_part (
  id text, nama text, kategori text, merek text, satuan text, beli numeric, jual numeric,
  awal int, min int, rak text, pop float, henti int, supplier text, cocok text[], barcode text
);

insert into seed_part values
  ('P001','Oli Mesin MPX2 10W-30 0,8 L','Oli & cairan','AHM Oil','botol',48000,58000,30,10,'A1',0.90,null,'CV Sumber Motor Jogja','{beat,scoopy,vario125,vario150,pcx,genio}','8997001100011'),
  ('P002','Oli Yamalube Matic 0,8 L','Oli & cairan','Yamalube','botol',45000,55000,24,10,'A1',0.60,null,'UD Maju Motor','{nmax,aerox,mio}','8997001100028'),
  ('P003','Oli Gardan 120 ml','Oli & cairan','AHM Oil','botol',15000,20000,30,10,'A2',0.55,null,'CV Sumber Motor Jogja','{beat,scoopy,vario125,vario150,pcx,genio}','8997001100035'),
  ('P004','Kampas Rem Depan','Rem','AHM','set',42000,55000,8,5,'B1',0.15,null,'CV Sumber Motor Jogja','{vario125,vario150,pcx}','8997001100042'),
  ('P005','Kampas Rem Depan','Rem','Aspira','set',30000,42000,12,5,'B1',0.20,null,'Toko Sinar Jaya Sparepart','{beat,scoopy,genio}','8997001100059'),
  ('P006','Kampas Rem Belakang (tromol)','Rem','Aspira','set',28000,38000,12,5,'B2',0.20,null,'Toko Sinar Jaya Sparepart','{beat,scoopy,vario125,genio}','8997001100066'),
  ('P007','Kampas Rem Depan','Rem','YGP','set',45000,60000,6,4,'B1',0.13,null,'UD Maju Motor','{nmax,aerox}','8997001100073'),
  ('P008','Busi NGK CPR9EA-9','Kelistrikan','NGK','pcs',17000,25000,30,12,'C1',0.35,null,'CV Sumber Motor Jogja','{vario125,vario150,pcx,nmax,aerox}','8997001100080'),
  ('P009','Busi NGK C7HSA','Kelistrikan','NGK','pcs',13000,20000,20,12,'C1',0.15,null,'CV Sumber Motor Jogja','{supra,mio}','8997001100097'),
  ('P010','V-Belt Kit','CVT','AHM','set',145000,185000,4,3,'D1',0.06,null,'CV Sumber Motor Jogja','{vario125}','8997001100103'),
  ('P011','V-Belt','CVT','AHM','pcs',110000,140000,5,3,'D1',0.08,null,'CV Sumber Motor Jogja','{beat,scoopy,genio}','8997001100110'),
  ('P012','Roller Set 18 gr','CVT','AHM','set',55000,75000,6,4,'D2',0.08,null,'CV Sumber Motor Jogja','{vario125,vario150}','8997001100127'),
  ('P013','Filter Udara','Filter','AHM','pcs',48000,65000,8,4,'E1',0.12,null,'CV Sumber Motor Jogja','{beat,scoopy,genio}','8997001100134'),
  ('P014','Filter Udara','Filter','YGP','pcs',55000,72000,8,4,'E1',0.10,null,'UD Maju Motor','{nmax,aerox}','8997001100141'),
  ('P015','Aki GS GTZ5S','Kelistrikan','GS Astra','pcs',210000,260000,4,2,'F1',0.05,null,'Toko Sinar Jaya Sparepart','{beat,scoopy,vario125,supra,mio,genio}','8997001100158'),
  ('P016','Ban Luar 80/90-14','Ban','IRC','pcs',165000,205000,6,3,'G1',0.07,null,'UD Maju Motor','{beat,scoopy,vario125,mio,genio}','8997001100165'),
  ('P017','Ban Luar 110/70-13','Ban','IRC','pcs',260000,315000,4,2,'G1',0.05,null,'UD Maju Motor','{nmax,aerox}','8997001100172'),
  ('P018','Bohlam Lampu Depan','Kelistrikan','Osram','pcs',22000,32000,15,6,'C2',0.10,null,'Toko Sinar Jaya Sparepart','{supra,mio,satria}','8997001100189'),
  ('P019','Rantai Kit (Gear Set)','Penggerak','AHM','set',210000,265000,3,2,'D3',0.04,null,'CV Sumber Motor Jogja','{supra}','8997001100196'),
  ('P020','Kabel Gas','Kabel','Aspira','pcs',25000,35000,6,3,'H1',0.06,null,'Toko Sinar Jaya Sparepart','{beat,scoopy}','8997001100202'),
  ('P021','Coolant Radiator 500 ml','Oli & cairan','AHM','botol',22000,30000,18,6,'A2',0.25,null,'CV Sumber Motor Jogja','{vario125,vario150,pcx,nmax,aerox}','8997001100219'),
  ('P022','Minyak Rem DOT 3 50 ml','Oli & cairan','Prestone','botol',12000,18000,25,8,'A2',0.15,null,'Toko Sinar Jaya Sparepart','{beat,scoopy,vario125,vario150,pcx,supra,genio,nmax,aerox,mio,satria}','8997001100226'),
  ('P023','Kampas Kopling Ganda','CVT','AHM','set',180000,230000,4,2,'D2',0.04,null,'CV Sumber Motor Jogja','{vario150,pcx}','8997001100233'),
  ('P024','Seal Shock Depan','Suspensi','Aspira','set',30000,42000,12,4,'H2',0.08,null,'Toko Sinar Jaya Sparepart','{beat,scoopy,vario125,mio}','8997001100240'),
  ('P025','Oli Mesin Federal Ultratec 0,8 L','Oli & cairan','Federal Oil','botol',42000,52000,20,8,'A1',0.30,null,'Toko Sinar Jaya Sparepart','{beat,scoopy,vario125,genio,mio}','8997001100257'),
  ('P026','Oli Mesin 4T 20W-50 1 L','Oli & cairan','Enduro','botol',50000,62000,15,6,'A1',0.15,null,'Toko Sinar Jaya Sparepart','{supra,satria}','8997001100264'),
  ('P027','Kampas Rem Belakang (cakram)','Rem','YGP','set',40000,55000,6,3,'B2',0.06,null,'UD Maju Motor','{nmax,aerox}','8997001100271'),
  ('P028','Busi Iridium IRIDIUM IX','Kelistrikan','NGK','pcs',85000,115000,6,2,'C1',0.04,null,'CV Sumber Motor Jogja','{vario125,vario150,pcx,nmax,aerox}','8997001100288'),
  ('P029','Lampu Sein Kuning','Kelistrikan','Osram','pcs',8000,12000,20,8,'C2',0.10,null,'Toko Sinar Jaya Sparepart','{beat,scoopy,vario125,supra,mio,genio}','8997001100295'),
  ('P030','Kiprok (Regulator)','Kelistrikan','AHM','pcs',95000,130000,3,1,'F2',0.02,null,'CV Sumber Motor Jogja','{beat,scoopy,vario125}','8997001100301'),
  ('P031','Relay Starter','Kelistrikan','Aspira','pcs',35000,50000,5,2,'F2',0.03,null,'Toko Sinar Jaya Sparepart','{beat,scoopy,vario125,vario150,genio}','8997001100318'),
  ('P032','Roller Set 15 gr','CVT','YGP','set',65000,85000,5,3,'D2',0.05,null,'UD Maju Motor','{nmax,aerox}','8997001100325'),
  ('P033','V-Belt','CVT','YGP','pcs',150000,190000,4,2,'D1',0.04,null,'UD Maju Motor','{nmax,aerox}','8997001100332'),
  ('P034','Mangkok Kopling','CVT','AHM','pcs',120000,160000,3,1,'D3',0.02,null,'CV Sumber Motor Jogja','{beat,scoopy,vario125}','8997001100349'),
  ('P035','Filter Oli','Filter','YGP','pcs',18000,28000,10,4,'E2',0.08,null,'UD Maju Motor','{nmax,aerox,satria}','8997001100356'),
  ('P036','Saringan Bensin','Filter','Aspira','pcs',10000,15000,12,4,'E2',0.05,null,'Toko Sinar Jaya Sparepart','{supra,mio,satria}','8997001100363'),
  ('P037','Ban Dalam 17','Ban','IRC','pcs',35000,45000,10,4,'G2',0.06,null,'UD Maju Motor','{supra,satria}','8997001100370'),
  ('P038','Ban Luar 90/90-14','Ban','FDR','pcs',190000,235000,4,2,'G1',0.04,null,'UD Maju Motor','{beat,scoopy,vario125,vario150,genio}','8997001100387'),
  ('P039','Pentil Ban Tubeless','Ban','Aspira','pcs',5000,10000,40,10,'G2',0.12,null,'Toko Sinar Jaya Sparepart','{beat,scoopy,vario125,vario150,pcx,genio,nmax,aerox,mio}','8997001100394'),
  ('P040','Kabel Rem Belakang','Kabel','Aspira','pcs',22000,32000,6,3,'H1',0.04,null,'Toko Sinar Jaya Sparepart','{beat,scoopy,mio}','8997001100400'),
  ('P041','Kabel Speedometer','Kabel','Aspira','pcs',30000,42000,4,2,'H1',0.02,null,'Toko Sinar Jaya Sparepart','{supra,mio}','8997001100417'),
  ('P042','Bearing Komstir Set','Suspensi','KTC','set',45000,65000,4,2,'H2',0.03,null,'Toko Sinar Jaya Sparepart','{beat,scoopy,vario125,supra,mio}','8997001100424'),
  ('P043','Gear Set 428','Penggerak','SSS','set',230000,295000,3,1,'D3',0.02,null,'UD Maju Motor','{satria}','8997001100431'),
  -- part yang tidak laku sejak lama atau tidak pernah laku (contoh untuk laporan)
  ('P044','Shock Belakang Racing 300 mm','Suspensi','Daytona','pcs',450000,560000,4,1,'H3',0.00,null,'UD Maju Motor','{beat,scoopy,mio}','8997001100448'),
  ('P045','Ban Luar 130/70-13','Ban','FDR','pcs',320000,390000,3,1,'G1',0.00,null,'UD Maju Motor','{pcx,nmax}','8997001100455'),
  ('P046','Velg Racing 14 inci','Penggerak','Rossi','set',850000,1050000,2,1,'H3',0.00,null,'UD Maju Motor','{beat,scoopy,mio}','8997001100462'),
  ('P047','Knalpot Racing','Penggerak','Daytona','pcs',600000,750000,3,1,'H3',0.03,100,'UD Maju Motor','{beat,scoopy,vario125}','8997001100479'),
  ('P048','Lampu LED Depan H4','Kelistrikan','Philips','pcs',95000,135000,8,2,'C2',0.06,95,'Toko Sinar Jaya Sparepart','{supra,mio,satria}','8997001100486');

insert into public.sparepart (id, nama, kategori, merek, satuan, harga_beli, harga_jual, stok, stok_min, rak, barcode)
select id, nama, kategori, merek, satuan, beli, jual, 0, min, rak, barcode from seed_part
on conflict do nothing;

insert into public.kompatibilitas (sparepart_id, kendaraan_id)
select s.id, k from seed_part s, unnest(s.cocok) k
where exists (select 1 from public.kendaraan where id = k)
on conflict do nothing;

-- ---------- Simulasi transaksi 4 bulan -------------------------------
do $$
declare
  v_mulai   int := 120;              -- hari ke belakang
  d         int;
  hari      date;
  menit     int;
  sp        record;
  ev        record;
  q         int;
  tid       text;
  n_item    int;
  plats     text[];
  huruf     text := 'ABCDEFGHJKLMNPRSTUVWXYZ';
  i         int;
  sup_id    bigint;
begin
  if exists (select 1 from public.transaksi) then
    raise notice 'Transaksi sudah ada, simulasi data contoh dilewati.';
    return;
  end if;
  perform setseed(0.4242);

  -- 70 plat pelanggan langganan
  for i in 1..70 loop
    plats := plats || ((array['AB','AB','AB','AD','AA','H'])[1 + floor(random() * 6)::int] || ' ' ||
              (1000 + floor(random() * 8999)::int)::text || ' ' ||
              substr(huruf, 1 + floor(random() * 23)::int, 1) || substr(huruf, 1 + floor(random() * 23)::int, 1));
  end loop;

  create temp table sim on commit drop as
    select id, awal as stok, min, pop, henti, beli, jual, supplier from seed_part;

  -- Saldo awal semua part
  insert into public.transaksi (id, tipe, jenis, tanggal, waktu, dibuat_oleh)
  values ('M-0001', 'masuk', 'Saldo awal', current_date - v_mulai, (current_date - v_mulai) + time '07:30', 'data contoh');
  insert into public.transaksi_detail (transaksi_id, sparepart_id, jumlah, harga, hpp)
  select 'M-0001', id, stok, beli, beli from sim where stok > 0;
  perform setval('public.seq_masuk', 1);

  for d in reverse v_mulai - 1 .. 1 loop
    hari  := current_date - d;
    menit := 8 * 60 + floor(random() * 30)::int;

    -- Kejadian penjualan hari ini
    create temp table ev_hari on commit drop as
      select s.id, 1 + (random() < 0.15)::int as q, random() as urut
      from sim s
      where s.pop > 0 and (s.henti is null or d > s.henti)
        and random() < s.pop * (case when extract(dow from hari) = 0 then 0.3 else 1 end);
    -- Satu transaksi berisi 1-3 part
    while exists (select 1 from ev_hari) loop
      n_item := 1 + floor(random() * 3)::int;
      tid := 'K-' || lpad(nextval('public.seq_keluar')::text, 4, '0');
      menit := menit + 10 + floor(random() * 50)::int;
      if random() < 0.68 then
        insert into public.transaksi (id, tipe, jenis, tanggal, waktu, plat, dibuat_oleh)
        values (tid, 'keluar', 'Pemakaian', hari, hari + make_interval(mins => least(menit, 17 * 60 + 30)),
                plats[1 + floor(random() * 70)::int], 'data contoh');
      else
        insert into public.transaksi (id, tipe, jenis, tanggal, waktu, dibuat_oleh)
        values (tid, 'keluar', 'Penjualan', hari, hari + make_interval(mins => least(menit, 17 * 60 + 30)), 'data contoh');
      end if;
      for ev in select e.id, e.q from ev_hari e order by e.urut limit n_item loop
        select stok into q from sim where id = ev.id;
        if q >= ev.q then
          insert into public.transaksi_detail (transaksi_id, sparepart_id, jumlah, harga, hpp)
          select tid, ev.id, ev.q, jual, beli from sim where id = ev.id;
          update sim set stok = stok - ev.q where id = ev.id;
        end if;
        delete from ev_hari where id = ev.id;
      end loop;
      if not exists (select 1 from public.transaksi_detail where transaksi_id = tid) then
        delete from public.transaksi where id = tid;
      end if;
    end loop;
    drop table ev_hari;

    -- Penyesuaian contoh
    if d = 47 then
      insert into public.transaksi (id, tipe, jenis, tanggal, waktu, alasan, catatan, dibuat_oleh)
      values ('S-0001', 'penyesuaian', 'Pengurangan', hari, hari + time '16:40', 'Rusak', 'Bohlam pecah saat dipindah rak', 'data contoh');
      insert into public.transaksi_detail (transaksi_id, sparepart_id, jumlah, harga, hpp)
      select 'S-0001', 'P018', 1, beli, beli from sim where id = 'P018' and stok >= 1;
      update sim set stok = stok - 1 where id = 'P018' and stok >= 1;
    end if;
    if d = 15 then
      insert into public.transaksi (id, tipe, jenis, tanggal, waktu, alasan, catatan, dibuat_oleh)
      values ('S-0002', 'penyesuaian', 'Penambahan', hari, hari + time '17:10', 'Selisih opname', 'Hitung ulang rak C1 akhir bulan', 'data contoh');
      insert into public.transaksi_detail (transaksi_id, sparepart_id, jumlah, harga, hpp)
      select 'S-0002', 'P009', 2, beli, beli from sim where id = 'P009';
      update sim set stok = stok + 2 where id = 'P009';
    end if;

    -- Belanja ulang tiap Senin dan Kamis: part yang stoknya <= minimum, per supplier.
    -- Minggu terakhir belum belanja, jadi beberapa part tampil "perlu dibeli".
    for sp in
      select distinct supplier from sim
      where stok <= min and pop > 0 and (henti is null or d > henti)
        and extract(dow from hari) in (1, 4) and d > 7 and random() < 0.85
    loop
      select id into sup_id from public.supplier where nama = sp.supplier;
      tid := 'M-' || lpad(nextval('public.seq_masuk')::text, 4, '0');
      insert into public.transaksi (id, tipe, jenis, tanggal, waktu, supplier_id, nota, dibuat_oleh)
      values (tid, 'masuk', 'Pembelian', hari, hari + time '17:45', sup_id,
              'INV-' || to_char(hari, 'YYMMDD') || '-' || (10 + floor(random() * 89)::int), 'data contoh');
      insert into public.transaksi_detail (transaksi_id, sparepart_id, jumlah, harga, hpp)
      select tid, id, greatest(min * 3 - stok, 1), beli, beli from sim
      where supplier = sp.supplier and stok <= min and pop > 0 and (henti is null or d > henti);
      update sim set stok = stok + greatest(min * 3 - stok, 1)
      where supplier = sp.supplier and stok <= min and pop > 0 and (henti is null or d > henti);
    end loop;
  end loop;

  -- Dua transaksi hari ini
  for i in 1..2 loop
    tid := 'K-' || lpad(nextval('public.seq_keluar')::text, 4, '0');
    insert into public.transaksi (id, tipe, jenis, tanggal, waktu, plat, dibuat_oleh)
    values (tid, 'keluar', case when i = 1 then 'Pemakaian' else 'Penjualan' end, current_date,
            now() - make_interval(mins => 30 * (3 - i)), case when i = 1 then plats[1] end, 'data contoh');
    insert into public.transaksi_detail (transaksi_id, sparepart_id, jumlah, harga, hpp)
    select tid, id, 1, jual, beli from sim where id = case when i = 1 then 'P001' else 'P008' end and stok >= 1;
    update sim set stok = stok - 1 where id = case when i = 1 then 'P001' else 'P008' end and stok >= 1;
  end loop;

  update public.sparepart p set stok = s.stok from sim s where s.id = p.id;
  perform setval('public.seq_penyesuaian', 2);
end;
$$;

drop table if exists seed_part;

-- Nomor transaksi berikutnya melanjutkan data yang ada.
select setval('public.seq_keluar', greatest((select coalesce(max(substr(id, 3)::int), 0) from public.transaksi where id like 'K-%'), 1));
select setval('public.seq_masuk',  greatest((select coalesce(max(substr(id, 3)::int), 0) from public.transaksi where id like 'M-%'), 1));
select setval('public.seq_penyesuaian', greatest((select coalesce(max(substr(id, 3)::int), 0) from public.transaksi where id like 'S-%'), 1));

-- Lengkapi hpp transaksi lama (versi 1) agar laporan margin bisa dihitung.
update public.transaksi_detail d set hpp = p.harga_beli
from public.sparepart p where p.id = d.sparepart_id and d.hpp is null;

-- ---------- Akun pemilik pertama ------------------------------------
-- Ganti dengan email Google yang akan kamu pakai untuk login.
insert into public.pengguna (email, nama, peran)
values (lower('GANTI-DENGAN-EMAIL-GOOGLE-KAMU@gmail.com'), 'Pemilik', 'pemilik')
on conflict (email) do update set peran = 'pemilik';
