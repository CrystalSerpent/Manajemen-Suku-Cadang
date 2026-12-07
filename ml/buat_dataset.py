"""
Membuat dataset keluhan pelanggan -> kategori sparepart untuk melatih Naive Bayes.

PENTING: data ini SINTETIS. Kalimat keluhan disusun dari pola keluhan yang umum
di bengkel motor (hasil tanya ke bengkel keluarga + pengetahuan umum), lalu
divariasikan otomatis (sapaan, nama motor, salah ketik, bahasa santai).
Setelah aplikasi dipakai, data ini diganti dengan catatan keluhan asli.

Kategori mengikuti kolom `kategori` di tabel sparepart Supabase.

Jalankan:  python buat_dataset.py   -> menulis data_keluhan.csv
"""
import csv
import random
from pathlib import Path

random.seed(42)

KELUHAN = {
    "Oli & cairan": [
        "waktunya ganti oli", "oli sudah hitam", "oli mesin sudah lewat 2000 km", "minta ganti oli mesin",
        "oli rembes di bawah mesin", "mesin cepat panas", "indikator suhu naik terus", "air radiator berkurang",
        "radiator kering", "mesin overheat kalau macet", "suara mesin kasar belum ganti oli",
        "oli gardan belum pernah diganti", "gardan bunyi ngung", "minyak rem tinggal sedikit",
        "minyak rem sudah keruh", "tangki minyak rem kosong", "coolant habis", "lampu oli menyala",
        "ganti oli sekalian oli gardan", "mesin panas dan bau gosong",
    ],
    "Rem": [
        "rem bunyi decit", "rem belakang bunyi", "rem depan kurang pakem", "kampas rem habis",
        "rem harus ditekan dalam baru makan", "rem bunyi besi gesek", "rem depan bergetar saat ngerem",
        "cakram tergores", "rem tromol bunyi kalau direm", "rem ngunci sendiri", "rem kurang makan waktu hujan",
        "pengereman tidak pakem", "rem belakang blong", "kampas rem tipis", "rem cakram bunyi cit cit",
        "rem depan keras tapi tidak berhenti", "rem belakang bunyi krek",
    ],
    "Kelistrikan": [
        "susah distarter", "starter tidak bunyi", "aki soak", "aki tekor tiap pagi", "lampu depan mati",
        "lampu sein mati", "lampu sein kedip cepat", "klakson tidak bunyi", "mesin brebet", "busi kotor",
        "mesin susah hidup pagi hari", "lampu redup", "starter cuma bunyi tek tek", "relay starter bunyi cetek",
        "pengisian aki tidak jalan", "aki cepat habis", "mesin mati mendadak di jalan", "lampu putus",
        "speedometer digital mati semua", "mesin pincang", "harus diselah terus", "lampu rem tidak nyala",
    ],
    "CVT": [
        "tarikan berat", "gredek saat jalan awal", "motor bergetar waktu digas pelan", "bunyi kasar dari cvt",
        "v belt putus", "tarikan loyo", "rpm tinggi tapi motor pelan", "selip waktu digas",
        "bunyi gluduk dari bak cvt", "roller aus", "ada suara mendecit dari cvt", "akselerasi lemot",
        "motor tidak mau jalan padahal mesin hidup", "getar di bagian bawah jok saat start",
        "tarikan awal tersendat", "kampas kopling ganda aus", "bunyi tek tek dari cvt",
    ],
    "Filter": [
        "boros bensin", "filter udara kotor", "tarikan ngempos", "mesin tersendat saat digas",
        "saringan bensin mampet", "asap knalpot hitam", "bensin tidak lancar", "filter oli kotor",
        "mesin ngempos di tanjakan", "udara masuk kurang", "motor sering mati di lampu merah karena bensin",
        "konsumsi bensin naik", "tarikan berat dan boros", "mesin batuk batuk",
    ],
    "Ban": [
        "ban bocor", "ban gundul", "ban kempes terus", "pentil bocor", "ban retak retak", "ban benjol",
        "ban licin saat hujan", "minta ganti ban", "ban belakang kempes", "ban depan aus sebelah",
        "ban kena paku", "angin ban cepat habis", "ban tubeless bocor halus", "ban dalam sobek",
    ],
    "Penggerak": [
        "rantai kendor", "rantai bunyi", "gir aus", "rantai loncat", "gear set tajam", "suara rantai kasar",
        "rantai sering lepas", "velg peyang", "knalpot bocor", "knalpot bising", "gir depan habis",
        "rantai karatan", "velg goyang", "bunyi krek krek dari rantai",
    ],
    "Kabel": [
        "gas keras", "gas tidak kembali sendiri", "kabel gas putus", "speedometer mati",
        "jarum speedometer tidak gerak", "kabel rem belakang putus", "tarikan gas seret",
        "handle rem belakang kendor", "gas nyangkut", "kilometer tidak jalan", "kabel gas kaku",
        "putaran gas berat",
    ],
    "Suspensi": [
        "shock bocor oli", "shock depan rembes", "setang oleng", "bunyi gluduk di depan lewat jalan rusak",
        "komstir oblak", "suspensi keras", "shock belakang ambles", "setang berat kalau belok",
        "depan bunyi tek kalau ngerem", "motor mantul mantul", "shock depan bunyi", "setang goyang",
    ],
}

