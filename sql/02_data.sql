SET DEFINE OFF;
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK;

-- 1. Territories (5 regions for RLS and territory analysis)
INSERT INTO territories (territory_id, territory_code, territory_name, region_name, manager_name)
SELECT 1, 'TER-N', 'North Territory',   'North',   'Sarah Jenkins' FROM dual UNION ALL
SELECT 2, 'TER-S', 'South Territory',   'South',   'Marcus Vance'  FROM dual UNION ALL
SELECT 3, 'TER-E', 'East Territory',    'East',    'David Chen'    FROM dual UNION ALL
SELECT 4, 'TER-W', 'West Territory',    'West',    'Elena Rostova' FROM dual UNION ALL
SELECT 5, 'TER-C', 'Central Territory', 'Central', 'Omar Farouk'   FROM dual;

-- 2. Products (40 SKUs across 4 wholesale categories)
INSERT INTO products (
  product_id, sku, product_name, category, sub_category,
  unit_cost, unit_price, reorder_point, lead_time_days, is_active
)
SELECT
  LEVEL AS product_id,
  'SKU-' || LPAD(LEVEL, 4, '0') AS sku,
  CASE MOD(LEVEL, 4)
    WHEN 1 THEN 'Heavy-Duty Valve Assembly ' || LEVEL
    WHEN 2 THEN 'Industrial Circuit Breaker ' || LEVEL
    WHEN 3 THEN 'Hydraulic Copper Coupling ' || LEVEL
    ELSE        ' ANSI Class-3 Safety Harness ' || LEVEL
  END AS product_name,
  CASE MOD(LEVEL, 4)
    WHEN 1 THEN 'Industrial Hardware'
    WHEN 2 THEN 'Electrical Supplies'
    WHEN 3 THEN 'Plumbing & HVAC'
    ELSE        'Safety & PPE'
  END AS category,
  CASE MOD(LEVEL, 4)
    WHEN 1 THEN 'Valves & Actuators'
    WHEN 2 THEN 'Breakers & Panels'
    WHEN 3 THEN 'Fittings & Piping'
    ELSE        'Fall Protection'
  END AS sub_category,
  ROUND(18 + MOD(LEVEL * 7, 165), 2) AS unit_cost,
  ROUND((18 + MOD(LEVEL * 7, 165)) * (1.28 + MOD(LEVEL, 5) * 0.04), 2) AS unit_price,
  60 + MOD(LEVEL * 15, 140) AS reorder_point,
  5 + MOD(LEVEL * 3, 21) AS lead_time_days,
  'Y' AS is_active
FROM dual
CONNECT BY LEVEL <= 40;

-- 3. Customers (120 wholesale accounts distributed across the 5 territories)
INSERT INTO customers (
  customer_id, customer_code, customer_name, segment,
  territory_id, city, credit_limit, account_opened_date
)
SELECT
  LEVEL AS customer_id,
  'CUST-' || LPAD(LEVEL, 5, '0') AS customer_code,
  'Apex Distribution Partner ' || LEVEL AS customer_name,
  CASE MOD(LEVEL, 3)
    WHEN 0 THEN 'Enterprise'
    WHEN 1 THEN 'Mid-Market'
    ELSE        'SMB'
  END AS segment,
  MOD(LEVEL - 1, 5) + 1 AS territory_id,
  CASE MOD(LEVEL - 1, 5) + 1
    WHEN 1 THEN 'Chicago'
    WHEN 2 THEN 'Atlanta'
    WHEN 3 THEN 'Newark'
    WHEN 4 THEN 'Phoenix'
    ELSE        'Dallas'
  END AS city,
  CASE MOD(LEVEL, 3)
    WHEN 0 THEN 150000
    WHEN 1 THEN 75000
    ELSE        25000
  END AS credit_limit,
  DATE '2022-01-15' + MOD(LEVEL * 11, 680) AS account_opened_date
FROM dual
CONNECT BY LEVEL <= 120;

-- 4. Orders (2,400 orders spanning exact 24 months up to yesterday, with YoY volume growth)
INSERT INTO orders (
  order_id, order_number, customer_id, territory_id, order_date, ship_date, order_status
)
WITH order_seed AS (
  SELECT
    LEVEL AS order_id,
    MOD(LEVEL * 13, 120) + 1 AS customer_id,
    CASE
      WHEN LEVEL <= 1100 THEN (TRUNC(SYSDATE) - 730) + MOD(LEVEL * 17, 365)
      ELSE                    (TRUNC(SYSDATE) - 365) + MOD(LEVEL * 19, 365)
    END AS order_date,
    CASE
      WHEN MOD(LEVEL, 25) = 0 THEN 'CANCELLED'
      WHEN MOD(LEVEL, 18) = 0 THEN 'PROCESSING'
      WHEN MOD(LEVEL, 4)  = 0 THEN 'SHIPPED'
      ELSE                         'DELIVERED'
    END AS order_status
  FROM dual
  CONNECT BY LEVEL <= 2400
)
SELECT
  s.order_id,
  'SO-' || TO_CHAR(s.order_date, 'YYYY') || '-' || LPAD(s.order_id, 6, '0') AS order_number,
  s.customer_id,
  c.territory_id,
  s.order_date,
  CASE
    WHEN s.order_status IN ('SHIPPED', 'DELIVERED') THEN s.order_date + (1 + MOD(s.order_id, 4))
    ELSE NULL
  END AS ship_date,
  s.order_status
