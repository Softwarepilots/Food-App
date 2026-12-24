-- Garuda Pilot (delivery_app): riders log in with phone + Firebase OTP (#66), like customers,
-- so a delivery_partner no longer needs an email and password. Riders who registered with
-- email + password (#3) keep both and can still use #4. Also adds the optional gender picked
-- on the Pilot sign-up screen. Safe to run twice.

ALTER TABLE users DROP CONSTRAINT IF EXISTS users_password_roles_have_credentials;
ALTER TABLE users ADD CONSTRAINT users_password_roles_have_credentials CHECK (
  role IN ('customer', 'delivery_partner') OR (email IS NOT NULL AND password_hash IS NOT NULL)
);

ALTER TABLE users ADD COLUMN IF NOT EXISTS gender text
  CONSTRAINT users_gender_check CHECK (gender IN ('male', 'female', 'other'));
