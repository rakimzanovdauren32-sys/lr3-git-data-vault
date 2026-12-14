-- ЛР № 2, вариант 12. Проверка после 01_3nf.sql и 02_data_vault.sql.
-- Демонстрационные данные и временные объекты откатываются в конце.
BEGIN;
SET LOCAL TIME ZONE 'Europe/Moscow';
SET LOCAL DateStyle TO 'ISO, YMD';
SELECT current_setting('server_version') AS postgresql_version;

INSERT INTO supply_3nf.supplier VALUES ('LR2-S1', 'СеверОпт');
INSERT INTO supply_3nf.product VALUES
    ('LR2-ICE', 'Скребок для льда'), ('LR2-LAMP', 'Гирлянда');
INSERT INTO supply_3nf.season VALUES
    ('LR2-W26', 'Зима 2026/27', DATE '2026-12-01', DATE '2027-02-28');
INSERT INTO supply_3nf.purchase_order VALUES
    ('LR2-PO12', 'LR2-S1', 'LR2-W26', DATE '2026-11-16', DATE '2026-12-10', 'PLACED');
INSERT INTO supply_3nf.order_line VALUES
    ('LR2-L10', 'LR2-PO12', 10, 'LR2-ICE', 100, 230.00),
    ('LR2-L20', 'LR2-PO12', 20, 'LR2-LAMP', 60, 780.00),
    ('LR2-L30', 'LR2-PO12', 30, 'LR2-ICE', 20, 225.00);

