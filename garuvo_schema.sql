-- Garuda schema, built from backend/migrations. Run once on an EMPTY database.
BEGIN;

-- ===== 0001_baseline =====
-- =============================================================================
-- Garuda food-delivery platform — PostgreSQL schema
-- =============================================================================
-- Serves all four apps:
--   * mobile/          customer app        (MOBILE_CUSTOMER_APP_SCREEN_FLOW.md)
--   * restaurant_app/  restaurant partner  (RESTAURANT_APP_SCREEN_FLOW.md)
--   * delivery_app/    rider               (DELIVERY_APP_SCREEN_FLOW.md)
--   * admin_app/       admin console       (ADMIN_APP_SCREEN_FLOW.md)
--
-- Target: PostgreSQL 15+ (the old Django backend ran on Supabase Postgres).
-- Business timezone for "today" figures: Asia/Kolkata.
-- Money: numeric(10,2) in INR. Ratings: 1..5.
--
-- Comments tagged [Cxx] / [Rxx] / [Dxx] / [Axx] point at the issue number in the
-- customer / restaurant / delivery / admin document that the rule addresses.
--
-- Run once on an empty database:  psql "$DATABASE_URL" -f DATABASE_SCHEMA_UPDATED.sql
-- =============================================================================


CREATE EXTENSION IF NOT EXISTS citext;      -- case-insensitive email
CREATE EXTENSION IF NOT EXISTS pg_trgm;     -- substring search (admin Users, restaurant names)

-- -----------------------------------------------------------------------------
-- Enums (values are the exact strings the apps already send and parse)
-- -----------------------------------------------------------------------------
CREATE TYPE user_role          AS ENUM ('customer', 'restaurant_owner', 'delivery_partner', 'admin');
CREATE TYPE address_label      AS ENUM ('home', 'work', 'other');
CREATE TYPE approval_status    AS ENUM ('pending', 'approved', 'rejected');
CREATE TYPE food_type          AS ENUM ('veg', 'non_veg', 'egg', 'vegan');
CREATE TYPE order_status       AS ENUM ('placed', 'accepted', 'preparing', 'ready_for_pickup',
                                        'out_for_delivery', 'delivered', 'cancelled');
CREATE TYPE payment_method     AS ENUM ('cod', 'online');
CREATE TYPE payment_status     AS ENUM ('pending', 'paid', 'failed', 'refunded');
CREATE TYPE vehicle_type       AS ENUM ('bicycle', 'motorcycle', 'scooter', 'car');
CREATE TYPE partner_status     AS ENUM ('offline', 'online', 'on_delivery');
CREATE TYPE shift_booking_status AS ENUM ('booked', 'cancelled');

-- Keeps updated_at current on every UPDATE.
CREATE FUNCTION set_updated_at() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END $$;


-- =============================================================================
-- 1. Identity and authentication
-- =============================================================================

-- One account = one role. Every app reads `role` from GET /auth/me/.
--   customer          : phone + OTP only, no password (mobile/)
--   restaurant_owner,
--   delivery_partner,
--   admin             : email + password (restaurant_app/, delivery_app/, admin_app/)
-- Admins are created directly in the database; there is no admin sign-up.
CREATE TABLE users (
  id                 uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  role               user_role   NOT NULL,
  full_name          text        NOT NULL DEFAULT '',
  email              citext      UNIQUE,
  phone_number       text        NOT NULL UNIQUE
                       CHECK (phone_number ~ '^\+?[1-9][0-9]{7,14}$'),
  password_hash      text,
  profile_image_url  text,
  is_phone_verified  boolean     NOT NULL DEFAULT false,
  is_email_verified  boolean     NOT NULL DEFAULT false,
  is_active          boolean     NOT NULL DEFAULT true,   -- admin Activate / Deactivate
  last_login_at      timestamptz,
  created_at         timestamptz NOT NULL DEFAULT now(),
  updated_at         timestamptz NOT NULL DEFAULT now(),
  -- Password-based roles must have an email and a password.
  CONSTRAINT users_password_roles_have_credentials CHECK (
    role = 'customer' OR (email IS NOT NULL AND password_hash IS NOT NULL)
  )
);
CREATE INDEX users_role_idx       ON users (role);
CREATE INDEX users_created_at_idx ON users (created_at DESC);
-- Admin Users search (name / email / phone, substring match).
CREATE INDEX users_search_trgm_idx ON users
  USING gin ((full_name || ' ' || coalesce(email::text, '') || ' ' || phone_number) gin_trgm_ops);
CREATE TRIGGER users_updated_at BEFORE UPDATE ON users
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- [A-N1] Never deactivate or demote the last active admin.
CREATE FUNCTION protect_last_admin() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF OLD.role = 'admin' AND OLD.is_active
     AND (NEW.is_active = false OR NEW.role <> 'admin')
     AND NOT EXISTS (SELECT 1 FROM users
                     WHERE role = 'admin' AND is_active AND id <> OLD.id) THEN
    RAISE EXCEPTION 'Cannot deactivate the last active admin';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER users_protect_last_admin BEFORE UPDATE OF is_active, role ON users
  FOR EACH ROW EXECUTE FUNCTION protect_last_admin();

-- Customer OTP login: POST /auth/otp/request/ creates a row,
-- POST /auth/otp/verify/ consumes it. Store a hash, never the code.
CREATE TABLE otp_requests (
  id            bigint      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  phone_number  text        NOT NULL,
  code_hash     text        NOT NULL,
  attempts      smallint    NOT NULL DEFAULT 0 CHECK (attempts BETWEEN 0 AND 10),
  expires_at    timestamptz NOT NULL,
  consumed_at   timestamptz,
  created_at    timestamptz NOT NULL DEFAULT now()
);
-- Latest request per phone; also used to rate-limit Resend OTP [C-N20 area].
CREATE INDEX otp_requests_phone_idx ON otp_requests (phone_number, created_at DESC);

