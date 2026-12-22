-- In-app chat between an order's customer and its assigned rider (#75 / #76).
-- Messages are immutable (no edit/delete), so there is no updated_at. Safe to run twice.

CREATE TABLE IF NOT EXISTS order_messages (
  id           uuid         PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id     uuid         NOT NULL REFERENCES orders (id) ON DELETE CASCADE,
  sender_id    uuid         NOT NULL REFERENCES users (id) ON DELETE RESTRICT,
  -- Only the two chat parties; kept so the apps can place bubbles without another join.
  sender_role  user_role    NOT NULL CHECK (sender_role IN ('customer', 'delivery_partner')),
  body         text         NOT NULL CHECK (char_length(btrim(body)) BETWEEN 1 AND 500),
  created_at   timestamptz  NOT NULL DEFAULT now()
);

-- The chat screen polls "messages after X" for one order.
CREATE INDEX IF NOT EXISTS order_messages_order_idx ON order_messages (order_id, created_at, id);

-- Only the backend reads this table (Supabase API roles have no grants); RLS is defence in depth.
ALTER TABLE order_messages ENABLE ROW LEVEL SECURITY;
