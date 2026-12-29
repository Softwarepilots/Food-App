-- Rider pickup handover, like Swiggy / Zomato. Accepting a ready order (#41) now only assigns the
-- rider and gives the order a 4-digit pickup code; the order stays ready_for_pickup while the rider
-- rides to the restaurant. The rider taps "Arrived" (#124, stamps rider_arrived_at so the Partner
-- app shows "<name> has arrived"), then types the code the Partner app shows (#125), which moves the
-- order to out_for_delivery (the status trigger stamps picked_up_at). Orders accepted before this
-- migration have no code; they are already out for delivery.
ALTER TABLE orders
  ADD COLUMN rider_arrived_at timestamptz,
  ADD COLUMN pickup_code text,
  ADD CONSTRAINT orders_pickup_code_format CHECK (pickup_code IS NULL OR pickup_code ~ '^[0-9]{4}$');
