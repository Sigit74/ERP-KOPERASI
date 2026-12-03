-- SIMULTAN ERP: views, inventory automation, dan RPC transaksional

-- ==========================================================
-- STOK DARI PEMBELIAN PANEN
-- ==========================================================
CREATE OR REPLACE FUNCTION public.sync_purchase_to_stock()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        DELETE FROM public.stock_movements
        WHERE reference_note = 'Harvest Purchase: ' || OLD.transaction_code;
        RETURN OLD;
    END IF;

    IF TG_OP = 'UPDATE' AND OLD.status = 'completed' THEN
        DELETE FROM public.stock_movements
        WHERE reference_note = 'Harvest Purchase: ' || OLD.transaction_code;
    END IF;

    IF NEW.status = 'completed' THEN
        INSERT INTO public.stock_movements (
            shelter_id, product_id, movement_type, quantity, reference_note
        ) VALUES (
            NEW.shelter_id, NEW.product_id, 'IN', NEW.quantity,
            'Harvest Purchase: ' || NEW.transaction_code
        );
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

DROP TRIGGER IF EXISTS on_purchase_sync_stock ON public.purchase_transactions;
CREATE TRIGGER on_purchase_sync_stock
    AFTER INSERT OR UPDATE OR DELETE ON public.purchase_transactions
    FOR EACH ROW EXECUTE FUNCTION public.sync_purchase_to_stock();

-- ==========================================================
-- VALIDASI STOK DAN OTOMASI PENJUALAN
-- ==========================================================
CREATE OR REPLACE FUNCTION public.validate_stock_movement()
RETURNS TRIGGER AS $$
DECLARE
    available NUMERIC;
BEGIN
    IF NEW.movement_type <> 'OUT' THEN
        RETURN NEW;
    END IF;

    SELECT COALESCE(SUM(
        CASE WHEN movement_type = 'OUT' THEN -quantity ELSE quantity END
    ), 0)
    INTO available
    FROM public.stock_movements
    WHERE product_id = NEW.product_id
      AND shelter_id IS NOT DISTINCT FROM NEW.shelter_id;

    IF available < NEW.quantity THEN
        RAISE EXCEPTION 'Stok tidak cukup. Tersedia: %, diminta: %', available, NEW.quantity
            USING ERRCODE = '23514';
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS validate_stock_before_out ON public.stock_movements;
CREATE TRIGGER validate_stock_before_out
    BEFORE INSERT ON public.stock_movements
    FOR EACH ROW EXECUTE FUNCTION public.validate_stock_movement();

CREATE OR REPLACE FUNCTION public.apply_sale_item_inventory()
RETURNS TRIGGER AS $$
DECLARE
    sale_shelter UUID;
BEGIN
    IF TG_OP = 'DELETE' THEN
        IF OLD.lot_id IS NOT NULL THEN
            UPDATE public.product_lots
            SET available_quantity = available_quantity + OLD.quantity
            WHERE id = OLD.lot_id;
        ELSE
            INSERT INTO public.stock_movements (
                shelter_id, product_id, movement_type, quantity, reference_note
            )
            SELECT shelter_id, OLD.product_id, 'IN', OLD.quantity,
                   'Pembatalan item penjualan: ' || OLD.id
            FROM public.sales_transactions WHERE id = OLD.sale_id;
        END IF;
        RETURN OLD;
    END IF;

    SELECT shelter_id INTO sale_shelter
    FROM public.sales_transactions WHERE id = NEW.sale_id;

    IF NEW.lot_id IS NOT NULL THEN
        UPDATE public.product_lots
        SET available_quantity = available_quantity - NEW.quantity
        WHERE id = NEW.lot_id AND available_quantity >= NEW.quantity;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Stok lot tidak cukup untuk penjualan ini.' USING ERRCODE = '23514';
        END IF;
    ELSE
        IF sale_shelter IS NULL THEN
            RAISE EXCEPTION 'Shelter penjualan wajib diisi untuk barang stok.';
        END IF;

        INSERT INTO public.stock_movements (
            shelter_id, product_id, movement_type, quantity, reference_note
        ) VALUES (
            sale_shelter, NEW.product_id, 'OUT', NEW.quantity,
            'Retail Sale Item: ' || NEW.id
        );
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

