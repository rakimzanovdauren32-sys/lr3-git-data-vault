-- ЛР № 2, вариант 12. Data Vault для процесса сезонных закупок.
-- Выполнять один раз в учебной базе. Схема должна отсутствовать.
BEGIN;
CREATE SCHEMA supply_dv;

-- Хабы. Бизнес-ключ уникален. Дата и источник относятся к первому появлению.
CREATE TABLE supply_dv.hub_supplier (
    supplier_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    supplier_code text NOT NULL UNIQUE,
    load_dts timestamptz NOT NULL,
    record_source text NOT NULL
);
COMMENT ON TABLE supply_dv.hub_supplier IS 'Коды поставщиков';

CREATE TABLE supply_dv.hub_product (
    product_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    sku text NOT NULL UNIQUE,
    load_dts timestamptz NOT NULL,
    record_source text NOT NULL
);
COMMENT ON TABLE supply_dv.hub_product IS 'Артикулы товаров';

CREATE TABLE supply_dv.hub_season (
    season_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    season_code text NOT NULL UNIQUE,
    load_dts timestamptz NOT NULL,
    record_source text NOT NULL
);
COMMENT ON TABLE supply_dv.hub_season IS 'Коды календарных сезонов';

CREATE TABLE supply_dv.hub_order (
    order_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_no text NOT NULL UNIQUE,
    load_dts timestamptz NOT NULL,
    record_source text NOT NULL
);
COMMENT ON TABLE supply_dv.hub_order IS 'Номера заказов поставщикам';

CREATE TABLE supply_dv.hub_line (
    line_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    line_code text NOT NULL UNIQUE,
    load_dts timestamptz NOT NULL,
    record_source text NOT NULL
);
COMMENT ON TABLE supply_dv.hub_line IS 'Стабильные коды позиций ERP';

CREATE TABLE supply_dv.hub_receipt (
    receipt_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    receipt_no text NOT NULL UNIQUE,
    load_dts timestamptz NOT NULL,
    record_source text NOT NULL
);
COMMENT ON TABLE supply_dv.hub_receipt IS 'Номера партий приёмки';

-- Связи. Дата и источник относятся к первой фиксации сочетания ключей.
-- UNIQUE на ведущем FK закрепляет неизменную принадлежность по условию модели.
CREATE TABLE supply_dv.link_order_context (
    link_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id bigint NOT NULL REFERENCES supply_dv.hub_order (order_id),
    supplier_id bigint NOT NULL REFERENCES supply_dv.hub_supplier (supplier_id),
    season_id bigint NOT NULL REFERENCES supply_dv.hub_season (season_id),
    load_dts timestamptz NOT NULL,
    record_source text NOT NULL,
    UNIQUE (order_id)
);
COMMENT ON TABLE supply_dv.link_order_context IS 'Поставщик и сезон заказа, постоянные в рамках версии модели';

CREATE TABLE supply_dv.link_order_line (
    link_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id bigint NOT NULL REFERENCES supply_dv.hub_order (order_id),
    line_id bigint NOT NULL REFERENCES supply_dv.hub_line (line_id),
    product_id bigint NOT NULL REFERENCES supply_dv.hub_product (product_id),
    line_no integer NOT NULL CHECK (line_no > 0),
    load_dts timestamptz NOT NULL,
    record_source text NOT NULL,
    UNIQUE (line_id),
    UNIQUE (order_id, line_no)
);
COMMENT ON TABLE supply_dv.link_order_line IS 'Состав заказа, включая номер позиции и товар';

CREATE TABLE supply_dv.link_receipt_line (
    link_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    receipt_id bigint NOT NULL REFERENCES supply_dv.hub_receipt (receipt_id),
    line_id bigint NOT NULL REFERENCES supply_dv.hub_line (line_id),
    load_dts timestamptz NOT NULL,
    record_source text NOT NULL,
    UNIQUE (receipt_id)
);
COMMENT ON TABLE supply_dv.link_receipt_line IS 'Привязка каждой партии приёмки к одной позиции заказа';

-- Сателлиты. Для ключа допустима одна версия на момент загрузки.
-- Загрузчик вставляет изменённые строки. Конец версии выводится через LEAD.
CREATE TABLE supply_dv.sat_supplier (
    supplier_id bigint NOT NULL REFERENCES supply_dv.hub_supplier (supplier_id),
    load_dts timestamptz NOT NULL,
    record_source text NOT NULL,
    supplier_name text NOT NULL,
    PRIMARY KEY (supplier_id, load_dts)
);
COMMENT ON TABLE supply_dv.sat_supplier IS 'История названия поставщика';

CREATE TABLE supply_dv.sat_product (
    product_id bigint NOT NULL REFERENCES supply_dv.hub_product (product_id),
    load_dts timestamptz NOT NULL,
    record_source text NOT NULL,
    product_name text NOT NULL,
    PRIMARY KEY (product_id, load_dts)
);
COMMENT ON TABLE supply_dv.sat_product IS 'История наименования товара';

CREATE TABLE supply_dv.sat_season (
    season_id bigint NOT NULL REFERENCES supply_dv.hub_season (season_id),
    load_dts timestamptz NOT NULL,
    record_source text NOT NULL,
    season_name text NOT NULL,
    starts_on date NOT NULL,
    ends_on date NOT NULL,
    CHECK (ends_on >= starts_on),
    PRIMARY KEY (season_id, load_dts)
);
COMMENT ON TABLE supply_dv.sat_season IS 'Версии описания и границ сезона';

CREATE TABLE supply_dv.sat_order (
    order_id bigint NOT NULL REFERENCES supply_dv.hub_order (order_id),
    load_dts timestamptz NOT NULL,
    record_source text NOT NULL,
    ordered_on date NOT NULL,
    expected_on date NOT NULL,
    status text NOT NULL,
    CHECK (expected_on >= ordered_on),
    CHECK (status IN ('PLACED', 'PARTIAL', 'RECEIVED', 'CANCELLED')),
    PRIMARY KEY (order_id, load_dts)
);
COMMENT ON TABLE supply_dv.sat_order IS 'История срока и статуса заказа';

CREATE TABLE supply_dv.sat_line (
    line_id bigint NOT NULL REFERENCES supply_dv.hub_line (line_id),
    load_dts timestamptz NOT NULL,
    record_source text NOT NULL,
    ordered_qty integer NOT NULL CHECK (ordered_qty > 0),
    unit_price numeric(12,2) NOT NULL CHECK (unit_price >= 0),
    PRIMARY KEY (line_id, load_dts)
);
COMMENT ON TABLE supply_dv.sat_line IS 'Версии количества и цены позиции заказа';

CREATE TABLE supply_dv.sat_receipt (
    receipt_id bigint NOT NULL REFERENCES supply_dv.hub_receipt (receipt_id),
    load_dts timestamptz NOT NULL,
    record_source text NOT NULL,
    received_on date NOT NULL,
    received_qty integer NOT NULL CHECK (received_qty > 0),
    PRIMARY KEY (receipt_id, load_dts)
);
COMMENT ON TABLE supply_dv.sat_receipt IS 'Версии даты и количества по отдельной партии';

COMMENT ON COLUMN supply_dv.sat_order.load_dts IS 'Момент фиксации версии в хранилище';
COMMENT ON COLUMN supply_dv.sat_receipt.received_on IS 'Фактическая дата приёмки из ERP';
COMMIT;
