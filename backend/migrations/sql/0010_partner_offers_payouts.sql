-- Garuda Partner round 2 (Dec 2026): restaurant offers, payout bank account, delivery radius.
-- Safe to run twice.

-- 1. Restaurant offers (#99-#101). NULL = a platform coupon (admin, any restaurant); set = only
--    valid on that restaurant's orders (#24, #54). `code` stays globally unique (citext).
ALTER TABLE coupons
  ADD COLUMN IF NOT EXISTS restaurant_id uuid REFERENCES restaurants (id) ON DELETE CASCADE;
CREATE INDEX IF NOT EXISTS coupons_restaurant_idx ON coupons (restaurant_id, created_at DESC);

-- 2. Delivery radius (#106, #13). The baseline column (numeric(5,2) NOT NULL DEFAULT 10) was never
--    set by any app nor enforced anywhere, so every value is that default: reset it to NULL
--    ("no limit") so turning the #13 filter on hides no restaurant until its owner picks a radius.
ALTER TABLE restaurants DROP CONSTRAINT IF EXISTS restaurants_delivery_radius_km_check;
ALTER TABLE restaurants ALTER COLUMN delivery_radius_km DROP NOT NULL;
ALTER TABLE restaurants ALTER COLUMN delivery_radius_km DROP DEFAULT;
DO $$
BEGIN
  -- Only on the first run (while the column is still numeric(5,2)): a second run must not wipe radii.
  IF (SELECT numeric_scale FROM information_schema.columns
      WHERE table_name = 'restaurants' AND column_name = 'delivery_radius_km') = 2 THEN
    UPDATE restaurants SET delivery_radius_km = NULL;
    ALTER TABLE restaurants ALTER COLUMN delivery_radius_km TYPE numeric(4,1);
  END IF;
END $$;
ALTER TABLE restaurants DROP CONSTRAINT IF EXISTS restaurants_delivery_radius_range;
ALTER TABLE restaurants ADD CONSTRAINT restaurants_delivery_radius_range
  CHECK (delivery_radius_km IS NULL OR delivery_radius_km BETWEEN 1 AND 30);

-- 3. Payout bank account (#103/#104), like rider_bank_accounts (0004). One per restaurant.
CREATE TABLE IF NOT EXISTS restaurant_bank_accounts (
  restaurant_id        uuid         PRIMARY KEY REFERENCES restaurants (id) ON DELETE CASCADE,
  account_holder_name  text         NOT NULL CHECK (btrim(account_holder_name) <> ''),
  account_number       text         NOT NULL CHECK (account_number ~ '^[0-9]{9,18}$'),
  ifsc_code            text         NOT NULL CHECK (ifsc_code ~ '^[A-Z]{4}0[A-Z0-9]{6}$'),
  bank_name            text,
  created_at           timestamptz  NOT NULL DEFAULT now(),
  updated_at           timestamptz  NOT NULL DEFAULT now()
);

CREATE OR REPLACE TRIGGER restaurant_bank_accounts_updated_at BEFORE UPDATE ON restaurant_bank_accounts
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- RLS on with no policies: only the backend's table-owner connection can read it (CLAUDE.md 4.5).
ALTER TABLE restaurant_bank_accounts ENABLE ROW LEVEL SECURITY;