DROP TRIGGER IF EXISTS on_sale_item_inventory ON public.sales_items;
CREATE TRIGGER on_sale_item_inventory
    AFTER INSERT OR DELETE ON public.sales_items
    FOR EACH ROW EXECUTE FUNCTION public.apply_sale_item_inventory();

-- RPC membuat header dan item dalam satu transaksi database.
CREATE OR REPLACE FUNCTION public.create_sale(p_header JSONB, p_items JSONB)
RETURNS UUID AS $$
DECLARE
    v_sale_id UUID;
    v_item JSONB;
BEGIN
    IF p_items IS NULL OR jsonb_array_length(p_items) = 0 THEN
        RAISE EXCEPTION 'Item penjualan tidak boleh kosong.';
    END IF;

    INSERT INTO public.sales_transactions (
        transaction_code, shelter_id, transaction_date, customer_name,
        customer_address, reference_number, total_amount, tax_amount,
        shipping_cost, vehicle_number, driver_name, payment_method, status, notes
    ) VALUES (
        COALESCE(NULLIF(p_header->>'transaction_code', ''),
            'SLS-' || to_char(NOW(), 'YYYYMMDDHH24MISS') || '-' || substr(gen_random_uuid()::text, 1, 6)),
        NULLIF(p_header->>'shelter_id', '')::UUID,
        COALESCE(NULLIF(p_header->>'transaction_date', '')::TIMESTAMPTZ, NOW()),
        COALESCE(NULLIF(p_header->>'customer_name', ''), 'Umum'),
        NULLIF(p_header->>'customer_address', ''),
        NULLIF(p_header->>'reference_number', ''),
        COALESCE((p_header->>'total_amount')::NUMERIC, 0),
        COALESCE((p_header->>'tax_amount')::NUMERIC, 0),
        COALESCE((p_header->>'shipping_cost')::NUMERIC, 0),
        NULLIF(p_header->>'vehicle_number', ''),
        NULLIF(p_header->>'driver_name', ''),
        COALESCE(NULLIF(p_header->>'payment_method', ''), 'CASH'),
        COALESCE(NULLIF(p_header->>'status', ''), 'completed'),
        NULLIF(p_header->>'notes', '')
    ) RETURNING id INTO v_sale_id;

    FOR v_item IN SELECT value FROM jsonb_array_elements(p_items)
    LOOP
        INSERT INTO public.sales_items (
            sale_id, product_id, lot_id, quantity, price_per_unit, subtotal
        ) VALUES (
            v_sale_id,
            NULLIF(v_item->>'product_id', '')::UUID,
            NULLIF(v_item->>'lot_id', '')::UUID,
            COALESCE((v_item->>'quantity')::NUMERIC, 0),
            COALESCE((v_item->>'price_per_unit')::NUMERIC, 0),
            COALESCE((v_item->>'subtotal')::NUMERIC, 0)
        );
    END LOOP;

    RETURN v_sale_id;
END;
$$ LANGUAGE plpgsql SECURITY INVOKER SET search_path = public;

-- RPC jurnal memastikan header, detail, dan balance dibuat atomik.
CREATE OR REPLACE FUNCTION public.create_journal(p_entry JSONB, p_lines JSONB)
RETURNS UUID AS $$
DECLARE
    v_journal_id UUID;
    v_line JSONB;
    v_total_debit NUMERIC := 0;
    v_total_credit NUMERIC := 0;
    v_debit NUMERIC;
    v_credit NUMERIC;
