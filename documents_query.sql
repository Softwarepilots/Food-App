-- =============================================================================
-- Garuda: restaurant partner compliance documents
-- =============================================================================
-- Stores the files a restaurant partner uploads for verification:
--   * FSSAI license      (fssai_license)
--   * PAN card           (pan_card)
--   * GSTIN certificate  (gstin_certificate)
--
-- Files live in the PRIVATE Supabase Storage bucket "documents", uploaded via
-- the FastAPI backend. We store the object path inside the bucket (never a
-- public/signed URL); the API creates a short-lived signed URL when the admin
-- app needs to show the file.
--   e.g. storage_path = 'restaurants/<restaurant_id>/fssai_license/<uuid>.pdf'
--
-- Follows DATABASE_SCHEMA_UPDATED.sql conventions: uuid ids, timestamptz,
-- set_updated_at() trigger, reuse of the approval_status enum, regex checks
-- identical to restaurants.pan_number / fssai_number / gst_number.
--
-- Run after DATABASE_SCHEMA_UPDATED.sql:
--   psql "$DATABASE_URL" -f documents_query.sql
-- =============================================================================

BEGIN;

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

COMMIT;
