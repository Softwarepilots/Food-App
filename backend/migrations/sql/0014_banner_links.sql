-- 0014: what a Home banner opens when tapped (admin picks it per banner).
--   link_type 'restaurant' -> link_value = the restaurant's id
--   link_type 'category'   -> link_value = a restaurant_categories slug
--   link_type 'offers'     -> the customer app's Offers screen (no value)
--   both null              -> the banner is display-only (every banner before 0014)
-- Text + CHECK rather than an enum: this is a link kind, not a status, and the service
-- checks that the restaurant / category exists when the admin saves.
ALTER TABLE banners
  ADD COLUMN link_type text,
  ADD COLUMN link_value text,
  ADD CONSTRAINT banners_link_check CHECK (
    (link_type IS NULL AND link_value IS NULL)
    OR (link_type = 'offers' AND link_value IS NULL)
    OR (link_type IN ('restaurant', 'category') AND link_value IS NOT NULL
        AND char_length(link_value) BETWEEN 1 AND 100)
  );