-- Refresh tokens, so POST /auth/logout/ can revoke them (all four apps).
CREATE TABLE refresh_tokens (
  id          bigint      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id     uuid        NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  token_hash  text        NOT NULL UNIQUE,
  expires_at  timestamptz NOT NULL,
  revoked_at  timestamptz,
  created_at  timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX refresh_tokens_user_idx ON refresh_tokens (user_id) WHERE revoked_at IS NULL;


-- =============================================================================
-- 2. Customer addresses
-- =============================================================================

CREATE TABLE addresses (
  id             uuid          PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id        uuid          NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  label          address_label NOT NULL DEFAULT 'home',
  address_line1  text          NOT NULL CHECK (btrim(address_line1) <> ''),
  address_line2  text,
  city           text          NOT NULL CHECK (btrim(city) <> ''),
  state          text          NOT NULL CHECK (btrim(state) <> ''),
  pincode        text          NOT NULL CHECK (pincode ~ '^[0-9]{4,10}$'),
  -- Nullable instead of the app's current 0,0 placeholder [C-N19].
  latitude       numeric(9,6)  CHECK (latitude  BETWEEN -90  AND 90),
  longitude      numeric(9,6)  CHECK (longitude BETWEEN -180 AND 180),
  is_default     boolean       NOT NULL DEFAULT false,
  created_at     timestamptz   NOT NULL DEFAULT now(),
  updated_at     timestamptz   NOT NULL DEFAULT now()
);
CREATE INDEX addresses_user_idx ON addresses (user_id);
-- At most one default address per customer.
CREATE UNIQUE INDEX addresses_one_default_per_user ON addresses (user_id) WHERE is_default;
CREATE TRIGGER addresses_updated_at BEFORE UPDATE ON addresses
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();


-- =============================================================================
-- 3. Restaurants
-- =============================================================================

-- Home / Restaurant List category chips (GET /restaurants/categories/).
CREATE TABLE restaurant_categories (
  id          uuid    PRIMARY KEY DEFAULT gen_random_uuid(),
  slug        text    NOT NULL UNIQUE,
  name        text    NOT NULL,
  icon_url    text,
  sort_order  integer NOT NULL DEFAULT 0
);

CREATE TABLE restaurants (
  id                     uuid            PRIMARY KEY DEFAULT gen_random_uuid(),
  -- The partner app supports one restaurant per owner (it uses the first one).
  owner_id               uuid            NOT NULL UNIQUE REFERENCES users (id) ON DELETE RESTRICT,
  name                   text            NOT NULL CHECK (btrim(name) <> ''),
  description            text,
  address_line           text            NOT NULL,
  city                   text            NOT NULL,
  latitude               numeric(9,6)    NOT NULL CHECK (latitude  BETWEEN -90  AND 90),
  longitude              numeric(9,6)    NOT NULL CHECK (longitude BETWEEN -180 AND 180),
  cover_image_url        text,
  cuisine_tags           text[]          NOT NULL DEFAULT '{}',
  avg_prep_time_minutes  smallint        NOT NULL DEFAULT 30 CHECK (avg_prep_time_minutes BETWEEN 1 AND 180),
  delivery_radius_km     numeric(5,2)    NOT NULL DEFAULT 10 CHECK (delivery_radius_km > 0),

  -- Indian compliance IDs, validated the same way as the Setup form.
  pan_number             text            NOT NULL CHECK (pan_number ~ '^[A-Z]{5}[0-9]{4}[A-Z]$'),
  fssai_number           text            NOT NULL CHECK (fssai_number ~ '^[0-9]{14}$'),
  shop_license_number    text            NOT NULL CHECK (btrim(shop_license_number) <> ''),
  gst_number             text            CHECK (gst_number ~ '^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][0-9]Z[A-Z0-9]$'),

  -- Admin review (Restaurants screen: Approve / Reject with reason).
  approval_status        approval_status NOT NULL DEFAULT 'pending',
  rejection_reason       text,
  reviewed_by            uuid            REFERENCES users (id) ON DELETE SET NULL,
  reviewed_at            timestamptz,

  is_active              boolean         NOT NULL DEFAULT true,   -- admin suspend [A-N7]
  is_accepting_orders    boolean         NOT NULL DEFAULT false,  -- owner's pause switch

  -- Maintained by the application from order_reviews (used for sorting).
  average_rating         numeric(3,2)    NOT NULL DEFAULT 0 CHECK (average_rating BETWEEN 0 AND 5),
  total_reviews          integer         NOT NULL DEFAULT 0 CHECK (total_reviews >= 0),

  created_at             timestamptz     NOT NULL DEFAULT now(),
  updated_at             timestamptz     NOT NULL DEFAULT now(),

  -- [A-N4] A rejection must carry a reason.
  CONSTRAINT restaurants_rejection_has_reason CHECK (
    approval_status <> 'rejected' OR btrim(coalesce(rejection_reason, '')) <> ''
  ),
  -- [R-N13] Only an approved, active restaurant can take orders.
  CONSTRAINT restaurants_accepting_requires_approval CHECK (
    NOT is_accepting_orders OR (approval_status = 'approved' AND is_active)
  )
);
CREATE INDEX restaurants_approval_idx ON restaurants (approval_status, created_at DESC);
CREATE INDEX restaurants_city_idx     ON restaurants (city);
CREATE INDEX restaurants_rating_idx   ON restaurants (average_rating DESC);
CREATE INDEX restaurants_cuisine_idx  ON restaurants USING gin (cuisine_tags);
CREATE INDEX restaurants_name_trgm_idx ON restaurants USING gin (name gin_trgm_ops);
CREATE TRIGGER restaurants_updated_at BEFORE UPDATE ON restaurants
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TABLE restaurant_category_links (
  restaurant_id  uuid NOT NULL REFERENCES restaurants (id) ON DELETE CASCADE,
  category_id    uuid NOT NULL REFERENCES restaurant_categories (id) ON DELETE CASCADE,
  PRIMARY KEY (restaurant_id, category_id)
);
CREATE INDEX restaurant_category_links_category_idx ON restaurant_category_links (category_id);

-- Customer app reads an `images` list on restaurants.
CREATE TABLE restaurant_images (
  id             uuid     PRIMARY KEY DEFAULT gen_random_uuid(),
  restaurant_id  uuid     NOT NULL REFERENCES restaurants (id) ON DELETE CASCADE,
  image_url      text     NOT NULL,
  sort_order     integer  NOT NULL DEFAULT 0
);
CREATE INDEX restaurant_images_restaurant_idx ON restaurant_images (restaurant_id, sort_order);

-- Business Hours screen: one row per weekday, 0 = Monday … 6 = Sunday.
-- Missing days are treated by the app as "Closed 09:00–22:00".
CREATE TABLE business_hours (
  restaurant_id  uuid     NOT NULL REFERENCES restaurants (id) ON DELETE CASCADE,
  day_of_week    smallint NOT NULL CHECK (day_of_week BETWEEN 0 AND 6),
  opening_time   time     NOT NULL DEFAULT '09:00',
  closing_time   time     NOT NULL DEFAULT '22:00',
  is_closed      boolean  NOT NULL DEFAULT false,
  PRIMARY KEY (restaurant_id, day_of_week),
  -- [R-N18] Closing must be after opening. Hours past midnight are not supported.
  CONSTRAINT business_hours_order CHECK (is_closed OR closing_time > opening_time)
);

-- Customer favourites (heart on cards / detail, Favorites screen).
CREATE TABLE favorites (
  user_id        uuid        NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  restaurant_id  uuid        NOT NULL REFERENCES restaurants (id) ON DELETE CASCADE,
  created_at     timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, restaurant_id)
);
CREATE INDEX favorites_restaurant_idx ON favorites (restaurant_id);

-- "Open now" (customer list filter, closed banner): approved, active, accepting
-- orders, and inside today's business hours in Asia/Kolkata.
CREATE FUNCTION restaurant_is_open_now(r restaurants) RETURNS boolean
LANGUAGE sql STABLE AS $$
  SELECT r.approval_status = 'approved' AND r.is_active AND r.is_accepting_orders
     AND EXISTS (
       SELECT 1 FROM business_hours bh
       WHERE bh.restaurant_id = r.id
         AND bh.day_of_week = (extract(isodow FROM now() AT TIME ZONE 'Asia/Kolkata')::int - 1)
         AND NOT bh.is_closed
         AND (now() AT TIME ZONE 'Asia/Kolkata')::time >= bh.opening_time
         AND (now() AT TIME ZONE 'Asia/Kolkata')::time <  bh.closing_time
     )
