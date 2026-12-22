-- Seed the Home "What's on your mind?" chips (#14). Admins link restaurants to them via #87.
-- No icon_url: the apps show their built-in fallback icon. Re-running is a no-op (slug is UNIQUE).
INSERT INTO restaurant_categories (slug, name, sort_order) VALUES
  ('biryani',       'Biryani',       1),
  ('south-indian',  'South Indian',  2),
  ('north-indian',  'North Indian',  3),
  ('chinese',       'Chinese',       4),
  ('seafood',       'Seafood',       5),
  ('pizza',         'Pizza',         6),
  ('burgers',       'Burgers',       7),
  ('rolls',         'Rolls',         8),
  ('tiffin',        'Tiffin',        9),
  ('meals',         'Meals',        10),
  ('desserts',      'Desserts',     11),
  ('beverages',     'Beverages',    12)
ON CONFLICT (slug) DO NOTHING;
