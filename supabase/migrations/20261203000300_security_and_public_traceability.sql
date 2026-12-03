-- SIMULTAN ERP: RLS, helper role, storage, dan traceability publik yang aman

-- ==========================================================
-- HELPER ROLE (SECURITY DEFINER MENCEGAH REKURSI RLS)
-- ==========================================================
CREATE OR REPLACE FUNCTION public.has_role(p_role TEXT)
RETURNS BOOLEAN AS $$
    SELECT EXISTS (
        SELECT 1
        FROM public.user_roles ur
        JOIN public.roles r ON r.id = ur.role_id
        WHERE ur.user_id = auth.uid()
          AND r.name = p_role
    );
$$ LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS BOOLEAN AS $$
    SELECT public.has_role('super_admin') OR public.has_role('admin');
$$ LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public;

REVOKE ALL ON FUNCTION public.has_role(TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.is_admin() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.has_role(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_admin() TO authenticated;

-- ==========================================================
-- BERSIHKAN POLICY LAMA PADA TABEL APLIKASI
-- ==========================================================
DO $$
DECLARE
    table_name TEXT;
    policy_record RECORD;
BEGIN
    FOREACH table_name IN ARRAY ARRAY[
        'users', 'roles', 'shelters', 'user_roles', 'farmer_groups', 'farmers',
        'farms', 'farm_polygons', 'districts', 'villages', 'products',
        'warehouses', 'stock_movements', 'purchase_transactions', 'files',
        'batches', 'batch_sources', 'processing_logs', 'product_lots',
        'lot_batches', 'sales_transactions', 'sales_items', 'coop_staff',
        'savings_transactions', 'loans', 'loan_repayments', 'vendors',
        'external_purchases', 'operational_expenses', 'coa',
        'journal_entries', 'journal_lines', 'fixed_assets', 'system_settings'
    ] LOOP
        IF to_regclass('public.' || table_name) IS NOT NULL THEN
            EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', table_name);
            FOR policy_record IN
                SELECT policyname FROM pg_policies
                WHERE schemaname = 'public' AND tablename = table_name
            LOOP
                EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', policy_record.policyname, table_name);
            END LOOP;
        END IF;
    END LOOP;
END $$;

-- ==========================================================
-- POLICY OPERASIONAL: HANYA USER AUTHENTICATED
-- ==========================================================
DO $$
DECLARE
    table_name TEXT;
BEGIN
    FOREACH table_name IN ARRAY ARRAY[
        'shelters', 'farmer_groups', 'farmers', 'farms', 'farm_polygons',
        'districts', 'villages', 'products', 'warehouses', 'stock_movements',
        'purchase_transactions', 'files', 'batches', 'batch_sources',
        'processing_logs', 'product_lots', 'lot_batches', 'sales_transactions',
        'sales_items', 'coop_staff', 'savings_transactions', 'loans',
        'loan_repayments', 'vendors', 'external_purchases',
        'operational_expenses', 'coa', 'journal_entries', 'journal_lines',
        'fixed_assets'
    ] LOOP
        EXECUTE format(
            'CREATE POLICY authenticated_all ON public.%I FOR ALL TO authenticated USING (true) WITH CHECK (true)',
            table_name
        );
    END LOOP;
END $$;

-- ==========================================================
-- POLICY USER, ROLE, DAN PENGATURAN
-- ==========================================================
CREATE POLICY users_read_self_or_admin ON public.users
    FOR SELECT TO authenticated
    USING (id = auth.uid() OR public.is_admin());

CREATE POLICY users_update_self_or_admin ON public.users
    FOR UPDATE TO authenticated
    USING (id = auth.uid() OR public.is_admin())
    WITH CHECK (id = auth.uid() OR public.is_admin());

CREATE POLICY users_admin_insert ON public.users
    FOR INSERT TO authenticated
    WITH CHECK (public.is_admin());

CREATE POLICY users_admin_delete ON public.users
    FOR DELETE TO authenticated
    USING (public.is_admin());

CREATE POLICY roles_read_authenticated ON public.roles
    FOR SELECT TO authenticated USING (true);

CREATE POLICY roles_admin_write ON public.roles
    FOR ALL TO authenticated
    USING (public.is_admin()) WITH CHECK (public.is_admin());

CREATE POLICY user_roles_read_self_or_admin ON public.user_roles
    FOR SELECT TO authenticated
    USING (user_id = auth.uid() OR public.is_admin());

CREATE POLICY user_roles_admin_write ON public.user_roles
    FOR ALL TO authenticated
    USING (public.is_admin()) WITH CHECK (public.is_admin());

-- Branding boleh dibaca sebelum login dan diubah staff melalui menu Settings.
CREATE POLICY settings_public_read ON public.system_settings
    FOR SELECT TO anon, authenticated USING (true);

CREATE POLICY settings_branding_insert ON public.system_settings
    FOR INSERT TO authenticated WITH CHECK (key = 'branding');

CREATE POLICY settings_branding_update ON public.system_settings
    FOR UPDATE TO authenticated
    USING (key = 'branding') WITH CHECK (key = 'branding');

CREATE POLICY settings_admin_delete ON public.system_settings
    FOR DELETE TO authenticated USING (public.is_admin());

-- ==========================================================
-- RPC TRACEABILITY PUBLIK
-- Hanya data non-sensitif yang diekspos; NIK, telepon, dan alamat tidak disertakan.
-- ==========================================================
CREATE OR REPLACE FUNCTION public.get_public_traceability(p_lot_code TEXT)
RETURNS JSONB AS $$
DECLARE
    result JSONB;
BEGIN
    SELECT jsonb_build_object(
        'lot_code', pl.lot_code,
        'product_name', p.name,
        'quantity', pl.quantity,
        'created_at', pl.created_at,
        'qc', COALESCE((
            SELECT jsonb_agg(b.qc_data)
            FROM public.lot_batches lb
            JOIN public.batches b ON b.id = lb.batch_id
            WHERE lb.lot_id = pl.id AND b.qc_data IS NOT NULL
        ), '[]'::jsonb),
        'farmers', COALESCE((
            SELECT jsonb_agg(DISTINCT jsonb_build_object(
                'name', f.name,
                'group', fg.name,
                'village', f.village,
                'district', f.district
            ))
            FROM public.lot_batches lb
            JOIN public.batch_sources bs ON bs.batch_id = lb.batch_id
            JOIN public.purchase_transactions pt ON pt.id = bs.purchase_transaction_id
            JOIN public.farmers f ON f.id = pt.farmer_id
            LEFT JOIN public.farmer_groups fg ON fg.id = f.group_id
            WHERE lb.lot_id = pl.id
        ), '[]'::jsonb)
    )
    INTO result
    FROM public.product_lots pl
    JOIN public.products p ON p.id = pl.final_product_id
    WHERE pl.lot_code = p_lot_code;

    RETURN result;
END;
$$ LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public;

REVOKE ALL ON FUNCTION public.get_public_traceability(TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_public_traceability(TEXT) TO anon, authenticated;

REVOKE ALL ON FUNCTION public.create_sale(JSONB, JSONB) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_sale(JSONB, JSONB) TO authenticated;
REVOKE ALL ON FUNCTION public.create_journal(JSONB, JSONB) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_journal(JSONB, JSONB) TO authenticated;
REVOKE ALL ON FUNCTION public.create_batch(JSONB, JSONB) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_batch(JSONB, JSONB) TO authenticated;
REVOKE ALL ON FUNCTION public.create_lot(JSONB, JSONB) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_lot(JSONB, JSONB) TO authenticated;
REVOKE ALL ON FUNCTION public.close_batch(UUID, UUID, NUMERIC, NUMERIC, JSONB) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.close_batch(UUID, UUID, NUMERIC, NUMERIC, JSONB) TO authenticated;

-- ==========================================================
-- STORAGE BUCKET GAMBAR
-- ==========================================================
INSERT INTO storage.buckets (id, name, public)
VALUES ('images', 'images', true)
ON CONFLICT (id) DO UPDATE SET public = true;

DROP POLICY IF EXISTS "SIMULTAN public image read" ON storage.objects;
DROP POLICY IF EXISTS "SIMULTAN authenticated image insert" ON storage.objects;
DROP POLICY IF EXISTS "SIMULTAN authenticated image update" ON storage.objects;
DROP POLICY IF EXISTS "SIMULTAN authenticated image delete" ON storage.objects;

CREATE POLICY "SIMULTAN public image read" ON storage.objects
    FOR SELECT TO anon, authenticated
    USING (bucket_id = 'images');

CREATE POLICY "SIMULTAN authenticated image insert" ON storage.objects
    FOR INSERT TO authenticated
    WITH CHECK (bucket_id = 'images');

CREATE POLICY "SIMULTAN authenticated image update" ON storage.objects
    FOR UPDATE TO authenticated
    USING (bucket_id = 'images') WITH CHECK (bucket_id = 'images');

CREATE POLICY "SIMULTAN authenticated image delete" ON storage.objects
    FOR DELETE TO authenticated
    USING (bucket_id = 'images');

-- ==========================================================
-- TIMESTAMP SYSTEM SETTINGS
-- ==========================================================
DROP TRIGGER IF EXISTS set_system_settings_updated_at ON public.system_settings;
CREATE TRIGGER set_system_settings_updated_at
    BEFORE UPDATE ON public.system_settings
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();