BEGIN
    IF p_lines IS NULL OR jsonb_array_length(p_lines) < 2 THEN
        RAISE EXCEPTION 'Jurnal membutuhkan minimal dua baris.';
    END IF;

    FOR v_line IN SELECT value FROM jsonb_array_elements(p_lines)
    LOOP
        v_total_debit := v_total_debit + COALESCE((v_line->>'debit')::NUMERIC, 0);
        v_total_credit := v_total_credit + COALESCE((v_line->>'credit')::NUMERIC, 0);
    END LOOP;

    IF v_total_debit <= 0 OR ABS(v_total_debit - v_total_credit) > 0.009 THEN
        RAISE EXCEPTION 'Jurnal tidak seimbang: debit %, kredit %', v_total_debit, v_total_credit;
    END IF;

    INSERT INTO public.journal_entries (
        entry_number, entry_date, description, reference, status
    ) VALUES (
        COALESCE(NULLIF(p_entry->>'entry_number', ''), 'JE-' || to_char(NOW(), 'YYYYMMDDHH24MISS')),
        COALESCE(NULLIF(p_entry->>'entry_date', '')::DATE, CURRENT_DATE),
        p_entry->>'description',
        p_entry->>'reference',
        COALESCE(NULLIF(p_entry->>'status', ''), 'posted')
    ) RETURNING id INTO v_journal_id;

    FOR v_line IN SELECT value FROM jsonb_array_elements(p_lines)
    LOOP
        v_debit := COALESCE((v_line->>'debit')::NUMERIC, 0);
        v_credit := COALESCE((v_line->>'credit')::NUMERIC, 0);
        IF v_debit < 0 OR v_credit < 0 OR (v_debit > 0 AND v_credit > 0) THEN
            RAISE EXCEPTION 'Baris jurnal tidak valid.';
        END IF;

        INSERT INTO public.journal_lines (
            journal_id, coa_id, debit, credit, description
        ) VALUES (
            v_journal_id,
            NULLIF(v_line->>'coa_id', '')::UUID,
            v_debit,
            v_credit,
            COALESCE(NULLIF(v_line->>'description', ''), p_entry->>'description')
        );
    END LOOP;

    RETURN v_journal_id;
END;
$$ LANGUAGE plpgsql SECURITY INVOKER SET search_path = public;

-- RPC batch dan lot menjaga header/detail tetap atomik.
CREATE OR REPLACE FUNCTION public.create_batch(p_batch JSONB, p_sources JSONB)
RETURNS UUID AS $$
DECLARE
    v_batch_id UUID;
    v_source JSONB;
    v_purchase RECORD;
    v_quantity NUMERIC;
    v_total_weight NUMERIC := 0;
    v_total_cost NUMERIC := 0;
BEGIN
    IF p_sources IS NULL OR jsonb_array_length(p_sources) = 0 THEN
        RAISE EXCEPTION 'Pilih minimal satu transaksi sumber.';
    END IF;

    FOR v_source IN SELECT value FROM jsonb_array_elements(p_sources)
    LOOP
        SELECT quantity, total_amount INTO v_purchase
        FROM public.purchase_transactions
        WHERE id = NULLIF(v_source->>'purchase_transaction_id', '')::UUID;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Transaksi sumber tidak ditemukan.';
        END IF;

        v_quantity := COALESCE((v_source->>'quantity_used')::NUMERIC, 0);
        v_total_weight := v_total_weight + v_quantity;
        v_total_cost := v_total_cost + (
            COALESCE(v_purchase.total_amount, 0) * v_quantity / NULLIF(v_purchase.quantity, 0)
        );
    END LOOP;

    INSERT INTO public.batches (
        batch_code, shelter_id, status, notes, total_input_weight, total_cost
    ) VALUES (
        p_batch->>'batch_code',
        NULLIF(p_batch->>'shelter_id', '')::UUID,
        COALESCE(NULLIF(p_batch->>'status', ''), 'open'),
        p_batch->>'notes',
        v_total_weight,
        v_total_cost
    ) RETURNING id INTO v_batch_id;

    FOR v_source IN SELECT value FROM jsonb_array_elements(p_sources)
    LOOP
        INSERT INTO public.batch_sources (
            batch_id, purchase_transaction_id, quantity_used
        ) VALUES (
            v_batch_id,
            NULLIF(v_source->>'purchase_transaction_id', '')::UUID,
            COALESCE((v_source->>'quantity_used')::NUMERIC, 0)
        );
    END LOOP;

    RETURN v_batch_id;
END;
$$ LANGUAGE plpgsql SECURITY INVOKER SET search_path = public;

CREATE OR REPLACE FUNCTION public.create_lot(p_lot JSONB, p_batches JSONB)
RETURNS UUID AS $$
DECLARE
    v_lot_id UUID;
    v_batch_item JSONB;
    v_batch RECORD;
    v_weight NUMERIC;
    v_total_weight NUMERIC := 0;
    v_total_value NUMERIC := 0;