$$;


-- =============================================================================
-- 4. Menu
-- =============================================================================

-- Restaurant Detail menu tabs. Foods with no category are "uncategorized".
CREATE TABLE menu_categories (
  id             uuid     PRIMARY KEY DEFAULT gen_random_uuid(),
  restaurant_id  uuid     NOT NULL REFERENCES restaurants (id) ON DELETE CASCADE,
  name           text     NOT NULL,
  sort_order     integer  NOT NULL DEFAULT 0,
  UNIQUE (restaurant_id, name)
);

CREATE TABLE foods (
  id                        uuid          PRIMARY KEY DEFAULT gen_random_uuid(),
  restaurant_id             uuid          NOT NULL REFERENCES restaurants (id) ON DELETE CASCADE,
  category_id               uuid          REFERENCES menu_categories (id) ON DELETE SET NULL,
  name                      text          NOT NULL CHECK (btrim(name) <> ''),
  description               text,
  image_url                 text,
  food_type                 food_type     NOT NULL DEFAULT 'veg',
  -- [R-N18] Price must be positive.
  base_price                numeric(10,2) NOT NULL CHECK (base_price > 0),
  discount_amount           numeric(10,2) NOT NULL DEFAULT 0 CHECK (discount_amount >= 0),
  gst_rate                  numeric(5,2)  NOT NULL DEFAULT 5 CHECK (gst_rate BETWEEN 0 AND 28),
  is_available              boolean       NOT NULL DEFAULT true,  -- owner's switch
  is_in_stock               boolean       NOT NULL DEFAULT true,
  is_bestseller             boolean       NOT NULL DEFAULT false,
  calories                  integer       CHECK (calories >= 0),
  preparation_time_minutes  smallint      CHECK (preparation_time_minutes BETWEEN 1 AND 180),
  sort_order                integer       NOT NULL DEFAULT 0,
  -- Maintained by the application from food_reviews.
  average_rating            numeric(3,2)  NOT NULL DEFAULT 0 CHECK (average_rating BETWEEN 0 AND 5),
  total_reviews             integer       NOT NULL DEFAULT 0 CHECK (total_reviews >= 0),
  created_at                timestamptz   NOT NULL DEFAULT now(),
  updated_at                timestamptz   NOT NULL DEFAULT now(),
  CONSTRAINT foods_discount_below_price CHECK (discount_amount < base_price)
);
CREATE INDEX foods_restaurant_idx ON foods (restaurant_id, category_id, sort_order);
CREATE TRIGGER foods_updated_at BEFORE UPDATE ON foods
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TABLE food_variants (
  id            uuid          PRIMARY KEY DEFAULT gen_random_uuid(),
  food_id       uuid          NOT NULL REFERENCES foods (id) ON DELETE CASCADE,
  name          text          NOT NULL,
  price         numeric(10,2) NOT NULL CHECK (price > 0),
  is_default    boolean       NOT NULL DEFAULT false,
  is_available  boolean       NOT NULL DEFAULT true,
  is_in_stock   boolean       NOT NULL DEFAULT true,
  sort_order    integer       NOT NULL DEFAULT 0,
  UNIQUE (food_id, name)
);
CREATE UNIQUE INDEX food_variants_one_default ON food_variants (food_id) WHERE is_default;

CREATE TABLE food_addons (
  id            uuid          PRIMARY KEY DEFAULT gen_random_uuid(),
  food_id       uuid          NOT NULL REFERENCES foods (id) ON DELETE CASCADE,
  name          text          NOT NULL,
  price         numeric(10,2) NOT NULL CHECK (price >= 0),
  max_quantity  smallint      NOT NULL DEFAULT 1 CHECK (max_quantity BETWEEN 1 AND 20),
  is_available  boolean       NOT NULL DEFAULT true,
  sort_order    integer       NOT NULL DEFAULT 0,
  UNIQUE (food_id, name)
);

-- Pricing block the customer app reads (food.pricing{…}).
CREATE VIEW food_pricing AS
SELECT f.id                                                       AS food_id,
       f.base_price                                               AS unit_price,
       f.discount_amount,
       f.base_price - f.discount_amount                           AS price_after_discount,
       f.gst_rate,
       round((f.base_price - f.discount_amount) * f.gst_rate / 100, 2) AS gst_amount,
       round((f.base_price - f.discount_amount) * (1 + f.gst_rate / 100), 2) AS final_price
FROM foods f;


-- =============================================================================
-- 5. Delivery partners (rider profile)
-- =============================================================================

-- Created on the rider's Setup screen. No row = the app shows Setup.
CREATE TABLE delivery_partners (
  user_id           uuid           PRIMARY KEY REFERENCES users (id) ON DELETE CASCADE,
  vehicle_type      vehicle_type   NOT NULL DEFAULT 'motorcycle',
  vehicle_number    text           NOT NULL CHECK (btrim(vehicle_number) <> ''),
  license_number    text           NOT NULL CHECK (btrim(license_number) <> ''),
  status            partner_status NOT NULL DEFAULT 'offline',
  is_verified       boolean        NOT NULL DEFAULT false,
  verified_by       uuid           REFERENCES users (id) ON DELETE SET NULL,
  verified_at       timestamptz,
  -- Maintained by the application from order_reviews.delivery_rating
  -- and delivered orders.
  rating_avg        numeric(3,2)   NOT NULL DEFAULT 0 CHECK (rating_avg BETWEEN 0 AND 5),
  total_deliveries  integer        NOT NULL DEFAULT 0 CHECK (total_deliveries >= 0),
  created_at        timestamptz    NOT NULL DEFAULT now(),
  updated_at        timestamptz    NOT NULL DEFAULT now(),
  -- [D-N4] Only verified riders can go online or deliver.
  CONSTRAINT delivery_partners_verified_to_work CHECK (status = 'offline' OR is_verified)
);
CREATE INDEX delivery_partners_verified_idx ON delivery_partners (is_verified, created_at DESC);
CREATE INDEX delivery_partners_status_idx   ON delivery_partners (status);
CREATE TRIGGER delivery_partners_updated_at BEFORE UPDATE ON delivery_partners
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();


-- =============================================================================
-- 6. Orders
-- =============================================================================

CREATE SEQUENCE order_number_seq START 1001;

