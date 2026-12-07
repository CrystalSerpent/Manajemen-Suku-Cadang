"""Menyusun naive_bayes_keluhan.ipynb lalu menjalankan semua sel supaya output ikut tersimpan.
(Alat bantu pembuatan saja; notebook-nya bisa dibuka & dijalankan ulang di Google Colab.)"""
import base64, contextlib, io, json, os, sys, traceback
from pathlib import Path

HERE = Path(__file__).parent
os.chdir(HERE)

cells = []
def md(s): cells.append(("markdown", s.strip("\n")))
def code(s): cells.append(("code", s.strip("\n")))

md("""
# MSC — Naive Bayes: tebak kategori sparepart dari keluhan pelanggan

**Masalah:** karyawan baru di bengkel sering bingung, keluhan seperti *"rem belakang bunyi"* atau *"tarikan berat"* itu urusan part apa.
**Tujuan model:** dari teks keluhan, menebak **kategori sparepart** (Rem, CVT, Kelistrikan, …). Aplikasi lalu menampilkan part di kategori itu yang **cocok dengan motor pelanggan**, lengkap dengan rak dan stok.

**Kenapa Naive Bayes?** Data berupa teks pendek, kelasnya sedikit (9), data latih masih kecil. Multinomial Naive Bayes cepat, ringan (model cukup ~20 KB sehingga bisa jalan langsung di HP tanpa server), dan mudah dijelaskan: tiap kata punya "bobot" ke tiap kategori.

**Fitur (X):** kata-kata di kalimat keluhan (bag of words).  **Target (y):** kolom `kategori`.

> Catatan jujur: `data_keluhan.csv` adalah **data sintetis** yang disusun dari pola keluhan umum di bengkel, lalu divariasikan otomatis (`buat_dataset.py`). Karena itu model juga diuji dengan `uji_manual.csv`, yaitu 54 kalimat yang ditulis terpisah dengan gaya bahasa berbeda, supaya kelihatan performa yang lebih realistis.
""")

code("""
import json, re
from pathlib import Path
import numpy as np
import pandas as pd
import matplotlib.pyplot as plt
from sklearn.feature_extraction.text import CountVectorizer
from sklearn.naive_bayes import MultinomialNB
from sklearn.model_selection import train_test_split
from sklearn.metrics import accuracy_score, precision_score, recall_score, f1_score, classification_report, ConfusionMatrixDisplay

# Di Google Colab: upload data_keluhan.csv dan uji_manual.csv, atau ambil dari repo GitHub.
REPO_RAW = 'https://raw.githubusercontent.com/CrystalSerpent/Manajemen-Suku-Cadang/main/ml/'
for nama in ['data_keluhan.csv', 'uji_manual.csv']:
    if not Path(nama).exists():
        import urllib.request
        urllib.request.urlretrieve(REPO_RAW + nama, nama)

data = pd.read_csv('data_keluhan.csv')
uji_manual = pd.read_csv('uji_manual.csv')
print('Data latih+uji :', data.shape)
print('Uji manual     :', uji_manual.shape)
data.sample(5, random_state=1)
""")

code("""
data['kategori'].value_counts()
""")

md("""
## 1. Normalisasi teks
Pelanggan menulis dengan bahasa santai dan salah ketik. Sebelum dihitung, teks dirapikan:
huruf kecil → ambil kata (huruf/angka) → buang akhiran *-nya* (`tarikannya` → `tarikan`) → samakan kata santai (`ga` → `tidak`, `udah` → `sudah`).
Aturan yang **sama persis** dipakai di aplikasi (JavaScript), jadi hasil di notebook = hasil di aplikasi.
""")

code("""
NORMAL = {'ga': 'tidak', 'gak': 'tidak', 'nggak': 'tidak', 'tdk': 'tidak', 'gk': 'tidak', 'udah': 'sudah', 'sdh': 'sudah',
          'kalo': 'kalau', 'klo': 'kalau', 'pas': 'waktu', 'wktu': 'waktu', 'cepet': 'cepat', 'vbelt': 'v belt',
          'speedo': 'speedometer', 'odometer': 'kilometer', 'abis': 'habis', 'bunyi2': 'bunyi', 'sy': 'saya',
          'aku': 'saya', 'dgn': 'dengan', 'kenceng': 'kencang', 'diem': 'diam', 'nyala': 'hidup'}

def normalisasi(teks):
    hasil = []
    for kata in re.findall(r'[a-z0-9]+', str(teks).lower()):
        if kata.endswith('nya') and len(kata) > 5:
            kata = kata[:-3]
        hasil.append(NORMAL.get(kata, kata))
    return ' '.join(hasil)

for contoh in ['Tarikannya berat bgt, udah ga kuat nanjak', 'Vbelt nya retak retak']:
    print(contoh, '->', normalisasi(contoh))
""")

