-- SIMULTAN ERP: consolidated core schema
-- Dapat dijalankan pada project Supabase baru maupun поверх setup lama.
-- Urutan: 000100 core -> 000200 views/triggers -> 000300 security.

CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- ==========================================================
-- IDENTITY, RBAC, DAN UNIT KOPERASI
-- ==========================================================
CREATE TABLE IF NOT EXISTS public.users (
    id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    email TEXT UNIQUE NOT NULL,
    full_name TEXT,
    phone TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.roles (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL UNIQUE,
    description TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.shelters (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    code TEXT UNIQUE NOT NULL,
    name TEXT NOT NULL,
    location TEXT,
    capacity_limit NUMERIC DEFAULT 0,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.user_roles (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID REFERENCES public.users(id) ON DELETE CASCADE,
    role_id UUID REFERENCES public.roles(id) ON DELETE CASCADE,
    shelter_id UUID REFERENCES public.shelters(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(user_id, role_id)
);

-- ==========================================================
-- MASTER ANGGOTA, WILAYAH, DAN LAHAN
-- ==========================================================
CREATE TABLE IF NOT EXISTS public.farmer_groups (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    leader_name TEXT,
    location TEXT,
    code TEXT UNIQUE,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.farmers (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    group_id UUID REFERENCES public.farmer_groups(id) ON DELETE SET NULL,
    username TEXT UNIQUE,
    name TEXT NOT NULL,
    nik TEXT UNIQUE,
    gender TEXT CHECK (gender IN ('L', 'P')),
    birth_date DATE,
    mother_name TEXT,
    phone TEXT,
    address TEXT,
    village TEXT,
    district TEXT,
    status TEXT DEFAULT 'active' CHECK (status IN ('active', 'inactive', 'banned')),
    membership_status TEXT DEFAULT 'Anggota',
    farm_count NUMERIC DEFAULT 1,
    total_farm_area_ha NUMERIC DEFAULT 0,
    productive_area_ha NUMERIC DEFAULT 0,
    conservation_area_ha NUMERIC DEFAULT 0,
    natural_ecosystem_area_ha NUMERIC DEFAULT 0,
    coordinates TEXT,
    farm_polygon TEXT,
    farm_recommendation TEXT,
    primary_crop TEXT,
    secondary_crop TEXT,
    crop_age NUMERIC DEFAULT 0,
    productive_trees_count NUMERIC DEFAULT 0,
    unproductive_trees_count NUMERIC DEFAULT 0,
    clones TEXT,
    cocoa_pests TEXT,
    cocoa_diseases TEXT,
    fertilizers_used TEXT,
    fungicides_used TEXT,
    insecticides_used TEXT,
    herbicides_used TEXT,
    shade_trees_type TEXT,
    shade_trees_count NUMERIC DEFAULT 0,
    worker_names TEXT,
    male_workers_count NUMERIC DEFAULT 0,
    female_workers_count NUMERIC DEFAULT 0,
    last_year_production_kg NUMERIC DEFAULT 0,
    current_year_production_kg NUMERIC DEFAULT 0,
    sales_commitment_kg NUMERIC DEFAULT 0,
    quota_kg NUMERIC DEFAULT 0,
    photo_url TEXT,
    farm_photo_url TEXT,
    signature_photo_url TEXT,
    surveyor_name TEXT,
    join_date DATE DEFAULT CURRENT_DATE,
    created_by UUID REFERENCES public.users(id),
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.farms (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    farmer_id UUID REFERENCES public.farmers(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    location_address TEXT,
    size_hectares NUMERIC NOT NULL DEFAULT 0 CHECK (size_hectares >= 0),
    elevation_mdpl NUMERIC,
    polygon_json JSONB,
    center_point TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.farm_polygons (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    farm_id UUID REFERENCES public.farms(id) ON DELETE CASCADE,
    coordinates JSONB NOT NULL,
    center_point TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.districts (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL UNIQUE,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.villages (
    id TEXT PRIMARY KEY,
    district_id UUID REFERENCES public.districts(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- ==========================================================
-- PRODUK, SHELTER, DAN PERSEDIAAN
-- ==========================================================
CREATE TABLE IF NOT EXISTS public.products (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    sku TEXT UNIQUE NOT NULL,
    name TEXT NOT NULL,
    unit TEXT DEFAULT 'KG',
    price_guide NUMERIC DEFAULT 0 CHECK (price_guide >= 0),
    description TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Tabel legacy dipertahankan agar halaman/template lama tidak merusak instalasi.
CREATE TABLE IF NOT EXISTS public.warehouses (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    code TEXT UNIQUE NOT NULL,
    name TEXT NOT NULL,
    location TEXT,
    capacity_limit NUMERIC,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.stock_movements (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    shelter_id UUID REFERENCES public.shelters(id),
    warehouse_id UUID REFERENCES public.warehouses(id),
    product_id UUID REFERENCES public.products(id) NOT NULL,
    movement_type TEXT NOT NULL CHECK (movement_type IN ('IN', 'OUT', 'ADJUSTMENT')),
    quantity NUMERIC NOT NULL CHECK (quantity > 0),
    reference_note TEXT,
    created_by UUID REFERENCES public.users(id),
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- ==========================================================
-- PEMBELIAN HASIL PANEN DAN FILE PENDUKUNG
-- ==========================================================
CREATE TABLE IF NOT EXISTS public.purchase_transactions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    transaction_code TEXT UNIQUE NOT NULL,
    farmer_id UUID REFERENCES public.farmers(id) NOT NULL,
    product_id UUID REFERENCES public.products(id) NOT NULL,
    shelter_id UUID REFERENCES public.shelters(id),
    warehouse_id UUID REFERENCES public.warehouses(id),
    quantity NUMERIC NOT NULL CHECK (quantity > 0),
    gross_weight NUMERIC DEFAULT 0,
    price_per_unit NUMERIC NOT NULL DEFAULT 0 CHECK (price_per_unit >= 0),
    total_amount NUMERIC NOT NULL DEFAULT 0,
    tax_amount NUMERIC DEFAULT 0,
    price_after_tax NUMERIC DEFAULT 0,
    transaction_date TIMESTAMPTZ DEFAULT NOW(),
    notes TEXT,
    ims_name TEXT,
    quality_details JSONB DEFAULT '{}'::jsonb,
    status TEXT DEFAULT 'completed' CHECK (status IN ('draft', 'completed', 'cancelled', 'posted')),
    created_by UUID REFERENCES public.users(id),
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.files (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    bucket_path TEXT NOT NULL,
    file_name TEXT NOT NULL,
    mime_type TEXT,
    size_bytes BIGINT,
    related_table TEXT,
    related_id UUID,
    uploaded_by UUID REFERENCES public.users(id),
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- ==========================================================
-- PRODUKSI, LOT, DAN TRACEABILITY
-- ==========================================================
CREATE TABLE IF NOT EXISTS public.batches (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    batch_code TEXT UNIQUE NOT NULL,
    shelter_id UUID REFERENCES public.shelters(id),
    final_product_id UUID REFERENCES public.products(id),
    start_date TIMESTAMPTZ DEFAULT NOW(),
    end_date TIMESTAMPTZ,
    status TEXT DEFAULT 'open' CHECK (status IN ('open', 'processing', 'closed')),
    total_input_weight NUMERIC DEFAULT 0,
    total_output_weight NUMERIC DEFAULT 0,
    reject_weight NUMERIC DEFAULT 0,
    total_cost NUMERIC DEFAULT 0,
    hpp_per_kg NUMERIC DEFAULT 0,
    qc_data JSONB DEFAULT '{}'::jsonb,
    notes TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.batch_sources (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    batch_id UUID REFERENCES public.batches(id) ON DELETE CASCADE,
    purchase_transaction_id UUID REFERENCES public.purchase_transactions(id) ON DELETE RESTRICT,
    quantity_used NUMERIC NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(batch_id, purchase_transaction_id)
);

CREATE TABLE IF NOT EXISTS public.processing_logs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    batch_id UUID REFERENCES public.batches(id) ON DELETE CASCADE,
    process_type TEXT CHECK (process_type IN ('FERMENTATION', 'DRYING', 'SORTING', 'QC')),
    log_date TIMESTAMPTZ DEFAULT NOW(),
    notes TEXT,
    temperature NUMERIC,
    humidity NUMERIC,
    weight_loss NUMERIC,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.product_lots (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    lot_code TEXT UNIQUE NOT NULL,
    final_product_id UUID REFERENCES public.products(id),
    quantity NUMERIC NOT NULL DEFAULT 0,
    available_quantity NUMERIC NOT NULL DEFAULT 0 CHECK (available_quantity >= 0),
    hpp_per_kg NUMERIC DEFAULT 0,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.lot_batches (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    lot_id UUID REFERENCES public.product_lots(id) ON DELETE CASCADE,
    batch_id UUID REFERENCES public.batches(id) ON DELETE RESTRICT,
    weight_contributed NUMERIC NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(lot_id, batch_id)
);

-- ==========================================================
-- PENJUALAN
-- ==========================================================
CREATE TABLE IF NOT EXISTS public.sales_transactions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    transaction_code TEXT UNIQUE NOT NULL DEFAULT (
        'SLS-' || to_char(NOW(), 'YYYYMMDDHH24MISS') || '-' || substr(gen_random_uuid()::text, 1, 6)
    ),
    shelter_id UUID REFERENCES public.shelters(id),
    transaction_date TIMESTAMPTZ DEFAULT NOW(),
    customer_name TEXT NOT NULL DEFAULT 'Umum',
    customer_address TEXT,
    reference_number TEXT,
    total_amount NUMERIC NOT NULL DEFAULT 0,
    tax_amount NUMERIC DEFAULT 0,
    shipping_cost NUMERIC DEFAULT 0,
    vehicle_number TEXT,
    driver_name TEXT,
    payment_method TEXT DEFAULT 'CASH' CHECK (payment_method IN ('CASH', 'TRANSFER', 'DEBT')),
    status TEXT DEFAULT 'completed' CHECK (status IN ('completed', 'void')),
    notes TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.sales_items (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    sale_id UUID REFERENCES public.sales_transactions(id) ON DELETE CASCADE,
    product_id UUID REFERENCES public.products(id),
    lot_id UUID REFERENCES public.product_lots(id),
    quantity NUMERIC NOT NULL CHECK (quantity > 0),
    price_per_unit NUMERIC NOT NULL DEFAULT 0,
    subtotal NUMERIC NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- ==========================================================
-- KEUANGAN ANGGOTA DAN OPERASIONAL
-- ==========================================================
CREATE TABLE IF NOT EXISTS public.coop_staff (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    full_name TEXT NOT NULL,
    position TEXT,
    phone TEXT,
    address TEXT,
    status TEXT DEFAULT 'active' CHECK (status IN ('active', 'inactive')),
    basic_salary NUMERIC DEFAULT 0,
    allowance NUMERIC DEFAULT 0,
    join_date DATE DEFAULT CURRENT_DATE,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.savings_transactions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    farmer_id UUID REFERENCES public.farmers(id) ON DELETE CASCADE,
    transaction_type TEXT NOT NULL CHECK (transaction_type IN ('DEPOSIT', 'WITHDRAW')),
    saving_category TEXT NOT NULL CHECK (saving_category IN ('POKOK', 'WAJIB', 'SUKARELA')),
    amount NUMERIC NOT NULL DEFAULT 0 CHECK (amount >= 0),
    description TEXT,
    notes TEXT,
    transaction_date TIMESTAMPTZ DEFAULT NOW(),
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.loans (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    farmer_id UUID REFERENCES public.farmers(id) ON DELETE CASCADE,
    amount_requested NUMERIC NOT NULL DEFAULT 0,
    amount_approved NUMERIC DEFAULT 0,
    tenor_months INTEGER DEFAULT 12,
    interest_rate NUMERIC DEFAULT 1.5,
    status TEXT DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected', 'active', 'paid', 'bad_debt')),
    purpose TEXT,
    loan_date TIMESTAMPTZ,
    due_date TIMESTAMPTZ,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.loan_repayments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    loan_id UUID REFERENCES public.loans(id) ON DELETE CASCADE,
    amount_paid NUMERIC NOT NULL CHECK (amount_paid > 0),
    payment_date TIMESTAMPTZ DEFAULT NOW(),
    notes TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.vendors (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    contact_person TEXT,
    phone TEXT,
    address TEXT,
    category TEXT CHECK (category IN ('SAPRODI', 'OFFICE', 'LOGISTICS', 'OTHER')),
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.external_purchases (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    vendor_id UUID REFERENCES public.vendors(id) ON DELETE RESTRICT,
    shelter_id UUID REFERENCES public.shelters(id) ON DELETE RESTRICT,
    transaction_code TEXT UNIQUE NOT NULL,
    transaction_date DATE DEFAULT CURRENT_DATE,
    total_amount NUMERIC NOT NULL DEFAULT 0,
    status TEXT DEFAULT 'completed' CHECK (status IN ('pending', 'completed', 'cancelled')),
    notes TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.operational_expenses (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    expense_date DATE NOT NULL DEFAULT CURRENT_DATE,
    category TEXT NOT NULL,
    amount NUMERIC NOT NULL CHECK (amount >= 0),
    notes TEXT,
    payment_method TEXT CHECK (payment_method IN ('CASH', 'BANK_TRANSFER')),
    staff_id UUID REFERENCES public.coop_staff(id) ON DELETE SET NULL,
    coa_id UUID,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- ==========================================================
-- AKUNTANSI
-- ==========================================================
CREATE TABLE IF NOT EXISTS public.coa (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    code TEXT NOT NULL UNIQUE,
    name TEXT NOT NULL,
    type TEXT NOT NULL CHECK (type IN ('ASSET', 'LIABILITY', 'EQUITY', 'REVENUE', 'EXPENSE')),
    normal_balance TEXT CHECK (normal_balance IN ('DEBIT', 'CREDIT')),
    parent_id UUID REFERENCES public.coa(id),
    is_header BOOLEAN DEFAULT false,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.journal_entries (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    entry_number TEXT UNIQUE NOT NULL,
    entry_date DATE NOT NULL DEFAULT CURRENT_DATE,
    description TEXT,
    reference TEXT,
    reference_id UUID,
    reference_type TEXT,
    status TEXT DEFAULT 'posted' CHECK (status IN ('draft', 'posted', 'void')),
    created_by UUID REFERENCES public.users(id),
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.journal_lines (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    journal_id UUID REFERENCES public.journal_entries(id) ON DELETE CASCADE,
    coa_id UUID REFERENCES public.coa(id) ON DELETE RESTRICT,
    account_id UUID REFERENCES public.coa(id) ON DELETE RESTRICT,
    debit NUMERIC DEFAULT 0 CHECK (debit >= 0),
    credit NUMERIC DEFAULT 0 CHECK (credit >= 0),
    description TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE public.operational_expenses
    ADD COLUMN IF NOT EXISTS coa_id UUID REFERENCES public.coa(id) ON DELETE SET NULL;

-- ==========================================================
-- ASET TETAP DAN PENGATURAN SISTEM
-- ==========================================================
CREATE TABLE IF NOT EXISTS public.fixed_assets (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    category TEXT NOT NULL CHECK (category IN ('VEHICLE', 'BUILDING', 'LAND', 'EQUIPMENT', 'ELECTRONIC', 'OTHER')),
    acquisition_date DATE NOT NULL,
    acquisition_cost NUMERIC(15,2) NOT NULL DEFAULT 0,
    useful_life_years INTEGER DEFAULT 4,
    salvage_value NUMERIC(15,2) DEFAULT 0,
    location TEXT,
    status TEXT DEFAULT 'active' CHECK (status IN ('active', 'maintenance', 'disposed')),
    serial_number TEXT,
    description TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.system_settings (
    key TEXT PRIMARY KEY,
    value JSONB NOT NULL,
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- ==========================================================
-- PATCH SCHEMA DRIFT DARI SCRIPT VERSI SEBELUMNYA
-- ==========================================================
ALTER TABLE public.farmer_groups ADD COLUMN IF NOT EXISTS code TEXT UNIQUE;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS username TEXT UNIQUE;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS mother_name TEXT;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS village TEXT;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS district TEXT;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS membership_status TEXT DEFAULT 'Anggota';
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS farm_count NUMERIC DEFAULT 1;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS conservation_area_ha NUMERIC DEFAULT 0;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS natural_ecosystem_area_ha NUMERIC DEFAULT 0;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS coordinates TEXT;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS farm_polygon TEXT;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS farm_recommendation TEXT;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS primary_crop TEXT;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS secondary_crop TEXT;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS crop_age NUMERIC DEFAULT 0;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS productive_trees_count NUMERIC DEFAULT 0;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS unproductive_trees_count NUMERIC DEFAULT 0;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS clones TEXT;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS cocoa_pests TEXT;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS cocoa_diseases TEXT;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS fertilizers_used TEXT;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS fungicides_used TEXT;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS insecticides_used TEXT;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS herbicides_used TEXT;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS shade_trees_type TEXT;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS shade_trees_count NUMERIC DEFAULT 0;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS worker_names TEXT;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS male_workers_count NUMERIC DEFAULT 0;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS female_workers_count NUMERIC DEFAULT 0;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS last_year_production_kg NUMERIC DEFAULT 0;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS current_year_production_kg NUMERIC DEFAULT 0;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS sales_commitment_kg NUMERIC DEFAULT 0;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS quota_kg NUMERIC DEFAULT 0;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS photo_url TEXT;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS farm_photo_url TEXT;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS signature_photo_url TEXT;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS surveyor_name TEXT;
ALTER TABLE public.farmers ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ DEFAULT NOW();

ALTER TABLE public.purchase_transactions ADD COLUMN IF NOT EXISTS gross_weight NUMERIC DEFAULT 0;
ALTER TABLE public.purchase_transactions ADD COLUMN IF NOT EXISTS tax_amount NUMERIC DEFAULT 0;
ALTER TABLE public.purchase_transactions ADD COLUMN IF NOT EXISTS price_after_tax NUMERIC DEFAULT 0;
ALTER TABLE public.purchase_transactions ADD COLUMN IF NOT EXISTS ims_name TEXT;
ALTER TABLE public.purchase_transactions ADD COLUMN IF NOT EXISTS quality_details JSONB DEFAULT '{}'::jsonb;
ALTER TABLE public.purchase_transactions ADD COLUMN IF NOT EXISTS shelter_id UUID REFERENCES public.shelters(id);
ALTER TABLE public.purchase_transactions ADD COLUMN IF NOT EXISTS warehouse_id UUID REFERENCES public.warehouses(id);
ALTER TABLE public.purchase_transactions ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ DEFAULT NOW();
ALTER TABLE public.batches ADD COLUMN IF NOT EXISTS reject_weight NUMERIC DEFAULT 0;
ALTER TABLE public.batches ADD COLUMN IF NOT EXISTS qc_data JSONB DEFAULT '{}'::jsonb;
ALTER TABLE public.batches ADD COLUMN IF NOT EXISTS notes TEXT;
ALTER TABLE public.batches ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ DEFAULT NOW();

ALTER TABLE public.stock_movements ADD COLUMN IF NOT EXISTS shelter_id UUID REFERENCES public.shelters(id);
ALTER TABLE public.stock_movements ADD COLUMN IF NOT EXISTS warehouse_id UUID REFERENCES public.warehouses(id);
ALTER TABLE public.stock_movements ADD COLUMN IF NOT EXISTS created_by UUID REFERENCES public.users(id);
ALTER TABLE public.journal_entries ADD COLUMN IF NOT EXISTS reference TEXT;
ALTER TABLE public.journal_entries ADD COLUMN IF NOT EXISTS reference_id UUID;
ALTER TABLE public.journal_entries ADD COLUMN IF NOT EXISTS reference_type TEXT;
ALTER TABLE public.journal_entries ADD COLUMN IF NOT EXISTS created_by UUID REFERENCES public.users(id);
ALTER TABLE public.journal_entries ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ DEFAULT NOW();
ALTER TABLE public.journal_lines ADD COLUMN IF NOT EXISTS coa_id UUID REFERENCES public.coa(id) ON DELETE RESTRICT;
ALTER TABLE public.journal_lines ADD COLUMN IF NOT EXISTS account_id UUID REFERENCES public.coa(id) ON DELETE RESTRICT;
ALTER TABLE public.savings_transactions ADD COLUMN IF NOT EXISTS description TEXT;
ALTER TABLE public.savings_transactions ADD COLUMN IF NOT EXISTS notes TEXT;
ALTER TABLE public.savings_transactions ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ DEFAULT NOW();
ALTER TABLE public.loans ADD COLUMN IF NOT EXISTS purpose TEXT;
ALTER TABLE public.loans ADD COLUMN IF NOT EXISTS due_date TIMESTAMPTZ;
ALTER TABLE public.loans ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ DEFAULT NOW();
ALTER TABLE public.coop_staff ADD COLUMN IF NOT EXISTS address TEXT;
ALTER TABLE public.coop_staff ADD COLUMN IF NOT EXISTS join_date DATE DEFAULT CURRENT_DATE;
ALTER TABLE public.coop_staff ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ DEFAULT NOW();
ALTER TABLE public.fixed_assets ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ DEFAULT NOW();

-- Kolom wajib dari DDL legacy tidak boleh menggagalkan insert berbasis shelter/coa.
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='purchase_transactions' AND column_name='warehouse_id') THEN
        ALTER TABLE public.purchase_transactions ALTER COLUMN warehouse_id DROP NOT NULL;
    END IF;
    IF EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='stock_movements' AND column_name='warehouse_id') THEN
        ALTER TABLE public.stock_movements ALTER COLUMN warehouse_id DROP NOT NULL;
    END IF;
    IF EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='journal_lines' AND column_name='account_id') THEN
        ALTER TABLE public.journal_lines ALTER COLUMN account_id DROP NOT NULL;
    END IF;
END $$;

ALTER TABLE public.purchase_transactions ALTER COLUMN total_amount DROP EXPRESSION IF EXISTS;

-- ==========================================================
-- INDEX
-- ==========================================================
CREATE INDEX IF NOT EXISTS idx_farmers_name ON public.farmers(name);
CREATE INDEX IF NOT EXISTS idx_farmers_nik ON public.farmers(nik);
CREATE INDEX IF NOT EXISTS idx_farmers_group ON public.farmers(group_id);
CREATE INDEX IF NOT EXISTS idx_purchases_date ON public.purchase_transactions(transaction_date);
CREATE INDEX IF NOT EXISTS idx_purchases_farmer ON public.purchase_transactions(farmer_id);
CREATE INDEX IF NOT EXISTS idx_stock_product_shelter ON public.stock_movements(product_id, shelter_id);
CREATE INDEX IF NOT EXISTS idx_stock_reference ON public.stock_movements(reference_note);
CREATE INDEX IF NOT EXISTS idx_batches_code ON public.batches(batch_code);
CREATE INDEX IF NOT EXISTS idx_batch_sources_purchase ON public.batch_sources(purchase_transaction_id);
CREATE INDEX IF NOT EXISTS idx_lots_code ON public.product_lots(lot_code);
CREATE INDEX IF NOT EXISTS idx_sales_date ON public.sales_transactions(transaction_date);
CREATE INDEX IF NOT EXISTS idx_sales_items_sale ON public.sales_items(sale_id);
CREATE INDEX IF NOT EXISTS idx_journal_date ON public.journal_entries(entry_date);
CREATE INDEX IF NOT EXISTS idx_journal_lines_journal ON public.journal_lines(journal_id);
CREATE INDEX IF NOT EXISTS idx_journal_lines_coa ON public.journal_lines(coa_id);
CREATE INDEX IF NOT EXISTS idx_savings_farmer ON public.savings_transactions(farmer_id);
CREATE INDEX IF NOT EXISTS idx_loans_farmer ON public.loans(farmer_id);

-- ==========================================================
-- TIMESTAMP TRIGGERS
-- ==========================================================
DO $$
DECLARE
    table_name TEXT;
BEGIN
    FOREACH table_name IN ARRAY ARRAY[
        'users', 'roles', 'shelters', 'farmer_groups', 'farmers', 'farms',
        'products', 'warehouses', 'purchase_transactions', 'batches',
        'product_lots', 'sales_transactions', 'coop_staff',
        'savings_transactions', 'loans', 'vendors', 'external_purchases',
        'operational_expenses', 'coa', 'journal_entries', 'fixed_assets'
    ] LOOP
        IF EXISTS (
            SELECT 1 FROM information_schema.columns
            WHERE table_schema='public' AND table_name=table_name AND column_name='updated_at'
        ) THEN
            EXECUTE format('DROP TRIGGER IF EXISTS set_updated_at ON public.%I', table_name);
            EXECUTE format(
                'CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.%I FOR EACH ROW EXECUTE FUNCTION public.set_updated_at()',
                table_name
            );
        END IF;
    END LOOP;
END $$;

-- Sinkronisasi profile ketika user Auth dibuat.
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
    INSERT INTO public.users (id, email, full_name)
    VALUES (NEW.id, NEW.email, NEW.raw_user_meta_data->>'full_name')
    ON CONFLICT (id) DO UPDATE SET
        email = EXCLUDED.email,
        full_name = COALESCE(EXCLUDED.full_name, public.users.full_name);
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
    AFTER INSERT ON auth.users
    FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- ==========================================================
-- SEED MINIMUM
-- ==========================================================
INSERT INTO public.roles (name, description) VALUES
    ('super_admin', 'Akses penuh'),
    ('field_officer', 'Petugas lapangan'),
    ('accountant', 'Staff keuangan')
ON CONFLICT (name) DO NOTHING;

INSERT INTO public.products (sku, name, unit, price_guide) VALUES
    ('KAKAO-BSH', 'Biji Kakao Basah', 'KG', 15000),
    ('KAKAO-FRM', 'Biji Kakao Fermentasi', 'KG', 45000)
ON CONFLICT (sku) DO NOTHING;

INSERT INTO public.coa (code, name, type, normal_balance) VALUES
    ('1-1001', 'Kas Besar', 'ASSET', 'DEBIT'),
    ('1-1002', 'Bank BNI', 'ASSET', 'DEBIT'),
    ('1-1201', 'Piutang Anggota', 'ASSET', 'DEBIT'),
    ('1-1301', 'Persediaan', 'ASSET', 'DEBIT'),
    ('1-1310', 'Persediaan Barang Jadi', 'ASSET', 'DEBIT'),
    ('1-1320', 'Persediaan Barang Dalam Proses', 'ASSET', 'DEBIT'),
    ('2-1001', 'Hutang Dagang', 'LIABILITY', 'CREDIT'),
    ('2-1101', 'Simpanan Sukarela Anggota', 'LIABILITY', 'CREDIT'),
    ('3-1001', 'Modal Awal', 'EQUITY', 'CREDIT'),
    ('3-1002', 'Laba Ditahan', 'EQUITY', 'CREDIT'),
    ('4-1001', 'Pendapatan Penjualan', 'REVENUE', 'CREDIT'),
    ('4-1002', 'Pendapatan Bunga Pinjaman', 'REVENUE', 'CREDIT'),
    ('5-1001', 'Beban Gaji Staff', 'EXPENSE', 'DEBIT'),
    ('5-1002', 'Beban ATK', 'EXPENSE', 'DEBIT')
ON CONFLICT (code) DO NOTHING;