CREATE TABLE orders (
  id                      uuid           PRIMARY KEY DEFAULT gen_random_uuid(),
  order_number            text           NOT NULL UNIQUE
                            DEFAULT 'GRD-' || nextval('order_number_seq'),
  customer_id             uuid           NOT NULL REFERENCES users (id) ON DELETE RESTRICT,
  restaurant_id           uuid           NOT NULL REFERENCES restaurants (id) ON DELETE RESTRICT,
  delivery_partner_id     uuid           REFERENCES delivery_partners (user_id) ON DELETE RESTRICT,

  -- Address is copied at order time, so deleting or editing an address
  -- never changes a past order. delivery_address_id is kept for reference.
  delivery_address_id     uuid           REFERENCES addresses (id) ON DELETE SET NULL,
  delivery_address_text   text           NOT NULL,
  delivery_latitude       numeric(9,6),
  delivery_longitude      numeric(9,6),

  status                  order_status   NOT NULL DEFAULT 'placed',
  payment_method          payment_method NOT NULL,
  payment_status          payment_status NOT NULL DEFAULT 'pending',

  subtotal                numeric(10,2)  NOT NULL CHECK (subtotal >= 0),
  delivery_fee            numeric(10,2)  NOT NULL DEFAULT 0 CHECK (delivery_fee >= 0),
  tax_amount              numeric(10,2)  NOT NULL DEFAULT 0 CHECK (tax_amount >= 0),
  discount_amount         numeric(10,2)  NOT NULL DEFAULT 0 CHECK (discount_amount >= 0),
  total_amount            numeric(10,2)  NOT NULL CHECK (total_amount >= 0),

  notes                   text,                       -- "note for the restaurant"
  accept_deadline         timestamptz,                -- partner app countdown
  estimated_prep_minutes  smallint       CHECK (estimated_prep_minutes BETWEEN 1 AND 180),
  estimated_delivery_at   timestamptz,

  cancelled_by            uuid           REFERENCES users (id) ON DELETE SET NULL,
  cancellation_reason     text,

  created_at              timestamptz    NOT NULL DEFAULT now(),
  accepted_at             timestamptz,
  ready_at                timestamptz,
  picked_up_at            timestamptz,
  delivered_at            timestamptz,
  cancelled_at            timestamptz,
  updated_at              timestamptz    NOT NULL DEFAULT now(),

  CONSTRAINT orders_total_matches CHECK (
    total_amount = subtotal + delivery_fee + tax_amount - discount_amount
  ),
  -- Accepting an order requires a prep time (prep-time sheet).
  CONSTRAINT orders_accepted_has_prep_time CHECK (
    status IN ('placed', 'cancelled') OR estimated_prep_minutes IS NOT NULL
  ),
  -- Out for delivery or delivered means a rider is assigned.
  CONSTRAINT orders_rider_when_dispatched CHECK (
    status NOT IN ('out_for_delivery', 'delivered') OR delivery_partner_id IS NOT NULL
  )
);
-- Customer "My Orders", restaurant order list, rider "My deliveries", admin filter.
CREATE INDEX orders_customer_idx   ON orders (customer_id, created_at DESC);
CREATE INDEX orders_restaurant_idx ON orders (restaurant_id, status, created_at DESC);
CREATE INDEX orders_partner_idx    ON orders (delivery_partner_id, status, created_at DESC);
CREATE INDEX orders_status_idx     ON orders (status, created_at DESC);
-- Rider job board: ready for pickup and not yet claimed.
CREATE INDEX orders_job_board_idx  ON orders (created_at)
  WHERE status = 'ready_for_pickup' AND delivery_partner_id IS NULL;
CREATE TRIGGER orders_updated_at BEFORE UPDATE ON orders
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- Item lines. Names and prices are copied, so editing or deleting a dish
-- never changes a past order.
CREATE TABLE order_items (
  id            uuid          PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id      uuid          NOT NULL REFERENCES orders (id) ON DELETE CASCADE,
  food_id       uuid          REFERENCES foods (id) ON DELETE SET NULL,
  variant_id    uuid          REFERENCES food_variants (id) ON DELETE SET NULL,
  food_name     text          NOT NULL,
  variant_name  text,
  quantity      smallint      NOT NULL CHECK (quantity BETWEEN 1 AND 20),  -- [C-N17]
  unit_price    numeric(10,2) NOT NULL CHECK (unit_price >= 0),  -- incl. add-ons, per unit
  line_total    numeric(10,2) NOT NULL CHECK (line_total >= 0),
  notes         text,                                            -- special instructions
  CONSTRAINT order_items_line_total CHECK (line_total = unit_price * quantity)
);
CREATE INDEX order_items_order_idx ON order_items (order_id);
CREATE INDEX order_items_food_idx  ON order_items (food_id);

CREATE TABLE order_item_addons (
  order_item_id  uuid          NOT NULL REFERENCES order_items (id) ON DELETE CASCADE,
  addon_id       uuid          REFERENCES food_addons (id) ON DELETE SET NULL,
  addon_name     text          NOT NULL,
  unit_price     numeric(10,2) NOT NULL CHECK (unit_price >= 0),
  quantity       smallint      NOT NULL CHECK (quantity >= 1),
  PRIMARY KEY (order_item_id, addon_name)
);

-- Every status change, with who made it. Feeds the customer's status timeline
-- and gives admins an audit trail. Written by the trigger below.
CREATE TABLE order_status_history (
  id          bigint       GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  order_id    uuid         NOT NULL REFERENCES orders (id) ON DELETE CASCADE,
  from_status order_status,
  to_status   order_status NOT NULL,
  changed_by  uuid         REFERENCES users (id) ON DELETE SET NULL,
  note        text,
  changed_at  timestamptz  NOT NULL DEFAULT now()
);
CREATE INDEX order_status_history_order_idx ON order_status_history (order_id, changed_at);

-- Allowed status transitions (all four documents):
--   placed           -> accepted (restaurant) | cancelled (customer, restaurant, admin)
--   accepted         -> preparing (restaurant) | cancelled (customer, restaurant, admin)
--   preparing        -> ready_for_pickup (restaurant) | cancelled (admin)
--   ready_for_pickup -> out_for_delivery (rider Accept) | cancelled (admin)
--   out_for_delivery -> delivered (rider) | cancelled (admin)
--   delivered, cancelled: final
-- WHO may make each change is checked in the API; the database guarantees the
-- order of steps, stamps the timestamps and records history.
-- The API sets `app.user_id` (SET LOCAL app.user_id = '<uuid>') per transaction.
CREATE FUNCTION orders_status_change() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
  actor uuid := nullif(current_setting('app.user_id', true), '')::uuid;
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.status <> 'placed' THEN
      RAISE EXCEPTION 'New orders must start as placed';
    END IF;
    INSERT INTO order_status_history (order_id, from_status, to_status, changed_by)
    VALUES (NEW.id, NULL, NEW.status, actor);
    RETURN NEW;
  END IF;

  IF NEW.status = OLD.status THEN
    RETURN NEW;
  END IF;

  IF NOT (
       (OLD.status = 'placed'           AND NEW.status IN ('accepted', 'cancelled'))
    OR (OLD.status = 'accepted'         AND NEW.status IN ('preparing', 'cancelled'))
    OR (OLD.status = 'preparing'        AND NEW.status IN ('ready_for_pickup', 'cancelled'))
    OR (OLD.status = 'ready_for_pickup' AND NEW.status IN ('out_for_delivery', 'cancelled'))
    OR (OLD.status = 'out_for_delivery' AND NEW.status IN ('delivered', 'cancelled'))
  ) THEN
    RAISE EXCEPTION 'Invalid order status change: % -> %', OLD.status, NEW.status;
  END IF;

  CASE NEW.status
    WHEN 'accepted'         THEN NEW.accepted_at  := now();
    WHEN 'ready_for_pickup' THEN NEW.ready_at     := now();
    WHEN 'out_for_delivery' THEN NEW.picked_up_at := now();
    WHEN 'delivered'        THEN NEW.delivered_at := now();
    WHEN 'cancelled'        THEN NEW.cancelled_at := now();
                                 NEW.cancelled_by := coalesce(NEW.cancelled_by, actor);
    ELSE NULL;
  END CASE;

  INSERT INTO order_status_history (order_id, from_status, to_status, changed_by, note)
  VALUES (NEW.id, OLD.status, NEW.status, actor,
          CASE WHEN NEW.status = 'cancelled' THEN NEW.cancellation_reason END);
  RETURN NEW;