md("## 2. Bagi data latih dan data uji (80 : 20)")
code("""
X = data['keluhan'].map(normalisasi)
y = data['kategori']
X_train, X_test, y_train, y_test = train_test_split(X, y, test_size=0.2, random_state=42, stratify=y)

vektor = CountVectorizer(token_pattern=r'[a-z0-9]+')
Xtr = vektor.fit_transform(X_train)
Xte = vektor.transform(X_test)
print('Jumlah kata unik (fitur):', len(vektor.vocabulary_))
print('Data latih:', Xtr.shape[0], '| Data uji:', Xte.shape[0])
""")

md("## 3. Latih Multinomial Naive Bayes")
code("""
model = MultinomialNB(alpha=0.5)   # alpha = smoothing, supaya kata yang belum pernah muncul tidak membuat peluang 0
model.fit(Xtr, y_train)

def metrik(y_true, y_pred, judul):
    print(judul)
    print(f"  Akurasi : {accuracy_score(y_true, y_pred):.3f}")
    print(f"  Presisi : {precision_score(y_true, y_pred, average='macro', zero_division=0):.3f}  (macro)")
    print(f"  Recall  : {recall_score(y_true, y_pred, average='macro', zero_division=0):.3f}  (macro)")
    print(f"  F1      : {f1_score(y_true, y_pred, average='macro', zero_division=0):.3f}  (macro)")

metrik(y_test, model.predict(Xte), 'Data uji (20% dari data sintetis):')
""")

code("""
print(classification_report(y_test, model.predict(Xte), zero_division=0))
""")

code("""
fig, ax = plt.subplots(figsize=(7.5, 6.5))
ConfusionMatrixDisplay.from_predictions(y_test, model.predict(Xte), ax=ax, xticks_rotation=45, colorbar=False, cmap='Blues')
ax.set_title('Confusion matrix — data uji sintetis')
plt.tight_layout(); plt.show()
""")

md("""
## 4. Uji yang lebih jujur: kalimat yang ditulis terpisah
Skor di atas tinggi karena data uji masih "bersaudara" dengan data latih (dibuat dari pola yang sama).
`uji_manual.csv` berisi kalimat dengan gaya berbeda, mendekati cara pelanggan sungguhan bercerita.
Aplikasi menampilkan **3 kategori teratas**, jadi akurasi top-3 juga dihitung.
""")

code("""
Xm = vektor.transform(uji_manual['keluhan'].map(normalisasi))
prob = model.predict_proba(Xm)
kelas = model.classes_
pred1 = kelas[prob.argmax(axis=1)]
top3 = [set(kelas[np.argsort(-p)[:3]]) for p in prob]

metrik(uji_manual['kategori'], pred1, 'Uji manual (54 kalimat):')
print(f"  Top-3   : {np.mean([k in s for k, s in zip(uji_manual['kategori'], top3)]):.3f}  (kategori benar ada di 3 saran teratas)")
""")

code("""
salah = uji_manual.assign(tebakan=pred1)[lambda d: d['kategori'] != d['tebakan']]
print(f'{len(salah)} kalimat salah tebak:')
salah
""")

md("## 5. Coba prediksi")
code("""
def tebak(keluhan, n=3):
    p = model.predict_proba(vektor.transform([normalisasi(keluhan)]))[0]
    urut = np.argsort(-p)[:n]
    return [(str(kelas[i]), round(float(p[i]) * 100, 1)) for i in urut]

for k in ['Beat rem belakang bunyi', 'motor gredek pas mulai jalan', 'pagi2 susah distarter', 'ban bocor kena paku', 'bensin boros banget']:
    print(f'{k:35s} -> {tebak(k)}')
""")

md("""
## 6. Ekspor model untuk aplikasi
Naive Bayes cukup disimpan sebagai angka: peluang awal tiap kategori (`log prior`) dan bobot tiap kata per kategori (`log likelihood`).
Aplikasi (web & HP) menghitung skornya sendiri di perangkat, jadi tidak perlu server dan tetap jalan saat sinyal jelek.
Model dilatih ulang pakai **seluruh** data sintetis sebelum diekspor.
""")

