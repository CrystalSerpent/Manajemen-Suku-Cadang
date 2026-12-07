// Supabase Edge Function: asisten-part
// AI API (Google Gemini) untuk membantu karyawan baru memilih part.
// Input  : keluhan pelanggan, model motor, kategori hasil Naive Bayes, dan daftar part kandidat.
// Output : penjelasan singkat bahasa Indonesia: part mana yang paling mungkin, apa yang dicek dulu, hati-hati apa.
//
// Keamanan:
// - Hanya pengguna yang login DAN terdaftar di tabel `pengguna` (pemilik/admin) yang dilayani.
// - Data part diambil ulang dari database dengan hak akses si pengguna (RLS), bukan dipercaya dari browser.
// - Kunci Gemini disimpan di server (secret GEMINI_API_KEY atau Supabase Vault), tidak pernah dikirim ke browser.
import { createClient } from "npm:@supabase/supabase-js@2.112.3";

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...CORS, "Content-Type": "application/json" } });

const MODEL_UTAMA = Deno.env.get("GEMINI_MODEL") || "gemini-3.5-flash-lite";
const MODEL_CADANGAN = "gemini-2.5-flash";

async function tanyaGemini(model: string, key: string, sistem: string, pesan: string) {
  const res = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`, {
    method: "POST",
    headers: { "Content-Type": "application/json", "x-goog-api-key": key },
    body: JSON.stringify({
      systemInstruction: { parts: [{ text: sistem }] },
      contents: [{ role: "user", parts: [{ text: pesan }] }],
      generationConfig: { temperature: 0.3, maxOutputTokens: 600 },
    }),
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) throw Object.assign(new Error(data?.error?.message || `Gemini ${res.status}`), { status: res.status });
  const teks = (data?.candidates?.[0]?.content?.parts || []).map((p: { text?: string }) => p.text || "").join("").trim();
  if (!teks) throw new Error("Jawaban AI kosong.");
  return teks;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return json({ error: "Gunakan POST." }, 405);

  const auth = req.headers.get("Authorization") || "";
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY") || Deno.env.get("SUPABASE_PUBLISHABLE_KEY") || "";
  const sb = createClient(Deno.env.get("SUPABASE_URL")!, anonKey, {
    global: { headers: { Authorization: auth } },
  });

  // 1. Cek hak akses: harus anggota bengkel
  const { data: profil, error: eProfil } = await sb.rpc("profil_saya");
  if (eProfil || !profil?.peran) return json({ error: "Akun ini belum diberi akses ke aplikasi bengkel." }, 403);

  // 2. Baca & batasi input
  const body = await req.json().catch(() => ({}));
  const keluhan = String(body.keluhan || "").trim().slice(0, 300);
  const kendaraanId = String(body.kendaraan_id || "").slice(0, 40);
  const kategori: string[] = Array.isArray(body.kategori) ? body.kategori.slice(0, 3).map(String) : [];
  const partIds: string[] = Array.isArray(body.part_ids) ? body.part_ids.slice(0, 12).map(String) : [];
  if (keluhan.length < 3) return json({ error: "Tulis keluhannya dulu." }, 400);

  // 3. Ambil data dari database (dengan hak akses si pengguna)
  const [{ data: motor }, { data: parts }] = await Promise.all([
    kendaraanId ? sb.from("kendaraan").select("merek, model").eq("id", kendaraanId).maybeSingle() : Promise.resolve({ data: null }),
    partIds.length
      ? sb.from("sparepart").select("id, nama, kategori, merek, stok, rak, tips").in("id", partIds)
      : Promise.resolve({ data: [] }),
  ]);

  // Kunci Gemini: dari secret GEMINI_API_KEY, atau dari Supabase Vault lewat fungsi kunci_ai() (hanya service_role)
  let key = Deno.env.get("GEMINI_API_KEY") || "";
  if (!key) {
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") || "";
    if (serviceKey) {
      const admin = createClient(Deno.env.get("SUPABASE_URL")!, serviceKey);
      const { data } = await admin.rpc("kunci_ai");
      key = typeof data === "string" ? data : "";
    }
  }
  if (!key) return json({ error: "Asisten AI belum diaktifkan: kunci Gemini belum diisi di Supabase." }, 503);

  const sistem = [
    "Kamu mentor mekanik senior di bengkel motor Indonesia yang membimbing karyawan baru.",
    "Jawab dalam bahasa Indonesia sederhana, maksimal 6 poin pendek, tanpa basa-basi.",
    "Hanya rekomendasikan part dari DAFTAR PART yang diberikan; jangan mengarang part, harga, atau stok.",
    "Kalau keluhan bisa disebabkan beberapa hal, sebutkan urutan pengecekan dari yang paling murah/mudah.",
    "Kalau tidak ada part yang cocok di daftar, katakan terus terang dan sarankan bertanya ke mekanik senior.",
    "Utamakan keselamatan: kalau menyangkut rem, ban, atau setang, ingatkan untuk tes jalan setelah perbaikan.",
  ].join(" ");

  const daftar = (parts || []).map((p: Record<string, unknown>) =>
    `- ${p.id}: ${p.nama} (${p.merek}), kategori ${p.kategori}, stok ${p.stok}, rak ${p.rak}` +
    (p.tips ? `, catatan senior: ${p.tips}` : "")
  ).join("\n") || "(tidak ada part kandidat)";

  const pesan = [
    `Motor: ${motor ? `${motor.merek} ${motor.model}` : "belum dipilih"}`,
    `Keluhan pelanggan: "${keluhan}"`,
    `Tebakan kategori dari model Naive Bayes (urut paling mungkin): ${kategori.join(", ") || "-"}`,
    "DAFTAR PART yang cocok dengan motor ini di stok bengkel:",
    daftar,
    "",
    "Tugas: jelaskan ke karyawan baru (1) kemungkinan penyebab, (2) apa yang dicek dulu sebelum mengambil part,",
    "(3) part mana dari daftar yang paling mungkin dipakai beserta kodenya dan raknya, (4) satu hal yang sering salah.",
  ].join("\n");

  try {
    let teks: string, dipakai = MODEL_UTAMA;
    try {
      teks = await tanyaGemini(MODEL_UTAMA, key, sistem, pesan);
    } catch (e) {
      if ((e as { status?: number }).status !== 404) throw e;
      dipakai = MODEL_CADANGAN;
      teks = await tanyaGemini(MODEL_CADANGAN, key, sistem, pesan);
    }
    return json({ jawaban: teks, model: dipakai });
  } catch (e) {
    const status = (e as { status?: number }).status;
    if (status === 429) return json({ error: "Kuota AI sedang habis. Coba lagi beberapa saat lagi." }, 429);
    return json({ error: "Asisten AI sedang tidak bisa dihubungi: " + (e as Error).message }, 502);
  }
});