END $$;
CREATE TRIGGER orders_status_insert AFTER INSERT ON orders
  FOR EACH ROW EXECUTE FUNCTION orders_status_change();
CREATE TRIGGER orders_status_update BEFORE UPDATE OF status ON orders
  FOR EACH ROW EXECUTE FUNCTION orders_status_change();

-- Once a rider is assigned, the order cannot move to another rider. This also
-- makes the rider claim race safe: the second rider's UPDATE fails.
CREATE FUNCTION orders_rider_locked() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF OLD.delivery_partner_id IS NOT NULL
     AND NEW.delivery_partner_id IS DISTINCT FROM OLD.delivery_partner_id THEN
    RAISE EXCEPTION 'Order % already has a rider', OLD.order_number;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER orders_rider_locked BEFORE UPDATE OF delivery_partner_id ON orders
  FOR EACH ROW EXECUTE FUNCTION orders_rider_locked();

-- Online payments [C-N8]. One order can have several attempts.
CREATE TABLE payments (
  id                   uuid           PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id             uuid           NOT NULL REFERENCES orders (id) ON DELETE RESTRICT,
  provider             text           NOT NULL DEFAULT 'razorpay',
  provider_order_id    text,
  provider_payment_id  text           UNIQUE,
  amount               numeric(10,2)  NOT NULL CHECK (amount > 0),
  status               payment_status NOT NULL DEFAULT 'pending',
  failure_reason       text,
  created_at           timestamptz    NOT NULL DEFAULT now(),
  updated_at           timestamptz    NOT NULL DEFAULT now()
);
CREATE INDEX payments_order_idx ON payments (order_id);
CREATE TRIGGER payments_updated_at BEFORE UPDATE ON payments
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();


-- =============================================================================
-- 7. Reviews
-- =============================================================================

-- "Rate your order" on a delivered order: restaurant stars (required), rider
-- stars (optional). One review per order; resubmitting updates it.
CREATE TABLE order_reviews (
  order_id         uuid        PRIMARY KEY REFERENCES orders (id) ON DELETE CASCADE,
  customer_id      uuid        NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  rating           smallint    NOT NULL CHECK (rating BETWEEN 1 AND 5),
  delivery_rating  smallint    CHECK (delivery_rating BETWEEN 1 AND 5),
  comment          text,
  created_at       timestamptz NOT NULL DEFAULT now(),
  updated_at       timestamptz NOT NULL DEFAULT now()
);
CREATE TRIGGER order_reviews_updated_at BEFORE UPDATE ON order_reviews
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- Only delivered orders can be reviewed, and only by their customer.
CREATE FUNCTION order_review_allowed() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM orders o
                 WHERE o.id = NEW.order_id
                   AND o.status = 'delivered'
                   AND o.customer_id = NEW.customer_id) THEN
    RAISE EXCEPTION 'Only the customer of a delivered order can review it';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER order_reviews_allowed BEFORE INSERT OR UPDATE ON order_reviews
  FOR EACH ROW EXECUTE FUNCTION order_review_allowed();

-- Per-dish reviews shown read-only on Food Details. Tied to a delivered order
-- containing that dish ("you can't rate something you haven't received").
CREATE TABLE food_reviews (
  id          uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  food_id     uuid        NOT NULL REFERENCES foods (id) ON DELETE CASCADE,
  user_id     uuid        NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  order_id    uuid        NOT NULL REFERENCES orders (id) ON DELETE CASCADE,
  rating      smallint    NOT NULL CHECK (rating BETWEEN 1 AND 5),
  comment     text        NOT NULL DEFAULT '',
  created_at  timestamptz NOT NULL DEFAULT now(),
  UNIQUE (order_id, food_id)
);
CREATE INDEX food_reviews_food_idx ON food_reviews (food_id, created_at DESC);

CREATE FUNCTION food_review_allowed() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM orders o
                 JOIN order_items oi ON oi.order_id = o.id
                 WHERE o.id = NEW.order_id
                   AND o.status = 'delivered'
                   AND o.customer_id = NEW.user_id
                   AND oi.food_id = NEW.food_id) THEN
    RAISE EXCEPTION 'Only the customer of a delivered order containing this dish can review it';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER food_reviews_allowed BEFORE INSERT OR UPDATE ON food_reviews
  FOR EACH ROW EXECUTE FUNCTION food_review_allowed();


-- =============================================================================
-- 8. Rider gigs (shifts)
-- =============================================================================

-- Gigs: bookable time slots. booked_count is maintained only by the
-- shift_bookings trigger (section 10). The API just INSERTs into
-- shift_bookings; the insert fails with "Shift is full" when capacity is reached.
-- Never update booked_count from the API.
CREATE TABLE shifts (
  id                 uuid          PRIMARY KEY DEFAULT gen_random_uuid(),
  city               text,
  shift_date         date          NOT NULL,
  start_time         time          NOT NULL,
  end_time           time          NOT NULL,
  rate_min_per_hour  numeric(8,2)  NOT NULL CHECK (rate_min_per_hour >= 0),
  rate_max_per_hour  numeric(8,2)  NOT NULL,
  is_peak            boolean       NOT NULL DEFAULT false,
  capacity           integer       NOT NULL CHECK (capacity > 0),
  booked_count       integer       NOT NULL DEFAULT 0,
  created_at         timestamptz   NOT NULL DEFAULT now(),
  CONSTRAINT shifts_time_order   CHECK (end_time > start_time),
  CONSTRAINT shifts_rate_order   CHECK (rate_max_per_hour >= rate_min_per_hour),
  CONSTRAINT shifts_capacity     CHECK (booked_count BETWEEN 0 AND capacity),
  UNIQUE (city, shift_date, start_time)
);
CREATE INDEX shifts_upcoming_idx ON shifts (shift_date, start_time);

CREATE TABLE shift_bookings (
  id            uuid                 PRIMARY KEY DEFAULT gen_random_uuid(),
  shift_id      uuid                 NOT NULL REFERENCES shifts (id) ON DELETE CASCADE,
  partner_id    uuid                 NOT NULL REFERENCES delivery_partners (user_id) ON DELETE CASCADE,
  status        shift_booking_status NOT NULL DEFAULT 'booked',
  booked_at     timestamptz          NOT NULL DEFAULT now(),
  cancelled_at  timestamptz
);
-- [D-N9] A rider can hold at most one active booking per slot.
CREATE UNIQUE INDEX shift_bookings_one_active ON shift_bookings (shift_id, partner_id)
  WHERE status = 'booked';
