-- 0019 (Jan 2027): the Partner app's new Business Hours and Additional Options screens.
--  * business_hour_slots: up to 4 meal slots (0 Breakfast, 1 Lunch, 2 Evening, 3 Dinner), the same
--    every open day. business_hours keeps which weekdays are open (is_closed) and, for older apps
--    and the customer's detail page, the span from the first slot's opening to the last's closing.
--    A restaurant with no slot rows works exactly as before (per-day hours only).
--  * restaurant_special_days: one date closed (Holiday Schedule) or open at other hours (Special
--    Timings). It replaces that date's usual hours.
--  * restaurants.closed_until (Temporary Closure) and busy_until (Busy Mode): no orders before then;
--    both end by themselves.
-- A closing time of 00:00 on a slot or special day means midnight (open until the day ends).

CREATE TABLE business_hour_slots (
  restaurant_id uuid     NOT NULL REFERENCES restaurants (id) ON DELETE CASCADE,
  slot          smallint NOT NULL CHECK (slot BETWEEN 0 AND 3),
  opening_time  time     NOT NULL,
  closing_time  time     NOT NULL,
  is_enabled    boolean  NOT NULL DEFAULT true,
  PRIMARY KEY (restaurant_id, slot),
  CONSTRAINT business_hour_slots_order CHECK (closing_time > opening_time OR closing_time = '00:00')
);
ALTER TABLE business_hour_slots ENABLE ROW LEVEL SECURITY;

CREATE TABLE restaurant_special_days (
  restaurant_id uuid        NOT NULL REFERENCES restaurants (id) ON DELETE CASCADE,
  day           date        NOT NULL,
  is_closed     boolean     NOT NULL DEFAULT true,
  opening_time  time,
  closing_time  time,
  note          text        CHECK (char_length(note) <= 80),
  created_at    timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (restaurant_id, day),
  CONSTRAINT restaurant_special_days_hours CHECK (
    is_closed OR (opening_time IS NOT NULL AND closing_time IS NOT NULL
                  AND (closing_time > opening_time OR closing_time = '00:00'))
  )
);
ALTER TABLE restaurant_special_days ENABLE ROW LEVEL SECURITY;

ALTER TABLE restaurants
  ADD COLUMN closed_until timestamptz,
  ADD COLUMN busy_until   timestamptz;

CREATE OR REPLACE FUNCTION restaurant_is_open_now(r restaurants) RETURNS boolean
LANGUAGE sql STABLE AS $$
  WITH local_now AS (
    SELECT (now() AT TIME ZONE 'Asia/Kolkata') AS ts
  ), d AS (
    SELECT ts::date AS day, extract(isodow FROM ts)::int - 1 AS dow, ts::time AS tm,
           (extract(isodow FROM ts)::int - 1 + 6) % 7 AS prev_dow
    FROM local_now
  )
  SELECT r.approval_status = 'approved' AND r.is_active AND r.is_accepting_orders
    AND (r.closed_until IS NULL OR r.closed_until <= now())
    AND (r.busy_until IS NULL OR r.busy_until <= now())
    AND (
      SELECT CASE
        -- A holiday or special timing replaces the usual hours for that date.
        WHEN sd.restaurant_id IS NOT NULL THEN
          NOT sd.is_closed AND d.tm >= sd.opening_time
          AND (sd.closing_time = '00:00' OR d.tm < sd.closing_time)
        -- Meal slots: an open weekday and inside an enabled slot.
        WHEN EXISTS (SELECT 1 FROM business_hour_slots s WHERE s.restaurant_id = r.id) THEN
          EXISTS (SELECT 1 FROM business_hours bh WHERE bh.restaurant_id = r.id
                  AND bh.day_of_week = d.dow AND NOT bh.is_closed)
          AND EXISTS (SELECT 1 FROM business_hour_slots s WHERE s.restaurant_id = r.id AND s.is_enabled
                      AND d.tm >= s.opening_time AND (s.closing_time = '00:00' OR d.tm < s.closing_time))
        -- Per-day hours, as before 0019 (overnight rows included).
        ELSE EXISTS (
          SELECT 1 FROM business_hours bh
          WHERE bh.restaurant_id = r.id AND NOT bh.is_closed
            AND ((bh.day_of_week = d.dow AND bh.opening_time <= bh.closing_time
                  AND d.tm >= bh.opening_time AND d.tm < bh.closing_time)
              OR (bh.day_of_week = d.dow AND bh.opening_time > bh.closing_time
                  AND d.tm >= bh.opening_time)
              OR (bh.day_of_week = d.prev_dow AND bh.opening_time > bh.closing_time
                  AND d.tm < bh.closing_time)))
      END
      FROM d LEFT JOIN restaurant_special_days sd ON sd.restaurant_id = r.id AND sd.day = d.day
    )
$$;
