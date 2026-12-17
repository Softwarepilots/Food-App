-- Garuda: optional hosted image for home-screen banners (A10 banner image preview)
-- =============================================================================
BEGIN;

ALTER TABLE banners
  ADD COLUMN image_url text;

COMMIT;