CREATE INDEX shift_bookings_partner_idx ON shift_bookings (partner_id, status);


-- =============================================================================
-- 9. Dashboard views
-- =============================================================================

-- Admin Dashboard (GET /dashboard/stats/): all 16 cards in one row.
CREATE VIEW admin_dashboard_stats AS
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
  (SELECT count(*) FROM delivery_partners)                              AS delivery_total;

-- Restaurant partner Dashboard (GET /restaurants/{id}/dashboard/):
-- filter with WHERE restaurant_id = $1.
CREATE VIEW restaurant_today_stats AS
SELECT
  r.id                                                                   AS restaurant_id,
  r.name                                                                 AS restaurant_name,
  count(o.id)                                                            AS today_orders_count,
  -- All orders still waiting for the restaurant, whatever day they were placed.
  (SELECT count(*) FROM orders p
    WHERE p.restaurant_id = r.id AND p.status = 'placed')               AS pending_orders_count,
  count(o.id) FILTER (WHERE o.status = 'delivered')                      AS completed_orders_count,
  coalesce(round(100.0 * count(o.id) FILTER (WHERE o.status = 'cancelled')
                 / nullif(count(o.id), 0), 1), 0)                        AS cancellation_rate_percent,
  coalesce(sum(o.total_amount) FILTER (WHERE o.status = 'delivered'), 0) AS today_sales,
  coalesce(round(avg(o.total_amount) FILTER (WHERE o.status = 'delivered'), 2), 0)
                                                                         AS average_order_value,
  r.average_rating                                                       AS rating
FROM restaurants r
LEFT JOIN orders o
  ON o.restaurant_id = r.id
 AND (o.created_at AT TIME ZONE 'Asia/Kolkata')::date = (now() AT TIME ZONE 'Asia/Kolkata')::date
GROUP BY r.id;


-- =============================================================================
-- 10. Production-readiness additions
-- =============================================================================

-- Checkout retry protection. Django should reuse the same UUID for retries of
-- one checkout request and return the existing order when it already exists.
ALTER TABLE orders ADD COLUMN idempotency_key uuid;
CREATE UNIQUE INDEX orders_customer_idempotency_idx
  ON orders (customer_id, idempotency_key)
  WHERE idempotency_key IS NOT NULL;

-- Validate delivery coordinates when present; coordinates may be NULL until
-- the address is geocoded, but never use the app's 0,0 placeholder.
ALTER TABLE orders ADD CONSTRAINT orders_delivery_latitude_valid
  CHECK (delivery_latitude IS NULL OR delivery_latitude BETWEEN -90 AND 90);
ALTER TABLE orders ADD CONSTRAINT orders_delivery_longitude_valid
  CHECK (delivery_longitude IS NULL OR delivery_longitude BETWEEN -180 AND 180);

-- Shift bookings: maintain booked_count in the database so it cannot drift.
-- The shift row is locked by UPDATE; concurrent bookings serialize and capacity
-- overflow rolls back the booking insert/update.
CREATE FUNCTION maintain_shift_booked_count() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
  target_shift uuid;
  delta integer;
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.status = 'booked' THEN
      UPDATE shifts
         SET booked_count = booked_count + 1
       WHERE id = NEW.shift_id AND booked_count < capacity;
      IF NOT FOUND THEN
        RAISE EXCEPTION 'Shift is full or no longer exists';
      END IF;
    END IF;
    RETURN NEW;
  ELSIF TG_OP = 'DELETE' THEN
    IF OLD.status = 'booked' THEN
      -- No row found = the shift itself is being deleted (cascade); nothing to do.
      -- shifts_capacity stops the count going below 0.
      UPDATE shifts SET booked_count = booked_count - 1 WHERE id = OLD.shift_id;
    END IF;
    RETURN OLD;
  ELSE
    IF OLD.shift_id <> NEW.shift_id THEN
      RAISE EXCEPTION 'A booking cannot be moved to another shift; cancel and rebook';
    END IF;
    IF OLD.status = 'cancelled' AND NEW.status = 'booked' THEN
      UPDATE shifts SET booked_count = booked_count + 1
       WHERE id = NEW.shift_id AND booked_count < capacity;
      IF NOT FOUND THEN RAISE EXCEPTION 'Shift is full'; END IF;
    ELSIF OLD.status = 'booked' AND NEW.status = 'cancelled' THEN
      UPDATE shifts SET booked_count = booked_count - 1
       WHERE id = OLD.shift_id AND booked_count > 0;
      IF NOT FOUND THEN RAISE EXCEPTION 'Shift booked_count inconsistency'; END IF;
    END IF;
    RETURN NEW;
  END IF;
END $$;
CREATE TRIGGER shift_bookings_count_insert_delete
  AFTER INSERT OR DELETE ON shift_bookings
  FOR EACH ROW EXECUTE FUNCTION maintain_shift_booked_count();
CREATE TRIGGER shift_bookings_count_update
  AFTER UPDATE OF status, shift_id ON shift_bookings
  FOR EACH ROW EXECUTE FUNCTION maintain_shift_booked_count();

-- Enforce cancelled_at/status consistency.
ALTER TABLE shift_bookings ADD CONSTRAINT shift_bookings_cancelled_at_consistent
  CHECK ((status = 'cancelled' AND cancelled_at IS NOT NULL)
      OR (status = 'booked' AND cancelled_at IS NULL));