-- Загрузчик только для этого набора. Один источник, загрузки по возрастанию p_load.
CREATE FUNCTION pg_temp.load_lr2_snapshot(p_load timestamptz)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
    INSERT INTO supply_dv.hub_supplier (supplier_code, load_dts, record_source)
    SELECT src.supplier_code, p_load, 'ERP'
    FROM supply_3nf.supplier AS src WHERE src.supplier_code = 'LR2-S1'
    ON CONFLICT (supplier_code) DO NOTHING;

    INSERT INTO supply_dv.hub_product (sku, load_dts, record_source)
    SELECT src.sku, p_load, 'ERP'
    FROM supply_3nf.product AS src WHERE src.sku IN ('LR2-ICE', 'LR2-LAMP')
    ON CONFLICT (sku) DO NOTHING;

    INSERT INTO supply_dv.hub_season (season_code, load_dts, record_source)
    SELECT src.season_code, p_load, 'ERP'
    FROM supply_3nf.season AS src WHERE src.season_code = 'LR2-W26'
    ON CONFLICT (season_code) DO NOTHING;

    INSERT INTO supply_dv.hub_order (order_no, load_dts, record_source)
    SELECT src.order_no, p_load, 'ERP'
    FROM supply_3nf.purchase_order AS src WHERE src.order_no = 'LR2-PO12'
    ON CONFLICT (order_no) DO NOTHING;

    INSERT INTO supply_dv.hub_line (line_code, load_dts, record_source)
    SELECT src.line_code, p_load, 'ERP'
    FROM supply_3nf.order_line AS src WHERE src.line_code IN ('LR2-L10', 'LR2-L20', 'LR2-L30')
    ON CONFLICT (line_code) DO NOTHING;

    INSERT INTO supply_dv.hub_receipt (receipt_no, load_dts, record_source)
    SELECT src.receipt_no, p_load, 'ERP'
    FROM supply_3nf.receipt_batch AS src WHERE src.receipt_no IN ('LR2-R01', 'LR2-R02', 'LR2-R03')
    ON CONFLICT (receipt_no) DO NOTHING;

    INSERT INTO supply_dv.link_order_context
        (order_id, supplier_id, season_id, load_dts, record_source)
    SELECT o.order_id, s.supplier_id, c.season_id, p_load, 'ERP'
    FROM supply_3nf.purchase_order AS src
    JOIN supply_dv.hub_order AS o USING (order_no)
    JOIN supply_dv.hub_supplier AS s USING (supplier_code)
    JOIN supply_dv.hub_season AS c USING (season_code)
    WHERE src.order_no = 'LR2-PO12'
    ON CONFLICT (order_id) DO NOTHING;

    INSERT INTO supply_dv.link_order_line
        (order_id, line_id, product_id, line_no, load_dts, record_source)
    SELECT o.order_id, l.line_id, p.product_id, src.line_no, p_load, 'ERP'
    FROM supply_3nf.order_line AS src
    JOIN supply_dv.hub_order AS o USING (order_no)
    JOIN supply_dv.hub_line AS l USING (line_code)
    JOIN supply_dv.hub_product AS p USING (sku)
    WHERE src.order_no = 'LR2-PO12'
    ON CONFLICT (line_id) DO NOTHING;

    INSERT INTO supply_dv.link_receipt_line (receipt_id, line_id, load_dts, record_source)
    SELECT r.receipt_id, l.line_id, p_load, 'ERP'
    FROM supply_3nf.receipt_batch AS src
    JOIN supply_dv.hub_receipt AS r USING (receipt_no)
    JOIN supply_dv.hub_line AS l USING (line_code)
    WHERE src.receipt_no IN ('LR2-R01', 'LR2-R02', 'LR2-R03')
    ON CONFLICT (receipt_id) DO NOTHING;

    INSERT INTO supply_dv.sat_supplier
        (supplier_id, load_dts, record_source, supplier_name)
    SELECT h.supplier_id, p_load, 'ERP', src.supplier_name
    FROM supply_3nf.supplier AS src
    JOIN supply_dv.hub_supplier AS h USING (supplier_code)
    LEFT JOIN LATERAL (
        SELECT supplier_name FROM supply_dv.sat_supplier
        WHERE supplier_id = h.supplier_id ORDER BY load_dts DESC LIMIT 1
    ) AS prev ON true
    WHERE src.supplier_code = 'LR2-S1'
      AND (src.supplier_name)
          IS DISTINCT FROM (prev.supplier_name);

    INSERT INTO supply_dv.sat_product
        (product_id, load_dts, record_source, product_name)
    SELECT h.product_id, p_load, 'ERP', src.product_name
    FROM supply_3nf.product AS src
    JOIN supply_dv.hub_product AS h USING (sku)
    LEFT JOIN LATERAL (
        SELECT product_name FROM supply_dv.sat_product
        WHERE product_id = h.product_id ORDER BY load_dts DESC LIMIT 1
    ) AS prev ON true
    WHERE src.sku IN ('LR2-ICE', 'LR2-LAMP')
      AND (src.product_name)
          IS DISTINCT FROM (prev.product_name);

    INSERT INTO supply_dv.sat_season
        (season_id, load_dts, record_source, season_name, starts_on, ends_on)
    SELECT h.season_id, p_load, 'ERP', src.season_name, src.starts_on, src.ends_on
    FROM supply_3nf.season AS src
    JOIN supply_dv.hub_season AS h USING (season_code)
    LEFT JOIN LATERAL (
        SELECT season_name, starts_on, ends_on FROM supply_dv.sat_season
        WHERE season_id = h.season_id ORDER BY load_dts DESC LIMIT 1
    ) AS prev ON true
    WHERE src.season_code = 'LR2-W26'
      AND (src.season_name, src.starts_on, src.ends_on)
          IS DISTINCT FROM (prev.season_name, prev.starts_on, prev.ends_on);

    INSERT INTO supply_dv.sat_order
        (order_id, load_dts, record_source, ordered_on, expected_on, status)
    SELECT h.order_id, p_load, 'ERP', src.ordered_on, src.expected_on, src.status
    FROM supply_3nf.purchase_order AS src
    JOIN supply_dv.hub_order AS h USING (order_no)
    LEFT JOIN LATERAL (
        SELECT ordered_on, expected_on, status FROM supply_dv.sat_order
        WHERE order_id = h.order_id ORDER BY load_dts DESC LIMIT 1
    ) AS prev ON true
    WHERE src.order_no = 'LR2-PO12'
      AND (src.ordered_on, src.expected_on, src.status)
          IS DISTINCT FROM (prev.ordered_on, prev.expected_on, prev.status);

    INSERT INTO supply_dv.sat_line
        (line_id, load_dts, record_source, ordered_qty, unit_price)
    SELECT h.line_id, p_load, 'ERP', src.ordered_qty, src.unit_price
    FROM supply_3nf.order_line AS src
    JOIN supply_dv.hub_line AS h USING (line_code)
    LEFT JOIN LATERAL (
        SELECT ordered_qty, unit_price FROM supply_dv.sat_line
        WHERE line_id = h.line_id ORDER BY load_dts DESC LIMIT 1
    ) AS prev ON true
    WHERE src.line_code IN ('LR2-L10', 'LR2-L20', 'LR2-L30')
      AND (src.ordered_qty, src.unit_price)
          IS DISTINCT FROM (prev.ordered_qty, prev.unit_price);

    INSERT INTO supply_dv.sat_receipt
        (receipt_id, load_dts, record_source, received_on, received_qty)
    SELECT h.receipt_id, p_load, 'ERP', src.received_on, src.received_qty
    FROM supply_3nf.receipt_batch AS src
    JOIN supply_dv.hub_receipt AS h USING (receipt_no)
    LEFT JOIN LATERAL (
        SELECT received_on, received_qty FROM supply_dv.sat_receipt
        WHERE receipt_id = h.receipt_id ORDER BY load_dts DESC LIMIT 1
    ) AS prev ON true
    WHERE src.receipt_no IN ('LR2-R01', 'LR2-R02', 'LR2-R03')
      AND (src.received_on, src.received_qty)
          IS DISTINCT FROM (prev.received_on, prev.received_qty);
END;
$$;

-- Загрузка 1. Заказ оформлен, поступлений ещё нет.
DO $$ BEGIN PERFORM pg_temp.load_lr2_snapshot('2026-11-17 09:00:00+03'); END $$;
SELECT order_no, status FROM supply_3nf.purchase_order WHERE order_no = 'LR2-PO12';