BEGIN
    IF p_batches IS NULL OR jsonb_array_length(p_batches) = 0 THEN
        RAISE EXCEPTION 'Pilih minimal satu batch.';
    END IF;

    FOR v_batch_item IN SELECT value FROM jsonb_array_elements(p_batches)
    LOOP
        SELECT id, total_output_weight, hpp_per_kg, status INTO v_batch
        FROM public.batches
        WHERE id = NULLIF(v_batch_item->>'batch_id', '')::UUID
        FOR UPDATE;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Batch tidak ditemukan.';
        END IF;
        IF v_batch.status <> 'closed' THEN
            RAISE EXCEPTION 'Hanya batch closed yang dapat dibuat menjadi lot.';
        END IF;

        v_weight := COALESCE((v_batch_item->>'weight_contributed')::NUMERIC, v_batch.total_output_weight);
        IF v_weight <= 0 THEN
            RAISE EXCEPTION 'Berat kontribusi batch harus lebih dari nol.';
        END IF;

        v_total_weight := v_total_weight + v_weight;
        v_total_value := v_total_value + (v_weight * COALESCE(v_batch.hpp_per_kg, 0));
    END LOOP;

    INSERT INTO public.product_lots (
        lot_code, final_product_id, quantity, available_quantity, hpp_per_kg
    ) VALUES (
        p_lot->>'lot_code',
        NULLIF(p_lot->>'final_product_id', '')::UUID,
        v_total_weight,
        v_total_weight,
        CASE WHEN v_total_weight > 0 THEN v_total_value / v_total_weight ELSE 0 END
    ) RETURNING id INTO v_lot_id;

    FOR v_batch_item IN SELECT value FROM jsonb_array_elements(p_batches)
    LOOP
        INSERT INTO public.lot_batches (lot_id, batch_id, weight_contributed)
        VALUES (
            v_lot_id,
            NULLIF(v_batch_item->>'batch_id', '')::UUID,
            COALESCE((v_batch_item->>'weight_contributed')::NUMERIC, 0)
        );
    END LOOP;

    RETURN v_lot_id;
END;
$$ LANGUAGE plpgsql SECURITY INVOKER SET search_path = public;

CREATE OR REPLACE FUNCTION public.close_batch(
    p_batch_id UUID,
    p_final_product_id UUID,
    p_final_weight NUMERIC,
    p_reject_weight NUMERIC,
    p_qc_data JSONB
)
RETURNS UUID AS $$
DECLARE
    v_batch RECORD;
    v_hpp NUMERIC;
    v_fg_coa UUID;
    v_wip_coa UUID;
BEGIN
    SELECT * INTO v_batch FROM public.batches WHERE id = p_batch_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Batch tidak ditemukan.';
    END IF;
    IF v_batch.status = 'closed' THEN
        RAISE EXCEPTION 'Batch sudah ditutup.';
    END IF;
    IF p_final_weight <= 0 THEN
        RAISE EXCEPTION 'Berat hasil jadi harus lebih dari nol.';
    END IF;

    v_hpp := COALESCE(v_batch.total_cost, 0) / p_final_weight;

    UPDATE public.batches SET
        status = 'closed',
        final_product_id = p_final_product_id,
        end_date = NOW(),
        total_output_weight = p_final_weight,
        reject_weight = COALESCE(p_reject_weight, 0),
        hpp_per_kg = v_hpp,
        qc_data = COALESCE(p_qc_data, '{}'::jsonb)
    WHERE id = p_batch_id;

    SELECT id INTO v_fg_coa FROM public.coa WHERE code = '1-1310';
    SELECT id INTO v_wip_coa FROM public.coa WHERE code = '1-1320';

    IF COALESCE(v_batch.total_cost, 0) > 0 AND v_fg_coa IS NOT NULL AND v_wip_coa IS NOT NULL THEN
        PERFORM public.create_journal(
            jsonb_build_object(
                'entry_number', 'PROD-' || v_batch.batch_code,
                'entry_date', CURRENT_DATE,
                'description', 'Transfer nilai produksi batch ' || v_batch.batch_code,
                'reference', 'BATCH:' || v_batch.batch_code,
                'status', 'posted'
            ),
            jsonb_build_array(
                jsonb_build_object(
                    'coa_id', v_fg_coa,
                    'debit', v_batch.total_cost,
                    'credit', 0,
                    'description', 'Penerimaan barang jadi ' || v_batch.batch_code
                ),
                jsonb_build_object(
                    'coa_id', v_wip_coa,
                    'debit', 0,
                    'credit', v_batch.total_cost,
                    'description', 'Pelepasan barang dalam proses ' || v_batch.batch_code
                )
            )
        );
    END IF;

    RETURN p_batch_id;
