# SIMULTAN ERP — ERP Koperasi Produsen

Aplikasi ERP berbasis React + TypeScript + Vite dengan backend Supabase (PostgreSQL, Auth, Storage).
Dirancang untuk di-deploy sebagai situs statis pada **subdomain khusus**, misalnya `https://erp.koperasianda.id`.

## Fitur Utama

- Dashboard, anggota & kelompok tani, peta lahan
- Pembelian petani/supplier, produk, shelter, stok & aset tetap
- Produksi (batch & lot), QC, traceability publik via QR (`/#/trace/:lotCode`)
- Penjualan retail & komoditas B2B, simpan pinjam, vendor & biaya operasional
- Akuntansi: CoA, jurnal umum, buku besar, laba rugi, neraca, arus kas
- HR, manajemen pengguna & role (RBAC), pengaturan branding sistem

## Teknologi

| Layer | Teknologi |
| --- | --- |
| Frontend | React 19, TypeScript, Vite, Tailwind CSS, React Router |
| Backend | Supabase (PostgreSQL + RLS, Auth, Storage, RPC) |
| Ekspor data | ExcelJS (lazy-load saat ekspor/impor) |

## Menjalankan Secara Lokal

Prasyarat: Node.js 20+

```bash
npm install
cp .env.example .env.local   # isi nilai Supabase Anda
npm run dev
```

## Environment Variable

Salin `.env.example` menjadi `.env.local` (lokal) atau isi di dashboard hosting (produksi):

| Variable | Keterangan |
| --- | --- |
| `VITE_PUBLIC_APP_URL` | Origin publik aplikasi, contoh `https://erp.koperasianda.id` (tanpa path & tanpa `#`) |
| `VITE_BASE_PATH` | `/` untuk subdomain khusus. Isi `/erp/` hanya jika dipasang di subpath |
| `VITE_SUPABASE_URL` | Supabase Project Settings → API → Project URL |
| `VITE_SUPABASE_ANON_KEY` | Supabase anon/publishable key (aman di frontend karena dilindungi RLS) |
| `VITE_ALLOW_RUNTIME_SUPABASE_CONFIG` | `false` di produksi — konfigurasi hanya dari environment |
| `VITE_ENABLE_DEMO` | `false` di produksi — mode demo hanya untuk lingkungan demo |

> Jangan pernah menaruh `service_role` key di frontend/variable `VITE_*`.

## Setup Database Supabase

1. Buat project di [supabase.com](https://supabase.com) (region Singapore disarankan).
2. Jalankan migration secara berurutan melalui **SQL Editor** atau Supabase CLI:
   - `supabase/migrations/20261203000100_core_schema.sql` — skema inti, trigger, seed role/CoA/produk
   - `supabase/migrations/20261203000200_views_inventory_and_accounting.sql` — view stok/akuntansi, RPC transaksi atomik (`create_sale`, `create_journal`, `create_batch`, `create_lot`, `close_batch`), validasi stok & jurnal
   - `supabase/migrations/20261203000300_security_and_public_traceability.sql` — RLS, helper role, bucket storage `images`, RPC traceability publik
3. Di **Authentication → URL Configuration**:
   - Site URL: `https://erp.koperasianda.id`
   - Redirect URLs: tambahkan `https://erp.koperasianda.id/**` (aplikasi memakai HashRouter, termasuk `/#/reset-password`)
4. Buat user admin pertama di **Authentication → Users**, lalu jadikan `super_admin` lewat SQL Editor:

```sql
INSERT INTO public.user_roles (user_id, role_id)
SELECT u.id, r.id
FROM public.users u, public.roles r
WHERE u.email = 'admin@koperasianda.id' AND r.name = 'super_admin'
ON CONFLICT (user_id, role_id) DO NOTHING;
```

Setelah itu, pengguna & role tambahan dikelola dari menu **Staff → Manajemen User** (hanya `super_admin`/`admin`).

## Deploy ke Subdomain

### Opsi A — Vercel (sudah ada `vercel.json`)

1. Import repository, framework preset **Vite**.
2. Isi environment variable di atas, lalu deploy.
3. Di **Settings → Domains**, tambahkan `erp.koperasianda.id`, lalu buat DNS `CNAME erp → cname.vercel-dns.com` di penyedia domain Anda.

### Opsi B — Netlify (sudah ada `netlify.toml` + `public/_redirects` + `public/_headers`)

1. Import repository; build command `npm run build`, publish `dist`.
2. Isi environment variable, lalu deploy.
3. Di **Domain management**, tambahkan subdomain dan buat DNS `CNAME` sesuai instruksi Netlify.

### Opsi C — cPanel / Apache shared hosting (sudah ada `public/.htaccess`)

1. Jalankan `npm run build` di komputer Anda.
2. Upload **isi folder `dist/`** ke direktori subdomain (mis. `public_html/erp/` atau root subdomain).
3. Pastikan `mod_rewrite` aktif; file `.htaccess` bawaan menangani fallback SPA & header keamanan.

### Catatan routing

Aplikasi memakai HashRouter (`https://erp.domain.id/#/dashboard`) agar kompatibel dengan semua static hosting tanpa konfigurasi server tambahan. Tautan traceability publik & reset password otomatis memakai `VITE_PUBLIC_APP_URL`.

## Checklist Go-Live

- [ ] Migration 1–3 dijalankan berurutan tanpa error
- [ ] `VITE_SUPABASE_URL` & `VITE_SUPABASE_ANON_KEY` mengarah ke project produksi
- [ ] `VITE_ENABLE_DEMO=false` dan `VITE_ALLOW_RUNTIME_SUPABASE_CONFIG=false`
- [ ] Site URL & Redirect URLs Supabase Auth sesuai subdomain produksi
- [ ] User `super_admin` pertama dibuat & terverifikasi bisa login
- [ ] HTTPS aktif di subdomain (otomatis di Vercel/Netlify)
- [ ] Uji alur inti: login → pembelian → batch → lot → penjualan → jurnal → laporan
- [ ] Buka tautan traceability publik dari QR lot tanpa login

## Perintah

| Perintah | Fungsi |
| --- | --- |
| `npm run dev` | Development server |
| `npm run build` | Type-check (`tsc --noEmit`) + build produksi ke `dist/` |
| `npm run typecheck` | Type-check saja |
| `npm run preview` | Preview hasil build lokal |

## Struktur Penting

```
src/
  App.tsx                 Routing + proteksi route (ProtectedRoute)
  contexts/AuthContext    Sesi Supabase Auth & role pengguna
  lib/supabase.ts         Client Supabase dari environment variable
  lib/appUrl.ts           URL publik & tautan HashRouter
  pages/                  60+ halaman modul ERP
supabase/migrations/      Skema database, RLS, view & RPC (sumber kebenaran skema)
vercel.json / netlify.toml / public/.htaccess   Konfigurasi deploy per platform
```
