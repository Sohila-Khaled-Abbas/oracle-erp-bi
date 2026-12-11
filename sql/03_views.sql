SET DEFINE OFF;
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK;

-- 1. Idempotently index foreign keys and filter columns on base tables (Oracle does not auto-index FKs)
DECLARE
  PROCEDURE ensure_index(p_ddl VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_ddl;
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE != -955 THEN
        RAISE;
      END IF;
  END;
BEGIN
  ensure_index('CREATE INDEX idx_customers_territory ON customers(territory_id)');
  ensure_index('CREATE INDEX idx_orders_customer     ON orders(customer_id)');
  ensure_index('CREATE INDEX idx_orders_territory    ON orders(territory_id)');
  ensure_index('CREATE INDEX idx_orders_date_status  ON orders(order_date, order_status)');
  ensure_index('CREATE INDEX idx_order_lines_order   ON order_lines(order_id)');
  ensure_index('CREATE INDEX idx_order_lines_product ON order_lines(product_id)');
  ensure_index('CREATE INDEX idx_inventory_prod_date ON inventory(product_id, snapshot_date)');
END;
/

BEGIN
  DBMS_STATS.GATHER_SCHEMA_STATS(ownname => 'SALESDEMO');
END;
/

-- 2. Sales Fact View (Order-Line Grain, excluding cancelled orders)
CREATE OR REPLACE VIEW vw_fact_sales AS
SELECT
  ol.order_line_id,
  ol.order_id,
  o.order_number,
  ol.line_number,
  o.order_date,
  o.ship_date,
  o.order_status,
  o.customer_id,
  o.territory_id,
  ol.product_id,
  ol.quantity,
  ol.unit_price,
  ol.discount_pct,
  ol.unit_cost,
  ROUND(ol.quantity * ol.unit_price, 2) AS gross_revenue,
  ROUND(ol.quantity * ol.unit_price * (1 - ol.discount_pct / 100), 2) AS net_revenue,
  ROUND(ol.quantity * ol.unit_cost, 2) AS total_cost,
  ROUND((ol.quantity * ol.unit_price * (1 - ol.discount_pct / 100)) - (ol.quantity * ol.unit_cost), 2) AS gross_profit
FROM order_lines ol
JOIN orders o ON o.order_id = ol.order_id
WHERE o.order_status <> 'CANCELLED';

-- 3. Customer Dimension View
CREATE OR REPLACE VIEW vw_dim_customer AS
SELECT
  c.customer_id,
  c.customer_code,
  c.customer_name,
  c.segment,
  c.territory_id,
  t.territory_code,
  t.territory_name,
  t.region_name,
  c.city,
  c.credit_limit,
  c.account_opened_date
FROM customers c
JOIN territories t ON t.territory_id = c.territory_id;

-- 4. Product Dimension View
CREATE OR REPLACE VIEW vw_dim_product AS
SELECT
  p.product_id,
  p.sku,
  p.product_name,
  p.category,
  p.sub_category,
  p.unit_cost,
  p.unit_price,
  ROUND((p.unit_price - p.unit_cost) / NULLIF(p.unit_price, 0) * 100, 2) AS list_margin_pct,
  p.reorder_point,
  p.lead_time_days,
  p.is_active
FROM products p;

-- 5. Inventory Position View (Monthly snapshot + reorder flag + rolling 60-day Days of Cover)
CREATE OR REPLACE VIEW vw_inventory_position AS
SELECT
  i.inventory_id,
  i.snapshot_date,
  i.product_id,
  p.sku,
  p.product_name,
  p.category,
  i.on_hand_qty,
  i.reserved_qty,
  GREATEST(i.on_hand_qty - i.reserved_qty, 0) AS available_qty,
  i.on_order_qty,
  i.unit_cost,
  ROUND(i.on_hand_qty * i.unit_cost, 2) AS inventory_value,
  p.reorder_point,
  CASE WHEN i.on_hand_qty <= p.reorder_point THEN 1 ELSE 0 END AS below_reorder_flag,
  d.trailing_60d_units,
  ROUND(d.trailing_60d_units / 60, 2) AS avg_daily_usage,
  ROUND(i.on_hand_qty / NULLIF(d.trailing_60d_units / 60, 0), 1) AS days_of_cover,
  CASE WHEN i.snapshot_date = MAX(i.snapshot_date) OVER () THEN 'Y' ELSE 'N' END AS is_latest_snapshot
FROM inventory i
JOIN products p ON p.product_id = i.product_id
OUTER APPLY (
  SELECT NVL(SUM(ol.quantity), 0) AS trailing_60d_units
  FROM order_lines ol
  JOIN orders o ON o.order_id = ol.order_id
  WHERE ol.product_id = i.product_id
    AND o.order_status <> 'CANCELLED'
    AND o.order_date > i.snapshot_date - 60
    AND o.order_date <= i.snapshot_date
) d;

-- Phase 2 Acceptance Verification Queries
SET LONG 10000;
SET PAGESIZE 200;
SET LINESIZE 140;

SELECT view_name, text
FROM user_views
WHERE view_name LIKE 'VW\_%' ESCAPE '\'
ORDER BY view_name;

EXPLAIN PLAN FOR
SELECT territory_id, SUM(net_revenue)
FROM vw_fact_sales
WHERE order_date >= DATE '2026-01-01'
GROUP BY territory_id;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY);

SET TIMING ON;
SELECT 'VW_DIM_CUSTOMER'       AS view_name, COUNT(*) AS row_cnt FROM vw_dim_customer       UNION ALL
SELECT 'VW_DIM_PRODUCT',                     COUNT(*)            FROM vw_dim_product        UNION ALL
SELECT 'VW_FACT_SALES',                      COUNT(*)            FROM vw_fact_sales         UNION ALL
SELECT 'VW_INVENTORY_POSITION',              COUNT(*)            FROM vw_inventory_position;
SET TIMING OFF;

EXIT;
