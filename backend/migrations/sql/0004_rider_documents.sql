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