FROM order_seed s
JOIN customers c ON c.customer_id = s.customer_id;

-- 5. Order Lines (1 to 5 distinct product lines per order = ~7,200 rows)
INSERT INTO order_lines (
  order_line_id, order_id, line_number, product_id, quantity, unit_price, discount_pct, unit_cost
)
SELECT
  ROWNUM AS order_line_id,
  o.order_id,
  l.line_num AS line_number,
  p.product_id,
  2 + MOD(o.order_id * 3 + l.line_num * 7, 24) AS quantity,
  p.unit_price,
  CASE MOD(o.order_id + l.line_num, 10)
    WHEN 0 THEN 10.00
    WHEN 1 THEN 5.00
    WHEN 2 THEN 5.00
    ELSE 0.00
  END AS discount_pct,
  p.unit_cost
FROM orders o
CROSS JOIN (
  SELECT LEVEL AS line_num FROM dual CONNECT BY LEVEL <= 5
) l
JOIN products p
  ON p.product_id = MOD(o.order_id * 7 + l.line_num * 11, 40) + 1
WHERE l.line_num <= 1 + MOD(o.order_id, 5);

-- 6. Inventory (24 monthly snapshots x 40 SKUs = 960 rows; 8 SKUs below reorder point in latest snapshot)
INSERT INTO inventory (
  inventory_id, snapshot_date, product_id, on_hand_qty, reserved_qty, on_order_qty, unit_cost
)
WITH months AS (
  SELECT
    LEVEL AS m_idx,
    LAST_DAY(ADD_MONTHS(TRUNC(SYSDATE, 'MM'), -(LEVEL - 1))) AS snapshot_date
  FROM dual
  CONNECT BY LEVEL <= 24
)
SELECT
  ROWNUM AS inventory_id,
  m.snapshot_date,
  p.product_id,
  CASE
    WHEN m.m_idx = 1 AND MOD(p.product_id, 5) = 0
      THEN GREATEST(5, ROUND(p.reorder_point * 0.45))
    ELSE
      ROUND(p.reorder_point * (1.25 + MOD(p.product_id * 3 + m.m_idx * 5, 11) * 0.12))
  END AS on_hand_qty,
  ROUND(p.reorder_point * 0.15) AS reserved_qty,
  CASE
    WHEN m.m_idx = 1 AND MOD(p.product_id, 5) = 0 THEN p.reorder_point * 2
    WHEN MOD(p.product_id + m.m_idx, 4) = 0       THEN p.reorder_point
    ELSE 0
  END AS on_order_qty,
  p.unit_cost
FROM months m
CROSS JOIN products p;

COMMIT;

-- Phase 1 Acceptance Verification Queries
SELECT 'TERRITORIES' AS table_name, COUNT(*) AS row_cnt FROM territories UNION ALL
SELECT 'PRODUCTS',                  COUNT(*)            FROM products    UNION ALL
SELECT 'CUSTOMERS',                 COUNT(*)            FROM customers   UNION ALL
SELECT 'ORDERS',                    COUNT(*)            FROM orders      UNION ALL
SELECT 'ORDER_LINES',               COUNT(*)            FROM order_lines UNION ALL
SELECT 'INVENTORY',                 COUNT(*)            FROM inventory;

SELECT
  TO_CHAR(MIN(order_date), 'YYYY-MM-DD') AS min_order_date,
  TO_CHAR(MAX(order_date), 'YYYY-MM-DD') AS max_order_date,
  ROUND(MONTHS_BETWEEN(MAX(order_date), MIN(order_date)), 1) AS months_span
FROM orders;

SELECT territory_id, territory_code, territory_name, region_name, manager_name
FROM territories
ORDER BY territory_id;

SELECT
  p.sku,
  p.product_name,
  TO_CHAR(i.snapshot_date, 'YYYY-MM-DD') AS latest_snapshot,
  i.on_hand_qty,
  p.reorder_point,
  (i.on_hand_qty - p.reorder_point) AS variance_to_rop
FROM inventory i
JOIN products p ON p.product_id = i.product_id
WHERE i.snapshot_date = (SELECT MAX(snapshot_date) FROM inventory)
  AND i.on_hand_qty <= p.reorder_point
ORDER BY p.sku;

EXIT;
