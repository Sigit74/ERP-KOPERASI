/**
 * Skema database kini dikelola melalui migration resmi di folder
 * `supabase/migrations/` (sumber kebenaran tunggal). Template lama yang
 * tertanam di aplikasi sudah tidak dipakai karena tidak sinkron dengan kode
 * dan dapat membuka policy yang terlalu longgar. Konstanta di bawah hanya
 * berisi panduan aman agar halaman dokumentasi tidak membagikan skrip usang.
 */

export const staffSetupScript = `-- ============================================================
-- SETUP AKSES STAFF (RBAC)
-- ============================================================
-- 1. Jalankan migration berikut secara berurutan di SQL Editor Supabase:
--    supabase/migrations/20261203000100_core_schema.sql
--    supabase/migrations/20261203000200_views_inventory_and_accounting.sql
--    supabase/migrations/20261203000300_security_and_public_traceability.sql
--
-- 2. Buat user pertama di Authentication > Users, lalu jadikan super_admin:
INSERT INTO public.user_roles (user_id, role_id)
SELECT u.id, r.id
FROM public.users u, public.roles r
WHERE u.email = 'admin@koperasianda.id' AND r.name = 'super_admin'
ON CONFLICT (user_id, role_id) DO NOTHING;
`;

export const fullScript = `-- ============================================================
-- FULL DATABASE SETUP
-- ============================================================
-- Skema lengkap tidak lagi ditempel di sini. Jalankan file migration
-- resmi berikut secara berurutan melalui SQL Editor Supabase atau
-- Supabase CLI (supabase db push):
--
--   1. supabase/migrations/20261203000100_core_schema.sql
--      Skema inti, trigger stok, seed role/CoA/produk.
--   2. supabase/migrations/20261203000200_views_inventory_and_accounting.sql
--      View stok & akuntansi, RPC atomik: create_sale, create_journal,
--      create_batch, create_lot, close_batch.
--   3. supabase/migrations/20261203000300_security_and_public_traceability.sql
--      Row Level Security, helper role, bucket storage "images",
--      dan RPC traceability publik get_public_traceability.
--
-- Setelah itu atur Authentication > URL Configuration:
--   Site URL    : https://erp.koperasianda.id
--   Redirect URL: https://erp.koperasianda.id/**
SELECT 'Gunakan file migration di folder supabase/migrations' AS panduan;
`;
