-- Garuda wallets & weekly payout statements (Dec 2026), ported from food_backend's orders/wallet.py.
-- Every balance is the sum of its wallet entries: positive = Garuda owes the partner, negative =
-- the partner owes Garuda (cash a rider collected). Entries are append-only; mistakes are fixed
-- with an `adjustment`. Start fresh: only orders delivered after this ships get entries (no backfill).
-- Safe to run twice.

-- 1. Rider cash limit (#108/#109): a rider holding this much cash can't accept another COD order.
ALTER TABLE billing_settings
  ADD COLUMN IF NOT EXISTS rider_cash_limit numeric(10,2) NOT NULL DEFAULT 2000;
ALTER TABLE billing_settings DROP CONSTRAINT IF EXISTS billing_settings_rider_cash_limit_check;
ALTER TABLE billing_settings ADD CONSTRAINT billing_settings_rider_cash_limit_check
  CHECK (rider_cash_limit >= 0);

-- 2. Optional UPI ID next to the bank accounts (#119, #120). The API's pattern {2,256}@...; Postgres
--    caps a repetition count at 255, so it is spelled {2,255} plus one optional character.
ALTER TABLE restaurants       ADD COLUMN IF NOT EXISTS upi_id text;
ALTER TABLE delivery_partners ADD COLUMN IF NOT EXISTS upi_id text;
ALTER TABLE restaurants DROP CONSTRAINT IF EXISTS restaurants_upi_id_check;
ALTER TABLE restaurants ADD CONSTRAINT restaurants_upi_id_check
  CHECK (upi_id IS NULL OR upi_id ~ '^[A-Za-z0-9._-]{2,255}[A-Za-z0-9._-]?@[A-Za-z][A-Za-z0-9]{1,63}$');
ALTER TABLE delivery_partners DROP CONSTRAINT IF EXISTS delivery_partners_upi_id_check;
ALTER TABLE delivery_partners ADD CONSTRAINT delivery_partners_upi_id_check
  CHECK (upi_id IS NULL OR upi_id ~ '^[A-Za-z0-9._-]{2,255}[A-Za-z0-9._-]?@[A-Za-z][A-Za-z0-9]{1,63}$');

-- 3. What moved money.
DO $$
BEGIN
  CREATE TYPE wallet_entry_kind AS ENUM (
    'earning',         -- restaurant: an order's payout, posted on delivery (#43)
    'rider_earning',   -- rider: an order's trip pay, posted on delivery (#43)
    'cash_collected',  -- rider: the COD cash taken at the door (negative)
    'cash_deposit',    -- rider: cash handed over to Garuda (admin, #114)
    'adjustment',      -- either: refund, penalty, bonus (admin, #114, note required)
    'payout'           -- either: a paid statement (admin, #117, negative)
  );
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

-- 4. Weekly statements: one per partner per week with a positive balance (Mon-Sun, Asia/Kolkata).
CREATE TABLE IF NOT EXISTS payout_statements (
  id             uuid           PRIMARY KEY DEFAULT gen_random_uuid(),
  restaurant_id  uuid           REFERENCES restaurants (id) ON DELETE RESTRICT,
  rider_id       uuid           REFERENCES delivery_partners (user_id) ON DELETE RESTRICT,
  week_ending    date           NOT NULL,  -- the Sunday the week ends on
  amount         numeric(10,2)  NOT NULL CHECK (amount > 0),
  reference      text,                     -- the admin's UPI / bank transfer reference
  paid_at        timestamptz,
  paid_by        uuid           REFERENCES users (id) ON DELETE SET NULL,
  created_at     timestamptz    NOT NULL DEFAULT now(),
  updated_at     timestamptz    NOT NULL DEFAULT now(),
  CONSTRAINT payout_statements_one_party CHECK ((restaurant_id IS NULL) <> (rider_id IS NULL)),
  CONSTRAINT payout_statements_paid_reference
    CHECK (paid_at IS NULL OR (reference IS NOT NULL AND btrim(reference) <> ''))
);
CREATE UNIQUE INDEX IF NOT EXISTS payout_statements_restaurant_week_key
  ON payout_statements (restaurant_id, week_ending) WHERE restaurant_id IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS payout_statements_rider_week_key
  ON payout_statements (rider_id, week_ending) WHERE rider_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS payout_statements_unpaid_idx
  ON payout_statements (week_ending DESC) WHERE paid_at IS NULL;
CREATE OR REPLACE TRIGGER payout_statements_updated_at BEFORE UPDATE ON payout_statements
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- A statement is never deleted or re-pointed; paying it (#117) sets reference/paid_at/paid_by
-- once, and it can't be undone.
CREATE OR REPLACE FUNCTION payout_statements_guard() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'Payout statements can''t be deleted.';
  END IF;
  IF (NEW.restaurant_id, NEW.rider_id, NEW.week_ending, NEW.amount, NEW.created_at)
     IS DISTINCT FROM (OLD.restaurant_id, OLD.rider_id, OLD.week_ending, OLD.amount, OLD.created_at) THEN
    RAISE EXCEPTION 'A payout statement''s party, week and amount can''t change.';
  END IF;
  IF OLD.paid_at IS NOT NULL
     AND (NEW.reference, NEW.paid_at, NEW.paid_by) IS DISTINCT FROM (OLD.reference, OLD.paid_at, OLD.paid_by) THEN
    RAISE EXCEPTION 'This statement is already paid; that can''t be undone.';
  END IF;
  RETURN CASE WHEN TG_OP = 'DELETE' THEN OLD ELSE NEW END;
END $$;
CREATE OR REPLACE TRIGGER payout_statements_guard BEFORE UPDATE OR DELETE ON payout_statements
  FOR EACH ROW EXECUTE FUNCTION payout_statements_guard();
ALTER TABLE payout_statements ENABLE ROW LEVEL SECURITY;

-- 5. The ledger. Signs per kind are fixed so a bug can't post money the wrong way round.
CREATE TABLE IF NOT EXISTS wallet_entries (
  id             bigint             GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  restaurant_id  uuid               REFERENCES restaurants (id) ON DELETE RESTRICT,
  rider_id       uuid               REFERENCES delivery_partners (user_id) ON DELETE RESTRICT,
  kind           wallet_entry_kind  NOT NULL,
  amount         numeric(10,2)      NOT NULL CHECK (amount <> 0),
  order_id       uuid               REFERENCES orders (id) ON DELETE RESTRICT,
  statement_id   uuid               REFERENCES payout_statements (id) ON DELETE RESTRICT,
  note           text,
  created_by     uuid               REFERENCES users (id) ON DELETE SET NULL,
  created_at     timestamptz        NOT NULL DEFAULT now(),
  CONSTRAINT wallet_entries_one_party CHECK ((restaurant_id IS NULL) <> (rider_id IS NULL)),
  CONSTRAINT wallet_entries_kind_party CHECK (
    CASE kind
      WHEN 'earning' THEN restaurant_id IS NOT NULL
      WHEN 'rider_earning' THEN rider_id IS NOT NULL
      WHEN 'cash_collected' THEN rider_id IS NOT NULL
      WHEN 'cash_deposit' THEN rider_id IS NOT NULL
      ELSE true
    END
  ),
  CONSTRAINT wallet_entries_kind_sign CHECK (
    CASE kind
      WHEN 'earning' THEN amount > 0
      WHEN 'rider_earning' THEN amount > 0
      WHEN 'cash_collected' THEN amount < 0
      WHEN 'cash_deposit' THEN amount > 0
      WHEN 'payout' THEN amount < 0
      ELSE true
    END
  ),
  CONSTRAINT wallet_entries_order_kinds CHECK (
    kind NOT IN ('earning', 'rider_earning', 'cash_collected') OR order_id IS NOT NULL
  ),
  CONSTRAINT wallet_entries_payout_statement CHECK (kind <> 'payout' OR statement_id IS NOT NULL),
  CONSTRAINT wallet_entries_adjustment_note CHECK (
    kind <> 'adjustment' OR (note IS NOT NULL AND btrim(note) <> '')
  )
);
-- An order is posted once (#43 inserts with ON CONFLICT DO NOTHING on this index).
CREATE UNIQUE INDEX IF NOT EXISTS wallet_entries_order_kind_key ON wallet_entries (order_id, kind)
  WHERE kind IN ('earning', 'rider_earning', 'cash_collected');
-- Balances, open entries for the statement job and the newest-first wallet lists.
CREATE INDEX IF NOT EXISTS wallet_entries_restaurant_idx
  ON wallet_entries (restaurant_id, statement_id, created_at) WHERE restaurant_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS wallet_entries_rider_idx
  ON wallet_entries (rider_id, statement_id, created_at) WHERE rider_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS wallet_entries_statement_idx
  ON wallet_entries (statement_id) WHERE statement_id IS NOT NULL;

-- Append-only: the only change ever allowed is the statement job linking an open entry
-- (statement_id NULL -> a statement), with every other column unchanged.
CREATE OR REPLACE FUNCTION wallet_entries_append_only() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'UPDATE' AND OLD.statement_id IS NULL AND NEW.statement_id IS NOT NULL
     AND (NEW.restaurant_id, NEW.rider_id, NEW.kind, NEW.amount, NEW.order_id, NEW.note,
          NEW.created_by, NEW.created_at)
     IS NOT DISTINCT FROM (OLD.restaurant_id, OLD.rider_id, OLD.kind, OLD.amount, OLD.order_id,
          OLD.note, OLD.created_by, OLD.created_at) THEN
    RETURN NEW;
  END IF;
  RAISE EXCEPTION 'Wallet entries can''t be changed or deleted. Add an adjustment instead.';
END $$;
CREATE OR REPLACE TRIGGER wallet_entries_append_only BEFORE UPDATE OR DELETE ON wallet_entries
  FOR EACH ROW EXECUTE FUNCTION wallet_entries_append_only();
ALTER TABLE wallet_entries ENABLE ROW LEVEL SECURITY;