END;
$$ LANGUAGE plpgsql SECURITY INVOKER SET search_path = public;

-- Validasi balance pada akhir transaksi, termasuk penulisan langsung via API.
CREATE OR REPLACE FUNCTION public.check_journal_balance()
RETURNS TRIGGER AS $$
DECLARE
    v_journal_id UUID;
    v_debit NUMERIC;
    v_credit NUMERIC;
BEGIN
    v_journal_id := COALESCE(NEW.journal_id, OLD.journal_id);
    SELECT COALESCE(SUM(debit), 0), COALESCE(SUM(credit), 0)
    INTO v_debit, v_credit
    FROM public.journal_lines WHERE journal_id = v_journal_id;

    IF ABS(v_debit - v_credit) > 0.009 THEN
        RAISE EXCEPTION 'Jurnal % tidak seimbang: debit %, kredit %', v_journal_id, v_debit, v_credit;
    END IF;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS journal_balance_check ON public.journal_lines;
CREATE CONSTRAINT TRIGGER journal_balance_check
    AFTER INSERT OR UPDATE OR DELETE ON public.journal_lines
    DEFERRABLE INITIALLY DEFERRED
    FOR EACH ROW EXECUTE FUNCTION public.check_journal_balance();

-- ==========================================================
-- VALIDASI ALOKASI BAHAN BAKU DAN HASIL PRODUKSI
-- ==========================================================
CREATE OR REPLACE FUNCTION public.validate_batch_source_quantity()
RETURNS TRIGGER AS $$
DECLARE
    purchase_quantity NUMERIC;
    allocated_quantity NUMERIC;
BEGIN
    SELECT quantity INTO purchase_quantity
    FROM public.purchase_transactions WHERE id = NEW.purchase_transaction_id;

    SELECT COALESCE(SUM(quantity_used), 0) INTO allocated_quantity
    FROM public.batch_sources
    WHERE purchase_transaction_id = NEW.purchase_transaction_id
      AND id IS DISTINCT FROM NEW.id;

    IF allocated_quantity + NEW.quantity_used > purchase_quantity THEN
        RAISE EXCEPTION 'Bahan baku pembelian ini sudah dialokasikan ke batch lain.'
            USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS validate_batch_source_quantity ON public.batch_sources;
CREATE TRIGGER validate_batch_source_quantity
    BEFORE INSERT OR UPDATE ON public.batch_sources
    FOR EACH ROW EXECUTE FUNCTION public.validate_batch_source_quantity();

CREATE OR REPLACE FUNCTION public.validate_lot_batch_quantity()
RETURNS TRIGGER AS $$
DECLARE
    batch_output NUMERIC;
    allocated_quantity NUMERIC;
BEGIN
    SELECT total_output_weight INTO batch_output
    FROM public.batches WHERE id = NEW.batch_id;

    SELECT COALESCE(SUM(weight_contributed), 0) INTO allocated_quantity
    FROM public.lot_batches
    WHERE batch_id = NEW.batch_id
      AND id IS DISTINCT FROM NEW.id;

    IF allocated_quantity + NEW.weight_contributed > COALESCE(batch_output, 0) THEN
        RAISE EXCEPTION 'Hasil batch ini sudah dialokasikan ke lot lain.'
            USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS validate_lot_batch_quantity ON public.lot_batches;
CREATE TRIGGER validate_lot_batch_quantity
    BEFORE INSERT OR UPDATE ON public.lot_batches
    FOR EACH ROW EXECUTE FUNCTION public.validate_lot_batch_quantity();

-- ==========================================================
-- VIEW STOK
-- ==========================================================
DROP VIEW IF EXISTS public.view_product_stocks CASCADE;
CREATE VIEW public.view_product_stocks
WITH (security_invoker = true) AS
SELECT
    sm.product_id,
    sm.shelter_id,
    p.sku,
    p.name AS product_name,
    p.unit,
    s.name AS shelter_name,
    COALESCE(SUM(
        CASE WHEN sm.movement_type = 'OUT' THEN -sm.quantity ELSE sm.quantity END
    ), 0) AS current_stock,
    MAX(sm.created_at) AS last_movement_at
