-- Garuda billing (Dec 2026): GST + distance slabs, ported from food_backend's orders/billing.py.
-- Fee mode "all_in": one delivery fee per distance slab with 18% GST inside it, no platform fee,
-- flat 5% GST on food. Rates are admin-editable (#108/#109); every order freezes what it used.
-- Safe to run twice.

-- 1. Rates: exactly one row (id = 1). Percentages are GST rates; distances are metres.
CREATE TABLE IF NOT EXISTS billing_settings (
  id                    smallint       PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  minimum_order         numeric(10,2)  NOT NULL DEFAULT 149 CHECK (minimum_order BETWEEN 0 AND 5000),
  food_gst_percent      numeric(5,2)   NOT NULL DEFAULT 5 CHECK (food_gst_percent BETWEEN 0 AND 28),
  service_gst_percent   numeric(5,2)   NOT NULL DEFAULT 18 CHECK (service_gst_percent BETWEEN 0 AND 28),
  rider_base_pay        numeric(10,2)  NOT NULL DEFAULT 20 CHECK (rider_base_pay >= 0),
  rider_base_distance_m integer        NOT NULL DEFAULT 2000 CHECK (rider_base_distance_m >= 0),
  rider_per_km          numeric(10,2)  NOT NULL DEFAULT 6 CHECK (rider_per_km >= 0),
  created_at            timestamptz    NOT NULL DEFAULT now(),
  updated_at            timestamptz    NOT NULL DEFAULT now()
);
CREATE OR REPLACE TRIGGER billing_settings_updated_at BEFORE UPDATE ON billing_settings
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();
INSERT INTO billing_settings (id) VALUES (1) ON CONFLICT (id) DO NOTHING;
ALTER TABLE billing_settings ENABLE ROW LEVEL SECURITY;

-- 2. Delivery fee slabs: the fee (GST included) for addresses up to max_distance_m away.
--    The last slab is the delivery area's edge.
CREATE TABLE IF NOT EXISTS delivery_slabs (
  id              uuid           PRIMARY KEY DEFAULT gen_random_uuid(),
  max_distance_m  integer        NOT NULL UNIQUE CHECK (max_distance_m > 0 AND max_distance_m <= 50000),
  fee             numeric(10,2)  NOT NULL CHECK (fee >= 0),
  created_at      timestamptz    NOT NULL DEFAULT now(),
  updated_at      timestamptz    NOT NULL DEFAULT now()
);
CREATE OR REPLACE TRIGGER delivery_slabs_updated_at BEFORE UPDATE ON delivery_slabs
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();
-- Seed only an empty table: a second run must not bring back slabs an admin removed.
INSERT INTO delivery_slabs (max_distance_m, fee)
SELECT v.m, v.fee FROM (VALUES (2000, 25), (4000, 35), (6000, 49), (8000, 65)) AS v (m, fee)
WHERE NOT EXISTS (SELECT 1 FROM delivery_slabs);
ALTER TABLE delivery_slabs ENABLE ROW LEVEL SECURITY;

-- 3. Per-restaurant packing charge (admin sets it with the commission, #63). Taxed as food.
ALTER TABLE restaurants
  ADD COLUMN IF NOT EXISTS packing_charge numeric(10,2) NOT NULL DEFAULT 0;
ALTER TABLE restaurants DROP CONSTRAINT IF EXISTS restaurants_packing_charge_check;
ALTER TABLE restaurants ADD CONSTRAINT restaurants_packing_charge_check CHECK (packing_charge >= 0);

-- 4. What each order was billed with, frozen at #24. NULL on orders placed before 0011.
--    subtotal = item total, delivery_fee = delivery before GST, tax_amount = food GST + delivery GST,
--    discount_amount = restaurant offer + Garuda coupon, total_amount = payable (whole rupees).
ALTER TABLE orders
  ADD COLUMN IF NOT EXISTS packing_charge    numeric(10,2) NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS round_off         numeric(10,2) NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS distance_m        integer,
  ADD COLUMN IF NOT EXISTS bill              jsonb,
  ADD COLUMN IF NOT EXISTS rates_used        jsonb,
  ADD COLUMN IF NOT EXISTS commission_amount numeric(10,2),
  ADD COLUMN IF NOT EXISTS commission_gst    numeric(10,2),
  ADD COLUMN IF NOT EXISTS restaurant_payout numeric(10,2),
  ADD COLUMN IF NOT EXISTS rider_pay         numeric(10,2);
ALTER TABLE orders DROP CONSTRAINT IF EXISTS orders_packing_charge_check;
ALTER TABLE orders ADD CONSTRAINT orders_packing_charge_check CHECK (packing_charge >= 0);
ALTER TABLE orders DROP CONSTRAINT IF EXISTS orders_round_off_check;
ALTER TABLE orders ADD CONSTRAINT orders_round_off_check CHECK (round_off BETWEEN -0.50 AND 0.50);
ALTER TABLE orders DROP CONSTRAINT IF EXISTS orders_distance_m_check;
ALTER TABLE orders ADD CONSTRAINT orders_distance_m_check CHECK (distance_m IS NULL OR distance_m >= 0);

-- Existing rows pass (their packing_charge and round_off are the new defaults, 0), so it is
-- validated. The one exception: rows billed by 0011, downgraded (which drops packing_charge and
-- round_off) and upgraded again; those stay unvalidated while every new row is still checked.
ALTER TABLE orders DROP CONSTRAINT IF EXISTS orders_total_matches;
ALTER TABLE orders ADD CONSTRAINT orders_total_matches CHECK (
  total_amount = subtotal + packing_charge + delivery_fee + tax_amount - discount_amount + round_off
) NOT VALID;
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM orders WHERE total_amount <> subtotal + packing_charge + delivery_fee + tax_amount
      - discount_amount + round_off
  ) THEN
    ALTER TABLE orders VALIDATE CONSTRAINT orders_total_matches;
  END IF;
END $$;

-- 5. A1 "Admin Commission" card: the commission frozen on each order (excl. its GST); orders
--    placed before 0011 fall back to subtotal x the restaurant's current rate, as before.
CREATE OR REPLACE VIEW admin_dashboard_stats AS
WITH today AS (SELECT (now() AT TIME ZONE 'Asia/Kolkata')::date AS d)
SELECT
  (SELECT count(*) FROM users)                                          AS users_total,
  (SELECT count(*) FROM users WHERE role = 'customer')                  AS users_customer,
  (SELECT count(*) FROM users WHERE role = 'restaurant_owner')          AS users_restaurant_owner,
  (SELECT count(*) FROM users WHERE role = 'delivery_partner')          AS users_delivery_partner,
  (SELECT count(*) FROM users WHERE role = 'admin')                     AS users_admin,
  (SELECT count(*) FROM restaurants)                                    AS restaurants_total,
  (SELECT count(*) FROM restaurants WHERE approval_status = 'pending')  AS restaurants_pending,
  (SELECT count(*) FROM restaurants WHERE approval_status = 'approved') AS restaurants_approved,
  (SELECT count(*) FROM restaurants WHERE approval_status = 'rejected') AS restaurants_rejected,
  (SELECT count(*) FROM orders WHERE status NOT IN ('delivered', 'cancelled')) AS orders_active,
  (SELECT count(*) FROM orders, today
     WHERE (created_at AT TIME ZONE 'Asia/Kolkata')::date = today.d)    AS orders_today_count,
  (SELECT coalesce(sum(total_amount), 0) FROM orders, today
     WHERE status = 'delivered'
       AND (delivered_at AT TIME ZONE 'Asia/Kolkata')::date = today.d)  AS orders_today_revenue,
  (SELECT count(*) FROM orders)                                         AS orders_total,
  (SELECT count(*) FROM delivery_partners WHERE status <> 'offline')    AS delivery_online,
  (SELECT count(*) FROM delivery_partners WHERE NOT is_verified)        AS delivery_unverified,
  (SELECT count(*) FROM delivery_partners)                              AS delivery_total,
  (SELECT coalesce(sum(total_amount), 0) FROM orders WHERE status = 'delivered')
                                                                         AS orders_total_delivered_revenue,
  (SELECT coalesce(sum(coalesce(o.commission_amount, o.subtotal * r.commission_rate_percent / 100)), 0)
     FROM orders o JOIN restaurants r ON r.id = o.restaurant_id
     WHERE o.status = 'delivered')                                     AS orders_total_commission;
