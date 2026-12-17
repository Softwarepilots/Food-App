-- =============================================================================
-- Garuda: commission tracking, coupons and home-screen banners
-- =============================================================================
-- Adds:
--   * restaurants.commission_rate_percent — admin sets per restaurant (A9).
--   * coupons — admin-managed discount codes, applied at checkout (#24).
--   * orders.coupon_id — which coupon (if any) an order used.
--   * banners — admin-managed promo banners for the customer app home screen.
--   * admin_dashboard_stats view — adds all-time delivered revenue + commission.
-- =============================================================================

BEGIN;

-- -----------------------------------------------------------------------------
-- Commission (A9 Restaurants table "Commission" column)
-- -----------------------------------------------------------------------------
ALTER TABLE restaurants
  ADD COLUMN commission_rate_percent numeric(5,2) NOT NULL DEFAULT 15.00
    CHECK (commission_rate_percent BETWEEN 0 AND 100);

-- -----------------------------------------------------------------------------
-- Coupons (admin CRUD; customers apply by code at checkout, #24)
-- -----------------------------------------------------------------------------
CREATE TYPE coupon_discount_type AS ENUM ('percentage', 'flat');

CREATE TABLE coupons (
  id                  uuid                 PRIMARY KEY DEFAULT gen_random_uuid(),
  -- citext: "SAVE10" and "save10" are the same code.
  code                citext               NOT NULL UNIQUE CHECK (btrim(code::text) <> ''),
  description         text,
  discount_type       coupon_discount_type NOT NULL,
  discount_value      numeric(10,2)        NOT NULL CHECK (discount_value > 0),
  max_discount_amount numeric(10,2)        CHECK (max_discount_amount IS NULL OR max_discount_amount > 0),
  min_order_value     numeric(10,2)        NOT NULL DEFAULT 0 CHECK (min_order_value >= 0),
  usage_limit         integer              CHECK (usage_limit IS NULL OR usage_limit > 0),
  times_used          integer              NOT NULL DEFAULT 0 CHECK (times_used >= 0),
  valid_from          timestamptz,
  valid_until         timestamptz,
  is_active           boolean              NOT NULL DEFAULT true,
  created_by          uuid                 REFERENCES users (id) ON DELETE SET NULL,
  created_at          timestamptz          NOT NULL DEFAULT now(),
  updated_at          timestamptz          NOT NULL DEFAULT now(),

  CONSTRAINT coupons_valid_window CHECK (
    valid_until IS NULL OR valid_from IS NULL OR valid_until > valid_from
  ),
  -- A flat-off coupon can be any positive amount; a percentage-off one can't exceed 100%.
  CONSTRAINT coupons_percentage_in_range CHECK (
    discount_type = 'flat' OR discount_value <= 100
  )
);
CREATE INDEX coupons_active_idx ON coupons (is_active, valid_until);
CREATE TRIGGER coupons_updated_at BEFORE UPDATE ON coupons
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

ALTER TABLE orders ADD COLUMN coupon_id uuid REFERENCES coupons (id) ON DELETE SET NULL;

-- -----------------------------------------------------------------------------
-- Banners (admin CRUD; customer app home screen carousel)
-- -----------------------------------------------------------------------------
CREATE TABLE banners (
  id               uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  title            text        NOT NULL CHECK (btrim(title) <> ''),
  subtitle         text,
  -- Name of a Material icon the apps already ship (e.g. "local_offer"); mapped
  -- to an IconData client-side, never a free-form asset path.
  icon_name        text        NOT NULL DEFAULT 'local_offer',
  background_color text        NOT NULL DEFAULT '#800020' CHECK (background_color ~ '^#[0-9A-Fa-f]{6}$'),
  sort_order       integer     NOT NULL DEFAULT 0,
  is_active        boolean     NOT NULL DEFAULT true,
  created_by       uuid        REFERENCES users (id) ON DELETE SET NULL,
  created_at       timestamptz NOT NULL DEFAULT now(),
  updated_at       timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX banners_active_sort_idx ON banners (is_active, sort_order);
CREATE TRIGGER banners_updated_at BEFORE UPDATE ON banners
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- -----------------------------------------------------------------------------
-- Admin dashboard: add all-time delivered revenue + commission (A1 cards).
-- CREATE OR REPLACE VIEW may only append columns, so the original 16 come first.
-- -----------------------------------------------------------------------------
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
  -- All-time, not just today (A1 "Total Delivered Revenue" / "Admin Commission" cards).
  (SELECT coalesce(sum(total_amount), 0) FROM orders WHERE status = 'delivered')
                                                                         AS orders_total_delivered_revenue,
  (SELECT coalesce(sum(o.subtotal * r.commission_rate_percent / 100), 0)
     FROM orders o JOIN restaurants r ON r.id = o.restaurant_id
     WHERE o.status = 'delivered')                                     AS orders_total_commission;

COMMIT;
