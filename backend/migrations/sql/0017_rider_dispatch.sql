-- 0017: nearby dispatch and idle Pilots.
-- * orders.rider_assigned_at: when #41 gave the order to a Pilot.
-- * delivery_partner_locations.moved_at + anchor point: the last time the Pilot moved more than
--   RIDER_MOVE_M from where they last stood (a slow, steady ride counts; GPS jitter on the spot
--   doesn't). The app shares the point from accept onward, and #40 saves it while job-hunting.
-- * order_rider_releases: a Pilot who accepted but didn't move for RIDER_IDLE_RELEASE_MIN is taken
--   off the order (the arq worker), which goes back to the job board for nearby Pilots; that Pilot
--   isn't offered it again.
-- * orders_rider_locked now lets an order go back to "no rider", only before the Pilot arrived
--   and while it is still ready_for_pickup. Rider to another rider is still refused.
ALTER TABLE orders ADD COLUMN rider_assigned_at timestamptz;
-- Orders already on their way to a restaurant get the full grace period from now.
UPDATE orders SET rider_assigned_at = now()
WHERE status = 'ready_for_pickup' AND delivery_partner_id IS NOT NULL;

ALTER TABLE delivery_partner_locations
  ADD COLUMN moved_at timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN anchor_latitude numeric(9,6),
  ADD COLUMN anchor_longitude numeric(9,6);
UPDATE delivery_partner_locations SET anchor_latitude = latitude, anchor_longitude = longitude;

CREATE TABLE order_rider_releases (
  id           bigint      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  order_id     uuid        NOT NULL REFERENCES orders (id) ON DELETE CASCADE,
  rider_id     uuid        NOT NULL REFERENCES delivery_partners (user_id) ON DELETE CASCADE,
  reason       text        NOT NULL,
  released_at  timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX order_rider_releases_order_idx ON order_rider_releases (order_id, rider_id);
ALTER TABLE order_rider_releases ENABLE ROW LEVEL SECURITY;

CREATE OR REPLACE FUNCTION orders_rider_locked() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF OLD.delivery_partner_id IS NOT NULL
     AND NEW.delivery_partner_id IS DISTINCT FROM OLD.delivery_partner_id THEN
    IF NEW.delivery_partner_id IS NULL AND OLD.status = 'ready_for_pickup'
       AND NEW.status = 'ready_for_pickup' AND OLD.rider_arrived_at IS NULL THEN
      RETURN NEW;  -- released before pickup (0017)
    END IF;
    RAISE EXCEPTION 'Order % already has a rider', OLD.order_number;
  END IF;
  RETURN NEW;
END $$;
