-- 0018: Garuda's Karaikal rate card (Dec 2026 sheet). All admin-editable afterwards (#108/#109).
-- * Customer delivery charge per distance slab (GST inside, as before) and, new, the Pilot's
--   payout per slab (delivery_slabs.rider_pay; NULL = the old base + per-km formula).
-- * Platform fee on every order and a small-order fee below a food total, both GST inside
--   (service GST), shown as their own bill lines. Orders below the old ₹149 minimum are now
--   allowed and pay the small-order fee instead (minimum_order 0).
-- * orders.extra_fees = platform + small-order fee before GST (their GST is in tax_amount), so
--   orders_total_matches still adds up.
ALTER TABLE billing_settings
  ADD COLUMN platform_fee      numeric(10,2) NOT NULL DEFAULT 0 CHECK (platform_fee BETWEEN 0 AND 500),
  ADD COLUMN small_order_fee   numeric(10,2) NOT NULL DEFAULT 0 CHECK (small_order_fee BETWEEN 0 AND 500),
  ADD COLUMN small_order_below numeric(10,2) NOT NULL DEFAULT 0 CHECK (small_order_below BETWEEN 0 AND 5000);
UPDATE billing_settings
SET platform_fee = 5, small_order_fee = 10, small_order_below = 149, minimum_order = 0;

ALTER TABLE delivery_slabs
  ADD COLUMN rider_pay numeric(10,2) CHECK (rider_pay IS NULL OR rider_pay >= 0);
-- The sheet replaces whatever slabs were set (orders already placed keep theirs in rates_used).
DELETE FROM delivery_slabs;
INSERT INTO delivery_slabs (max_distance_m, fee, rider_pay) VALUES
  (2000, 20, 22), (3000, 25, 25), (4000, 30, 30), (5000, 35, 35), (6000, 40, 40),
  (7000, 50, 45), (8000, 60, 55), (9000, 70, 60), (10000, 80, 68), (12000, 100, 78),
  (20000, 130, 100);

ALTER TABLE orders
  ADD COLUMN extra_fees numeric(10,2) NOT NULL DEFAULT 0 CHECK (extra_fees >= 0);
ALTER TABLE orders DROP CONSTRAINT IF EXISTS orders_total_matches;
ALTER TABLE orders ADD CONSTRAINT orders_total_matches CHECK (
  total_amount = subtotal + packing_charge + delivery_fee + extra_fees + tax_amount
    - discount_amount + round_off
) NOT VALID;
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM orders WHERE total_amount <> subtotal + packing_charge + delivery_fee + extra_fees
      + tax_amount - discount_amount + round_off
  ) THEN
    ALTER TABLE orders VALIDATE CONSTRAINT orders_total_matches;
  END IF;
END $$;
