# MSC – Manajemen Suku Cadang Bengkel

Aplikasi bengkel motor untuk **melatih karyawan baru memilih sparepart yang tepat**. Pengetahuan karyawan senior (part mana cocok untuk motor apa, ciri-cirinya, letaknya di rak) disimpan di sistem, sehingga karyawan baru tidak perlu terus bertanya.

Proyek individu Fundamen Sains Data · Muchamad Aril Kurniawan (25523115) · Kode SIRKEL: SIRKEL-04

| | Link |
| --- | --- |
| Aplikasi web | https://sparkling-daifuku-19b79b.netlify.app |
| Aplikasi HP (APK) | https://drive.google.com/file/d/1cfg4mnU15KRTj4i8tkwIIWBJyKcKvZ7z/view?usp=drivesdk |
| Notebook Machine Learning | [`ml/naive_bayes_keluhan.ipynb`](ml/naive_bayes_keluhan.ipynb) · [buka di Google Colab](https://colab.research.google.com/github/CrystalSerpent/Manajemen-Suku-Cadang/blob/main/ml/naive_bayes_keluhan.ipynb) |

## Dua aplikasi, satu data

| | Aplikasi web (laptop) | Aplikasi HP (APK) |
| --- | --- | --- |
| Untuk siapa | Pemilik dan admin | Karyawan di konter dan area servis |
| Fungsi utama | Kelola part, kecocokan part–motor, harga, supplier, barang masuk, laporan, pengguna, data keluhan untuk melatih ulang model | Cari part dari motor + keluhan, cek part cocok lewat scan barcode, baca catatan senior, catat barang keluar |
| Tampilan | Lengkap, semua menu | Ringkas: Cari part, Sparepart, Barang keluar, Riwayat |

Keduanya memakai **satu database Supabase** dan **login Google** yang sama. Kode web dan HP sama (satu `index.html`); aplikasi HP membuka mode karyawan lewat `?app=mobile`, yang juga menjadi `start_url` di manifest PWA/APK. Pemilik tetap bisa beralih ke tampilan lengkap dari HP.

### Alur end-to-end

1. **Pemilik (web)** menandai part yang cocok untuk tiap motor dan menulis catatan senior.
2. **Karyawan (HP)** memilih motor pelanggan dan mengetik keluhan, misalnya *"rem belakang bunyi"*.
3. Model **Naive Bayes** di HP menebak kategori part (Rem 99%). Aplikasi menampilkan part kategori itu yang cocok dengan motor, lengkap dengan rak, stok, dan catatan senior.
4. Kalau ragu, karyawan menekan **Tanya asisten AI** (Gemini lewat Supabase Edge Function), yang menjelaskan apa yang dicek dulu dan part mana yang paling mungkin.
5. Karyawan **scan barcode** part yang diambil. Aplikasi menjawab *cocok* atau *TIDAK cocok* untuk motor itu.
6. **Ambil & catat keluar** membuat transaksi; stok berkurang di database.
7. **Pemilik (web)** melihat keluhan yang dicari, tebakan model, koreksi karyawan, dan part yang dipilih, lalu mengunduhnya sebagai **data latih baru** (CSV) untuk melatih ulang model.

## Hak akses

Siapa pun bisa menekan "Masuk dengan Google", tetapi hanya email yang terdaftar di tabel `pengguna` yang bisa membaca atau mengubah data. Aturan dijaga di database (Row Level Security dan fungsi `security definer`), bukan hanya di tampilan.

| Peran | Bisa | Tidak bisa |
| --- | --- | --- |
| Pemilik | Semua fitur, termasuk laporan, harga, dan menu Pengguna | – |
| Admin / karyawan | Cari part, transaksi, catatan senior, scan, barang masuk/keluar | Laporan, nilai stok, mengubah harga part, mengelola pengguna |
| Email tak terdaftar | Hanya melihat layar "belum diberi akses" | Membaca data apa pun |
| Edge Function AI | Melayani hanya pengguna terdaftar; data part diambil ulang dengan hak akses si pengguna | Kunci Gemini (di Vault) tidak pernah dikirim ke browser |

## Machine Learning: Naive Bayes

- **Masalah:** dari teks keluhan pelanggan, tebak kategori sparepart (9 kategori: Ban, CVT, Filter, Kabel, Kelistrikan, Oli & cairan, Penggerak, Rem, Suspensi).
- **Algoritma:** Multinomial Naive Bayes (scikit-learn), fitur bag of words dengan normalisasi bahasa santai (`ga` → `tidak`, akhiran *-nya*).
- **Data:** 810 keluhan sintetis (`ml/data_keluhan.csv`, dibuat oleh `ml/buat_dataset.py`) + 54 kalimat uji yang ditulis terpisah (`ml/uji_manual.csv`).
- **Hasil:** akurasi data uji sintetis 99,4%; pada uji manual yang lebih realistis akurasi 87,0%, F1 makro 0,870, dan kategori yang benar selalu ada di 3 saran teratas (100%).
- **Di aplikasi:** model diekspor ke `web/ml/model_keluhan.json` (27 KB) dan dihitung langsung di perangkat, jadi tetap jalan tanpa server. Hitungan JavaScript diuji sama persis dengan scikit-learn (54/54).
- **Pemanfaatan data:** setiap pencarian dicatat di tabel `log_keluhan` (keluhan, motor, tebakan, koreksi, part dipilih). Pemilik mengunduhnya dari Dashboard untuk melatih ulang model dengan data asli.

## AI API: asisten karyawan baru

Supabase Edge Function `supabase/functions/asisten-part` memanggil **Google Gemini API**. Input: keluhan, motor, tebakan kategori dari Naive Bayes, dan part kandidat dari stok. Output: penjelasan singkat penyebab yang mungkin, urutan pengecekan, dan part dari daftar stok yang paling mungkin (dengan kode dan rak). AI diminta hanya memilih dari part yang ada di stok, tidak mengarang part atau harga.

## Struktur folder

```
web/                      aplikasi (web + PWA/APK), di-deploy ke Netlify
  index.html              seluruh aplikasi
  config.js               URL & publishable key Supabase (aman untuk publik)
  manifest.webmanifest    pengaturan aplikasi HP (start_url ?app=mobile)
  sw.js                   service worker
  ml/model_keluhan.json   model Naive Bayes hasil ekspor notebook
supabase/
  01_schema.sql           tabel, fungsi transaksi, aturan keamanan
  02_seed.sql             data contoh + akun pemilik pertama
  04_v4_karyawan_baru.sql catatan senior + log keluhan (v4)
  05_kunci_ai_vault.sql   kunci Gemini di Supabase Vault (opsional)
  functions/asisten-part/ Edge Function AI (Gemini)
ml/                       notebook, dataset, dan pembuat dataset
android/                  cara membuat APK (Trusted Web Activity)
tools/                    skrip uji otomatis (Playwright + PostgreSQL lokal)
```

## Cara menjalankan

### 1. Database (Supabase)

1. Buat project di [supabase.com](https://supabase.com) (region Singapore).
2. Di **SQL Editor**, jalankan berurutan: `supabase/01_schema.sql`, `supabase/02_seed.sql` (ganti email di bagian bawah dengan email Google pemilik), lalu `supabase/04_v4_karyawan_baru.sql`. Semua file aman dijalankan ulang.
3. **Authentication → Sign In / Providers → Google**: aktifkan, isi Client ID & Secret dari Google Cloud Console (OAuth client "Web application", redirect URI `https://<project>.supabase.co/auth/v1/callback`).
4. **Authentication → URL Configuration**: isi Site URL dengan alamat web (misalnya Netlify).

### 2. Asisten AI (Edge Function)

1. Buat API key Gemini gratis di [aistudio.google.com/apikey](https://aistudio.google.com/apikey).
2. Simpan key di server, pilih salah satu:
   - **Edge Functions → Secrets**: tambah `GEMINI_API_KEY` berisi key tadi. Opsional: `GEMINI_MODEL` (bawaan `gemini-3.5-flash-lite`).
   - **Supabase Vault** (yang dipakai proyek ini): ikuti `supabase/05_kunci_ai_vault.sql`. Kunci tersimpan terenkripsi dan hanya bisa dibaca server.
3. Deploy fungsi: lewat dashboard (**Edge Functions → Deploy a new function**, tempel `supabase/functions/asisten-part/index.ts`) atau dengan CLI:
   ```bash
   supabase functions deploy asisten-part --project-ref <project-ref>
   supabase secrets set GEMINI_API_KEY=<key> --project-ref <project-ref>
   ```
   Tanpa key, aplikasi tetap jalan; tombol asisten AI menampilkan pesan bahwa AI belum aktif.

### 3. Aplikasi web

1. Isi `web/config.js` dengan Project URL dan publishable key (Project Settings → API). **Jangan** pakai service_role key.
2. Coba di laptop: `cd web && python -m http.server 8000`, buka `http://localhost:8000` (tambahkan `http://localhost:8000` di Redirect URLs Supabase supaya login Google kembali ke sini).
3. Deploy: di Netlify, buka situs → **Deploys**, seret folder `web` ke kotak upload.

### 4. Aplikasi HP (APK)

Lihat [`android/README.md`](android/README.md): APK dibuat sebagai Trusted Web Activity dari PWA yang sudah online, jadi login Google dan data sama dengan versi web.

### 5. Notebook Machine Learning

Buka `ml/naive_bayes_keluhan.ipynb` di Google Colab, jalankan semua sel. Notebook membaca dataset, melatih model, menampilkan akurasi/presisi/recall/F1 dan confusion matrix, lalu mengekspor `model_keluhan.json`. Untuk melatih ulang dengan data asli, gabungkan CSV dari Dashboard → *Unduh data latih* ke `data_keluhan.csv`.

### 6. Uji otomatis (opsional)

`tools/uji/` berisi server tiruan Supabase di atas PostgreSQL lokal dan 39 skenario Playwright (cari part, Naive Bayes, AI, scan cocok/tidak cocok, catatan senior, transaksi, hak akses, tampilan HP).

## Belum selesai

- Modul servis lengkap (antrean, nota servis, laporan jasa) sudah dibuat di versi sebelumnya tetapi belum dipasang di database online.
- Mode latihan (kuis part untuk karyawan baru) dan tombol "lapor kecocokan salah" masih rencana.
- Model Naive Bayes masih dilatih dengan data sintetis; perlu dilatih ulang setelah data keluhan asli terkumpul.
- Impor data part dari Excel (masukan reviewer) belum dibuat.
