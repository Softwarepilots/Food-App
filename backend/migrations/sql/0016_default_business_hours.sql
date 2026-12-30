-- 0016: a restaurant with no business_hours rows was "closed" every day (restaurant_is_open_now
-- needs today's row), so a newly approved restaurant showed Closed to customers even while its
-- owner's switch said Active. #32 now seeds 09:00-23:00 every day; this gives the same default to
-- restaurants that have no hours at all. Restaurants with any saved hours are left untouched.
INSERT INTO business_hours (restaurant_id, day_of_week, opening_time, closing_time, is_closed)
SELECT r.id, d.day, time '09:00', time '23:00', false
FROM restaurants r
CROSS JOIN generate_series(0, 6) AS d(day)
WHERE NOT EXISTS (SELECT 1 FROM business_hours bh WHERE bh.restaurant_id = r.id);
