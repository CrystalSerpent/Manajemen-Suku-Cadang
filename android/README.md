# Membuat APK MSC

Aplikasi HP MSC adalah **Trusted Web Activity (TWA)**: APK Android yang membuka aplikasi web MSC di mesin Chrome, layar penuh, dengan ikon sendiri. Karena berjalan di Chrome, login Google bekerja normal (Google memblokir login di WebView biasa) dan datanya sama dengan versi web.

APK membuka `https://sparkling-daifuku-19b79b.netlify.app/?app=mobile`, yaitu **mode karyawan**: Cari part, Sparepart, Barang keluar, Riwayat.

APK versi ini: package `app.netlify.sparkling_daifuku_19b79b.twa`, unduh di [Google Drive](https://drive.google.com/file/d/1cfg4mnU15KRTj4i8tkwIIWBJyKcKvZ7z/view?usp=drivesdk). File `web/.well-known/assetlinks.json` sudah berisi sidik jari kunci APK ini.

## Cara tercepat: PWABuilder (±5 menit, tanpa Android Studio)

1. Pastikan folder `web` versi terbaru sudah di-deploy ke Netlify.
2. Buka [pwabuilder.com](https://www.pwabuilder.com), masukkan `https://sparkling-daifuku-19b79b.netlify.app`, klik **Start**.
3. Klik **Package For Stores** → **Android** → **Generate Package**. Isian bawaan sudah benar (nama, ikon, warna diambil dari `manifest.webmanifest`). Pastikan *Start URL* berisi `/?app=mobile`.
4. Unduh zip-nya. Isinya: file `.apk` (untuk dipasang langsung), `.aab` (untuk Play Store), `signing.keystore` + `signing-key-info.txt` (**simpan, jangan dibagikan**), dan `assetlinks.json`.
5. Upload `assetlinks.json` ke situs di alamat `/.well-known/assetlinks.json`: taruh di `web/.well-known/assetlinks.json`, lalu deploy ulang. Tanpa file ini APK tetap jalan, hanya muncul bilah alamat kecil di atas.
6. Upload file `.apk` ke **GitHub Releases** repo ini (atau Google Drive yang dibagikan "siapa saja dengan link") supaya bisa diunduh dosen.

## Memasang APK di HP Android

1. Unduh file `.apk` dari link rilis.
2. Buka file tersebut; kalau diminta, izinkan "Instal aplikasi tidak dikenal" untuk browser/file manager.
3. Buka **MSC**, masuk dengan akun Google yang sudah didaftarkan pemilik.

## Alternatif: Bubblewrap CLI

Bagi yang punya Node.js dan JDK 17:

```bash
npm i -g @bubblewrap/cli
bubblewrap init --manifest https://sparkling-daifuku-19b79b.netlify.app/manifest.webmanifest
bubblewrap build
```

Bubblewrap mengunduh Android SDK sendiri saat pertama dijalankan dan menghasilkan `app-release-signed.apk`.