-- Загрузка 2. Две партии на позицию 10 и одна на позицию 20.
INSERT INTO supply_3nf.receipt_batch VALUES
    ('LR2-R01', 'LR2-L10', DATE '2026-12-04', 40),
    ('LR2-R02', 'LR2-L10', DATE '2026-12-07', 25),
    ('LR2-R03', 'LR2-L20', DATE '2026-12-07', 60);
UPDATE supply_3nf.purchase_order SET status = 'PARTIAL' WHERE order_no = 'LR2-PO12';
DO $$ BEGIN PERFORM pg_temp.load_lr2_snapshot('2026-12-08 09:00:00+03'); END $$;

SELECT order_no, status FROM supply_3nf.purchase_order WHERE order_no = 'LR2-PO12';
SELECT l.line_no, b.receipt_no, b.received_on, b.received_qty
FROM supply_3nf.order_line AS l
JOIN supply_3nf.receipt_batch AS b USING (line_code)
WHERE l.order_no = 'LR2-PO12' ORDER BY l.line_no, b.received_on, b.receipt_no;

CREATE TEMP VIEW lr2_balance_3nf AS
SELECT l.line_no, l.sku, l.ordered_qty, count(b.receipt_no) AS batches,
       coalesce(sum(b.received_qty), 0) AS received_qty,
       greatest(l.ordered_qty - coalesce(sum(b.received_qty), 0), 0) AS remaining_qty
FROM supply_3nf.order_line AS l
LEFT JOIN supply_3nf.receipt_batch AS b USING (line_code)
WHERE l.order_no = 'LR2-PO12'
GROUP BY l.line_no, l.sku, l.ordered_qty;

-- Сначала выбираем по одной последней версии позиции и партии, затем суммируем.
CREATE TEMP VIEW lr2_balance_dv AS
WITH latest_line AS (
    SELECT DISTINCT ON (line_id) line_id, ordered_qty
    FROM supply_dv.sat_line ORDER BY line_id, load_dts DESC
), latest_batch AS (
    SELECT DISTINCT ON (receipt_id) receipt_id, received_qty
    FROM supply_dv.sat_receipt ORDER BY receipt_id, load_dts DESC
)
SELECT ol.line_no, p.sku, d.ordered_qty, count(b.receipt_id) AS batches,
       coalesce(sum(b.received_qty), 0) AS received_qty,
       greatest(d.ordered_qty - coalesce(sum(b.received_qty), 0), 0) AS remaining_qty
FROM supply_dv.hub_order AS o
JOIN supply_dv.link_order_line AS ol USING (order_id)
JOIN supply_dv.hub_product AS p USING (product_id)
JOIN latest_line AS d USING (line_id)
LEFT JOIN supply_dv.link_receipt_line AS rb USING (line_id)
LEFT JOIN latest_batch AS b USING (receipt_id)
WHERE o.order_no = 'LR2-PO12'
GROUP BY ol.line_no, p.sku, d.ordered_qty;

SELECT * FROM lr2_balance_3nf ORDER BY line_no;
SELECT * FROM lr2_balance_dv ORDER BY line_no;

CREATE TEMP VIEW lr2_status_dv AS
SELECT o.order_no, s.load_dts,
       lead(s.load_dts) OVER (PARTITION BY o.order_id ORDER BY s.load_dts) AS next_load_dts,
       s.status, s.record_source
FROM supply_dv.hub_order AS o
JOIN supply_dv.sat_order AS s USING (order_id)
WHERE o.order_no = 'LR2-PO12';

SELECT * FROM lr2_status_dv ORDER BY load_dts;

-- Проверяем совпадение обеих моделей и ожидаемые версии статуса.
DO $$
BEGIN
    IF EXISTS (
        (TABLE lr2_balance_3nf EXCEPT ALL TABLE lr2_balance_dv)
        UNION ALL
        (TABLE lr2_balance_dv EXCEPT ALL TABLE lr2_balance_3nf)
    ) OR (SELECT array_agg(remaining_qty ORDER BY line_no) FROM lr2_balance_dv)
         IS DISTINCT FROM ARRAY[35, 0, 20]::bigint[]
      OR (SELECT array_agg(batches ORDER BY line_no) FROM lr2_balance_dv)
         IS DISTINCT FROM ARRAY[2, 1, 0]::bigint[] THEN
        RAISE EXCEPTION 'Проверка партий и остатков не пройдена';
    END IF;
    IF (SELECT status FROM supply_3nf.purchase_order WHERE order_no = 'LR2-PO12')
         IS DISTINCT FROM 'PARTIAL'
      OR (SELECT array_agg(status ORDER BY load_dts) FROM lr2_status_dv)
         IS DISTINCT FROM ARRAY['PLACED', 'PARTIAL'] THEN
        RAISE EXCEPTION 'Проверка статусов не пройдена';
    END IF;
END;
$$;
SELECT 'OK' AS verification;
ROLLBACK;