MOTOR = ["beat", "scoopy", "vario 125", "vario 150", "pcx", "genio", "nmax", "aerox", "mio", "supra", "satria", ""]
AWAL = ["", "", "", "mas", "pak", "motor saya", "motor", "tolong cek", "minta dicek", "kok", "ini"]
AKHIR = ["", "", "", "dari kemarin", "sejak minggu lalu", "kalau pagi", "pas jalan jauh", "waktu hujan",
         "sudah lama", "makin parah", "tolong dicek", "mas", "kayaknya"]
SANTAI = {"tidak": ["ga", "gak", "nggak", "tdk"], "sudah": ["udah", "sdh"], "kalau": ["kalo", "klo"],
          "saya": ["sy", "aku"], "dengan": ["dgn"], "bunyi": ["bunyi", "bunyi2"], "waktu": ["wktu", "pas"]}


def santai(kalimat: str) -> str:
    kata = kalimat.split()
    for i, k in enumerate(kata):
        if k in SANTAI and random.random() < 0.35:
            kata[i] = random.choice(SANTAI[k])
    return " ".join(kata)


def salah_ketik(kalimat: str) -> str:
    # sesekali satu huruf hilang, seperti orang mengetik cepat di HP
    if random.random() < 0.15 and len(kalimat) > 6:
        i = random.randrange(1, len(kalimat) - 1)
        if kalimat[i] != " ":
            return kalimat[:i] + kalimat[i + 1:]
    return kalimat


def buat(kategori: str, inti: str) -> str:
    bagian = [random.choice(AWAL)]
    motor = random.choice(MOTOR)
    if motor and random.random() < 0.5:
        bagian.append(motor)
    bagian.append(inti)
    bagian.append(random.choice(AKHIR))
    teks = " ".join(b for b in bagian if b)
    teks = salah_ketik(santai(teks))
    if random.random() < 0.3:
        teks = teks.capitalize()
    return teks


def main():
    baris = []
    for kategori, daftar in KELUHAN.items():
        target = 90  # jumlah contoh per kategori
        for n in range(target):
            inti = daftar[n % len(daftar)]
            baris.append((buat(kategori, inti), kategori))
    random.shuffle(baris)
    out = Path(__file__).with_name("data_keluhan.csv")
    with out.open("w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["keluhan", "kategori"])
        w.writerows(baris)
    print(f"{len(baris)} baris ditulis ke {out.name}")


if __name__ == "__main__":
    main()