code("""
vektor_final = CountVectorizer(token_pattern=r'[a-z0-9]+')
X_all = vektor_final.fit_transform(data['keluhan'].map(normalisasi))
model_final = MultinomialNB(alpha=0.5).fit(X_all, data['kategori'])

kata = vektor_final.get_feature_names_out().tolist()
ekspor = {
    'versi': 1,
    'algoritma': 'MultinomialNB',
    'alpha': 0.5,
    'normal': NORMAL,
    'kelas': model_final.classes_.tolist(),
    'log_prior': [round(float(v), 5) for v in model_final.class_log_prior_],
    'kata': kata,
    'log_prob': [[round(float(v), 4) for v in baris] for baris in model_final.feature_log_prob_],
    'dilatih_dari': f'{len(data)} keluhan sintetis',
    'uji_manual': {'akurasi_top1': round(float(accuracy_score(uji_manual['kategori'], pred1)), 3),
                   'akurasi_top3': round(float(np.mean([k in s for k, s in zip(uji_manual['kategori'], top3)])), 3)},
}
tujuan = Path('../web/ml/model_keluhan.json') if Path('../web').exists() else Path('model_keluhan.json')
tujuan.parent.mkdir(parents=True, exist_ok=True)
tujuan.write_text(json.dumps(ekspor, ensure_ascii=False, separators=(',', ':')), encoding='utf-8')
print('Tersimpan:', tujuan, f'({tujuan.stat().st_size / 1024:.1f} KB,', len(kata), 'kata,', len(ekspor['kelas']), 'kategori)')
""")

md("""
## 7. Keterbatasan dan langkah berikutnya
- Data latih masih sintetis. Setelah aplikasi dipakai, setiap keluhan yang dicatat bersama part yang benar-benar dipasang menjadi data latih baru, lalu model dilatih ulang.
- Model hanya menebak **kategori**, bukan part spesifik. Pemilihan part tetap dibatasi oleh data kecocokan part–motor di Supabase, dan karyawan tetap memastikan dengan scan barcode.
- Kesalahan yang masih terjadi umumnya pada kata yang dipakai lintas kategori (misalnya *bunyi*, *retak*, *getar*). Ini wajar untuk Naive Bayes yang menganggap tiap kata berdiri sendiri.
""")

# ---------- jalankan sel & simpan output ----------
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

ns = {}
nb_cells = []
count = 0
for kind, src in cells:
    if kind == 'markdown':
        nb_cells.append({"cell_type": "markdown", "metadata": {}, "source": src.splitlines(keepends=True)})
        continue
    count += 1
    outputs = []
    buf = io.StringIO()
    figs = []
    orig_show = plt.show
    def fake_show(*a, **k):
        for num in plt.get_fignums():
            fig = plt.figure(num); b = io.BytesIO(); fig.savefig(b, format='png', dpi=110, bbox_inches='tight')
            figs.append(base64.b64encode(b.getvalue()).decode()); plt.close(fig)
    plt.show = fake_show
    try:
        with contextlib.redirect_stdout(buf):
            lines = src.rstrip().split('\n')
            # nilai baris terakhir ditampilkan seperti Jupyter
            last = lines[-1]
            body = '\n'.join(lines[:-1])
            value = None
            is_expr = not last.startswith((' ', '\t')) and not any(last.startswith(k) for k in ('for ', 'print', 'if ', 'def ', 'import ', 'from ', 'plt.', 'tujuan', 'metrik', 'with ', 'fig')) and '=' not in last.split('(')[0]
            if is_expr:
                exec(compile(body, f'<cell{count}>', 'exec'), ns)
                value = eval(compile(last, f'<cell{count}>', 'eval'), ns)
            else:
                exec(compile(src, f'<cell{count}>', 'exec'), ns)
    except Exception:
        traceback.print_exc()
        sys.exit(1)
    finally:
        plt.show = orig_show
    text = buf.getvalue()
    if text:
        outputs.append({"output_type": "stream", "name": "stdout", "text": text.splitlines(keepends=True)})
    for f in figs:
        outputs.append({"output_type": "display_data", "metadata": {}, "data": {"image/png": f, "text/plain": ["<Figure>"]}})
    if value is not None:
        data = {"text/plain": [str(value)]}
        if hasattr(value, 'to_html'):
            data["text/html"] = [value.to_html()]
        outputs.append({"output_type": "execute_result", "execution_count": count, "metadata": {}, "data": data})
    nb_cells.append({"cell_type": "code", "execution_count": count, "metadata": {}, "outputs": outputs, "source": src.splitlines(keepends=True)})

nb = {"cells": nb_cells, "metadata": {"kernelspec": {"display_name": "Python 3", "language": "python", "name": "python3"},
      "language_info": {"name": "python"}, "colab": {"provenance": []}}, "nbformat": 4, "nbformat_minor": 5}
Path('naive_bayes_keluhan.ipynb').write_text(json.dumps(nb, ensure_ascii=False, indent=1), encoding='utf-8')
print('notebook ditulis:', count, 'sel kode dijalankan')