-- Rider's latest location for job assignment and future customer tracking.
-- Keep only the latest point per partner; history can be added separately.
CREATE TABLE delivery_partner_locations (
  partner_id  uuid PRIMARY KEY REFERENCES delivery_partners (user_id) ON DELETE CASCADE,
  latitude    numeric(9,6) NOT NULL CHECK (latitude BETWEEN -90 AND 90),
  longitude   numeric(9,6) NOT NULL CHECK (longitude BETWEEN -180 AND 180),
  heading     numeric(5,2) CHECK (heading >= 0 AND heading < 360),
  recorded_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX delivery_partner_locations_recorded_idx
  ON delivery_partner_locations (recorded_at DESC);

-- Payment attempts have provider metadata and idempotency protection.
ALTER TABLE payments ADD COLUMN idempotency_key text;
ALTER TABLE payments ADD COLUMN provider_metadata jsonb NOT NULL DEFAULT '{}'::jsonb;
ALTER TABLE payments ADD COLUMN paid_at timestamptz;
ALTER TABLE payments ADD COLUMN refunded_amount numeric(10,2) NOT NULL DEFAULT 0
  CHECK (refunded_amount >= 0 AND refunded_amount <= amount);
ALTER TABLE payments ADD COLUMN currency char(3) NOT NULL DEFAULT 'INR';
CREATE UNIQUE INDEX payments_idempotency_idx
  ON payments (provider, idempotency_key)
  WHERE idempotency_key IS NOT NULL;
CREATE UNIQUE INDEX payments_provider_order_idx
  ON payments (provider, provider_order_id)
  WHERE provider_order_id IS NOT NULL;

-- Refund ledger supports partial and multiple refunds; gateway calls are made
-- by Django and confirmed by webhook, never trusted from the client.
CREATE TABLE payment_refunds (
  id                    uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  payment_id            uuid NOT NULL REFERENCES payments (id) ON DELETE RESTRICT,
  provider_refund_id     text UNIQUE,
  amount                numeric(10,2) NOT NULL CHECK (amount > 0),
  status                text NOT NULL CHECK (status IN ('pending','processed','failed')),
  reason                text,
  provider_metadata      jsonb NOT NULL DEFAULT '{}'::jsonb,
  idempotency_key       text UNIQUE,
  created_at             timestamptz NOT NULL DEFAULT now(),
  updated_at             timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX payment_refunds_payment_idx ON payment_refunds (payment_id, created_at DESC);
CREATE TRIGGER payment_refunds_updated_at BEFORE UPDATE ON payment_refunds
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- Store gateway webhook event IDs to prevent duplicate processing.
CREATE TABLE payment_webhook_events (
  id                 bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  provider            text NOT NULL,
  provider_event_id   text NOT NULL,
  event_type          text NOT NULL,
  payload             jsonb NOT NULL DEFAULT '{}'::jsonb,
  received_at         timestamptz NOT NULL DEFAULT now(),
  processed_at        timestamptz,
  processing_error    text,
  UNIQUE (provider, provider_event_id)
);

-- Admin audit trail for sensitive operations (approvals, suspensions,
-- verification, role changes). Django writes actor and before/after JSON.
CREATE TABLE admin_audit_logs (
  id             bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  admin_id       uuid REFERENCES users (id) ON DELETE SET NULL,
  action         text NOT NULL,
  entity_type    text NOT NULL,
  entity_id      uuid,
  old_values     jsonb,
  new_values     jsonb,
  reason         text,
  ip_address     inet,
  created_at     timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX admin_audit_logs_created_idx ON admin_audit_logs (created_at DESC);
CREATE INDEX admin_audit_logs_entity_idx ON admin_audit_logs (entity_type, entity_id, created_at DESC);
CREATE INDEX admin_audit_logs_admin_idx ON admin_audit_logs (admin_id, created_at DESC);

-- Persistent in-app notifications and push-device registration.
CREATE TABLE notifications (
  id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id        uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  title          text NOT NULL,
  body           text NOT NULL,
  notification_type text NOT NULL,
  data           jsonb NOT NULL DEFAULT '{}'::jsonb,
  read_at        timestamptz,
  created_at     timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX notifications_user_unread_idx ON notifications (user_id, created_at DESC)
  WHERE read_at IS NULL;
CREATE TABLE user_device_tokens (
  id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id        uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  token          text NOT NULL UNIQUE,
  platform       text NOT NULL CHECK (platform IN ('android','ios','web')),
  is_active      boolean NOT NULL DEFAULT true,
  last_seen_at  timestamptz NOT NULL DEFAULT now(),
  created_at    timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX user_device_tokens_user_idx ON user_device_tokens (user_id) WHERE is_active;

-- Make last-admin protection safe against concurrent admin changes.
CREATE OR REPLACE FUNCTION protect_last_admin() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF OLD.role = 'admin' AND OLD.is_active
     AND (NEW.is_active = false OR NEW.role <> 'admin') THEN
    -- Serialize changes to admin membership within this database.
    PERFORM pg_advisory_xact_lock(741852963);
    IF NOT EXISTS (SELECT 1 FROM users
                   WHERE role = 'admin' AND is_active AND id <> OLD.id) THEN
      RAISE EXCEPTION 'Cannot deactivate or demote the last active admin';
    END IF;
  END IF;
  RETURN NEW;
END $$;

-- Permit overnight business hours (e.g. 18:00 to 02:00); equal times are invalid.
ALTER TABLE business_hours DROP CONSTRAINT business_hours_order;
ALTER TABLE business_hours ADD CONSTRAINT business_hours_order
  CHECK (is_closed OR closing_time <> opening_time);

-- Open-now: missing weekday rows mean closed. Supports overnight hours only
-- when opening_time > closing_time; evaluates the previous day's overnight row.
CREATE OR REPLACE FUNCTION restaurant_is_open_now(r restaurants) RETURNS boolean
LANGUAGE sql STABLE AS $$
  WITH local_now AS (
    SELECT (now() AT TIME ZONE 'Asia/Kolkata') AS ts
  ), current_day AS (
    SELECT extract(isodow FROM ts)::int - 1 AS dow, ts::time AS tm,
           (extract(isodow FROM ts)::int - 1 + 6) % 7 AS prev_dow
    FROM local_now
  )
  SELECT r.approval_status = 'approved' AND r.is_active AND r.is_accepting_orders
    AND EXISTS (
      SELECT 1 FROM business_hours bh, current_day d
      WHERE bh.restaurant_id = r.id AND NOT bh.is_closed
        AND ((bh.day_of_week = d.dow AND bh.opening_time <= bh.closing_time
              AND d.tm >= bh.opening_time AND d.tm < bh.closing_time)
          OR (bh.day_of_week = d.dow AND bh.opening_time > bh.closing_time
              AND d.tm >= bh.opening_time)
          OR (bh.day_of_week = d.prev_dow AND bh.opening_time > bh.closing_time
              AND d.tm < bh.closing_time))
    )
$$;


-- ===== 0002_commerce_admin =====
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


-- ===== 0003_banner_image =====
-- Garuda: optional hosted image for home-screen banners (A10 banner image preview)
-- =============================================================================

ALTER TABLE banners
  ADD COLUMN image_url text;


-- ===== 0002_restaurant_documents =====
-- =============================================================================
-- 0002: restaurant partner compliance documents (FSSAI licence, PAN card, GSTIN certificate)
-- =============================================================================
-- Files live in the PRIVATE Supabase Storage bucket "documents", uploaded by the API
-- (POST /restaurants/{id}/documents/). The table stores the object path, never a URL;
-- the API hands out short-lived signed URLs when a file has to be shown.
--   storage_path = 'restaurants/<restaurant_id>/<document_type>/<uuid>.<ext>'
-- Same conventions as 0001_baseline.sql: uuid ids, timestamptz, set_updated_at(),
-- approval_status reused, regexes identical to restaurants.pan_number / fssai_number / gst_number.
-- =============================================================================


CREATE TYPE restaurant_document_type AS ENUM ('fssai_license', 'pan_card', 'gstin_certificate');

CREATE TABLE restaurant_documents (
  id                   uuid                     PRIMARY KEY DEFAULT gen_random_uuid(),
  restaurant_id        uuid                     NOT NULL REFERENCES restaurants (id) ON DELETE CASCADE,
  document_type        restaurant_document_type NOT NULL,

  -- Number printed on the document (FSSAI no. / PAN / GSTIN).
  document_number      text                     NOT NULL,

  -- File in the private "documents" bucket.
  storage_bucket       text                     NOT NULL DEFAULT 'documents',
  storage_path         text                     NOT NULL UNIQUE
                         CHECK (btrim(storage_path) <> ''
                                AND storage_path !~ '^(https?://|/)'),   -- a path, not a URL
  original_filename    text,
  content_type         text                     NOT NULL
                         CHECK (content_type IN ('application/pdf', 'image/jpeg', 'image/png', 'image/webp')),
  file_size_bytes      integer                  NOT NULL
                         CHECK (file_size_bytes > 0 AND file_size_bytes <= 10485760),  -- max 10 MB

  -- Only FSSAI licenses expire; PAN and GSTIN do not.
  expiry_date          date,

  uploaded_by          uuid                     REFERENCES users (id) ON DELETE SET NULL,

  -- Admin verification (same flow as restaurants.approval_status).
  verification_status  approval_status          NOT NULL DEFAULT 'pending',
  rejection_reason     text,
  reviewed_by          uuid                     REFERENCES users (id) ON DELETE SET NULL,
  reviewed_at          timestamptz,

  created_at           timestamptz              NOT NULL DEFAULT now(),
  updated_at           timestamptz              NOT NULL DEFAULT now(),

  -- One current document of each type per restaurant; a re-upload replaces it.
  CONSTRAINT restaurant_documents_one_per_type UNIQUE (restaurant_id, document_type),

  -- Document number format per type (same regexes as the restaurants table).
  CONSTRAINT restaurant_documents_number_format CHECK (
    CASE document_type
      WHEN 'fssai_license'     THEN document_number ~ '^[0-9]{14}$'
      WHEN 'pan_card'          THEN document_number ~ '^[A-Z]{5}[0-9]{4}[A-Z]$'
      WHEN 'gstin_certificate' THEN document_number ~ '^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][0-9]Z[A-Z0-9]$'
    END
  ),

  -- FSSAI must carry an expiry date; the others must not.
  CONSTRAINT restaurant_documents_expiry_rule CHECK (
    (document_type = 'fssai_license') = (expiry_date IS NOT NULL)
  ),

  -- A rejection must carry a reason.
  CONSTRAINT restaurant_documents_rejection_has_reason CHECK (
    verification_status <> 'rejected' OR btrim(coalesce(rejection_reason, '')) <> ''
  ),

  -- Approved / rejected rows must record when they were reviewed.
  CONSTRAINT restaurant_documents_review_recorded CHECK (
    verification_status = 'pending' OR reviewed_at IS NOT NULL
  )
);

-- Admin review queue: pending documents, oldest first / newest first.
CREATE INDEX restaurant_documents_status_idx
  ON restaurant_documents (verification_status, created_at DESC);

-- FSSAI licences expiring soon (renewal reminders / auto-suspend job).
CREATE INDEX restaurant_documents_expiry_idx
  ON restaurant_documents (expiry_date)
  WHERE expiry_date IS NOT NULL;

-- (restaurant_id, document_type) lookups use the UNIQUE constraint's index.

CREATE TRIGGER restaurant_documents_updated_at BEFORE UPDATE ON restaurant_documents
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- A new file or number sends the document back for review.
CREATE FUNCTION restaurant_documents_reset_review() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.storage_path    IS DISTINCT FROM OLD.storage_path
  OR NEW.document_number IS DISTINCT FROM OLD.document_number
  OR NEW.expiry_date     IS DISTINCT FROM OLD.expiry_date THEN
    NEW.verification_status := 'pending';
    NEW.rejection_reason    := NULL;
    NEW.reviewed_by         := NULL;
    NEW.reviewed_at         := NULL;
  END IF;
  RETURN NEW;
END $$;

CREATE TRIGGER restaurant_documents_reset_review
  BEFORE UPDATE OF storage_path, document_number, expiry_date ON restaurant_documents
  FOR EACH ROW EXECUTE FUNCTION restaurant_documents_reset_review();

-- Identity documents: Supabase's anon/authenticated roles must never read this table directly.
-- RLS on with no policies (only the backend's table-owner connection can read it), as CLAUDE.md 4.5 says.
ALTER TABLE restaurant_documents ENABLE ROW LEVEL SECURITY;


-- ===== 0004_rider_documents =====
-- Rider KYC (Setup screen D4): identity files, the live selfie and the payout bank account.
-- Written so it can safely run twice: it was first applied by hand, because the live database is at
-- 0003_banner_image and that migration file isn't in the repository.

DO $$ BEGIN
  CREATE TYPE rider_document_type AS ENUM ('aadhaar', 'voter_id', 'pan_card', 'driving_licence', 'selfie');
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

-- References users, not delivery_partners: files are uploaded before the profile (#38) exists.
CREATE TABLE IF NOT EXISTS rider_documents (
  id                 uuid                 PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id            uuid                 NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  document_type      rider_document_type  NOT NULL,

  -- Supabase Storage: the object path only, never a URL. No Aadhaar number is stored anywhere.
  storage_bucket     text                 NOT NULL DEFAULT 'documents',
  storage_path       text                 NOT NULL UNIQUE
                       CHECK (btrim(storage_path) <> '' AND storage_path !~ '^(https?://|/)'),
  original_filename  text,
  content_type       text                 NOT NULL
                       CHECK (content_type IN ('application/pdf', 'image/jpeg', 'image/png')),
  file_size_bytes    integer              NOT NULL
                       CHECK (file_size_bytes > 0 AND file_size_bytes <= 10485760),

  created_at         timestamptz          NOT NULL DEFAULT now(),
  updated_at         timestamptz          NOT NULL DEFAULT now(),

  -- One current file of each type per rider; a new upload replaces it.
  CONSTRAINT rider_documents_one_per_type UNIQUE (user_id, document_type),
  CONSTRAINT rider_documents_selfie_is_a_photo CHECK (
    document_type <> 'selfie' OR content_type <> 'application/pdf'
  )
);

CREATE OR REPLACE TRIGGER rider_documents_updated_at BEFORE UPDATE ON rider_documents
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- Where the rider's earnings are paid. One account per rider.
CREATE TABLE IF NOT EXISTS rider_bank_accounts (
  user_id         uuid         PRIMARY KEY REFERENCES users (id) ON DELETE CASCADE,
  account_number  text         NOT NULL CHECK (account_number ~ '^[0-9]{9,18}$'),
  ifsc_code       text         NOT NULL CHECK (ifsc_code ~ '^[A-Z]{4}0[A-Z0-9]{6}$'),
  created_at      timestamptz  NOT NULL DEFAULT now(),
  updated_at      timestamptz  NOT NULL DEFAULT now()
);

CREATE OR REPLACE TRIGGER rider_bank_accounts_updated_at BEFORE UPDATE ON rider_bank_accounts
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- RLS on with no policies: only the backend's table-owner connection can read these (CLAUDE.md 4.5).
ALTER TABLE rider_documents     ENABLE ROW LEVEL SECURITY;
ALTER TABLE rider_bank_accounts ENABLE ROW LEVEL SECURITY;

-- tells Alembic these migrations are already applied
CREATE TABLE alembic_version (version_num varchar(32) NOT NULL, CONSTRAINT alembic_version_pkc PRIMARY KEY (version_num));
INSERT INTO alembic_version VALUES ('0005_merge_heads');
COMMIT;
