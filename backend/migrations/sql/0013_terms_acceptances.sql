-- 0013: who accepted which terms, which version, and when (Dec 2026).
-- The customer app, Garuda Pilot and Garuda Partner show their terms with an agreement card
-- before the first OTP / registration; #66 records the acceptance here. Append-only: a
-- record of consent is never edited, and a user re-accepting the same version is a no-op.

CREATE TABLE IF NOT EXISTS terms_acceptances (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  document text NOT NULL CHECK (document IN ('customer_terms', 'pilot_terms', 'partner_terms')),
  version text NOT NULL CHECK (version ~ '^[0-9A-Za-z.-]{1,20}$'),
  ip_address text,
  accepted_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, document, version)
);

CREATE INDEX IF NOT EXISTS terms_acceptances_user_idx ON terms_acceptances (user_id, accepted_at DESC);

CREATE OR REPLACE FUNCTION terms_acceptances_append_only() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  RAISE EXCEPTION 'Terms acceptances can''t be changed or deleted.';
END $$;
-- Only UPDATE is blocked: deleting a user (a data-deletion request) must still cascade
-- their acceptance records away, and the API never deletes them on its own.
CREATE OR REPLACE TRIGGER terms_acceptances_append_only BEFORE UPDATE ON terms_acceptances
  FOR EACH ROW EXECUTE FUNCTION terms_acceptances_append_only();

ALTER TABLE terms_acceptances ENABLE ROW LEVEL SECURITY;
