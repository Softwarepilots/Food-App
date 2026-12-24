-- Garuda Partner (restaurant_app): restaurant owners log in with phone + Firebase OTP (#66),
-- like customers and Garuda Pilots (0008), so a restaurant_owner no longer needs an email and
-- password. Owners who registered with email + password (#3) keep both and can still use #4.
-- Only admins still require credentials. Safe to run twice.

ALTER TABLE users DROP CONSTRAINT IF EXISTS users_password_roles_have_credentials;
ALTER TABLE users ADD CONSTRAINT users_password_roles_have_credentials CHECK (
  role IN ('customer', 'delivery_partner', 'restaurant_owner')
  OR (email IS NOT NULL AND password_hash IS NOT NULL)
);