FROM public.stock_movements sm
JOIN public.products p ON p.id = sm.product_id
JOIN public.shelters s ON s.id = sm.shelter_id
GROUP BY sm.product_id, sm.shelter_id, p.sku, p.name, p.unit, s.name;

-- ==========================================================
-- VIEW AKUNTANSI: HANYA JURNAL POSTED
-- ==========================================================
DROP VIEW IF EXISTS public.view_general_ledger CASCADE;
CREATE VIEW public.view_general_ledger
WITH (security_invoker = true) AS
SELECT
    jl.id,
    COALESCE(jl.coa_id, jl.account_id) AS account_id,
    je.entry_date,
    je.entry_number,
    je.description AS journal_desc,
    jl.debit,
    jl.credit,
    c.code AS account_code,
    c.name AS account_name
FROM public.journal_lines jl
JOIN public.journal_entries je ON je.id = jl.journal_id
JOIN public.coa c ON c.id = COALESCE(jl.coa_id, jl.account_id)
WHERE je.status = 'posted'
ORDER BY je.entry_date DESC, je.entry_number;

DROP VIEW IF EXISTS public.view_income_statement CASCADE;
CREATE VIEW public.view_income_statement
WITH (security_invoker = true) AS
SELECT
    c.id AS coa_id,
    c.code,
    c.name,
    c.type,
    COALESCE(SUM(
        CASE
            WHEN c.type = 'REVENUE' THEN jl.credit - jl.debit
            WHEN c.type = 'EXPENSE' THEN jl.debit - jl.credit
            ELSE 0
        END
    ), 0) AS net_amount
FROM public.coa c
LEFT JOIN public.journal_lines jl
    ON jl.coa_id = c.id
    AND EXISTS (
        SELECT 1 FROM public.journal_entries je
        WHERE je.id = jl.journal_id AND je.status = 'posted'
    )
WHERE c.type IN ('REVENUE', 'EXPENSE')
GROUP BY c.id, c.code, c.name, c.type;

DROP VIEW IF EXISTS public.view_balance_sheet CASCADE;
CREATE VIEW public.view_balance_sheet
WITH (security_invoker = true) AS
WITH account_balances AS (
    SELECT
        c.id AS coa_id,
        c.code,
        c.name,
        c.type,
        COALESCE(SUM(
            CASE
                WHEN c.type = 'ASSET' THEN jl.debit - jl.credit
                WHEN c.type IN ('LIABILITY', 'EQUITY') THEN jl.credit - jl.debit
                ELSE 0
            END
        ), 0) AS net_amount
    FROM public.coa c
    LEFT JOIN public.journal_lines jl
        ON jl.coa_id = c.id
        AND EXISTS (
            SELECT 1 FROM public.journal_entries je
            WHERE je.id = jl.journal_id AND je.status = 'posted'
        )
    WHERE c.type IN ('ASSET', 'LIABILITY', 'EQUITY')
    GROUP BY c.id, c.code, c.name, c.type
),ncurrent_earnings AS (
    SELECT COALESCE(SUM(
        CASE
            WHEN c.type = 'REVENUE' THEN jl.credit - jl.debit
            WHEN c.type = 'EXPENSE' THEN -(jl.debit - jl.credit)
            ELSE 0
        END
    ), 0) AS net_amount
    FROM public.journal_lines jl
    JOIN public.journal_entries je ON je.id = jl.journal_id AND je.status = 'posted'
    JOIN public.coa c ON c.id = jl.coa_id
)
SELECT coa_id, code, name, type, net_amount FROM account_balances
UNION ALL
SELECT NULL::UUID, '3-9999', 'Laba Periode Berjalan', 'EQUITY', net_amount
FROM current_earnings;

DROP VIEW IF EXISTS public.view_cash_flow CASCADE;
CREATE VIEW public.view_cash_flow
WITH (security_invoker = true) AS
SELECT
    je.entry_date,
    je.entry_number,
    je.description,
    jl.debit - jl.credit AS cash_change
FROM public.journal_lines jl
JOIN public.journal_entries je ON je.id = jl.journal_id
JOIN public.coa c ON c.id = jl.coa_id
WHERE je.status = 'posted'
  AND c.type = 'ASSET'
  AND (c.name ILIKE '%Kas%' OR c.name ILIKE '%Bank%')
ORDER BY je.entry_date DESC, je.entry_number;