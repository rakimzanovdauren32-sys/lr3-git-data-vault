-- ЛР № 2, вариант 12. Операционная модель закупок в 3НФ.
-- Выполнять один раз в учебной базе. Схема должна отсутствовать.
BEGIN;
CREATE SCHEMA supply_3nf;

CREATE TABLE supply_3nf.supplier (
    supplier_code text PRIMARY KEY,
    supplier_name text NOT NULL
);
COMMENT ON TABLE supply_3nf.supplier IS 'Справочник поставщиков';

CREATE TABLE supply_3nf.product (
    sku text PRIMARY KEY,
    product_name text NOT NULL
);
COMMENT ON TABLE supply_3nf.product IS 'Каталог товаров с учётом в штуках';

CREATE TABLE supply_3nf.season (
    season_code text PRIMARY KEY,
    season_name text NOT NULL,
    starts_on date NOT NULL,
    ends_on date NOT NULL,
    CONSTRAINT season_dates_ck CHECK (ends_on >= starts_on)
);
COMMENT ON TABLE supply_3nf.season IS 'Календарный период сезонной закупки';

CREATE TABLE supply_3nf.purchase_order (
    order_no text PRIMARY KEY,
    supplier_code text NOT NULL REFERENCES supply_3nf.supplier (supplier_code),
    season_code text NOT NULL REFERENCES supply_3nf.season (season_code),
    ordered_on date NOT NULL,
    expected_on date NOT NULL,
    status text NOT NULL,
    CONSTRAINT order_dates_ck CHECK (expected_on >= ordered_on),
    CONSTRAINT order_status_ck
        CHECK (status IN ('PLACED', 'PARTIAL', 'RECEIVED', 'CANCELLED'))
);
COMMENT ON TABLE supply_3nf.purchase_order IS 'Заказ поставщику на сезон с текущим статусом';
COMMENT ON COLUMN supply_3nf.purchase_order.expected_on IS 'Плановая дата поступления';

CREATE TABLE supply_3nf.order_line (
    line_code text PRIMARY KEY,
    order_no text NOT NULL REFERENCES supply_3nf.purchase_order (order_no),
    line_no integer NOT NULL CHECK (line_no > 0),
    sku text NOT NULL REFERENCES supply_3nf.product (sku),
    ordered_qty integer NOT NULL CHECK (ordered_qty > 0),
    unit_price numeric(12,2) NOT NULL CHECK (unit_price >= 0),
    CONSTRAINT order_line_number_uq UNIQUE (order_no, line_no)
);
COMMENT ON TABLE supply_3nf.order_line IS 'Позиция заказа со стабильным кодом ERP';
COMMENT ON CONSTRAINT order_line_number_uq ON supply_3nf.order_line
    IS 'Номер позиции уникален внутри заказа, артикул может повторяться';
COMMENT ON COLUMN supply_3nf.order_line.unit_price IS 'Цена за штуку в рублях';

CREATE TABLE supply_3nf.receipt_batch (
    receipt_no text PRIMARY KEY,
    line_code text NOT NULL REFERENCES supply_3nf.order_line (line_code),
    received_on date NOT NULL,
    received_qty integer NOT NULL CHECK (received_qty > 0)
);
COMMENT ON TABLE supply_3nf.receipt_batch
    IS 'Зарегистрированная партия приёмки по одной позиции заказа';
COMMENT ON COLUMN supply_3nf.receipt_batch.received_qty
    IS 'Фактически принятое количество, возможна перепоставка';
COMMIT;
