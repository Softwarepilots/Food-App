# Customer Mobile App (`mobile/`, "Garuda") — Screen → API → Database

The shared envelope, error codes, endpoint numbers (#) and the transaction pattern are in [README.md](README.md). Each screen below follows the same 22 points. Confidence labels (verified, designed) are explained in the README.

**App facts that apply to every screen:**
- Phone sign-in via Firebase Phone Auth (SMS send+verify client-side; see C2/C3).
- A Riverpod + GoRouter shell with four tabs: Home, Orders, Cart, Profile.
- The cart lives on the phone only.
- Order screens poll every 15 s.
- Today the app reads mock data from `core/mock/mock_db.dart`.

---

## C1 · Splash

| # | Item | Detail |
|---|---|---|
| 1 | Screen | SplashScreen, `/splash` (initial route) |
| 2 | Purpose | Restore the saved session and send the user to Phone Entry or Home |
| 3 | Layout | Header: none. Cards: none. Animated Garuda logo with the tagline "Good Food. Fast. For You." Buttons, forms, lists: none. Navigation: left only by the router redirect. |
| 4 | User actions | None |
| 5–6 | API | **GET** `/auth/me/` (#7), only if a token is stored |
| 7 | Request | Header `Authorization: Bearer <access>`. No body. |
| 8 | Response | `{"success":true,"data":{"id":"u-1","phone_number":"+919876543210","full_name":"Priya","email":null,"role":"customer","is_active":true,"is_phone_verified":true,"created_at":"…"}}` |
| 9 | Backend | Decode the JWT → load the user by `id` → reject with 401 if `is_active` is false → serialize |
| 10 | Tables | `users` |
| 11 | Columns read | `id, role, full_name, email, phone_number, profile_image_url, is_phone_verified, is_email_verified, is_active, created_at` |
| 12–13 | Inserted / updated | — |
| 14 | FKs | — |
| 15 | Validation | The token must be valid and not expired |
| 16 | Business rules | Every route needs a login; there is no guest browsing. The app does not check `role` (designed: the server should return 403 for non-customers on customer endpoints). |
| 17 | Data flow | Splash → secure storage token → GET /auth/me/ → `users` → User → `authProvider = authenticated` → redirect `/home` |
| 18 | Errors | No token → `unauthenticated` → `/phone-entry`. A 401 triggers a refresh attempt; if that fails, storage is cleared → `/phone-entry`. |
| 19 | Loading | The whole screen is the loading state (`authProvider.status == unknown`) |
| 20 | Success | Redirect to `/home` |
| 21 | Sequence | `App→Storage: read token` · `App→API: GET /auth/me/` · `API→DB: SELECT users WHERE id` · `API→App: User` · `Router→Home` |
| 22 | Recommendations | Cache the user so cold starts don't wait on the network. Check `role == customer` in the app. |

---

## C2 · Phone Entry

**Dec 2026: full replacement of the custom OTP system with Firebase Phone Auth for login.**
SMS send+verify now happens entirely client-side via the `firebase_auth` SDK; `/auth/otp/request/`
and `/auth/otp/verify/` (#1, #2) are no longer called by this screen (see C3).

| # | Item | Detail |
|---|---|---|
| 1 | Screen | PhoneEntryScreen, `/phone-entry` |
| 2 | Purpose | Collect a mobile number and start Firebase phone verification |
| 3 | Layout | Header: logo and title. Form: one mobile-number field (autofocus, hint `+919876543210`). Buttons: **Continue**. Terms text (not tappable). Navigation: pushes OTP Verify. |
| 4 | User actions | Type the number; tap Continue or press Enter |
| 5–6 | API | None — `FirebaseAuth.verifyPhoneNumber()` (Firebase, not the Garuda API) |
| 7 | Request | Firebase SDK call: `phoneNumber: "+919876543210"` |
| 8 | Response | A `verificationId` once Firebase has sent the SMS (`codeSent`/`codeAutoRetrievalTimeout`). Some Android devices auto-verify without user input (`verificationCompleted`) — see C3. |
| 9 | Backend | None at this step: Firebase's own backend sends and tracks the code. The Garuda API only sees the result in #66 (C3). |
| 10 | Tables | — |
| 11 | Columns read | — |
| 12 | Columns inserted | — |
| 13 | Columns updated | — |
| 14 | FKs | — |
| 15 | Validation | App: required, `^\+?[1-9]\d{7,14}$` (Firebase also rejects malformed numbers: `invalid-phone-number`). |
| 16 | Business rules | Firebase enforces its own per-number/per-device SMS rate limits. |
| 17 | Data flow | Field → `FirebaseAuth.verifyPhoneNumber` → `verificationId` → push `/otp-verify` with `extra {phoneNumber, verificationId}` |
| 18 | Errors | Invalid format: an inline field error. `too-many-requests`, `network-request-failed`, or other Firebase errors: SnackBar, stay on the screen. |
| 19 | Loading | The Continue button shows a spinner and is disabled |
| 20 | Success | OTP Verify opens (or, on Android auto-verification, straight to Home — see C3) |
| 21 | Sequence | `User→App: Continue` · `App→Firebase: verifyPhoneNumber` · `Firebase→SMS: send` · `Firebase→App: verificationId` · `App→OTP screen` |
| 22 | Recommendations | Pass the phone as a query parameter instead of `extra`, so a refresh doesn't crash (N9). |

---

## C3 · OTP Verify

| # | Item | Detail |
|---|---|---|
| 1 | Screen | OtpVerifyScreen, `/otp-verify` (needs `extra`) |
| 2 | Purpose | Confirm the code with Firebase, then exchange the Firebase ID token for Garuda's own tokens |
| 3 | Layout | Header: AppBar with back. Form: a 6-digit OTP field, plus an optional **Full name** field (only used for a brand-new account). Buttons: **Verify & Continue**; **Resend OTP** (shows "Sending..."). Navigation: back → Phone Entry. |
| 4 | User actions | Enter the OTP (and name, if new); Verify; Resend |
| 5–6 | API | Firebase SDK: `PhoneAuthProvider.credential` + `signInWithCredential`; then **POST** `/auth/firebase/` (#66) |
| 7 | Request | Firebase: `{verificationId, smsCode}`. Garuda API: `{"id_token":"eyJ…","full_name":"Priya Raman"}` (`full_name` only for new users) |
| 8 | Response | `{"success":true,"data":{"user":{…},"access":"eyJ…","refresh":"eyJ…"}}` |
| 9 | Backend | Verify the Firebase ID token (`firebase-admin`: signature, expiry, revocation, `aud`/`iss`) → read its `phone_number` claim → find the user by phone or INSERT a customer → set `is_phone_verified`, `last_login_at` → issue a JWT pair → insert `refresh_tokens` |
| 10 | Tables | `users`, `refresh_tokens` |
| 11 | Columns read | `users.*` |
| 12 | Columns inserted | `users.role='customer', full_name, phone_number, is_phone_verified=true` (new user); `refresh_tokens.user_id, token_hash, expires_at` |
| 13 | Columns updated | `users.last_login_at, is_phone_verified` |
| 14 | FKs | `refresh_tokens.user_id → users.id` (CASCADE) |
| 15 | Validation | OTP exactly 6 digits (Firebase-side: `invalid-verification-code`, `session-expired`). Server: token must carry a `phone_number` claim, else 400 `details.id_token`. DB: `users_password_roles_have_credentials` allows a customer with no email or password. |
| 16 | Business rules | A number that has never been seen becomes a customer account. An existing number never needs a name. A number already registered to a partner/admin role → 403. |
| 17 | Data flow | Form → Firebase `signInWithCredential` → ID token → POST `/auth/firebase/` → `users` I/U → `refresh_tokens` I → tokens saved to secure storage → `authenticated` → redirect `/home` |
| 18 | Errors | Wrong or expired code: Firebase error → SnackBar. Invalid/expired ID token at the API: 401 → SnackBar. Resend failure: SnackBar. |
| 19 | Loading | Verify button spinner; Resend shows "Sending..." and is disabled |
| 20 | Success | Home. Resend shows "A new OTP has been sent." |
| 21 | Sequence | `App→Firebase: signInWithCredential` · `Firebase→App: ID token` · `App→API: POST /auth/firebase/` · `API→Google: verify token` · `API→DB: INSERT/UPDATE users` · `API→DB: INSERT refresh_tokens` · `API→App: tokens` · `Router→/home` |
| 22 | Recommendations | Some Android devices auto-verify (`verificationCompleted`) before this screen is even reached — Phone Entry's `sendLoginCode` handles that case directly and the router redirects to Home without this screen appearing. |

---

## C4 · Main shell (bottom tabs)

Home `/home`, Orders `/orders`, Cart `/cart` (badge = the cart's total quantity, from the phone), Profile `/profile`. **No API.** Re-tapping the active tab resets it to its root (`goBranch(i, initialLocation: true)`).

---

## C5 · Home

| # | Item | Detail |
|---|---|---|
| 1 | Screen | HomeScreen, `/home` (tab 0) |
| 2 | Purpose | Discovery: greeting, search entry, filters, categories, top restaurants |
| 3 | Layout | Header: a location pill "Karaikal ▾" (hard-coded) and a bell icon. A greeting "Hey <first name>". A search bar (a fake field). A **Veg / Non-veg** toggle. A promo carousel (currently 3 hard-coded banners, 4 s; `GET /banners/`, #58, exists but isn't wired in yet). Quick actions: Offers, Fast Delivery, Near Me, Popular. "What's on your mind?": a Swiggy-style two-row sideways-scrolling grid of round tiles (the category photo when `icon_url` is set, else a food emoji), tap to filter the list by `?category=` (hidden only if #14 returns nothing or fails). A list: the first 8 restaurant cards (image, name, cuisines, rating, prep time, heart). Navigation: card → Restaurant Detail; search, quick actions or See all → Restaurant List. |
| 4 | User actions | Tap a card; tap a heart; toggle Veg; tap a category chip; pull to refresh |
| 5–6 | API | **GET** `/restaurants/categories/` (#14); **GET** `/restaurants/?page=1&veg=&category=` (#13); **POST** or **DELETE** `/restaurants/{id}/favorite/` (#17/18) |
| 7 | Request | Query only: `?page=1&category=biryani&veg=veg` |
| 8 | Response | `{"success":true,"data":[{"id":"r-1","name":"Spice Garden","cover_image_url":"…","cuisine_tags":["South Indian"],"average_rating":"4.40","total_reviews":128,"avg_prep_time_minutes":25,"is_open_now":true,"display_status":"open","distance_km":null,"is_favorite":false}],"meta":{"count":12,"next":null,"previous":null}}` |
| 9 | Backend | **Built** (`modules/restaurants/`, customers only; partners get 403). Filter `restaurants WHERE approval_status='approved' AND is_active` → join category links → for `veg`, `EXISTS` a matching `foods.food_type` → compute `is_open_now` with `restaurant_is_open_now(r)` → `is_favorite` via `favorites` for the caller → order by rating → paginate |
| 10 | Tables | `restaurants`, `restaurant_category_links`, `restaurant_categories`, `restaurant_images`, `business_hours`, `favorites`, `foods` |
| 11 | Columns read | `restaurants.id, name, cover_image_url, cuisine_tags, address_line, city, avg_prep_time_minutes, average_rating, total_reviews, is_accepting_orders, approval_status, is_active`; `restaurant_categories.id, slug, name, icon_url, sort_order`; `business_hours.*`; `favorites.user_id, restaurant_id` |
| 12 | Columns inserted | Heart on: `favorites.user_id, restaurant_id` |
| 13 | Columns updated | — (heart off = DELETE from `favorites`) |
| 14 | FKs | `restaurant_category_links → restaurants, restaurant_categories`; `favorites → users, restaurants` (CASCADE) |
| 15 | Validation | `veg` ∈ {veg, non_veg} (else 400): `veg` = has a `veg`/`vegan` dish, `non_veg` = has a `non_veg`/`egg` dish. An unknown `category` slug just matches nothing. `lat`/`lng` both needed for `distance_km`; with them, restaurants whose owner set a `delivery_radius_km` (#106) smaller than the distance are left out. Favouriting an unlisted (pending/rejected/inactive) restaurant → 404. |
| 16 | Business rules | Only approved, active restaurants are listed. "Open" means approved, active, accepting orders, and inside today's hours or last night's overnight hours (Asia/Kolkata). |
| 17 | Data flow | Home build → GET categories + GET restaurants → `restaurantListProvider` → cards. Heart → optimistic flip → POST/DELETE favorite → `favorites`. |
| 18 | Errors | List fails: ErrorView with **Try again**. Heart fails: revert the heart. |
| 19 | Loading | Skeleton or spinner for the list; the category row loads separately |
| 20 | Success | Cards render; the heart stays flipped |
| 21 | Sequence | `App→API: GET /restaurants/categories/` ∥ `GET /restaurants/` · `API→DB: SELECT … restaurant_is_open_now(r)` · `API→App: page` · `User→heart` · `App→API: POST favorite` · `API→DB: INSERT favorites ON CONFLICT DO NOTHING` |
| 22 | Recommendations | Send `lat/lng/city` from a real location picker (the pill is fake). Wire up or remove the stub bell. |
| 23 | Dec 2026 update | Home and Restaurant List now keep separate filter state (`restaurantListProvider` vs `restaurantSearchProvider`; a heart changed in either shows in both). The search bar's filter icon opens Restaurant List with a **Filters** sheet (Veg/Non-veg, Open now, Sort), also on a "Filters" chip there. **Offers** opens the Offers screen (`/offers`, #121: every live coupon, copy the code, a restaurant's offer opens that restaurant). A banner with a link (migration 0014) opens a restaurant, a category's Restaurant List or Offers. |

---

## C6 · My Orders (tab 1)

| # | Item | Detail |
|---|---|---|
| 1 | Screen | OrderListScreen, `/orders` |
| 2 | Purpose | All of the customer's orders, newest first |
| 3 | Layout | Header: "My Orders". A list of order cards (restaurant image and name, `#GRD-1001`, status chip, total, date). Infinite scroll. Empty state "No orders yet". Navigation: card → Order Detail. |
| 4 | User actions | Tap a card; scroll to load more; pull to refresh |
| 5–6 | API | **GET** `/orders/?page=N` (#25), every 15 s for page 1 |
| 7 | Request | Query `page` |
| 8 | Response | `{"data":[{"id":"o-1","order_number":"GRD-1001","restaurant_name":"Spice Garden","restaurant_image_url":"…","status":"preparing","total_amount":"412.00","payment_method":"cod","created_at":"…","items":[…]}],"meta":{…}}` |
| 9 | Backend | `orders WHERE customer_id = caller ORDER BY created_at DESC` (`orders_customer_idx`) → prefetch items and add-ons → join the restaurant name and image → join the rider's name and phone |
| 10 | Tables | `orders`, `order_items`, `order_item_addons`, `restaurants`, `delivery_partners`, `users` |
| 11 | Columns read | `orders.id, order_number, status, total_amount, subtotal, delivery_fee, tax_amount, discount_amount, payment_method, payment_status, created_at, estimated_delivery_at, delivery_address_text, restaurant_id, delivery_partner_id`; `order_items.food_name, variant_name, quantity, unit_price, line_total, notes`; `order_item_addons.addon_name`; `restaurants.name, cover_image_url` |
| 12–13 | Inserted / updated | — |
| 14 | FKs | `orders.customer_id → users`, `orders.restaurant_id → restaurants`, `order_items.order_id → orders` |
| 15 | Validation | `page ≥ 1` |
| 16 | Business rules | A customer sees only their own orders |
| 17 | Data flow | Tab opened → GET /orders/ → `orderListProvider` → cards; a 15 s timer repeats page 1 |
| 18 | Errors | First load fails: ErrorView. A failed poll **stops polling silently** (N23). |
| 19 | Loading | Spinner first; a footer spinner while paging |
| 20 | Success | List shown |
| 21 | Sequence | `App→API: GET /orders/?page=1` · `API→DB: SELECT orders WHERE customer_id` · `API→App: page` · `loop 15 s` |
| 22 | Recommendations | ~~Reschedule the poll in `finally`~~ (done, N23: a failed poll is silent and the next one still runs). ~~Invalidate the list after placing an order~~ (done, N24). A poll merges page 1 over the loaded pages, so scrolled pages stay. Still open: move to push updates. |
| 23 | Status | **Built.** #25 is real: only the caller's orders, newest first, paged (default 20), with items and the rider's name and phone. |

---

## C7 · Cart (tab 2)

| # | Item | Detail |
|---|---|---|
| 1 | Screen | CartScreen, `/cart` |
| 2 | Purpose | Review cart lines before checkout |
| 3 | Layout | Header: "Cart" with a **Clear** action. "Ordering from <restaurant>". A list of cart lines with −/+ steppers. A bill-summary card. A **Proceed to checkout** button. Empty state (no button). Dialog D2 "Clear cart?". |
| 4 | User actions | − / + quantity (− at 1 removes the line); Clear → confirm; Proceed |
| 5–8 | API | **None.** The cart is held in `cartProvider` on the phone and is not persisted. |
| 9 | Backend | — |
| 10–14 | DB | — (prices are re-calculated from `foods` / `food_variants` / `food_addons` at checkout) |
| 15 | Validation | Single-restaurant cart. Each line is capped at 20 (`AppConstants.maxItemQuantity`, matching the `order_items.quantity` CHECK): Food Details, the Cart **+** and re-adding the same dish all stop at 20 (N17, done). |
| 16 | Business rules | The cart belongs to one restaurant; adding from another restaurant asks to start a new cart (D1) |
| 17 | Data flow | Steppers → `cartProvider` → bill recalculated on the phone → Proceed → push `/checkout` |
| 18 | Errors | — |
| 19 | Loading | — |
| 20 | Success | Checkout opens |
| 21 | Sequence | `User→Cart: +` · `Cart→cartProvider: increment` · `User→Proceed` · `App→/checkout` |
| 22 | Recommendations | Persist the cart. Add a "Browse restaurants" button to the empty state. |

---

## C8 · Profile (tab 3)

| # | Item | Detail |
|---|---|---|
| 1 | Screen | ProfileScreen, `/profile` |
| 2 | Purpose | Account hub |
| 3 | Layout | Header: avatar, name, phone, email. Menu list: Edit profile, My addresses, My orders, My favorites, **Log out** (red). Dialog D5 "Log out?". |
| 4 | User actions | Open a menu item; Log out → confirm |
| 5–6 | API | **POST** `/auth/logout/` (#6). The profile data comes from `authProvider` (#7). |
| 7 | Request | `{"refresh":"eyJ…"}` |
| 8 | Response | `{"success":true,"data":null}` |
| 9 | Backend | Hash the refresh token → `UPDATE refresh_tokens SET revoked_at=now() WHERE token_hash=$1 AND user_id=caller` |
| 10 | Tables | `refresh_tokens` (and `users` for the header) |
| 11 | Columns read | `users.full_name, phone_number, email, profile_image_url` |
| 12 | Columns inserted | — |
| 13 | Columns updated | `refresh_tokens.revoked_at` |
| 14 | FKs | `refresh_tokens.user_id → users` |
| 15 | Validation | — |
| 16 | Business rules | Logout must end this phone's session only |
| 17 | Data flow | Log out → POST logout → revoke the token → clear storage → `context.go('/phone-entry')` |
| 18 | Errors | Log out locally even if the server call fails |
| 19 | Loading | — |
| 20 | Success | Phone Entry |
| 21 | Sequence | `User→Log out→Confirm` · `App→API: POST /auth/logout/` · `API→DB: UPDATE refresh_tokens` · `App→Storage: clear` · `Router→/phone-entry` |
| 22 | Recommendations | ~~Invalidate every user-scoped provider on logout (N20)~~ **done**: `AuthNotifier._resetUserState()` runs on logout and on every login (cart, checkout, addresses, orders, favourites, restaurant list/detail). Switch tabs with `go` rather than `push` (N3). |

---

## C9 · Restaurant List

| # | Item | Detail |
|---|---|---|
| 1 | Screen | RestaurantListScreen, `/restaurants` |
| 2 | Purpose | Search and filter all restaurants |
| 3 | Layout | Header: AppBar with back and a search field (✕ to clear). Filter row: Veg toggle, **Open now** chip, **Sort** chip (opens the M1 sheet: Relevance / Rating / Delivery time / Distance), category chips. A list: infinite restaurant cards with hearts. Empty state. |
| 4 | User actions | Type a search (400 ms debounce); toggle filters; sort; scroll; tap a card or heart |
| 5–6 | API | **GET** `/restaurants/?page&search&category&only_open&veg&sort` (#13); #14; #17/18 |
| 7 | Request | `?page=2&search=dosa&only_open=true&veg=veg&category=south-indian` |
| 8 | Response | As C5, with `meta.next` |
| 9 | Backend | As C5, plus `search`: `name ILIKE '%'||$1||'%'` (`restaurants_name_trgm_idx`); `only_open`: `WHERE restaurant_is_open_now(r)` |
| 10 | Tables | As C5 |
| 11 | Columns read | As C5 |
| 12–13 | Inserted / updated | `favorites` I / D for hearts |
| 14 | FKs | As C5 |
| 15 | Validation | `search` trimmed and at most 100 characters (designed) |
| 16 | Business rules | **Sort is done on the phone and covers only the loaded pages** (verified). The server has no sort parameter. |
| 17 | Data flow | Filters → `restaurantListProvider.updateFilters` → GET page 1 → list; scrolling to the end → GET `next` |
| 18 | Errors | ErrorView with Try again; heart reverts on failure |
| 19 | Loading | Full spinner on a filter change; a footer spinner on paging |
| 20 | Success | Filtered list |
| 21 | Sequence | `User→search "dosa"` · `400 ms` · `App→API: GET /restaurants/?search=dosa` · `API→DB: SELECT … name % 'dosa'` · `API→App: page` |
| 22 | Recommendations | Add a `sort` parameter on the server. Carry the Home search text into this screen (`extra.initialSearch` already exists, but nothing passes it). |

---

## C10 · Restaurant Detail

| # | Item | Detail |
|---|---|---|
| 1 | Screen | RestaurantDetailScreen, `/restaurants/:id` |
| 2 | Purpose | Restaurant information and its full menu |
| 3 | Layout | Header: cover image, back, and a heart. Info: name, cuisines, rating, prep time. A **closed banner** when not open. Menu tabs: Recommended / Bestsellers / one per category. Chips: All / Veg / Non-Veg. A food grid: tiles with an **ADD** button (hidden if not orderable). Bottom bar **View Cart "N Items • ₹x"** when the cart belongs to this restaurant. |
| 4 | User actions | Heart; switch tabs; filter; tap a tile or ADD; View Cart |
| 5–6 | API | **GET** `/restaurants/{id}/` (#15); **GET** `/menu/restaurants/{id}/menu/` (#19); #17/18 |
| 7 | Request | Path `id` |
| 8 | Response | Menu: `{"data":{"restaurant_id":"r-1","categories":[{"id":"mc-1","name":"Dosa","sort_order":1,"foods":[{"id":"f-1","name":"Masala Dosa","food_type":"veg","base_price":"120.00","pricing":{"unit_price":"120.00","discount_amount":"0.00","price_after_discount":"120.00","gst_rate":"5.00","gst_amount":"6.00","final_price":"126.00"},"is_available":true,"is_in_stock":true,"is_orderable":true,"variants":[{"id":"v-1","name":"Regular","price":"120.00","is_default":true}],"addons":[{"id":"a-1","name":"Extra chutney","price":"15.00","max_quantity":3}]}]}],"uncategorized":[]}}` |
| 9 | Backend | **Built** (#15 in `modules/restaurants/`, #19 in `modules/menu/`; customers only, partners 403). Load the restaurant (404 unless approved and active) → `menu_categories ORDER BY sort_order` → `foods` grouped by category (NULL → uncategorized) → join `food_pricing` → prefetch variants and add-ons → `is_orderable = is_available AND is_in_stock` |
| 10 | Tables | `restaurants`, `restaurant_images`, `business_hours`, `favorites`, `menu_categories`, `foods`, `food_pricing`, `food_variants`, `food_addons` |
| 11 | Columns read | `foods.id, category_id, name, description, image_url, food_type, base_price, discount_amount, gst_rate, is_available, is_in_stock, is_bestseller, calories, preparation_time_minutes, average_rating, total_reviews, sort_order`; `food_variants.*`; `food_addons.*`; `business_hours.*` |
| 12–13 | Inserted / updated | `favorites` I / D |
| 14 | FKs | `foods.restaurant_id → restaurants` (CASCADE); `foods.category_id → menu_categories` (SET NULL); `food_variants.food_id`, `food_addons.food_id → foods` (CASCADE) |
| 15 | Validation | `id` is a UUID |
| 16 | Business rules | One default variant per dish (`food_variants_one_default`). Price = `food_pricing.final_price`. The closed banner shows, but **ordering is not blocked** (N7). |
| 17 | Data flow | Push `/restaurants/:id` → GET detail ∥ GET menu → providers → tabs and grid → tile → push `/food-details` with `extra {food}` |
| 18 | Errors | Detail or menu error: Try again (separate for each) |
| 19 | Loading | Spinner for each section |
| 20 | Success | Menu shown |
| 21 | Sequence | `App→API: GET /restaurants/r-1/` ∥ `GET /menu/restaurants/r-1/menu/` · `API→DB: SELECT foods ⋈ food_pricing …` · `API→App` · `User→tile` · `App→/food-details` |
| 22 | Recommendations | Disable ADD and Checkout when `!is_open_now`. Use a single favourites store so all screens agree (N12). Use `/restaurants/:rid/foods/:fid` instead of `extra`. |

---

## C11 · Food Details

| # | Item | Detail |
|---|---|---|
| 1 | Screen | FoodDetailsScreen, `/food-details` (needs `extra`) |
| 2 | Purpose | Customise a dish and add it to the cart |
| 3 | Layout | Header: dish image and back. Name, veg mark, description, price. Variant radios. Add-on −/+ rows (up to `max_quantity`). A special-instructions field. A read-only **Ratings & Reviews** list. A quantity stepper (1–20). Button **Add — ₹total**. Dialog D1 "Start a new cart?". |
| 4 | User actions | Choose a variant and add-ons; set the quantity; Add; confirm a new cart |
| 5–6 | API | **GET** `/menu/foods/{id}/reviews/` (#20). Add uses no API (the cart is on the phone). |
| 7 | Request | Path `id` |
| 8 | Response | `{"data":[{"id":"fr-1","user_name":"Arun","rating":5,"comment":"Crispy!","created_at":"…"}]}` |
| 9 | Backend | **Built** (`modules/menu/`, customers only, paged). 404 unless the dish's restaurant is approved and active → `food_reviews WHERE food_id ORDER BY created_at DESC` (`food_reviews_food_idx`) → join `users.full_name` (blank → "Garuda user"; never phone/email) |
| 10 | Tables | `food_reviews`, `users` |
| 11 | Columns read | `food_reviews.id, rating, comment, created_at, user_id`; `users.full_name` |
| 12–13 | Inserted / updated | — |
| 14 | FKs | `food_reviews.food_id → foods`, `user_id → users`, `order_id → orders` |
| 15 | Validation | App: quantity 1–20; − on an add-on is disabled at 0, + at `max_quantity`; Add is disabled if not orderable |
| 16 | Business rules | Price: the selected variant's price + GST (the discount is **not** re-applied), else `final_price`; plus add-ons; × quantity |
| 17 | Data flow | Selections → `foodSelectionProvider` → Add → `cartProvider.addItem` (or D1 → clear + add) → pop with a SnackBar |
| 18 | Errors | Reviews fail: the section shows an error; Add still works |
| 19 | Loading | Reviews spinner |
| 20 | Success | "Masala Dosa added to cart" |
| 21 | Sequence | `App→API: GET /menu/foods/f-1/reviews/` · `API→DB: SELECT food_reviews ⋈ users` · `User→Add` · `App→cartProvider` · `pop` |
| 22 | Recommendations | Fix the variant price so it uses `price − discount` before GST, matching `food_pricing`. Reset the selection after Add (N22). Expose dish-review writing; the trigger `food_reviews_allowed` already guards it. |

---

## C12 · Checkout

| # | Item | Detail |
|---|---|---|
| 1 | Screen | CheckoutScreen, `/checkout` |
| 2 | Purpose | Pick an address and payment method, then place the order |
| 3 | Layout | Header: AppBar with back. An address list (radio tiles) with **+ Add new**, or "Add delivery address" when there are none. Payment radios: **Cash on Delivery** / **Pay Online**. A "Note to restaurant" field. An "Apply coupon" field (backend ready via #53/#54; not wired into this screen yet). A bill-summary card. Button **Place order** (enabled only when an address is chosen and the cart has items). |
| 4 | User actions | Choose an address; add an address; choose payment; type a note; enter/apply a coupon code; Place order |
| 5–6 | API | **GET** `/auth/addresses/` (#9); **GET** `/coupons/?restaurant_id=<cart restaurant>` (#53: platform coupons plus that restaurant's own offers); **POST** `/coupons/validate/` (#54, send `restaurant_id` = the cart's restaurant); **POST** `/orders/quote/` (#107, the bill: on load and whenever cart, address or coupon changes); **POST** `/orders/` (#24, with `expected_payable` = the quote's `payable`) |
| 7 | Request | See README §2.5 (`restaurant_id, address_id, payment_method, notes, coupon_code?, items[], idempotency_key`) |
| 8 | Response | `201 {"success":true,"data":{"id":"o-77","order_number":"GRD-1077","status":"placed","subtotal":"240.00","delivery_fee":"30.00","tax_amount":"12.00","discount_amount":"0.00","coupon_code":null,"total_amount":"282.00","payment_method":"cod","payment_status":"pending","delivery_address_text":"12 Beach Rd, Karaikal, Puducherry 609602",…}}` |
| 9 | Backend | **One transaction:** (1) If `idempotency_key` matches an existing order for this customer, return it. (2) Load the restaurant: approved, active, accepting orders and `restaurant_is_open_now` → else 409. (3) The address must belong to the caller; build `delivery_address_text` and copy the lat/lng. (4) For each item, load the food, variant and add-ons; each must belong to this restaurant and be orderable; check the add-on quantity ≤ `max_quantity` and the line quantity is 1–20; `unit_price` = (variant price or `price_after_discount`) + add-ons; `line_total = unit_price × qty`. (5) `subtotal = Σ line_total`; GST from `food_pricing`; delivery fee from the pricing rules. (6) If `coupon_code` is sent, lock and validate it (#54's rules) against `subtotal` and this restaurant (a restaurant's own coupon, `coupons.restaurant_id` set, works only on that restaurant's orders), compute `discount_amount`, and bump `times_used`. (7) `SET LOCAL app.user_id`. (8) INSERT `orders` (status placed, `accept_deadline = now()+5 min`, `total_amount = subtotal + fee + tax - discount_amount`). (9) INSERT `order_items`, `order_item_addons`. (10) The trigger writes the first history row. |
| 10 | Tables | `restaurants`, `business_hours`, `addresses`, `foods`, `food_pricing`, `food_variants`, `food_addons`, `coupons`, `orders`, `order_items`, `order_item_addons`, `order_status_history` |
| 11 | Columns read | `addresses.*` (owner check); `restaurants.approval_status, is_active, is_accepting_orders`; `foods.restaurant_id, is_available, is_in_stock, base_price, discount_amount, gst_rate`; `food_variants.price, is_available, is_in_stock`; `food_addons.price, max_quantity, is_available`; `coupons.*` (when `coupon_code` is sent) |
| 12 | Columns inserted | `orders.customer_id, restaurant_id, delivery_address_id, delivery_address_text, delivery_latitude, delivery_longitude, payment_method, subtotal, delivery_fee, tax_amount, discount_amount, coupon_id, total_amount, notes, accept_deadline, idempotency_key` (`order_number`, `status`, `payment_status` use defaults); `order_items.order_id, food_id, variant_id, food_name, variant_name, quantity, unit_price, line_total, notes`; `order_item_addons.order_item_id, addon_id, addon_name, unit_price, quantity`; `order_status_history.order_id, to_status, changed_by` (trigger) |
| 13 | Columns updated | `coupons.times_used` (+1, only when `coupon_code` is sent and valid) |
| 14 | FKs | `orders → users (RESTRICT), restaurants (RESTRICT), addresses (SET NULL), coupons (SET NULL)`; `order_items → orders (CASCADE), foods/food_variants (SET NULL)`; `order_item_addons → order_items (CASCADE), food_addons (SET NULL)` |
| 15 | Validation | DB: `orders_total_matches` (total = subtotal + fee + tax − discount); `order_items_line_total`; quantity 1–20; lat/lng ranges; unique `(customer_id, idempotency_key)`; a new order must start as `placed`. Coupon: must exist, be active, inside its valid window, under `usage_limit`, and the subtotal must meet `min_order_value` — else 400 `details.code`. |
| 16 | Business rules | Prices are always calculated on the server; never trust the client's totals. The address and item names are copied (snapshots). A coupon's discount is capped by `max_discount_amount` (percentage) or the subtotal (flat). "Pay Online" has **no payment step** today (N8). |
| 17 | Data flow | Place order → POST /orders/ → service transaction → rows + trigger history → Order → cart cleared → `pushReplacement('/orders/o-77')` |
| 18 | Errors | 409 closed or not accepting / 400 item or coupon invalid (incl. `details.code: ["This coupon isn't valid for this restaurant."]` for another restaurant's offer) or total mismatch → SnackBar, stay. A network timeout → retry with the same `idempotency_key`. |
| 19 | Loading | The Place order button spinner; the address list spinner |
| 20 | Success | Order Detail replaces Checkout, so back can't re-submit |
| 21 | Sequence | `App→API: POST /orders/` · `API→DB: BEGIN` · `SELECT restaurant/address/foods FOR SHARE` · `SELECT coupons FOR UPDATE (if coupon_code)` · `INSERT orders` · `trigger→history` · `INSERT order_items, addons` · `COMMIT` · `API→App: 201 Order` · `App→/orders/o-77` |
| 22 | Recommendations | ~~Send an `idempotency_key`~~ (done: one key per attempt, kept for a retry). Add a payment route for online payment (`payments` rows + webhook); until then the server refuses `online` with 400. Show a server-side bill preview before placing the order (the delivery fee and GST appear only on the placed order today). Check the address against `delivery_radius_km` (#13 already hides restaurants out of range when the app sends `lat`/`lng`; #24 doesn't refuse yet). Wire the "Apply coupon" field to #53/#54 and send `coupon_code` on Place order (backend ready; Flutter not built yet). |
| 23 | Status | **Built.** #9, #24 and #107 are real. **Billing (Dec 2026, migration 0011)** replaces the flat `DELIVERY_FEE` and per-dish GST: #107 returns the `Bill` (README §2.5) — item total, packing, restaurant offer, flat 5% food GST (CGST/SGST), the distance-slab delivery fee with 18% GST inside (`delivery_fee_total`, ~straight-line × 1.3), Garuda coupon after GST, round-off to the rupee, `payable`. #107/#24 refuse: minimum order (₹149, `details.items` "Add ₹X more"), address without a map pin or outside the delivery area (`details.address_id`). #24 with a stale `expected_payable` → 409 `price_changed` (re-quote). `Order.bill` is frozen per order (null on older orders, which keep the old lines). Rows 8/9/12/15/22 above describe the pre-0011 maths. |

---

## C13 · Add Address

| # | Item | Detail |
|---|---|---|
| 1 | Screen | AddAddressScreen, `/checkout/add-address` (reached from Checkout and from Address List) |
| 2 | Purpose | Save a new delivery address |
| 3 | Layout | Two steps, like Swiggy/Zomato. **Step 1 · Select location:** full-screen OpenStreetMap with a fixed centre pin, a **Use current location** button, and a bottom card with the area under the pin (title + "city, state PIN") and **Confirm location** (enabled once the pin is the customer's own). **Step 2 · Add address details:** the pinned area with **Change** (back to the map), then House / Flat / Floor no. (required), Apartment / Building (optional), Area / Street / Locality (pre-filled, required), Landmark (optional), City + Pincode, State (pre-filled), "Save address as" Home / Work / Other, **Save address**. Back on step 2 returns to the map. |
| 4 | User actions | Allow location (asked once on open) or drag the map; Confirm location; type the house/flat no. (and building, landmark); check the pre-filled fields; Save |
| 5–6 | API | **POST** `/auth/addresses/` (#10). Map pin → address text uses OpenStreetMap Nominatim's `GET https://nominatim.openstreetmap.org/reverse?format=jsonv2&lat=…&lon=…` directly from the app (third party, not the Garuda API; no token sent). |
| 7 | Request | `{"label":"home","address_line1":"4B, Sea View Apartments","address_line2":"Bharathiar Road, Thalatheru, Landmark: Near the bus stand","city":"Karaikal","state":"Puducherry","pincode":"609602","latitude":10.925400,"longitude":79.838000}`. No house/landmark columns exist, so the app packs them: line 1 = "House, Building", line 2 = "Area, Landmark: …" (`AddressModel.composeLines`). Coordinates are the pin, rounded to 6 decimals for `numeric(9,6)`. |
| 8 | Response | `{"data":{"id":"ad-3","label":"home",…,"is_default":false}}` |
| 9 | Backend | **Built** (`modules/users/`, customers only). Validate → a `0,0` lat/lng pair becomes `NULL` → if it's the user's first address (or `is_default` is sent), clear the old default and set `is_default=true` → INSERT |
| 10 | Tables | `addresses` |
| 11 | Columns read | `addresses.user_id` (count existing) |
| 12 | Columns inserted | `user_id, label, address_line1, address_line2, city, state, pincode, latitude, longitude, is_default` |
| 13 | Columns updated | — |
| 14 | FKs | `addresses.user_id → users` (CASCADE) |
| 15 | Validation | App: house/flat no., area, city and state required; pincode `^\d{4,10}$`. DB: non-blank line 1, city and state; pincode regex; lat/lng ranges; one default per user (partial unique index). |
| 16 | Business rules | Confirm location (and so Save) needs the pin to be the customer's own (GPS fix or a drag), so no address is saved at the default Karaikal centre. Each settled pin (1.2 s debounce, inside Nominatim's 1 request/s policy) replaces area, city, state and a 6-digit pincode; the house no. is filled only when empty (OSM rarely knows it), building and landmark never. A failed lookup is silent: the customer types the area. Location is read once, while in use, never in the background. The server still turns a `0,0` pair into `NULL` (N19). The user's first address becomes the default. Orders copy line 1 + line 2, so the restaurant and rider see the house no. and landmark. |
| 17 | Data flow | Save → POST → INSERT `addresses` → the address is selected in Checkout → pop |
| 18 | Errors | 400 → SnackBar. Location off/denied → red caption (with **Settings** on phones); the map stays draggable. |
| 19 | Loading | Button spinner |
| 20 | Success | Back to the opener, with the new address selected |
| 21 | Sequence | `App→API: POST /auth/addresses/` · `API→DB: INSERT addresses` · `API→App: Address` · `pop` |
| 22 | Recommendations | Give house no. and landmark their own columns if they're ever needed separately. Switch Nominatim to a hosted geocoder before launch. Move the route to `/addresses/new` (N16). |

---

## C14 · Order Detail

| # | Item | Detail |
|---|---|---|
| 1 | Screen | OrderDetailScreen, `/orders/:id` |
| 2 | Purpose | Live tracking, cancellation and rating |
| 3 | Layout | Header: restaurant, `#GRD-1001`, date. A live OpenStreetMap (when `out_for_delivery`): restaurant, drop-off and the rider's pin, with "Rider location updated …" under it. A status timeline (or "This order was cancelled."). A delivery-partner card (the call button is a stub; **chat** opens the C14 Chat screen: bubbles, quick replies "I'm coming down" / "Please call me" / "Leave it at the door" / "Where are you now?", a text box, read-only with a note once the order is finished). Address, items and bill cards. **Cancel order** (when placed or accepted) → D3. A review card when delivered: restaurant stars (required), rider stars (when a rider was assigned), comment, **Submit**. |
| 4 | User actions | Cancel → confirm; rate → Submit; pull to refresh |
| 5–6 | API | **GET** `/orders/{id}/` (#26), every 15 s while active; **GET** `/orders/{id}/tracking/` (#71), every 10 s while out for delivery (the map); Chat: **GET** `/orders/{id}/messages/?after=` (#75) every 4 s while `can_send`, **POST** `/orders/{id}/messages/` (#76); **POST** `/orders/{id}/cancel/` (#27); **POST** `/orders/{id}/review/` (#28) |
| 7 | Request | Cancel `{"reason":"Ordered by mistake"}`; Review `{"rating":5,"delivery_rating":4,"comment":"Hot and on time"}` |
| 8 | Response | `Order` (README §2.5) including `delivery_partner_name`, `delivery_partner_phone`, and a status timeline built from history (designed field `status_history:[{to_status, changed_at}]`) |
| 9 | Backend | **GET:** the order must belong to the caller → join items, restaurant, rider (`delivery_partners ⋈ users`) and `order_status_history`. **Cancel:** `SET LOCAL app.user_id` → check the status is placed or accepted (customer rule) → `UPDATE orders SET status='cancelled', cancellation_reason=$1` → the trigger stamps `cancelled_at`, `cancelled_by` and logs it → if paid online, create a `payment_refunds` row (designed). **Review:** INSERT … `ON CONFLICT (order_id) DO UPDATE` → the trigger checks the order is delivered and belongs to the caller → recompute `restaurants.average_rating, total_reviews` and `delivery_partners.rating_avg`. |
| 10 | Tables | `orders`, `order_items`, `order_item_addons`, `order_status_history`, `restaurants`, `delivery_partners`, `users`, `order_reviews`, `payment_refunds` |
| 11 | Columns read | Every `orders` column the UI shows; `order_status_history.to_status, changed_at`; `users.full_name, phone_number` (rider) |
| 12 | Columns inserted | `order_reviews.order_id, customer_id, rating, delivery_rating, comment`; `order_status_history` (trigger) |
| 13 | Columns updated | `orders.status, cancellation_reason, cancelled_at, cancelled_by`; `restaurants.average_rating, total_reviews`; `delivery_partners.rating_avg` |
| 14 | FKs | `order_reviews.order_id → orders` (PK, CASCADE); `order_status_history.order_id → orders` |
| 15 | Validation | Rating 1–5 and delivery rating 1–5 (CHECK). Review allowed only when delivered and by the order's customer (trigger). The status transition is checked by the trigger. |
| 16 | Business rules | The customer may cancel only while the order is placed or accepted (API rule; the DB also lets admins cancel later stages). One review per order. Once `Order.review` is set, C14 shows **Your rating** (stars + comment) instead of the form, and My Orders shows "You rated ★ n" (else "Rate this order") on delivered orders. |
| 17 | Data flow | Open → GET → timeline → 15 s poll while active. Cancel → POST cancel → UPDATE + trigger → Order(cancelled) → polling stops. Submit → POST review → INSERT + averages → reload #26 (now with `review`) → "Your rating"; My Orders reloads. |
| 18 | Errors | 409 when the order has already moved past accepted → SnackBar and reload. A failed poll stops polling (N23). |
| 19 | Loading | Full spinner first; the Cancel and Submit buttons show spinners |
| 20 | Success | "Order cancelled" / "Review submitted" |
| 21 | Sequence | `App→API: POST /orders/o-1/cancel/` · `API→DB: SET LOCAL app.user_id; UPDATE orders SET status='cancelled' WHERE id AND customer_id AND status IN ('placed','accepted')` · `trigger→history` · `API→App: Order` |
| 22 | Recommendations | Make the rider call button real (`tel:`; needs `url_launcher`, not in this app). ~~Return the timeline from `order_status_history`~~ (done: `status_history`; the app's 4-step tracker doesn't show the times yet). Stop the per-order timers when leaving the screen. |
| 23 | Status | **Built.** #26, #27, #28, the rider chat (#75/#76, polled; no WebSocket client) and the live map (#71, `flutter_map` + `latlong2`, OpenStreetMap tiles) are real. A failed poll keeps the order on screen and retries (N23); a refused cancel reloads the order. No `payment_refunds` row yet: #24 accepts COD only. |

---

## C15 · Edit Profile

| # | Item | Detail |
|---|---|---|
| 1 | Screen | EditProfileScreen, `/profile/edit` |
| 2 | Purpose | Change the name and phone number |
| 3 | Layout | Header: AppBar with back. A form: Full name, Phone (pre-filled). Button **Save changes**. |
| 4 | User actions | Edit; Save |
| 5–6 | API | **PATCH** `/auth/me/` (#8); when the phone changes, first **POST** `/auth/otp/request/` (#1) to the new number |
| 7 | Request | `{"full_name":"Priya Raman","phone_number":"+919876500000","otp":"482913"}` (`otp` only when the number changes) |
| 8 | Response | `User` |
| 9 | Backend | **Built.** Validate → if the phone differs: `otp` required → number not in use → check + consume the newest live `otp_requests` row for the new number (same rules as #2) → `UPDATE users SET full_name, phone_number, is_phone_verified=true WHERE id=caller` |
| 10 | Tables | `users` |
| 11 | Columns read | `users.id` |
| 12 | Columns inserted | — |
| 13 | Columns updated | `full_name, phone_number, updated_at` (trigger) |
| 14 | FKs | — |
| 15 | Validation | Name required; phone `^\+?[1-9]\d{7,14}$` and unique (`users.phone_number UNIQUE`) |
| 16 | Business rules | The phone number is the login identity, so changing it needs an OTP sent to the new number (N14, done) |
| 17 | Data flow | Save → PATCH → UPDATE `users` → `authProvider` refreshed → pop with a SnackBar |
| 18 | Errors | 400 phone in use / wrong or expired OTP → SnackBar. Cancelling the OTP dialog saves nothing. |
| 19 | Loading | Button spinner |
| 20 | Success | "Profile updated" |
| 21 | Sequence | `App→API: PATCH /auth/me/` · `API→DB: UPDATE users` · `API→App: User` · `pop` |
| 22 | Recommendations | ~~Require an OTP for a new phone number~~ done (#1 + `otp` on #8). |

---

## C16 · Address List

| # | Item | Detail |
|---|---|---|
| 1 | Screen | AddressListScreen, `/profile/addresses` |
| 2 | Purpose | Manage saved addresses |
| 3 | Layout | Header: AppBar with **+**. A list of address tiles (the default is marked) with a trash icon. FAB **Add address**. Dialog D4 "Delete address?". Empty state. |
| 4 | User actions | Tap a tile (set it as default); trash → confirm; add |
| 5–6 | API | **GET** `/auth/addresses/` (#9); **PATCH** `/auth/addresses/{id}/` (#11); **DELETE** `/auth/addresses/{id}/` (#12) |
| 7 | Request | PATCH `{"is_default":true}`; DELETE has no body |
| 8 | Response | `Address` / `null` |
| 9 | Backend | **Built** (`modules/users/`, customers only; another user's id → 404). **Set default (one transaction):** `UPDATE addresses SET is_default=false WHERE user_id=caller AND is_default` → `UPDATE … SET is_default=true WHERE id AND user_id=caller`. **Delete:** `DELETE WHERE id AND user_id=caller`; past orders keep their address text. |
| 10 | Tables | `addresses` (`orders.delivery_address_id` becomes NULL on delete) |
| 11 | Columns read | `addresses.*` |
| 12 | Columns inserted | — |
| 13 | Columns updated | `addresses.is_default, updated_at` |
| 14 | FKs | `orders.delivery_address_id → addresses` (ON DELETE SET NULL) |
| 15 | Validation | One default per user (partial unique index), so the old default must be cleared first in the same transaction |
| 16 | Business rules | Only the owner can change or delete an address |
| 17 | Data flow | Tile tap → PATCH → list reload. Trash → D4 → DELETE → tile removed. |
| 18 | Errors | Set default and delete both show a SnackBar on failure; the list keeps its old state (N13, done) |
| 19 | Loading | List spinner |
| 20 | Success | The default mark moves; the tile disappears |
| 21 | Sequence | `App→API: PATCH /auth/addresses/ad-2/` · `API→DB: BEGIN; UPDATE … false; UPDATE … true; COMMIT` · `API→App` |
| 22 | Recommendations | Add an edit-address screen (the datasource already has `updateAddress`). |

---

## C17 · Favorites

| # | Item | Detail |
|---|---|---|
| 1 | Screen | FavoritesScreen, `/favorites` |
| 2 | Purpose | List the customer's saved restaurants |
| 3 | Layout | Header: AppBar with back. A list of restaurant cards with filled hearts. Empty state "No favorites yet". |
| 4 | User actions | Tap a card; tap a heart (remove) |
| 5–6 | API | **GET** `/restaurants/favorites/` (#16); **DELETE** `/restaurants/{id}/favorite/` (#18) |
| 7 | Request | — |
| 8 | Response | `RestaurantCard[]` with `is_favorite:true` |
| 9 | Backend | **Built** (`modules/restaurants/`, customers only, paged). `favorites WHERE user_id=caller ⋈ restaurants ORDER BY favorites.created_at DESC` (only approved, active restaurants; same card as #13); DELETE removes the pair |
| 10 | Tables | `favorites`, `restaurants`, `business_hours` |
| 11 | Columns read | `favorites.created_at`; the `restaurants` card columns |
| 12 | Columns inserted | — |
| 13 | Columns updated | — (DELETE) |
| 14 | FKs | `favorites → users, restaurants` (CASCADE) |
| 15 | Validation | — |
| 16 | Business rules | PK `(user_id, restaurant_id)`, so a pair can't be duplicated |
| 17 | Data flow | Open → GET → list. Heart → DELETE → reload the list. |
| 18 | Errors | Heart failure: SnackBar, the card stays (fixed) |
| 19 | Loading | Spinner |
| 20 | Success | The card disappears |
| 21 | Sequence | `App→API: DELETE /restaurants/r-1/favorite/` · `API→DB: DELETE favorites` · `App→API: GET /restaurants/favorites/` |
| 22 | Recommendations | Keep one favourite-IDs provider that every screen watches |

---

## Customer app: recommendations summary

1. **Order integrity:** server-side pricing, an `idempotency_key`, and blocking closed restaurants (N7).
2. **Payments:** a real gateway flow that writes `payments` and refunds on cancel.
3. **Session hygiene:** clear user-scoped state on logout (N20); make polling robust or replace it with push (N23).
4. **Location:** a real address geocode and a city/location picker. This makes `distance_km` and delivery-radius checks possible.
