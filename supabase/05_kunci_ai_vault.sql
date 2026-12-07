-- =====================================================================
-- MSC: menyimpan kunci Gemini di Supabase Vault (alternatif dari secret
-- Edge Function GEMINI_API_KEY). Edge Function asisten-part membaca kunci
-- lewat fungsi kunci_ai(), yang hanya boleh dipanggil service_role (server).
--
-- 1. Simpan kunci (ganti teksnya, jalankan SEKALI, jangan di-commit ke GitHub):
--    select vault.create_secret('ISI-KUNCI-GEMINI', 'gemini_api_key', 'Kunci Google Gemini untuk asisten-part');
-- 2. Jalankan bagian di bawah ini.
-- =====================================================================
create or replace function public.kunci_ai()
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select decrypted_secret from vault.decrypted_secrets where name = 'gemini_api_key' order by created_at desc limit 1
$$;
revoke all on function public.kunci_ai() from public, anon, authenticated;
grant execute on function public.kunci_ai() to service_role;
