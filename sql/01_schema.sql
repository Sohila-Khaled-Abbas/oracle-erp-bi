ALTER SESSION SET CONTAINER = FREEPDB1;

BEGIN
  EXECUTE IMMEDIATE 'DROP USER salesdemo CASCADE';
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE != -1918 THEN
      RAISE;
    END IF;
END;
/

CREATE USER salesdemo IDENTIFIED BY "SalesDemo_2026!"
  DEFAULT TABLESPACE users
  TEMPORARY TABLESPACE temp
  QUOTA UNLIMITED ON users;

GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE MATERIALIZED VIEW, CREATE SEQUENCE TO salesdemo;

ALTER SESSION SET CURRENT_SCHEMA = salesdemo;

CREATE TABLE territories (
  territory_id   NUMBER(4)     PRIMARY KEY,
  territory_code VARCHAR2(10)  NOT NULL UNIQUE,
  territory_name VARCHAR2(50)  NOT NULL,
  region_name    VARCHAR2(50)  NOT NULL,
  manager_name   VARCHAR2(80)  NOT NULL
);

CREATE TABLE products (
  product_id     NUMBER(6)     PRIMARY KEY,
  sku            VARCHAR2(20)  NOT NULL UNIQUE,
  product_name   VARCHAR2(100) NOT NULL,
  category       VARCHAR2(40)  NOT NULL,
  sub_category   VARCHAR2(40)  NOT NULL,
  unit_cost      NUMBER(10,2)  NOT NULL,
  unit_price     NUMBER(10,2)  NOT NULL,
  reorder_point  NUMBER(8)     NOT NULL,
  lead_time_days NUMBER(4)     NOT NULL,
  is_active      CHAR(1)       DEFAULT 'Y' NOT NULL CHECK (is_active IN ('Y','N'))
);

CREATE TABLE customers (
  customer_id         NUMBER(8)     PRIMARY KEY,
  customer_code       VARCHAR2(20)  NOT NULL UNIQUE,
  customer_name       VARCHAR2(100) NOT NULL,
  segment             VARCHAR2(30)  NOT NULL,
  territory_id        NUMBER(4)     NOT NULL REFERENCES salesdemo.territories(territory_id),
  city                VARCHAR2(50)  NOT NULL,
  credit_limit        NUMBER(12,2)  NOT NULL,
  account_opened_date DATE          NOT NULL
);

CREATE TABLE orders (
  order_id     NUMBER(10)    PRIMARY KEY,
  order_number VARCHAR2(25)  NOT NULL UNIQUE,
  customer_id  NUMBER(8)     NOT NULL REFERENCES salesdemo.customers(customer_id),
  territory_id NUMBER(4)     NOT NULL REFERENCES salesdemo.territories(territory_id),
  order_date   DATE          NOT NULL,
  ship_date    DATE,
  order_status VARCHAR2(20)  NOT NULL CHECK (order_status IN ('SHIPPED','DELIVERED','PROCESSING','CANCELLED'))
);

CREATE TABLE order_lines (
  order_line_id NUMBER(12)    PRIMARY KEY,
  order_id      NUMBER(10)    NOT NULL REFERENCES salesdemo.orders(order_id),
  line_number   NUMBER(3)     NOT NULL,
  product_id    NUMBER(6)     NOT NULL REFERENCES salesdemo.products(product_id),
  quantity      NUMBER(8)     NOT NULL CHECK (quantity > 0),
  unit_price    NUMBER(10,2)  NOT NULL,
  discount_pct  NUMBER(5,2)   DEFAULT 0 NOT NULL,
  unit_cost     NUMBER(10,2)  NOT NULL,
  CONSTRAINT uq_order_line UNIQUE (order_id, line_number)
);

CREATE TABLE inventory (
  inventory_id  NUMBER(10)    PRIMARY KEY,
  snapshot_date DATE          NOT NULL,
  product_id    NUMBER(6)     NOT NULL REFERENCES salesdemo.products(product_id),
  on_hand_qty   NUMBER(10)    NOT NULL CHECK (on_hand_qty >= 0),
  reserved_qty  NUMBER(10)    NOT NULL CHECK (reserved_qty >= 0),
  on_order_qty  NUMBER(10)    NOT NULL CHECK (on_order_qty >= 0),
  unit_cost     NUMBER(10,2)  NOT NULL,
  CONSTRAINT uq_inv_snap_prod UNIQUE (snapshot_date, product_id)
);

SELECT table_name FROM all_tables WHERE owner = 'SALESDEMO' ORDER BY table_name;
EXIT;
