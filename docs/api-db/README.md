# Garuda Platform — Screen → API → Database Reference

This reference covers all four apps and the PostgreSQL schema in one place. It has six parts:

| Part | File |
|---|---|
| Shared conventions, API documentation, database mapping, the cross-reference tables and the diagrams | **this file** |
| Customer Mobile App, every screen (C1–C17) | [01_CUSTOMER_APP.md](01_CUSTOMER_APP.md) |
| Restaurant Partner App, every screen (R1–R11) | [02_RESTAURANT_APP.md](02_RESTAURANT_APP.md) |
| Delivery Rider App, every screen (D1–D9) | [03_RIDER_APP.md](03_RIDER_APP.md) |
| Admin Panel, every screen (A1–A8) | [04_ADMIN_APP.md](04_ADMIN_APP.md) |

## Sources and how sure each part is

| Source | Used for |
|---|---|
| `MOBILE_CUSTOMER_APP_SCREEN_FLOW.md`, `RESTAURANT_APP_SCREEN_FLOW.md`, `DELIVERY_APP_SCREEN_FLOW.md`, `ADMIN_APP_SCREEN_FLOW.md` | The screens, buttons, form rules and which call each screen makes |
| `DATABASE_SCHEMA_UPDATED.sql` | Tables, columns, constraints, triggers and views |
| The old Flutter network layer in git (`e076c9d^`: `api_constants.dart`, `api_response.dart`, `auth_interceptor.dart`) | Base URL, envelope, error format, token refresh |

**Confidence labels used in every file:**
- **Verified:** taken directly from the app code (as recorded in the screen-flow documents) or from the schema.
- **Designed:** the request body or service steps a new backend must use to satisfy both the app and the schema. Where the old Django code is gone, this is the contract to build, not a record of past behaviour.
- **Proposed:** no endpoint has ever existed for it (the rider gigs). The address is a suggestion.

Today all four apps run on in-memory mock data (`core/mock/mock_db.dart`). None of this has been run against a server.

---

## 1. Shared conventions

### 1.1 Transport

| Item | Value |
|---|---|
| Base URL | `{host}/api/v1` (old default `http://localhost:8000/api/v1` on web, `http://10.0.2.2:8000/api/v1` on the Android emulator) |
| Authentication | `Authorization: Bearer <access>` on every call except OTP request/verify, login, register and token refresh |
| Token refresh | On a `401` the app calls `POST /auth/token/refresh/` with `{refresh}`, then retries the original request once. Concurrent 401s share one refresh. |
| Timeouts | Connect 15 s, send 20 s, receive 20 s |
| Content type | `application/json` |
| Time zone | All timestamps are ISO-8601 UTC. "Today" is computed in `Asia/Kolkata`. |
| Money | Strings or numbers with 2 decimals, INR (`numeric(10,2)`) |

### 1.2 Response envelope (verified)

```json
// single object
{ "success": true, "data": { ... } }

// paginated list
{ "success": true, "data": [ ... ], "meta": { "count": 42, "next": "…?page=2", "previous": null } }

// error
{ "success": false, "error": { "code": "validation_error", "message": "Phone number already in use.", "details": { "phone_number": ["Already in use."] } } }
```

The apps read `data` and `meta`. On an error they show `error.message` in a SnackBar. On register they also show `error.details.<field>` under the matching form field.

### 1.3 Error codes the service layer should return (designed)

| HTTP | `error.code` | When | App behaviour |
|---|---|---|---|
| 400 | `validation_error` | The request fails a serializer rule or a DB `CHECK` / `UNIQUE` constraint (map `23514` and `23505` to this) | SnackBar, plus field errors where the form has them |
| 401 | `not_authenticated` / `token_expired` | Missing or expired access token | Silent refresh, then retry; if the refresh fails, log out → Login |
| 403 | `permission_denied` | Wrong role, not the owner, or account inactive | SnackBar |
| 404 | `not_found` | The id doesn't exist or isn't visible to this user | SnackBar or "not found" state |
| 409 | `conflict` | Invalid status transition (`orders_status_change` raises), order already claimed, shift full | SnackBar, then reload |
| 409 | `cash_limit` | #41: the rider holds too much COD cash to accept another cash order (§2.13) | Show the server's message (dialog or SnackBar) |
| 429 | `throttled` | OTP resend or login rate limit | SnackBar |
| 500 | `server_error` | Anything unexpected | SnackBar with "Try again" |

### 1.4 How every write runs (designed)

```text
App ── HTTPS + Bearer ──► API view
  1. Authenticate the token          → users row (is_active must be true)
  2. Authorise                       → role check + ownership check
  3. Validate the body               → same rules as the DB constraints, for friendly messages
  4. BEGIN
     SET LOCAL app.user_id = '<caller uuid>'   -- the order-status trigger records this as the actor
     INSERT / UPDATE …                          -- DB constraints and triggers are the final guard
  5. COMMIT
  6. Serialize                       → { success, data }
```

`app.user_id` must be set inside the same transaction as any `orders.status` change. Otherwise `order_status_history.changed_by` and `orders.cancelled_by` are left `NULL`.

### 1.5 UI conventions shared by every app (verified)

- **Loading:** the first load shows a centred spinner. A refresh keeps the old data on screen, except where noted (Admin Dashboard, Rider Profile).
- **Error:** an `ErrorView` with a **Try again** button when there is no cached data, otherwise a SnackBar.
- **Buttons:** an `AppButton` shows a spinner and is disabled while its request runs.
- **Pull to refresh** is on every list screen unless stated.
- **Navigation:** GoRouter. A global `redirect` handles auth (and the restaurant or rider-profile gate), and `StatefulShellRoute.indexedStack` keeps each tab's state.

---

## 2. API documentation

All 52 endpoints the four apps call, plus the 4 gig endpoints P1–P4 (proposed at first, now built), plus
13 more added for commission tracking, admin coupons/banners and banner image uploads (#53–#65), plus
#66 (`/auth/firebase/`, the customer app's Firebase Phone Auth login), plus #67–#69 (Razorpay online
payments, proposed at first as #24's P6, now built), plus #93 (rider earnings), #98 (restaurant earnings) and #94–#97
(in-app notifications, §2.12), plus #99–#106 (Garuda Partner offers, analytics, payout account and ledger, delivery
radius; §2.6), plus the restaurant and rider
documents endpoints (built on a separate branch, also numbered #53–#61; see the note in §2.6). **App** column: C = customer,
R = restaurant, D = rider, A = admin.

### 2.1 Auth and account

| # | Method | Endpoint | App | Request body / query | Response `data` |
|---|---|---|---|---|---|
| 1 | POST | `/auth/otp/request/` | C | `{ "phone_number": "+919876543210" }` | `{ "is_new_user": true }`. No longer used for login (see #66) — only Edit Profile (#8) still calls this, to verify a *new* number. |
| 2 | POST | `/auth/otp/verify/` | C | `{ "phone_number", "otp": "482913", "full_name"? }` | `{ "user": User, "access", "refresh" }`. Superseded by #66 for login (full replacement, Dec 2026); left in place, unused by any current app build. |
| 3 | POST | `/auth/register/` | R, D | `{ "email", "phone_number", "full_name", "password", "role": "restaurant_owner" \| "delivery_partner" }` | `{ "user", "access", "refresh" }` |
| 4 | POST | `/auth/login/` | R, D, A | `{ "email", "password", "role"? }` | `{ "user", "access", "refresh" }`. Optional `role` (`restaurant_owner` / `delivery_partner` / `admin`): if the account has another role → 403 `permission_denied`, no tokens. Checked after the password, so a wrong password is still 401. R sends `"restaurant_owner"`, A sends `"admin"`. |
| 5 | POST | `/auth/token/refresh/` | all | `{ "refresh" }` | `{ "access", "refresh" }` |
| 6 | POST | `/auth/logout/` | all | `{ "refresh" }` | `null` |
| 7 | GET | `/auth/me/` | all | — | `User` |
| 8 | PATCH | `/auth/me/` | C, D | `{ "full_name", "phone_number", "otp"?, "gender"? }` | `User`. `gender` (`male` \| `female` \| `other`) is optional and only changes when sent. A **different** `phone_number` needs `otp`: the code #1 sent to the new number (checked like #2: attempts, expiry, single use). Missing → 400 `details.otp`; number taken → 400 `details.phone_number`. |
| 66 | POST | `/auth/firebase/` | C, D, R | `{ "id_token", "full_name"?, "role"?: "customer" \| "delivery_partner" \| "restaurant_owner", "gender"?: "male" \| "female" \| "other", "terms_version"?: "1.0" }` | `{ "user": User, "access", "refresh" }`. **Terms acceptance (Dec 2026, migration 0013):** `terms_version` (`^[0-9A-Za-z.-]{1,20}$`) is the version the user just accepted on the app's agreement card; the server records it in `terms_acceptances` (user, `customer_terms` / `pilot_terms` / `partner_terms` by `role`, version, IP, time) in the same transaction as the sign-in. Append-only, once per user + document + version (repeats are a no-op); omitted = nothing recorded. **Garuda Partner (R, Dec 2026)** sends `"role": "restaurant_owner"` and gets exactly the Pilot rules below: unknown number without `full_name` → 404 `not_found` ("No Garuda Partner account for this number. Please register first."); with `full_name` → creates a `restaurant_owner` user with no email/password (migration 0009) plus a `welcome` notification ("Welcome to Garuda Partner" / "Set up your restaurant to start receiving orders."); another role's number → 403 "This number is registered with a different Garuda account."; an owner registered by email (#3) can also sign in here when the stored phone matches exactly, and keeps using #4. **Garuda Pilot (D, Dec 2026)** sends `"role": "delivery_partner"` (default `"customer"`): unknown number **without** `full_name` → **404 `not_found`** ("No Garuda Pilot account for this number. Please register first.", the app shows "Register here"); unknown number **with** `full_name` → creates a `delivery_partner` user (no email/password, allowed since migration 0008, `gender` saved) plus a `welcome` notification; a number that belongs to another role → 403 `permission_denied` ("This number is registered with a different Garuda account."; from the customer app the message stays "This number belongs to a partner account."); deactivated → 403. `gender` also fills an existing account's gender once when it was never set. The phone match is exact (the token's E.164 `+91…`), so a rider registered by email with a phone stored without `+91` won't match. Customer login/registration: the app signs in with the Firebase Phone Auth SDK client-side (SMS send+verify happens entirely on-device), then exchanges the resulting Firebase ID token here. The server verifies the token (`firebase-admin`), reads the `phone_number` claim, and creates/finds the `users` row — same shape and same JWT issuance as the old #2. `full_name` only matters for a brand-new number. Invalid/expired/revoked token → 401 `not_authenticated`. |
| 77 | POST | `/auth/password/forgot/` | R, D, A | `{ "email", "role"? }` | `null`, always (never reveals whether the email has an account). An active partner/admin account (matching `role` when sent) gets a 6-digit code by email (Resend), valid 10 min, stored hashed in Redis (no table); a new request replaces the old code. Limits: 10/h per IP, 3 per 15 min per email, fail closed without Redis. Without `RESEND_API_KEY` the code is logged as `DEV password reset code for <email>: <code>` (non-production only) |
| 78 | POST | `/auth/password/reset/` | R, D, A | `{ "email", "code": "123456", "new_password" (8–128), "role"? }` | `null`. Wrong code → 400 with `details.code`; 5 wrong tries kill the code; expired/unknown → 400. Success sets the password and revokes every refresh token (signed out everywhere); the code works once |

`User` = `{ id, email, phone_number, full_name, role, profile_image_url, gender, is_phone_verified, is_email_verified, is_active, created_at }` (`gender`: `male` \| `female` \| `other` \| `null`, migration 0008)

### 2.2 Customer addresses

| # | Method | Endpoint | Request | Response `data` |
|---|---|---|---|---|
| 9 | GET | `/auth/addresses/` | — | `Address[]` |
| 10 | POST | `/auth/addresses/` | `{ label, address_line1, address_line2?, city, state, pincode, latitude?, longitude?, is_default? }` | `Address` |
| 11 | PATCH | `/auth/addresses/{id}/` | `{ "is_default": true }` (the app sends only this) | `Address` |
| 12 | DELETE | `/auth/addresses/{id}/` | — | `null` |
| 122 | GET | `/auth/addresses/geocode/?lat=&lng=` | — | `{ title, house_number, area, city, state, pincode }` or `null` (nothing there). Customer only. Google Geocoding API on the server (`GOOGLE_MAPS_API_KEY`), cached in Redis per ~11 m cell for 30 days; `title` = neighbourhood / sublocality / village, else the road. No key → 503 `not_configured`, Google failing → 502 `upstream_error`: the customer app then asks OpenStreetMap Nominatim directly. 120 per hour per IP |

`Address` = `{ id, label: home|work|other, address_line1, address_line2, city, state, pincode, latitude, longitude, is_default }`

### 2.3 Restaurants (customer side)

| # | Method | Endpoint | Request | Response `data` |
|---|---|---|---|---|
| 13 | GET | `/restaurants/` | `?page&search&category&cuisine&city&lat&lng&only_open&veg` | `RestaurantCard[]` + `meta`. With `lat`+`lng` it also hides restaurants that wouldn't deliver there: the bill's **estimated road distance** (haversine metres × 1.3, rounded; see #107) must be ≤ min(`delivery_radius_km` × 1000 (#106, NULL = ignored), the last delivery slab's `max_distance_m`). `distance_km` on the card stays the straight-line distance. Without `lat`/`lng` no distance filter applies Also limited to `CUSTOMER_EXPLORE_KM` (default 20, straight line) of `lat`/`lng` (0017-era setting, no migration). |
| 14 | GET | `/restaurants/categories/` | — | `[{ id, slug, name, icon_url }]`: every category (seeded by migration 0007), always shown. #13's `?category=<slug>` matches restaurants an admin linked via #87 **or** with a dish name / cuisine tag containing one of the category's keywords (`CATEGORY_KEYWORDS` in `modules/restaurants/service.py`, e.g. `tiffin` → dosa, idli, pongal, poori…) |
| 15 | GET | `/restaurants/{id}/` | — | `RestaurantCard` + `business_hours[]`, `description`, `delivery_radius_km` (decimal string like `"5.0"`, or `null` = no limit) |
| 16 | GET | `/restaurants/favorites/` | — | `RestaurantCard[]` |
| 17 | POST | `/restaurants/{id}/favorite/` | — | `{ "is_favorite": true }` |
| 18 | DELETE | `/restaurants/{id}/favorite/` | — | `{ "is_favorite": false }` |

`RestaurantCard` = `{ id, name, cover_image_url, primary_image_url, images[], cuisine_tags[], categories[], address_line, city, avg_prep_time_minutes, average_rating, total_reviews, display_status, is_open_now, distance_km, is_favorite }`

### 2.4 Menu

| # | Method | Endpoint | App | Request | Response `data` |
|---|---|---|---|---|---|
| 19 | GET | `/menu/restaurants/{id}/menu/` | C | — | `{ restaurant_id, categories:[{ id, name, sort_order, foods: Food[] }], uncategorized: Food[] }` |
| 20 | GET | `/menu/foods/{id}/reviews/` | C | — | `[{ id, user_name, rating, comment, created_at }]` |
| 21 | GET | `/menu/restaurants/{id}/foods/` | R | — | `Food[]` (owner view) |
| 22 | POST | `/menu/restaurants/{id}/foods/` | R | `{ name, base_price, food_type }` | `Food` |
| 23 | PATCH | `/menu/restaurants/{id}/foods/{foodId}/availability/` | R | `{ "is_available": false }` | `Food` |
| 126 | PATCH | `/menu/restaurants/{id}/foods/{foodId}/` | R | `{ name?, base_price?, food_type?, description? }` (only the fields sent change; `description: ""`/`null` clears it) | `Food`. Same rules as #22; `base_price` must stay above an admin-set `discount_amount` (400 `details.base_price`). Not this owner's dish → 404. The Partner app takes whole rupees (1–9999) and offers veg/vegan from the Veg tab, non_veg/egg from Non-Veg |
| 85 | POST | `/menu/restaurants/{id}/foods/{foodId}/image/` | R | multipart `file` (PNG/JPEG/WEBP/GIF, ≤5 MB) | `Food` (owner view) with the new `image_url`. Uploads to Supabase Storage's public `foods` bucket (`<restaurant_id>/<food_id>-<random>.<ext>`, auto-created on first use). Another owner's restaurant or a dish not in it → 404 |
| 79 | GET | `/menu/admin/restaurants/{id}/foods/` | A | — | `AdminMenu` = `{ restaurant_id, restaurant_name, categories:[{ id, name, sort_order }], foods: AdminFood[] }`. Any restaurant, any approval status; every dish, available or not |
| 80 | POST | `/menu/admin/restaurants/{id}/foods/` | A | `{ name, base_price, discount_amount?=0, gst_rate?=5, food_type?="veg", description?, category_id?, is_available?=true, is_bestseller?=false }` | `AdminFood` (201). `discount_amount < base_price`, `gst_rate` 0–28, `category_id` must belong to the restaurant (else 400 `details.category_id`). Audited (`food.create`) |
| 81 | PATCH | `/menu/admin/foods/{foodId}/` | A | any of #80's fields plus `is_in_stock`; `category_id: null` removes the category | `AdminFood`. Only sent fields change; the discount must stay below the (new or saved) price (400 `details.discount_amount`). Audited (`food.update`, old and new values) |
| 82 | DELETE | `/menu/admin/foods/{foodId}/` | A | — | `null`. Hard delete; variants, add-ons and dish reviews cascade, past `order_items` keep their copied name/price (`food_id` → NULL). Audited (`food.delete`) |
| 83 | POST | `/menu/admin/foods/{foodId}/image/` | A | multipart `file` (PNG/JPEG/WEBP/GIF, ≤5 MB) | `AdminFood` with the new `image_url` (same bucket and path scheme as #85). Audited (`food.image`, old and new URL) |
| 84 | POST | `/menu/admin/restaurants/{id}/categories/` | A | `{ name }` (1–100 chars) | `{ id, name, sort_order }` (201), appended last. Same name (case-insensitive) in the restaurant → 409. Audited (`menu_category.create`) |

`AdminFood` = `{ id, restaurant_id, category_id, name, description, image_url, food_type, base_price, discount_amount, gst_rate, is_available, is_in_stock, is_bestseller, sort_order, average_rating, total_reviews, updated_at }`. Replaced photos stay in storage (`# ponytail:` cleanup job if it grows).

`Food` = `{ id, name, description, image_url, primary_image_url, food_type, base_price, gst_rate, pricing:{ unit_price, discount_amount, price_after_discount, gst_rate, gst_amount, final_price }, is_available, is_in_stock, is_bestseller, is_orderable, calories, preparation_time_minutes, average_rating, total_reviews, variants:[{ id, name, price, is_default, is_available, is_in_stock, is_orderable }], addons:[{ id, name, price, is_available, max_quantity }] }`

### 2.5 Orders

| # | Method | Endpoint | App | Request | Response `data` |
|---|---|---|---|---|---|
| 107 | POST | `/orders/quote/` | C | #24's body without `payment_method`/`notes`/`idempotency_key`/`expected_payable`: `{ restaurant_id, address_id, items:[…], coupon_code? }` | `Bill`. Priced exactly as #24 would charge right now; writes nothing (a coupon is checked, not used). Same errors as #24. Rate limit 60/min per IP |
| 24 | POST | `/orders/` | C | see below | `Order` |
| 25 | GET | `/orders/` | C | `?page` | `Order[]` + `meta` |
| 26 | GET | `/orders/{id}/` | C | — | `Order` |
| 27 | POST | `/orders/{id}/cancel/` | C | `{ "reason"? }` | `Order` |
| 28 | POST | `/orders/{id}/review/` | C | `{ rating, delivery_rating?, comment? }` | `null` |
| 29 | GET | `/orders/restaurant-orders/` | R | `?page&page_size` (the app asks for 100) | `Order[]` + `meta` (with `customer_name`, `customer_phone`, `accept_deadline`) |
| 71 | GET | `/orders/{id}/tracking/` | C, D | — | `OrderTracking`. The order's customer or its assigned rider; anyone else → 404. Polled by C14 every 10 s while out for delivery |
| 75 | GET | `/orders/{id}/messages/` | C, D | `?after=<message id>` (optional polling cursor) | `OrderChat`. Chat between the order's customer and its assigned rider; anyone else → 404 (other roles 403). Oldest first, max 200 per call; polled every 4 s while `can_send` |
| 76 | POST | `/orders/{id}/messages/` | C, D | `{ "body": "…" }` (1–500 chars after trimming) | `OrderMessage` (201). Only while a rider is assigned and the order is `ready_for_pickup`/`out_for_delivery`, else 409 `conflict`. Rate limit 30/min per IP. Pushes `{ "type": "chat_message", id }` on `/ws/orders/{id}` after commit |
| 30 | PATCH | `/orders/{id}/status/` | R | `{ "status": "accepted", "prep_time_minutes": 20 }`; reject: `{ "status": "cancelled", "reason"? }` | `Order` |

Place-order request (`POST /orders/`):
```json
{
  "restaurant_id": "8b1c…",
  "address_id": "f02a…",
  "payment_method": "cod",
  "notes": "Less spicy please",
  "coupon_code": "WELCOME10",
  "idempotency_key": "6f3e…",
  "expected_payable": "235.00",
  "items": [
    { "food_id": "a1…", "variant_id": "v2…", "quantity": 2,
      "addon_quantities": { "ad9…": 1 }, "notes": "No onion" }
  ]
}
```
`idempotency_key` is **built**: the app sends one per attempt; a retry with the same key returns the first order (200, not 201).
#24 is **built**. The server prices every line from the DB: unit = (variant `price` or `food_pricing.price_after_discount`) + add-ons. Since migration 0011 the whole bill comes from one function shared with #107 (`app/modules/orders/billing.py`, a port of food_backend's `billing.py`, fee mode **all-in**; integer paise inside, half-up rounding):

- **Distance** = restaurant pin → the address's pin, straight-line (haversine) metres × 1.3, rounded (an estimate; no maps API). Address without a pin → 400 `details.address_id` `["Set this address's location on the map first."]`. Further than the last slab, or than the restaurant's `delivery_radius_km` when that is shorter → 400 `details.address_id` `["Sorry, this restaurant doesn't deliver to this address."]`.
- **Minimum order**: item total < `billing_settings.minimum_order` (0 since migration 0018, which replaced the ₹149 minimum with a small-order fee; was ₹149) → 400 `details.items` `["Minimum order is ₹149. Add ₹49 more."]`.
- **Coupons**: a coupon with `restaurant_id` is the restaurant's offer → `restaurant_discount` (before GST, lowers the restaurant's payout). A platform coupon (`restaurant_id` NULL) → `platform_discount` (after GST, Garuda pays it; payout unaffected). Amount and checks as #54 (`min_order_value` against the item total); errors 400 `details.code`.
- **Bill**: `food_taxable` = item total + `restaurants.packing_charge` − restaurant offer; `food_gst` = 5% (admin-editable, flat: `foods.gst_rate` is no longer used) of that; `delivery_fee_total` = the slab fee for the distance, GST **inside** (`delivery_fee` = fee ÷ 1.18, `delivery_gst` = the rest); `platform_fee` = `billing_settings.platform_fee` (₹5) on every order and `small_order_fee` = `billing_settings.small_order_fee` (₹10) when the item total is below `small_order_below` (₹149), both GST **inside** at the service rate (`fees_gst` = the GST in both; migration 0018); `total` = food_taxable + food GST + delivery fee total + platform fee + small-order fee − platform coupon; `payable` = `total` rounded to the nearest rupee (half up), `round_off` = the difference (−0.50…+0.49). GST is shown as CGST + SGST halves (odd paisa to SGST). No tips; no peak/rain surcharge (not built).
- **Restaurant**: `commission_amount` = food_taxable × the restaurant's rate; `commission_gst` = 18% of that; `restaurant_payout` = food_taxable − both.
- **Rider**: `rider_pay` = the slab's `rider_pay` for the same distance (migration 0018: 0–2 km ₹22 … 10–12 km ₹78, 12–20 km ₹100); a slab without one falls back to ₹20 base + ₹6/km beyond 2 km (admin-editable).
- **Frozen on the order**: `subtotal` = item total, `packing_charge`, `delivery_fee` = delivery before GST, `extra_fees` = platform + small-order fee before GST (0018), `tax_amount` = food GST + delivery GST + the fees' GST, `discount_amount` = restaurant offer + platform coupon, `round_off`, `total_amount` = payable (`orders_total_matches` = subtotal + packing_charge + delivery_fee + extra_fees + tax_amount − discount_amount + round_off), plus `distance_m`, `bill` (the `Bill` JSON), `rates_used` (rates, slabs, commission %, packing, radius used), `commission_amount`, `commission_gst`, `restaurant_payout`, `rider_pay`. Changing rates later never changes a placed order.
- **`expected_payable`** (optional, decimal string): the `payable` the customer saw on #107. If it differs from the server's → **409 `price_changed`** ("The price has changed. Please check the new bill."), no order is created and the coupon isn't used; the app re-quotes. An idempotent retry still returns the existing order first.

A dish with sizes needs a `variant_id`. `payment_method: "online"` is accepted and priced the same way as `"cod"`; see §2.9 (#67-69) for how it actually gets paid.

`Bill` (#107, and `Order.bill`) = `{ distance_km: "3.4", item_total, packing_charge, restaurant_discount, food_taxable, food_gst, food_cgst, food_sgst, food_gst_percent: "5.00", delivery_fee_total, delivery_fee, delivery_gst, delivery_cgst, delivery_sgst, service_gst_percent: "18.00", platform_fee, small_order_fee, small_order_below, fees_gst, platform_discount, coupon_code: "WELCOME10"|null, total, round_off, payable }`. Every amount is a decimal string in rupees; `distance_km` has one decimal. Example (₹200 of food, ₹10 packing, a ₹10 restaurant offer, 0.7 km): food_taxable 200.00, food_gst 10.00, delivery_fee_total 25.00 (= 21.19 + 3.81), total 235.00, round_off 0.00, payable 235.00. Bills frozen before migration 0018 have no `platform_fee`/`small_order_fee`/`small_order_below`/`fees_gst`: read them as 0.

#26 also returns `status_history:[{ to_status, changed_at }]` (built from `order_status_history`; lists leave it `[]`). #27 works only while `placed`/`accepted` (else 409). #28 needs a delivered order (else 409), replaces the one review per order, ignores `delivery_rating` when no rider was assigned, and recomputes `restaurants.average_rating/total_reviews` and `delivery_partners.rating_avg`.

`Order` = `{ id, order_number:"GRD-1001", restaurant_id, restaurant_name, restaurant_image_url, restaurant_address, restaurant_latitude, restaurant_longitude, items:[{ id, food_name, variant_name, addon_names[], quantity, unit_price, line_total, notes }], delivery_address_text, status, payment_status, payment_method, subtotal, delivery_fee, tax_amount, discount_amount, coupon_code, total_amount, notes, created_at, accept_deadline, estimated_prep_minutes, estimated_delivery_at, delivery_partner_name, delivery_partner_phone, customer_name, customer_phone, review, bill, packing_charge, round_off, restaurant_payout, commission_amount, commission_gst, rider_pay, rider_arrived_at, picked_up_at, pickup_code }`. Phones on finished orders (`delivered`/`cancelled`): for everyone but the admin, `customer_phone` and `delivery_partner_phone` come masked as `"+91 ******4457"` (country code + last 4), and `customer_phone` is `null` for the rider; after an order is over the customer, restaurant and Pilot contact Garuda support instead. `restaurant_address` (address line + city) and `restaurant_latitude`/`restaurant_longitude` are the pickup point (public restaurant info; the Pilot's New Order card and map). Pickup handover (migration 0015): `rider_arrived_at` (#124) and `picked_up_at` (#125) for everyone who can see the order; `pickup_code` only for the **restaurant owner** and admin, and only while the order is `ready_for_pickup` with a rider assigned (else `null`). `review` = `{ rating, delivery_rating, comment, updated_at }` once the customer has rated the order (#28), else `null`; C14 shows it instead of the rating form. Billing fields (migration 0011): `bill` = `Bill` (null on orders placed before 0011), visible to every role that can see the order; `packing_charge`, `round_off` always (`"0.00"` on older orders); `restaurant_payout`, `commission_amount`, `commission_gst` only for the **restaurant owner** (#29/#30) and admin, `null` for customers and riders (and on older orders); `rider_pay` only for the **rider** (#40–#43) and admin, `null` for customers and restaurants; on older orders it falls back to `delivery_fee`.
`OrderTracking` (#71) = `{ order_id, status, restaurant:{ latitude, longitude }, delivery:{ latitude, longitude } | null, rider:{ latitude, longitude, heading, recorded_at } | null }`. Coordinates are decimal strings (numeric(9,6)). `delivery` is null for addresses saved without coordinates; `rider` is set only while `out_for_delivery` and after the rider's first #70 point. The same point is pushed live on `/ws/orders/{id}` as `{ "type": "rider_location", latitude, longitude, heading, recorded_at }`.
`OrderChat` (#75) = `{ order_id, status, can_send, messages: OrderMessage[] }`; `OrderMessage` = `{ id, sender_role: "customer"|"delivery_partner", body, created_at, is_mine }`. `can_send` is false before a rider is assigned and once the order is delivered or cancelled; the history stays readable. `is_mine` is computed for the caller, so the apps never need their own user id. Table `order_messages` (migration 0006).

### 2.6 Restaurant management (partner)

| # | Method | Endpoint | Request | Response `data` |
|---|---|---|---|---|
| 31 | GET | `/restaurants/mine/` | — | `OwnerRestaurant[]` (the app uses item 0) |
| 32 | POST | `/restaurants/` | `{ name, description?, address_line, city, latitude, longitude, pan_number, fssai_number, shop_license_number, gst_number? }` | `OwnerRestaurant`. Also saves default business hours, 09:00–23:00 every day (migration 0016 gave the same to restaurants that had none), so a new restaurant isn't shown Closed all week |
| 33 | GET | `/restaurants/{id}/dashboard/` | — | `{ restaurant_name, display_status, today_orders_count, pending_orders_count, completed_orders_count, cancellation_rate_percent, rating, today_sales, average_order_value }` |
| 34 | PATCH | `/restaurants/{id}/status/` | `{ "is_accepting_orders": true }` | `OwnerRestaurant` |
| 98 | GET | `/restaurants/{id}/earnings/` | `?period=today\|week\|month` (default `today`; anything else → 400 `validation_error`, `details.period`) | `RestaurantEarnings`. Owner only; another owner's (or an unknown) id → 404. Same windows as #93 (Asia/Kolkata, on `orders.delivered_at`, delivered orders only) |
| 72 | PATCH | `/restaurants/{id}/location/` | `{ address_line, city, latitude, longitude }` (same rules as #32) | `OwnerRestaurant`. R10 Settings → Restaurant location; owner-only (another owner's id → 404). No re-approval needed |
| 35 | GET | `/restaurants/{id}/business-hours/` | — | `[{ day_of_week, opening_time:"09:00:00", closing_time, is_closed }]` |
| 36 | **PUT** | `/restaurants/{id}/business-hours/` | `{ "entries": [ 7 × { day_of_week, opening_time, closing_time, is_closed } ] }` | same as 35 Saving here also deletes the restaurant's meal slots (#129), so an older Partner app switches it back to per-day hours |
| 63 | PATCH | `/restaurants/{id}/commission/` (A) | `{ "commission_rate_percent": 12.5, "packing_charge"?: "10.00" }` | admin-restaurant row (§2.8), with the new rate (and packing charge) |
| 64 | GET | `/restaurants/admin/top/` (A) | `?limit` (default 5) | `TopRestaurant[]` — A1 Dashboard "Top Performing Partners" |
| 53 | GET | `/restaurants/{id}/documents/` | — | `RestaurantDocument[]` (FSSAI, PAN, GSTIN; another owner's id → 404) |
| 54 | POST | `/restaurants/{id}/documents/` | **multipart/form-data**: `document_type` (`fssai_license` \| `pan_card` \| `gstin_certificate`), `document_number`, `expiry_date` (`YYYY-MM-DD`, FSSAI only, must be in the future), `file` (PDF/JPG/PNG, ≤ 5 MB) | `RestaurantDocument` (201). Same type again replaces the file and goes back to `pending` |
| 99 | GET | `/restaurants/{id}/coupons/` | — | `Coupon[]` (§2.10): the restaurant's own offers, active or not, newest first |
| 100 | POST | `/restaurants/{id}/coupons/` | `{ code, description?, discount_type: "percentage"\|"flat", discount_value, max_discount_amount?, min_order_value? (default 0), usage_limit?, valid_from?, valid_until? }` (same rules as #56) | `Coupon` (201) with `restaurant_id` = `{id}`. Code already used anywhere (platform or another restaurant; case-insensitive) → 400 `validation_error`, `details.code`. Allowed before admin approval |
| 101 | PATCH | `/restaurants/{id}/coupons/{couponId}/` | any of `{ description, is_active, valid_until, usage_limit, min_order_value, max_discount_amount }` (`null` clears the nullable ones; `is_active`/`min_order_value` can't be null) | `Coupon`. Another restaurant's or a platform coupon → 404. `valid_until` not after the stored `valid_from` → 400 `details.valid_until` |
| 102 | GET | `/restaurants/{id}/analytics/` | `?range=7d\|30d\|90d` (default `7d`; else 400 `details.range`) | `RestaurantAnalytics` |
| 103 | GET | `/restaurants/{id}/bank-account/` | — | `RestaurantBankAccount` or `null` when none is saved |
| 104 | **PUT** | `/restaurants/{id}/bank-account/` | `{ account_holder_name, account_number (9–18 digits, spaces dropped), ifsc_code (AAAA0XXXXXX, any case), bank_name? }` | `RestaurantBankAccount` (same rules as the rider's #60; replaces the previous account) |
| 105 | GET | `/restaurants/{id}/payouts/` | `?page&page_size` | `PayoutRow[]` + `meta`, newest delivered first |
| 106 | PATCH | `/restaurants/{id}/delivery-radius/` | `{ "delivery_radius_km": 5 }` (1–30, one decimal place; `null` = no limit; the key is required) | `OwnerRestaurant` |
| 128 | GET | `/restaurants/{id}/schedule/` | — | `{ uses_slots, open_days:[0..6], slots:[4 × { slot, name, opening_time, closing_time, is_enabled }] }` (migration 0019). Slots: 0 Breakfast, 1 Lunch, 2 Evening, 3 Dinner, the same times every open day; `closing_time` `"00:00:00"` = midnight. `uses_slots: false` = still on per-day hours (#35); `slots` are then the defaults 07:00–11:00, 11:30–15:30, 15:30–19:00, 19:00–23:00 and `open_days` the days #35 has open |
| 129 | PUT | `/restaurants/{id}/schedule/` | `{ "open_days": [0,1,2,3,4,5,6], "slots": [4 × { slot, opening_time, closing_time, is_enabled }] }` | same as 128. Each slot 0–3 once; at least one enabled (400 "Turn on at least one time slot."); closing after opening or `00:00`. Also rewrites `business_hours` (closed = not in `open_days`; span = first enabled opening → last closing) for older apps and #15. `restaurant_is_open_now` then needs an open weekday **and** an enabled slot around now |
| 130 | GET | `/restaurants/{id}/special-days/` | — | `[{ day:"2027-01-14", is_closed, opening_time, closing_time, note }]` from today (Asia/Kolkata), soonest first, max 100. Holiday Schedule = `is_closed: true`; Special Timings = open with other hours |
| 131 | PUT | `/restaurants/{id}/special-days/{day}/` | `{ "is_closed": true, "note": "Pongal" }` or `{ "is_closed": false, "opening_time": "10:00:00", "closing_time": "14:00:00", "note": null }` | the saved row (upsert). Today up to 365 days ahead (400 `details.day`). That date's row replaces the usual hours/slots |
| 132 | DELETE | `/restaurants/{id}/special-days/{day}/` | — | `{ "deleted": true }`; no row → 404 |
| 133 | PATCH | `/restaurants/{id}/pause/` | `{ "busy_minutes": 30 }` (5–240; `null` ends Busy Mode) and/or `{ "closed_until": "2027-01-05T09:00:00+05:30" }` (after now, ≤ 90 days; `null` reopens). Only the keys sent change; neither → 400 | `OwnerRestaurant`. Either keeps `restaurant_is_open_now` false (customers see Closed, #24 refuses) until the time passes; nothing has to clear it |

`OwnerRestaurant` = `{ id, name, cover_image_url, address_line, city, latitude, longitude, average_rating, total_reviews, is_active, is_accepting_orders, approval_status, display_status, delivery_radius_km, closed_until, busy_until }`. `delivery_radius_km` is a JSON **number** (e.g. `5.0`) or `null` = no limit (#106). `closed_until`/`busy_until` (#133, migration 0019): end of Temporary Closure / Busy Mode, `null` when not paused or already over.
`RestaurantAnalytics` (#102) = `{ range: "7d", total_orders: 248, previous_total_orders: 194, orders_change_percent: 27.84|null, earnings: "62480.00", previous_earnings: "47300.00", earnings_change_percent: 32.09|null, buckets: [{ start_date: "2026-12-18", orders: 31, earnings: "7820.00" }] }`. Delivered orders only, on `orders.delivered_at` in Asia/Kolkata; `earnings` = payout, the #98 formula. The window ends today: `7d`/`30d` = that many days, one bucket per day; `90d` = 13 weekly buckets (`start_date` = Monday), so its window starts on the Monday 12 weeks before this week's and is 85–91 days long. `previous_*` covers the same number of days immediately before. Percentages 2 dp, `null` when the previous figure is 0. Buckets oldest first, zero-filled.
`RestaurantBankAccount` (#103/#104) = `{ account_holder_name, account_last4: "9012", ifsc_code, bank_name|null, updated_at }`. The full number is never returned. Table `restaurant_bank_accounts` (migration 0010). No payout system reads it yet.
`PayoutRow` (#105) = `{ order_id, order_number, delivered_at, sales, commission, commission_gst, restaurant_discount, payout }`: one delivered order's share, using #98's formula (each part rounded). `commission_gst` is `null` on orders placed before migration 0011; `restaurant_discount` is the restaurant's own offer on that order (from `orders.bill`, `"0.00"` if none). It's an **earnings ledger, not transfers**: Garuda has no payout system, so nothing records money actually paid out.
`RestaurantEarnings` = `{ period, total, sales, commission, completed_orders, previous_total, change_percent, daily: [{ date: "2026-12-17", amount, orders }] }`, e.g. `{"period":"today","total":"2850.00","sales":"3200.00","commission":"350.00","completed_orders":15,"previous_total":"2500.00","change_percent":14.0,"daily":[…7]}`. `sales` = sum of `orders.subtotal` (the item total); per order `commission` = `coalesce(commission_amount + commission_gst, subtotal × current rate / 100)` and payout = `coalesce(restaurant_payout, subtotal − subtotal × current rate / 100)`: orders placed since migration 0011 use what #24 froze (payout = item total + packing − restaurant offer − commission − GST on commission, so it is **not** `sales − commission` any more); older orders fall back to the restaurant's current rate. #44's `revenue.total_commission` counts `coalesce(commission_amount, subtotal × rate / 100)`, i.e. Garuda's commission without its GST. `total` = payout (sums rounded to paisa); `daily[].amount` is the payout of that day; `previous_total` is the payout of yesterday / last Mon–Sun week / last calendar month; `change_percent` 2 dp, `null` when `previous_total` is 0; `daily` always 7 entries, oldest first ending today, zero-filled. Money = decimal strings.
`TopRestaurant` = `{ id, name, owner_phone, cuisine_tags[], city, average_rating, commission_rate_percent, completed_orders, is_active }` — approved restaurants only, ranked by delivered-order count.
`RestaurantDocument` = `{ id, document_type, document_number, original_filename, content_type, file_size_bytes, expiry_date, verification_status: pending|approved|rejected, rejection_reason, reviewed_at, created_at, updated_at, file_url, download_url }`. Files live in the private Supabase Storage bucket `documents`; the table `restaurant_documents` (migration 0002) stores the object path only. `file_url` is a signed link valid for `SIGNED_URL_SECONDS` (300 s): open it right away, never store it. The number must match the restaurant's own `fssai_number` / `pan_number` / `gst_number` when that is set.

> **Numbering clash:** the documents endpoints (#53–#61 here and in §2.7/§2.8) were numbered on a
> separate branch and overlap #53–#61 used for commission, coupons and banners. Match them by path.

### 2.7 Delivery (rider)

| # | Method | Endpoint | Request | Response `data` |
|---|---|---|---|---|
| 37 | GET | `/delivery/partners/me/` | — | `Partner` (now with `upi_id`, migration 0012) or `404` (no profile) |
| 38 | POST | `/delivery/partners/me/` | `{ vehicle_type, vehicle_number, license_number }` | `Partner`. Documents (#59) or bank account (#60) missing → 400 that names them |
| 39 | PATCH | `/delivery/partners/me/status/` | `{ "status": "online" }` | `Partner` |
| 40 | GET | `/delivery/orders/available/` | `?page&page_size&lat&lng` | `Order[]` + `meta` (ready, unclaimed, oldest first; `customer_name`/`customer_phone` are `null`; `payment_method` `cod`\|`online` tells the rider whether cash is collected). A rider on a delivery who still has room (fewer than `RIDER_MAX_ORDERS`, default 2, and nothing picked up yet) sees only the restaurant they are already collecting from; otherwise 409 "Finish your current delivery first." Nearby dispatch (migration 0017): `?lat&lng` (the Pilot's GPS) lists only restaurants within `RIDER_JOB_RADIUS_KM` (default 5), nearest first, and saves the point so "New order available" alerts go only to nearby Pilots (Pilots with no point in the last 15 min still get them); without `lat`/`lng` (older apps) every ready order, oldest first. A Pilot taken off an order for not moving never sees it again. |
| 41 | POST | `/delivery/orders/{id}/accept/` | — | `Order`, still **`ready_for_pickup`** (migration 0015): assigns the rider and gives the order a 4-digit `pickup_code` (shown to the restaurant only); the rider then uses #124/#125. A **cash** order when the rider already holds cash ≥ `rider_cash_limit` (−wallet balance) → 409 with code **`cash_limit`** and the message "You're holding ₹X in cash. Deposit it with Garuda before taking another cash order." Online orders are never blocked Multi-order: a rider already holding an order may accept one more (up to `RIDER_MAX_ORDERS`) **from the same restaurant** while nothing is picked up yet; another restaurant → 409 "You can add a second order only from the same restaurant." #43 puts the rider back `online` only when no other order is held |
| 42 | GET | `/delivery/orders/mine/` | `?page&page_size` | `Order[]` + `meta` (newest first; `customer_phone` only while `out_for_delivery`) |
| 124 | POST | `/delivery/orders/{id}/arrived/` | `{ "latitude": 10.92, "longitude": 79.83 }` (required) | `Order` with `rider_arrived_at`. Only the assigned rider (else 404), only while `ready_for_pickup` (else 409). Repeat taps keep the first time and notify once (`rider_arrived`). The rider must be within `RIDER_GEOFENCE_M` (default 200 m, straight line) of the restaurant's pin, else 409 **`too_far`** "You're 1.2 km from the restaurant. Reach it first, then tap Arrived." with `details.distance_m`; a missing pin (old rows) isn't checked. The Pilot app sends a fresh GPS fix and refuses mocked (fake-GPS) locations |
| 125 | POST | `/delivery/orders/{id}/pickup/` | `{ "code": "1234" }` (4 digits, spaces trimmed) | `Order`, now `out_for_delivery` (`picked_up_at` stamped; `rider_arrived_at` too if #124 was skipped). The code the restaurant's app shows. Wrong code → 400 `details.code`; 5 wrong codes → 429 for 15 minutes; not assigned → 404; not waiting for pickup → 409 |
| 127 | POST | `/delivery/orders/{id}/decline/` | — | `{ "declined": true }`. The Pilot's Deny (or the 40 s running out) on a New Order Request: logged in `order_rider_releases` (reason `declined`), so #40 never lists the order to this Pilot again and the new-order alert skips them; other Pilots still get it. Only an open, unassigned order (else 404); declining twice is fine |
| 43 | POST | `/delivery/orders/{id}/deliver/` | `{ "latitude", "longitude" }` (required) | `Order`. Online order not paid yet → 409 `conflict` "The online payment hasn't been received." Posts the wallet entries (§2.13) in the same transaction. The rider must be within `RIDER_GEOFENCE_M` (default 200 m, straight line) of the order's delivery (customer) pin, else 409 **`too_far`** "You're 1.2 km from the customer's location. Reach it first, then mark it delivered." with `details.distance_m`; a missing pin (old rows) isn't checked. The Pilot app sends a fresh GPS fix and refuses mocked (fake-GPS) locations |
| 93 | GET | `/delivery/partners/me/earnings/` | `?period=today\|week\|month` (default `today`; anything else → 400 `validation_error`, `details.period`) | `Earnings`. A rider earns each delivered order's `rider_pay` (frozen by #24 since migration 0011; older orders: their `delivery_fee`). `delivery_fees` keeps its name and means that trip pay. Windows in Asia/Kolkata time on `orders.delivered_at`: today = midnight→now, week = Monday 00:00→now, month = the 1st 00:00→now; `previous_total` = all of yesterday / last Mon–Sun week / last calendar month. No rider profile → 404 |
| 70 | PUT | `/delivery/partners/me/location/` | `{ latitude, longitude, heading? }` (decimal strings or numbers; bounds = the table's CHECKs) | `{ order_id, recorded_at }`. Only while the rider has an order `out_for_delivery` (else 409); saves the latest point and pushes `rider_location` on that order's WebSocket. Max 30 per minute per rider Since 0017 also accepted (and sent by the app) from accept onward, while the order is still `ready_for_pickup`: `moved_at` advances only after `RIDER_MOVE_M` (50) from the last anchor. Late release (Jan 2027): an arq job every minute takes the Pilot off an order accepted ≥ `RIDER_IDLE_RELEASE_MIN` (10) min ago when they haven't tapped Arrived and aren't within `RIDER_GEOFENCE_M` of the restaurant, even if they are moving (`moved_at` no longer matters); the order returns to the board (logged in `order_rider_releases`), the Pilot gets `order_released`, the owner `rider_released`, nearby Pilots `order_available`. |
| 58 | GET | `/delivery/partners/me/documents/` | — | `RiderDocument[]` (the Setup files uploaded so far) |
| 59 | POST | `/delivery/partners/me/documents/` | **multipart/form-data**: `document_type` (`aadhaar` \| `voter_id` \| `pan_card` \| `driving_licence` \| `selfie`), `file` (PDF/JPG/PNG, ≤ 5 MB; the selfie must be a photo. The Pilot app picks ID cards from the photo gallery and takes the selfie live with the camera) | `RiderDocument` (201). Same type again replaces the file. Verified rider → 409 |
| 60 | PUT | `/delivery/partners/me/bank-account/` | `{ account_number, ifsc_code }` (9–18 digits; IFSC like `SBIN0001234`) | `{ account_last4, ifsc_code }`: never the full number. Verified rider → 409 |
| P1 | GET | `/delivery/shifts/` | `?page&page_size` | `Shift[]` + `meta` (slots that haven't ended, soonest first) |
| P2 | GET | `/delivery/shifts/mine/` | — | `Shift[]` (my active bookings that haven't ended) |
| P3 | POST | `/delivery/shifts/{id}/book/` | — | `Shift` (verified riders only; full, already booked or started → 409) |
| P4 | POST | `/delivery/shifts/{id}/cancel/` | — | `Shift` (before the slot starts; not booked → 404) |

`Partner` = `{ user_id, vehicle_type, vehicle_number, license_number, status: offline|online|on_delivery, is_verified, rating_avg, total_deliveries, upi_id|null }`
`RiderDocument` = `{ document_type, original_filename, content_type, file_size_bytes, updated_at }`. Tables `rider_documents` and `rider_bank_accounts` (migration 0004); files under `riders/<user_id>/` in the private `documents` bucket. No Aadhaar number is stored.
`Shift` = `{ id, date, start_time, end_time, rate_min_per_hour, rate_max_per_hour, is_peak, capacity, booked_count, is_full, is_booked_by_me }`
`Earnings` = `{ period, total, deliveries, delivery_fees, incentives, tips, previous_total, change_percent, daily: [{ date: "2026-12-17", amount, deliveries }] }`. Money fields are decimal strings (`"850.00"`); `total` = `delivery_fees` (+ `incentives` + `tips`, both always `"0.00"` for now: no data yet); `change_percent` is a number with 2 dp vs `previous_total`, `null` when that is 0; `daily` always has exactly 7 entries, the last 7 local days ending today, oldest first, zero-filled.

### 2.8 Admin

| # | Method | Endpoint | Request | Response `data` |
|---|---|---|---|---|
| 44 | GET | `/dashboard/stats/` | — | `{ users{total, customer, restaurant_owner, delivery_partner, admin}, restaurants{total, pending, approved, rejected}, orders{active, today_count, today_revenue, total}, delivery{online, unverified, total}, revenue{total_delivered, total_commission}, top_restaurants: TopRestaurant[] }` |
| 45 | GET | `/restaurants/admin/all/` | `?approval_status` | `[{ id, name, city, approval_status, is_active, is_accepting_orders, rejection_reason, commission_rate_percent, packing_charge, created_at }]` |
| 46 | POST | `/restaurants/{id}/approve/` | — | same row |
| 47 | POST | `/restaurants/{id}/reject/` | `{ "reason": "FSSAI number does not match the licence copy" }` | same row |
| 48 | GET | `/auth/admin/users/` | `?role&search` | `[{ id, full_name, email, phone_number, role, is_active, created_at }]` |
| 49 | PATCH | `/auth/admin/users/{id}/status/` | `{ "is_active": false }` | same row |
| 50 | GET | `/delivery/admin/partners/` | `?is_verified` | `[{ user_id, full_name, phone_number, vehicle_type, vehicle_number, status, is_verified, total_deliveries, rating_avg }]` |
| 51 | POST | `/delivery/admin/partners/{id}/verify/` | `{ "is_verified": true }` | same row |
| 61 | GET | `/delivery/admin/partners/{id}/documents/` | — | `RiderKyc` = `{ license_number, account_number, ifsc_code, documents: [RiderDocument + file_url, download_url] }`. Links last 5 minutes; bank fields are `null` when never given; no profile → 404 |
| 52 | GET | `/orders/admin/all/` | `?status&page&page_size` | `[{ id, order_number, restaurant_name, customer_name, status, total_amount, created_at, bill, packing_charge, round_off, restaurant_payout, commission_amount, commission_gst, rider_pay }]` + `meta` (billing fields as on `Order`, admins see all of them) |
| 63 | PATCH | `/restaurants/{id}/commission/` | `{ "commission_rate_percent": 12.5, "packing_charge"?: "10.00" }` (packing 0–500, 2 dp; left out = unchanged) | admin-restaurant row (#45), with the new values. Audited (`restaurant.commission`; `packing_charge` in old/new values when sent). Applies to new orders only |
| 108 | GET | `/billing/admin/settings/` | — | `BillingSettings` |
| 109 | **PUT** | `/billing/admin/settings/` | `BillingSettings` without `updated_at` (`rider_cash_limit` 0–50000, `platform_fee` 0–500, `small_order_fee` 0–500, `small_order_below` 0–5000 are optional: left out or `null` keeps the current value; a slab's `rider_pay` is optional, null = the base + per-km formula) | `BillingSettings`. Replaces every rate and all slabs in one transaction; new bills only (placed orders keep `rates_used`). Rules: 1–20 slabs, distances 0.5–50 km and strictly increasing, fees ≥ 0 and non-decreasing, `rider_pay` ≥ 0 (errors in `details.slabs`); GST 0–28; `minimum_order` 0–5000; rider values ≥ 0 (field errors by name). Audited (`billing.settings`, old/new values) |
| 86 | GET | `/restaurants/admin/{id}/categories/` | — | `[{ id, slug, name, icon_url, selected }]`: every Home category, `selected` when this restaurant is linked. Unknown restaurant → 404 |
| 87 | PUT | `/restaurants/admin/{id}/categories/` | `{ "category_ids": [uuid, …] }` (≤20, duplicates ignored, `[]` clears) | Same shape as #86, after replacing the restaurant's `restaurant_category_links`. Unknown id → 400 `details.category_ids`. Audited (`restaurant.categories`, old/new slugs) |
| 88 | GET | `/restaurants/admin/categories/` | — | `HomeCategory[]` = `[{ id, slug, name, icon_url, sort_order, restaurant_count }]` in display order (`restaurant_count` = admin links via #87) |
| 89 | POST | `/restaurants/admin/categories/` | `{ name (1–60), sort_order? (0–1000, default last) }` | `HomeCategory` (201). Slug derived from the name; a name whose slug exists → 409. Audited (`category.create`) |
| 90 | PATCH | `/restaurants/admin/categories/{id}/` | `{ name?, sort_order? }` | `HomeCategory`. The slug never changes (filters and links use it). Audited (`category.update`) |
| 91 | DELETE | `/restaurants/admin/categories/{id}/` | — | `null`. Restaurant links cascade; restaurants and dishes are untouched. Audited (`category.delete`) |
| 92 | POST | `/restaurants/admin/categories/{id}/image/` | multipart `file` (PNG/JPEG/WEBP/GIF, ≤5 MB) | `HomeCategory` with the new `icon_url` (public Supabase Storage `categories` bucket, `<slug>-<random>.<ext>`, auto-created). This is the photo customers see on #14. Audited (`category.image`) |
| 64 | GET | `/restaurants/admin/top/` | `?limit` | `TopRestaurant[]` (see §2.6) |
| 55 | GET | `/restaurants/admin/{id}/documents/` | — | `RestaurantDocument[]` of any restaurant (empty when nothing was uploaded; unknown id → 404) |
| 56 | POST | `/restaurants/admin/{id}/documents/{documentId}/approve/` | `{ "updated_at": "<as received>" }` | `RestaurantDocument`. Replaced since it was loaded, or already approved → 409 |
| 57 | POST | `/restaurants/admin/{id}/documents/{documentId}/reject/` | `{ "updated_at": "<as received>", "reason": "The photo is blurry" }` | `RestaurantDocument`. Same 409s; blank reason → 400 |
| 73 | GET | `/delivery/admin/shifts/` | `?page&page_size` | `Shift[]` + `meta` (gigs that haven't ended, soonest first) |
| 74 | POST | `/delivery/admin/shifts/` | `{ date, start_time, end_time, rate_min_per_hour, rate_max_per_hour, capacity, is_peak?, city? }` (Karaikal time; `city` defaults to `Karaikal`) | `Shift` (201). Start in the past → 400; same city, date and start time → 409 |

### 2.9 Payments (online orders)

| # | Method | Endpoint | Request | Response `data` |
|---|---|---|---|---|
| 67 | POST | `/payments/{order_id}/create/` | — | `{ key_id, razorpay_order_id, amount, currency, order_id, name, email, contact }` |
| 68 | POST | `/payments/{order_id}/confirm/` | `{ razorpay_order_id, razorpay_payment_id, razorpay_signature }` | `null` |
| 69 | POST | `/payments/webhook/` | raw Razorpay webhook body (`X-Razorpay-Signature` header) | `{ "status": "ok" }` — no envelope; not app-facing |

#67/#68/#69 are **built** (Razorpay). #24 still creates the order the same way for `payment_method: "online"` as for `"cod"` (`status: "placed"`, `payment_status: "pending"`) — but an unpaid online order is invisible to the restaurant: #29 and #30 both filter on `payment_method = 'cod' OR payment_status = 'paid'`, so it's a 404 from the restaurant's side until it's paid, the same as any order that isn't theirs. #67 creates (or resumes, if one's already pending) a Razorpay order sized from the order's own `total_amount` — never a client-sent amount — and returns Razorpay Checkout's `key_id`, order id and `amount` (paise) for the app to open its hosted Checkout UI (`razorpay_flutter`). #68 is the fast path: right after Checkout's success callback, the app posts the three Razorpay ids and the server verifies the HMAC signature (`order_id|payment_id` keyed with `key_secret`) before trusting it — that verification is what makes it safe to act on a client callback at all. #69 is the source of truth: Razorpay's own server-to-server notification, independent of whether the app ever reaches #68 (closed mid-payment, crashed, lost connection). Both share one "mark paid" path in `payments/service.py`; `payment_webhook_events` dedupes a retried delivery to a no-op. Cash on Delivery is unaffected — `payment_status` still only flips to `paid` at delivery (#43).

### 2.10 Coupons and banners (admin CRUD)

| # | Method | Endpoint | App | Request | Response `data` |
|---|---|---|---|---|---|
| 53 | GET | `/coupons/` | C | `?restaurant_id` (optional, the cart's restaurant) | `Coupon[]` (active and currently valid only; Checkout's "Apply coupon" list): platform coupons, plus that restaurant's own offers (#100) when `restaurant_id` is sent |
| 121 | GET | `/coupons/offers/` | C | — | `Offer[]`: Home → Offers. Every active, currently valid coupon: platform ones first, then the offers of listed (approved, active) restaurants, newest first. `Offer` = `Coupon` + `restaurant: { id, name, image_url }` (`null` for a platform coupon; `image_url` = the restaurant's cover photo). Not cached by the app |
| 54 | POST | `/coupons/validate/` | C | `{ "code", "subtotal", "restaurant_id"? }` | `{ coupon: Coupon, discount_amount }` (decimal string) — previews the discount, doesn't consume usage. A restaurant's own coupon without `restaurant_id`, or for another restaurant → 400 `validation_error`, `details.code: ["This coupon isn't valid for this restaurant."]` |
| 55 | GET | `/coupons/admin/all/` | A | `?page` | `Coupon[]` + `meta` (every coupon) |
| 56 | POST | `/coupons/admin/` | A | `{ code, description?, discount_type: "percentage"\|"flat", discount_value, max_discount_amount?, min_order_value?, usage_limit?, valid_from?, valid_until? }` | `Coupon` |
| 57 | PATCH | `/coupons/admin/{id}/` | A | any subset of the create fields, plus `is_active` | `Coupon` |
| 58 | GET | `/banners/` | C | — | `Banner[]` (active only, in `sort_order`; Home screen carousel) |
| 59 | GET | `/banners/admin/all/` | A | `?page` | `Banner[]` + `meta` |
| 60 | POST | `/banners/admin/` | A | `{ title, subtitle?, icon_name?, background_color?, image_url?, sort_order?, link_type?, link_value? }` | `Banner`. A bad link → 400 `details.link_value` (see `Banner`) |
| 61 | PATCH | `/banners/admin/{id}/` | A | any subset of the create fields, plus `is_active`. `link_type`/`link_value` go together: sending either replaces the link (`link_type: null` removes it) | `Banner` |
| 62 | DELETE | `/banners/admin/{id}/` | A | — | `null` |
| 65 | POST | `/banners/admin/image/` | A | multipart `file` (PNG/JPEG/WEBP/GIF, ≤5 MB) | `{ url }` — uploads to Supabase Storage (`banners` bucket, public); paste the returned `url` into #60/#61's `image_url` |

`Coupon` = `{ id, code, description, discount_type, discount_value, max_discount_amount, min_order_value, usage_limit, times_used, valid_from, valid_until, is_active, created_at, restaurant_id }`. `restaurant_id` `null` = a platform coupon (admin-made, any restaurant); set = a restaurant's own offer (#100), valid only on that restaurant's orders (#24, #54). Codes are unique across both. A percentage coupon's discount is capped by `max_discount_amount` (if set) and by the subtotal; a flat coupon is capped by the subtotal. Applying one at order placement (#24) locks the row (`FOR UPDATE`) and increments `times_used`, so two concurrent orders can't both slip past `usage_limit`.
`Banner` = `{ id, title, subtitle, icon_name, background_color, image_url, sort_order, is_active, created_at }`. `icon_name` is one of a fixed set of Material icon names the apps already ship (`local_offer`, `delivery_dining`, `local_shipping_outlined`, `storefront_outlined`, `restaurant_menu`, `discount`, `celebration`, `fastfood`), mapped to an `IconData` client-side — never a free-form asset path. `image_url` is optional: when set, the apps render it instead of the icon tile (e.g. via #65's upload). `link_type`/`link_value` (migration 0014) say what a tap opens in the customer app: `restaurant` (value = a restaurant id; must be approved and active when saved), `category` (value = a Home category slug that exists), `offers` (the Offers screen, #121; value always `null`), or both `null` = display-only. Audited with the other banner fields.

### 2.12 Notifications (any signed-in user)

In-app notifications from the `notifications` table; every route only sees the caller's own rows.

| # | Method | Endpoint | App | Request | Response `data` |
|---|---|---|---|---|---|
| 94 | GET | `/notifications/` | all (D first) | `?page&page_size` | `Notification[]` + `meta`, newest first |
| 95 | GET | `/notifications/unread-count/` | all | — | `{ "count": 3 }` |
| 96 | POST | `/notifications/{id}/read/` | all | — | `Notification` (already read: unchanged). Someone else's or unknown → 404 |
| 97 | POST | `/notifications/read-all/` | all | — | `{ "updated": 2 }` (how many were unread) |
| 123 | POST | `/notifications/devices/` | C, R, D | `{ "token": "<FCM registration token>" (20–4096), "platform": "android"\|"ios"\|"web" }` | `null`. Upserts `user_device_tokens` by token: a phone that signs in as someone else moves to them, and is active again. The apps send it after every sign-in and app start, and on FCM token refresh. Sign-out deletes the token on the phone (FCM then rejects it and the server marks it inactive). 60 per hour per IP |

`Notification` = `{ id, title, body, notification_type, data, read_at, created_at, is_read }`.
Rows are written by the action that causes them, in the same transaction (no row if it rolls back; no recipients is fine):

| `notification_type` | When | To | `title` / `body` | `data` |
|---|---|---|---|---|
| `order_available` | #30 moves an order to `ready_for_pickup` | every rider who is `online`, verified and active | "New order available" / "<restaurant name> · ₹<rider_pay>" (`delivery_fee` on pre-0011 orders) | `{ order_id }` |
| `delivery_completed` | #43 | that rider | "Delivery completed" / "₹<rider_pay> credited" (same fallback) | `{ order_id }` |
| `account_verified` | #51 with `is_verified: true` (an actual change) | that rider | "You're verified" / "You can now go online and accept orders." | `{}` |
| `welcome` | #66 creates a Garuda Pilot account | the new rider | "Welcome to Garuda Pilot" / "Together We Deliver..." | `{}` |
| `welcome` | #66 creates a Garuda Partner account | the new owner | "Welcome to Garuda Partner" / "Set up your restaurant to start receiving orders." | `{}` |
| `order_received` | #24 places a **COD** order; an **online** order only when it is marked paid (#68 confirm or #69 webhook, whichever flips `payment_status` to `paid` first — exactly once) | the restaurant's owner | "New order received" / "Order #<order_number> · ₹<total_amount>" | `{ order_id }` |
| `order_cancelled` | #27 (customer cancels), only if the restaurant could see the order (COD, or online and paid) | the restaurant's owner | "Order cancelled" / "Order #<order_number> was cancelled by the customer." | `{ order_id }` |
| `rider_assigned` | #41 (rider accepts; the order stays `ready_for_pickup`) | the restaurant's owner | "Rider assigned" / "<rider full_name> is coming to pick up order #<order_number>." | `{ order_id }` |
| `rider_arrived` | #124 (first tap only) | the restaurant's owner | "Rider has arrived" / "<rider full_name> has arrived for order #<order_number>. Give the pickup code with the food." | `{ order_id }` |
| `rider_picked_up` | #125 (right pickup code → `out_for_delivery`) | the restaurant's owner | "Rider on the way" / "<rider full_name> picked up order #<order_number>." | `{ order_id }` |
| `order_delivered` | #43 (the rider's `delivery_completed` is still written too) | the restaurant's owner | "Order delivered" / "Order #<order_number> was delivered." | `{ order_id }` |
| `restaurant_approved` | #46 | the owner | "Restaurant approved" / "You can now start accepting orders." | `{ restaurant_id }` |
| `restaurant_rejected` | #47 | the owner | "Restaurant not approved" / "Reason: <reason>" | `{ restaurant_id }` |
| `document_approved` | #56 | the owner | "Document approved" / "Your <FSSAI licence \| PAN card \| GSTIN certificate> was approved." | `{ restaurant_id, document_id }` |
| `document_rejected` | #57 | the owner | "Document rejected" / "Your <document> was rejected. Reason: <reason>" | `{ restaurant_id, document_id }` |

**Push (FCM, Dec 2026).** Every row above is also pushed to the user's active `user_device_tokens` once the
transaction commits (`notifications/push.py`: queued on the session, sent by an `after_commit` hook in a background
task, dropped on rollback; tokens FCM rejects are marked inactive). The customer app has no in-app list, so customers
get push only, after each order status change (`orders.service.publish_status`): `order_accepted` "Order accepted",
`order_ready_for_pickup` "Order packed", `order_out_for_delivery` "On the way", `order_delivered` "Order delivered",
`order_cancelled` "Order cancelled" (not when the customer cancelled it themselves); `data = { order_id, status }`. Plus `order_rider_assigned` "Rider assigned" on #41 (not a status change).
Every push's `data` also has `type` = the `notification_type`. Android channel by type (the apps create the same
channels): `garuda_order_ring` = the Partner's 3-minute new-order ringtone (`order_received`), `garuda_job_ring` = the
Pilot's 40 s new-job ringtone (`order_available`; the Pilot has 40 s to accept before the request closes itself), `garuda_alert` =
the Garuda eagle sound (`order_accepted`, `rider_arrived`),
`garuda_cancel` = the cancel sound (`order_cancelled`), `garuda_general` = default sound (everything else).
Nothing is sent without `FIREBASE_SERVICE_ACCOUNT_PATH`. Android only in the apps for now (iOS needs an APNs key in Firebase).

### 2.13 Wallets & weekly payouts (migration 0012)

Every balance is the sum of its wallet entries: **positive = Garuda owes the partner, negative = the partner owes Garuda** (a rider's collected cash). Entries are append-only (a DB trigger refuses updates and deletes; the only allowed change is the statement job setting `statement_id` once); mistakes are fixed with an `adjustment`. Money moves outside the app: an admin pays a statement by UPI or bank transfer and records the reference. Start fresh: only orders delivered after 0012 ships have entries.

Posted by **#43 deliver**, in the same transaction: restaurant `earning` = `coalesce(restaurant_payout, subtotal − subtotal × commission_rate_percent / 100)`; rider `rider_earning` = `coalesce(rider_pay, delivery_fee)`; for COD also rider `cash_collected` = −`total_amount`. Zero amounts are skipped; unique `(order_id, kind)` means an order is posted once. Cancelled orders post nothing.

**Statements**: every Monday 01:00 UTC (06:30 Asia/Kolkata) the arq cron `make_payout_statements` (and admin #116 on demand) takes each partner's open entries created before this Monday 00:00 Asia/Kolkata; if they sum to more than 0, one statement `{week_ending = the Sunday before, amount}` is created and the entries are linked to it. 0 or less → nothing (it carries forward). Unique per partner and week, so a second run creates nothing. **Paying** (#117) sets `reference`/`paid_at`/`paid_by` and adds a `payout` entry of −amount (note = the reference); it can't be undone, and paying again returns the statement unchanged.

| # | Method | Endpoint | Who | Request | Response `data` |
|---|---|---|---|---|---|
| 110 | GET | `/delivery/partners/me/wallet/` | delivery_partner | — | `Wallet` (`cash_limit` = `rider_cash_limit`). No profile → 404 |
| 111 | GET | `/restaurants/{id}/wallet/` | restaurant_owner | — | `Wallet` (`cash_limit` null). Another owner's id → 404 |
| 112 | GET | `/wallet/statements/{id}/` | restaurant_owner, delivery_partner | — | `Statement` + `entries: Entry[]` (oldest first, the payout entry included once paid). Not the caller's statement → 404 |
| 113 | GET | `/wallet/admin/balances/` | admin | `?party=restaurant\|rider` (default `restaurant`) `&search=` (name or phone) `&page&page_size` | `[{ party, party_id, name, phone\|null, balance, upi_id\|null, bank: { account_holder_name, account_last4, ifsc_code, bank_name\|null }\|null }]` + `meta`; restaurants = all, riders = every delivery partner profile; largest \|balance\| first. A rider's `account_holder_name` is their name, `bank_name` null |
| 114 | POST | `/wallet/admin/entries/` | admin | `{ party: "restaurant"\|"rider", party_id, kind: "cash_deposit"\|"adjustment", amount, note? }` | `Entry` (201). `cash_deposit`: riders only (`details.kind`), amount > 0 (`details.amount`). `adjustment`: amount ≠ 0, note required (`details.note`). Unknown party → `details.party_id`. Audited (`wallet.cash_deposit` / `wallet.adjustment`) |
| 115 | GET | `/wallet/admin/statements/` | admin | `?status=unpaid\|paid\|all` (default `unpaid`) `&party=restaurant\|rider\|all` (default `all`) `&page&page_size` | `AdminStatement[]` + `meta`, newest week first |
| 116 | POST | `/wallet/admin/statements/generate/` | admin | — | `{ created: n, statements: AdminStatement[] }`. Safe to repeat. Audited (`wallet.statements_generate`) |
| 117 | POST | `/wallet/admin/statements/{id}/pay/` | admin | `{ reference }` (3–60 chars, trimmed) | `AdminStatement`. Unknown id → 404. Idempotent. Audited (`wallet.statement_paid`) once |
| 118 | GET | `/wallet/admin/statements/export/` | admin | `?status=unpaid\|paid\|all` (default `unpaid`) `&party=` (default `all`) | **`text/csv`**, not the envelope; `Content-Disposition: attachment; filename="garuda-statements-<YYYY-MM-DD>.csv"`. Columns: `statement_id, week_ending, party, name, amount, upi_id, account_holder_name, account_number, ifsc_code, bank_name, paid_at, reference`. Any cell starting with `=` `+` `-` `@` (or tab/CR) gets a leading `'` |
| 119 | GET / **PUT** | `/restaurants/{id}/upi/` | restaurant_owner | PUT `{ upi_id: string\|null }` (blank = null) | `{ upi_id\|null }`. Bad ID → 400 `details.upi_id`. Another owner's id → 404. #103/#104 unchanged |
| 120 | **PUT** | `/delivery/partners/me/upi/` | delivery_partner | `{ upi_id: string\|null }` | `{ upi_id\|null }` (#37 returns it too). No profile → 404. Editable after verification (unlike #60) |
| 121 | GET | `/coupons/offers/` | customer | — | Home → Offers: every live coupon with its restaurant (see §2.10) |
| 122 | GET | `/auth/addresses/geocode/` | customer | `?lat&lng` | The address at a map point via Google (see §2.2) |

UPI ID rule (API and DB CHECK): `^[A-Za-z0-9._-]{2,256}@[A-Za-z][A-Za-z0-9]{1,63}$`, e.g. `kitchen@okaxis`.

`Entry` = `{ id (int), kind: earning|rider_earning|cash_collected|cash_deposit|adjustment|payout, amount (signed decimal string), order_id|null, order_number|null, note|null, created_at }`
`Statement` = `{ id, week_ending: "2026-12-27", amount, paid_at|null, reference|null, created_at }`
`Wallet` = `{ balance, app_owes_you, you_owe_app, cash_limit|null, recent: Entry[] (30 newest), statements: Statement[] (12 newest) }` — `app_owes_you` = max(balance, 0), `you_owe_app` = max(−balance, 0).
`AdminStatement` = `Statement` + `{ party, party_id, name, payout_to: { upi_id, account_holder_name, account_number (FULL, admins only), ifsc_code, bank_name }|null }` (null when there is neither a UPI ID nor a bank account).

### 2.11 Request-type usage

- **GET** reads. 28 endpoints, plus 2 proposed.
- **POST** creates or performs an action, such as cancel, accept, approve, book, validate a coupon, or pay. 25 endpoints (the online-payment create/confirm/webhook, #67–#69, are no longer proposed — they're built).
- **PATCH** changes one or two fields. 10 endpoints: the profile, an address's default flag, the accepting-orders switch, dish availability, order status (restaurant), rider status, the admin's user activate/deactivate, a restaurant's commission rate, its delivery radius (#106), and coupon/banner edits (admin #57, a restaurant's own offers #101).
- **PUT** replaces a whole set or record: business hours, and the rider's (#60) and restaurant's (#104) bank account.
- **DELETE** removes. 3 endpoints: an address, a favourite, and a banner.

---

`BillingSettings` (#108/#109) = `{ minimum_order: "149.00", food_gst_percent: "5.00", service_gst_percent: "18.00", rider_base_pay: "20.00", rider_base_distance_km: "2.0", rider_per_km: "6.00", rider_cash_limit: "2000.00", platform_fee: "5.00", small_order_fee: "10.00", small_order_below: "149.00", slabs: [{ max_distance_km: "2.0", fee: "20.00", rider_pay: "22.00" }, …], updated_at }`. `rider_cash_limit` (migration 0012, default ₹2,000): #41 refuses cash orders to a rider holding that much cash; 0 = riders can't take cash orders at all. Slab fees include GST; the last slab is the delivery area's edge. Migration 0018 set the Karaikal rate card (customer fee / Pilot pay): 2 km ₹20/₹22, 3 km ₹25/₹25, 4 km ₹30/₹30, 5 km ₹35/₹35, 6 km ₹40/₹40, 7 km ₹50/₹45, 8 km ₹60/₹55, 9 km ₹70/₹60, 10 km ₹80/₹68, 12 km ₹100/₹78, 20 km ₹130/₹100 (beyond 20 km can't order), platform fee ₹5, small-order fee ₹10 below ₹149, minimum order 0 (0011's defaults were 2/4/6/8 km ₹25/35/49/65 and a ₹149 minimum). There is no public slab endpoint: customers see their fee through #107.

## 3. Database mapping

What each table is, who writes it, and which endpoints touch it.

| Table / view | Purpose | Written by (endpoint #) | Read by (endpoint #) |
|---|---|---|---|
| `users` | Every account, one role each. Migration 0008: `delivery_partner` may have no email/password (phone login via #66) and optional `gender` text `CHECK (gender IN ('male','female','other'))`. Migration 0009 (`0009_partner_phone_login`): `restaurant_owner` may have none either, so only admins need credentials: `users_password_roles_have_credentials` = `role IN ('customer','delivery_partner','restaurant_owner') OR (email IS NOT NULL AND password_hash IS NOT NULL)` | 2, 3, 4 (`last_login_at`), 8, 49, 66 | 2, 4, 7, 29 (customer name), 40–43, 45–52 |
| `otp_requests` | Hashed OTP codes, attempt counts | 1 (insert), 2 (`attempts`, `consumed_at`) | 1 (rate limit), 2 |
| `refresh_tokens` | Revocable refresh tokens | 2, 3, 4, 5 (rotate), 6 (`revoked_at`) | 5 |
| `addresses` | Customer delivery addresses | 10, 11, 12 | 9, 24 (snapshot) |
| `restaurant_categories`, `restaurant_category_links` | Home and list category chips | admin/seed only | 13, 14 |
| `restaurants` | Restaurant profile, compliance, approval, switches, commission rate, delivery radius (migration 0010: `delivery_radius_km numeric(4,1) NULL CHECK (BETWEEN 1 AND 30)`, NULL = no limit; the baseline's unused `NOT NULL DEFAULT 10` was reset to NULL), packing charge (migration 0011: `packing_charge numeric(10,2) NOT NULL DEFAULT 0`, set by #63) | 32, 34, 46, 47, 63, 72, 106 | 13, 15, 16, 24, 31, 33, 44, 45, 64, 98, 102, 105 |
| `billing_settings` | The single rates row (`id = 1`): minimum order, food / service GST %, rider base pay, base distance (m), per-km (migration 0011, RLS on), `rider_cash_limit` (0012, default 2000) | 109 | 24, 41, 107, 108, 110 |
| `delivery_slabs` | Delivery fee (GST included) per distance band, `max_distance_m` unique 1–50000 (migration 0011, RLS on) | 109 (replaces all) | 13 (area limit), 24, 107, 108 |
| `restaurant_bank_accounts` | The restaurant's payout account, one per restaurant (migration 0010, RLS on) | 104 | 103, 113, 115, 118 |
| `wallet_entries` | The money ledger (migration 0012, RLS on): `id` identity, exactly one of `restaurant_id` / `rider_id`, `kind wallet_entry_kind`, signed `amount <> 0` (signs fixed per kind by CHECKs), `order_id`, `statement_id`, `note`, `created_by`. Append-only trigger; partial unique `(order_id, kind)` for the three order kinds | 43, 114, 116 (links `statement_id`), 117 (payout) | 41 (cash limit), 110–113, 116 |
| `payout_statements` | One per partner per week with a positive balance (migration 0012, RLS on): `week_ending`, `amount > 0`, `reference`, `paid_at`, `paid_by`; partial unique (party, week_ending); a trigger blocks deletes, changes to party/week/amount, and any change once paid | 116 (and the Monday cron), 117 | 110–112, 115, 118 |
| `restaurant_images` | Picture gallery | not written by any app | 13, 15 |
| `business_hours` | One row per weekday | 36 | 13 (`only_open`), 15, 35 |
| `favorites` | Customer ↔ restaurant | 17, 18 | 13, 15, 16 (`is_favorite`) |
| `menu_categories` | Menu tabs | not written by any app | 19 |
| `foods` | Dishes | 22, 23 | 19, 21, 24 |
| `food_variants`, `food_addons` | Sizes and extras | not written by any app | 19, 24 |
| `food_pricing` (view) | Price after discount and GST | — | 19, 24 |
| `orders` | One row per order. Migration 0011 adds the frozen bill: `packing_charge`, `round_off` (−0.50…0.50), `distance_m`, `bill` jsonb, `rates_used` jsonb, `commission_amount`, `commission_gst`, `restaurant_payout`, `rider_pay` (NULL on older orders) and widens `orders_total_matches` with packing and round-off | 24, 27, 30, 41, 43, 68/69 (`payment_status`) | 25, 26, 29, 30, 33, 40, 42, 44, 52, 67/68, 93, 98, 102, 105 |
| `coupons` | Discount codes: platform (admin, `restaurant_id` NULL) or a restaurant's own offer (migration 0010: `restaurant_id` FK, `coupons_restaurant_idx`) | 56, 57, 100, 101, 24 (`times_used`) | 24, 53, 54, 55, 99 |
| `order_items`, `order_item_addons` | Lines and extras, with prices copied in | 24 | 25, 26, 29, 40, 42 |
| `order_status_history` | Every status change and its actor (written by trigger) | 24, 27, 30, 41, 43 (via trigger) | 26 (timeline) |
| `payments`, `payment_webhook_events` | Online payment attempts, Razorpay webhook dedupe | 67 (insert), 68/69 (`status`, `provider_payment_id`, `paid_at`/`failure_reason`) | 67 (resume a pending attempt), 68/69 |
| `payment_refunds` | Refund ledger | not written by any app yet | — |
| `order_reviews` | One review per delivered order | 28 | 15 (rating) |
| `food_reviews` | Per-dish reviews | none (no UI writes them) | 20 |
| `delivery_partners` | Rider profile, verification, status | 38, 39, 43 (`total_deliveries`), 51 | 26 (partner name), 37, 44, 50 |
| `delivery_partner_locations` | Rider's latest position (one row per rider, upserted) | #70 writes, #71 reads | D7 sharing, C14 / D7 maps |
| `order_messages` | Customer ↔ rider chat per order (immutable) | 76 | 75 |
| `shifts`, `shift_bookings` | Gig slots and bookings (`booked_count` kept by trigger) | P3, P4 | P1, P2 |
| `restaurant_today_stats` (view) | Partner dashboard figures | — | 33 |
| `admin_dashboard_stats` (view) | The admin figures, plus all-time delivered revenue and commission (0011: `coalesce(orders.commission_amount, subtotal × rate)`) | — | 44 |
| `admin_audit_logs` | Admin actions, with before/after values | 46, 47, 49, 51, 56, 57, 60, 61, 62, 63 | none today |
| `banners` | Admin-managed home-screen promo carousel; `link_type`/`link_value` (0014) = what a tap opens | 60, 61, 62 | 58, 59 |
| `notifications`, `user_device_tokens` | In-app and push notifications | `notifications`: 30 (ready_for_pickup), 43, 51, 66 (I); 96, 97 (`read_at`). `user_device_tokens`: 123 (I/U); push sends (U `is_active` on dead tokens) | 94, 95; push sends |

### 3.1 Triggers and what they do automatically

| Trigger | On | Effect |
|---|---|---|
| `set_updated_at` (×8) | Any `UPDATE` | Sets `updated_at = now()` |
| `users_protect_last_admin` | `UPDATE OF is_active, role` on `users` | Takes an advisory lock and refuses to deactivate or demote the last active admin |
| `orders_status_insert` | `INSERT` on `orders` | Requires `status = placed` and writes the first history row |
| `orders_status_update` | `UPDATE OF status` on `orders` | Enforces the allowed transitions, stamps `accepted_at` / `ready_at` / `picked_up_at` / `delivered_at` / `cancelled_at` and `cancelled_by`, and writes a history row |
| `orders_rider_locked` | `UPDATE OF delivery_partner_id` | Refuses to change the rider once one is assigned |
| `order_reviews_allowed` | `INSERT/UPDATE` on `order_reviews` | Only the order's customer, and only once it is delivered |
| `food_reviews_allowed` | `INSERT/UPDATE` on `food_reviews` | Only the customer of a delivered order that contains the dish |
| `shift_bookings_count_*` | `INSERT/UPDATE/DELETE` on `shift_bookings` | Keeps `shifts.booked_count` correct and refuses bookings beyond capacity |

---

## 4. Screen-to-API mapping

| App | Screen | Endpoints (#) |
|---|---|---|
| Customer | C1 Splash | 7 |
| | C2 Phone Entry | 1 |
| | C3 OTP Verify | 2, 1 (resend) |
| | C5 Home | 13, 14, 17/18 |
| | C6 My Orders | 25 |
| | C7 Cart | none (held on the phone) |
| | C8 Profile | 6 (log out) |
| | C9 Restaurant List | 13, 14, 17/18 |
| | C10 Restaurant Detail | 15, 19, 17/18 |
| | C11 Food Details | 20 |
| | C12 Checkout | 9, 24, 53, 54 (online only, best-effort) |
| | C13 Add Address | 10 |
| | C14 Order Detail | 26, 27, 28, 53, 54 (Complete/Retry Payment), 71 (map), 75/76 (chat with the rider) |
| | C15 Edit Profile | 8 |
| | C16 Address List | 9, 11, 12 |
| | C17 Favorites | 16, 18 |
| Restaurant | R1 Splash | 7, 31 |
| | R2 Login | 4 |
| | R3 Register | 3 |
| | R4 Setup | 32 |
| | R6 Dashboard | 33, 34 |
| | R7 Orders (+ R7a prep sheet) | 29, 30 |
| | R8 Menu | 21, 23, 85 |
| | R9 Add / Edit Dish | 22, 126 |
| | R10 Settings | 34, 6 |
| | R11 Business Hours | 35, 36 |
| Rider | D1 Splash | 7, 37 |
| | D2 Login | 4 |
| | D3 Register | 3 |
| | D4 Rider Setup | 38 |
| | D6 Available | 39, 40, 41 |
| | D7 Gigs | P1, P2, P3, P4 |
| | D8 Deliveries | 42, 43, 75/76 (chat with the customer) |
| | D9 Profile | 37, 39, 6 |
| Admin | A1 Splash | 7 |
| | A2 Login | 4 |
| | A4 Dashboard | 44, 64 |
| | A5 Restaurants (+ reject dialog, commission edit, Home categories) | 45, 46, 47, 63, 86, 87 |
| | A6 Users | 48, 49 |
| | A7 Delivery | 50, 51 |
| | A8 Orders | 52 |
| | A9 Coupons | 53, 55, 56, 57 |
| | A10 Banners | 58, 59, 60, 61, 62 |
| | A12 Food Menus (+ Restaurants row "Menu" button) | 45, 79, 80, 81, 82, 83, 84, 86, 87 |
| | A13 Home Categories | 88, 89, 90, 91, 92 |
| | Rail · Log out | 6 |

---

## 5. API-to-table mapping

R = read, I = insert, U = update, D = delete. "T" means the action happens through a trigger.

| # | Endpoint | Tables |
|---|---|---|
| 1 | POST otp/request | users R · otp_requests R I |
| 2 | POST otp/verify | otp_requests R U · users R I/U (`is_phone_verified`, `last_login_at`) · refresh_tokens I |
| 3 | POST register | users I · refresh_tokens I |
| 4 | POST login | users R U (`last_login_at`) · refresh_tokens I |
| 5 | POST token/refresh | refresh_tokens R U (`revoked_at` on the old one) I (the new one) |
| 6 | POST logout | refresh_tokens U (`revoked_at`) |
| 77 | POST forgot password | users R (Redis holds the hashed code; no table) |
| 78 | POST reset password | users U (`password_hash`) · refresh_tokens U (`revoked_at`, all of the user's) |
| 7 | GET me | users R |
| 8 | PATCH me | users U (`full_name`, `phone_number`) |
| 9 | GET addresses | addresses R |
| 10 | POST addresses | addresses I (and U the old default if `is_default`) |
| 11 | PATCH address | addresses U (clear the old default, then set the new one, in one transaction) |
| 12 | DELETE address | addresses D (past orders keep their text snapshot; `orders.delivery_address_id` → NULL) |
| 13 | GET restaurants | restaurants R (`delivery_radius_km` with lat/lng) · delivery_slabs R (last slab) · restaurant_category_links R · restaurant_images R · business_hours R (`restaurant_is_open_now`) · favorites R |
| 14 | GET categories | restaurant_categories R |
| 15 | GET restaurant | restaurants R · restaurant_images R · business_hours R · favorites R |
| 16 | GET favorites | favorites R ⋈ restaurants R |
| 17/18 | POST/DELETE favorite | favorites I / D |
| 19 | GET menu | menu_categories R · foods R · food_pricing R · food_variants R · food_addons R |
| 20 | GET food reviews | food_reviews R ⋈ users R (`full_name` → `user_name`) |
| 21 | GET owner foods | foods R |
| 22 | POST food | foods I |
| 23 | PATCH availability | foods U (`is_available`) |
| 126 | PATCH dish | foods U (`name`, `base_price`, `food_type`, `description`) |
| 85 | POST owner food image | restaurants R (ownership) · foods U (`image_url`); file in Supabase Storage `foods` bucket |
| 79 | GET admin menu | restaurants R · menu_categories R · foods R |
| 80 | POST admin food | restaurants R · menu_categories R · foods I · admin_audit_logs I |
| 81 | PATCH admin food | foods U · menu_categories R · admin_audit_logs I |
| 82 | DELETE admin food | foods D (cascades food_variants, food_addons, food_reviews; order_items.food_id → NULL) · admin_audit_logs I |
| 83 | POST admin food image | foods U (`image_url`) · admin_audit_logs I; file in Supabase Storage `foods` bucket |
| 84 | POST admin menu category | restaurants R · menu_categories I · admin_audit_logs I |
| 107 | POST order quote | same reads as #24 (coupons R without lock) · no writes |
| 24 | POST orders | restaurants R (lat/lng, `packing_charge`, `delivery_radius_km`, `commission_rate_percent`) · billing_settings R · delivery_slabs R · business_hours R · addresses R (lat/lng required) · foods R · food_variants R · food_addons R · coupons R U (`FOR UPDATE`, `times_used` + 1, optional) · orders I · order_items I · order_item_addons I · order_status_history I (T) |
| 25 | GET orders | orders R · order_items R · order_item_addons R · restaurants R · delivery_partners ⋈ users R |
| 26 | GET order | as #25 + order_status_history R |
| 27 | POST cancel | orders U (`status`, `cancellation_reason`; T stamps `cancelled_at` and `cancelled_by`) · order_status_history I (T) |
| 28 | POST review | order_reviews I/U (T checks the order is delivered) · restaurants U (`average_rating`, `total_reviews`) · delivery_partners U (`rating_avg`) |
| 29 | GET restaurant orders | orders R · order_items R · order_item_addons R · users R (customer) |
| 30 | PATCH order status | orders U (`status`, `estimated_prep_minutes`; T stamps) · order_status_history I (T) · notifications I (`ready_for_pickup`: one INSERT … SELECT for the online riders) |
| 31 | GET my restaurant | restaurants R |
| 32 | POST restaurant | restaurants I, business_hours I |
| 33 | GET dashboard | restaurant_today_stats R (← orders, restaurants) |
| 34 | PATCH restaurant status | restaurants U (`is_accepting_orders`) |
| 35 | GET hours | business_hours R |
| 36 | PUT hours | business_hours D + I (or `INSERT … ON CONFLICT (restaurant_id, day_of_week) DO UPDATE`) |
| 37 | GET partner | delivery_partners R |
| 38 | POST partner | delivery_partners I |
| 39 | PATCH partner status | delivery_partners U (`status`) |
| 40 | GET available jobs | orders R (`orders_job_board_idx`) · order_items R · restaurants R · order_rider_releases R · delivery_partner_locations I/U (with lat/lng) |
| 41 | POST accept | orders U (`delivery_partner_id`, `pickup_code`; status unchanged) · delivery_partners U (`status` → on_delivery) · wallet_entries R + billing_settings R (cash limit, COD only) · notifications I |
| 127 | POST decline | order_rider_releases I (`reason = 'declined'`) |
| 128–129 | GET/PUT schedule | business_hour_slots S / D + I · business_hours U |
| 130–132 | special days | restaurant_special_days S / upsert / D |
| 133 | PATCH pause | restaurants U (`busy_until`, `closed_until`) |
| 124 | POST arrived | orders U (`rider_arrived_at`) · notifications I |
| 125 | POST pickup | orders U (`status` → out_for_delivery; T stamps `picked_up_at`) · order_status_history I (T) · notifications I |
| 42 | GET my deliveries | orders R · order_items R · restaurants R · users R (customer) |
| 43 | POST deliver | orders R (online paid?) U (`status` → delivered, `payment_status` → paid for COD; T stamps `delivered_at`) · order_status_history I (T) · delivery_partners U (`total_deliveries` + 1, `status`) · wallet_entries I (`ON CONFLICT DO NOTHING`) · notifications I |
| 93 | GET earnings | delivery_partners R · orders R (delivered, by `delivered_at`) |
| 98 | GET restaurant earnings | restaurants R (owner, `commission_rate_percent`) · orders R (delivered, by `delivered_at`) |
| 99 | GET restaurant coupons | restaurants R (owner) · coupons R (`restaurant_id`) |
| 100 | POST restaurant coupon | restaurants R (owner) · coupons R (code taken?) I |
| 101 | PATCH restaurant coupon | restaurants R (owner) · coupons U |
| 102 | GET analytics | restaurants R (owner, `commission_rate_percent`) · orders R (delivered, by `delivered_at`) |
| 103 | GET bank account | restaurants R (owner) · restaurant_bank_accounts R |
| 104 | PUT bank account | restaurants R (owner) · restaurant_bank_accounts I/U (`ON CONFLICT (restaurant_id)`) |
| 105 | GET payouts | restaurants R (owner, `commission_rate_percent`) · orders R (delivered) |
| 106 | PATCH delivery radius | restaurants U (`delivery_radius_km`) |
| 110 | GET rider wallet | delivery_partners R · wallet_entries R ⋈ orders R · payout_statements R · billing_settings R |
| 111 | GET restaurant wallet | restaurants R (owner) · wallet_entries R ⋈ orders R · payout_statements R |
| 112 | GET statement | payout_statements R ⋈ restaurants R (owner) · wallet_entries R |
| 119 | GET/PUT restaurant UPI | restaurants R (owner) U (`upi_id`) |
| 120 | PUT rider UPI | delivery_partners U (`upi_id`) |
| 121 | GET live offers | coupons R, restaurants R |
| 122 | GET reverse geocode | none (Google + Redis cache) |
| 94/95 | GET notifications / unread count | notifications R |
| 96/97 | POST read / read all | notifications U (`read_at`) |
| 123 | POST push device | user_device_tokens I/U (upsert by token) |
| P1/P2 | GET shifts | shifts R · shift_bookings R |
| P3 | POST book | shift_bookings I (T updates `shifts.booked_count`) |
| P4 | POST cancel | shift_bookings U (`status`, `cancelled_at`; T updates `shifts.booked_count`) |
| 44 | GET stats | admin_dashboard_stats R (← users, restaurants, orders, delivery_partners, commission) · restaurants R ⋈ users R (`top_restaurants`) |
| 45 | GET admin restaurants | restaurants R |
| 46 | POST approve | restaurants U (`approval_status`, `reviewed_by`, `reviewed_at`) · admin_audit_logs I |
| 47 | POST reject | restaurants U (+ `rejection_reason`) · admin_audit_logs I |
| 48 | GET admin users | users R (`users_search_trgm_idx`) |
| 49 | PATCH user status | users U (`is_active`; T protects the last admin) · refresh_tokens U (revoke on deactivate, designed) · admin_audit_logs I |
| 50 | GET admin partners | delivery_partners R ⋈ users R |
| 51 | POST verify | delivery_partners U (`is_verified`, `verified_by`, `verified_at`; `status` → offline on unverify) · admin_audit_logs I · notifications I (on verify) |
| 52 | GET admin orders | orders R ⋈ restaurants R ⋈ users R |
| 53 | GET coupons | coupons R (active, currently valid; platform + `?restaurant_id`'s own) |
| 54 | POST validate coupon | coupons R (unlocked preview; `FOR UPDATE` only when #24 consumes it) |
| 55 | GET admin coupons | coupons R |
| 56 | POST coupon | coupons I · admin_audit_logs I |
| 57 | PATCH coupon | coupons U · admin_audit_logs I |
| 58 | GET banners | banners R (active, `sort_order`) |
| 59 | GET admin banners | banners R |
| 60 | POST banner | banners I · admin_audit_logs I |
| 61 | PATCH banner | banners U · admin_audit_logs I |
| 62 | DELETE banner | banners D · admin_audit_logs I |
| 63 | PATCH commission | restaurants U (`commission_rate_percent`, `packing_charge`) · admin_audit_logs I |
| 108 | GET billing settings | billing_settings R · delivery_slabs R |
| 109 | PUT billing settings | billing_settings U (`FOR UPDATE`, incl. `rider_cash_limit`) · delivery_slabs D + I · admin_audit_logs I |
| 113 | GET balances | restaurants / delivery_partners R ⋈ users R · wallet_entries R (sum) · restaurant_bank_accounts / rider_bank_accounts R |
| 114 | POST entry | restaurants / delivery_partners R (exists) · wallet_entries I · admin_audit_logs I |
| 115 | GET statements | payout_statements R ⋈ restaurants / delivery_partners / users / bank accounts R |
| 116 | POST generate | wallet_entries R (`FOR UPDATE`) U (`statement_id`) · payout_statements I · admin_audit_logs I |
| 117 | POST pay | payout_statements R (`FOR UPDATE`) U (`reference`, `paid_at`, `paid_by`) · wallet_entries I (payout) · admin_audit_logs I |
| 118 | GET CSV | as 115 |
| 86 | GET restaurant categories | restaurants R · restaurant_categories R · restaurant_category_links R |
| 87 | PUT restaurant categories | restaurants R · restaurant_categories R · restaurant_category_links D + I · admin_audit_logs I |
| 88 | GET home categories | restaurant_categories R · restaurant_category_links R (count) |
| 89 | POST home category | restaurant_categories I · admin_audit_logs I |
| 90 | PATCH home category | restaurant_categories U (`name`, `sort_order`) · admin_audit_logs I |
| 91 | DELETE home category | restaurant_categories D (cascades restaurant_category_links) · admin_audit_logs I |
| 92 | POST home category image | restaurant_categories U (`icon_url`) · admin_audit_logs I; file in Supabase Storage `categories` bucket |
| 64 | GET admin top restaurants | restaurants R ⋈ users R (owner phone) ⋈ orders R (delivered count) |
| 65 | POST banner image | no DB write — uploads to Supabase Storage, returns a `url` for #60/#61 |
| 66 | POST firebase | users R I/U (`is_phone_verified`, `last_login_at`, `gender`) · refresh_tokens I · notifications I (new Pilot or Partner: `welcome`). No `otp_requests` row — Firebase verifies the SMS code itself. |
| 67 | POST payments create | orders R U (lock, FOR UPDATE) · payments R (resume pending) I |
| 68 | POST payments confirm | orders R U (`payment_status`) · payments R U (`status`, `paid_at`, `provider_payment_id`) |
| 70 | PUT rider location | orders R (the rider's held `ready_for_pickup`/`out_for_delivery` orders) · delivery_partner_locations I/U (upsert on `partner_id`) |
| 72 | PATCH restaurant location | restaurants U (`address_line`, `city`, `latitude`, `longitude`) |
| 71 | GET order tracking | orders R · restaurants R (lat/lng) · delivery_partner_locations R (only while out for delivery) |
| 75 | GET order chat | orders R (ownership) · order_messages R |
| 76 | POST order message | orders R (ownership, status, rider) · order_messages I |
| 69 | POST payments webhook | payment_webhook_events I (dedupe) · payments R U · orders U (`payment_status`) |
| 73 | GET admin gigs | shifts R · shift_bookings R |
| 74 | POST admin gig | shifts I · admin_audit_logs I |

---

## 6. Table relationship diagram

```mermaid
erDiagram
    users ||--o{ otp_requests : "phone (no FK)"
    users ||--o{ refresh_tokens : has
    users ||--o{ addresses : saves
    users ||--o| restaurants : "owns (owner_id UNIQUE)"
    users ||--o| delivery_partners : "is (user_id PK)"
    users ||--o{ favorites : likes
    users ||--o{ orders : "places (customer_id)"
    users ||--o{ order_reviews : writes
    users ||--o{ food_reviews : writes
    users ||--o{ notifications : receives
    users ||--o{ user_device_tokens : registers
    users ||--o{ admin_audit_logs : "performs (admin_id)"

    restaurants ||--o{ restaurant_images : shows
    restaurants ||--o{ restaurant_category_links : "tagged"
    restaurant_categories ||--o{ restaurant_category_links : groups
    restaurants ||--o{ business_hours : opens
    restaurants ||--o{ favorites : "liked in"
    restaurants ||--o{ menu_categories : has
    restaurants ||--o{ foods : sells
    menu_categories |o--o{ foods : contains
    foods ||--o{ food_variants : "sized as"
    foods ||--o{ food_addons : "extras"
    foods ||--o{ food_reviews : "rated in"

    restaurants ||--o{ orders : receives
    addresses |o--o{ orders : "snapshot from"
    delivery_partners |o--o{ orders : delivers
    orders ||--|{ order_items : contains
    foods |o--o{ order_items : "copied from"
    food_variants |o--o{ order_items : "copied from"
    order_items ||--o{ order_item_addons : has
    food_addons |o--o{ order_item_addons : "copied from"
    orders ||--o{ order_status_history : logs
    orders ||--o| order_reviews : "reviewed by"
    orders ||--o{ payments : "paid by"
    payments ||--o{ payment_refunds : refunds

    delivery_partners ||--o| delivery_partner_locations : "last seen"
    shifts ||--o{ shift_bookings : "booked as"
    delivery_partners ||--o{ shift_bookings : books
```

**Delete rules:**
- `CASCADE` removes the children: a user's addresses and tokens; a restaurant's dishes, hours and images; an order's items and history.
- `RESTRICT` blocks the delete: an order's customer and restaurant, and a payment's order.
- `SET NULL` keeps history intact: an order's address, food, variant and add-on references, and who reviewed or verified something.

---

## 7. End-to-end flow diagrams

### 7.1 One order across all four apps

```mermaid
sequenceDiagram
    actor Cu as Customer app
    actor Re as Restaurant app
    actor Ri as Rider app
    actor Ad as Admin app
    participant API
    participant DB as PostgreSQL

    Cu->>API: POST /orders/ {restaurant_id, address_id, items, payment_method}
    API->>DB: BEGIN · check open/approved · price items from foods/variants/addons
    API->>DB: INSERT orders (placed) + order_items + order_item_addons
    DB-->>DB: trigger → order_status_history (null → placed)
    API-->>Cu: 201 {data: Order GRD-1001}
    loop every 20 s
        Re->>API: GET /orders/restaurant-orders/
        API->>DB: SELECT orders WHERE restaurant_id = mine
    end
    Re->>API: PATCH /orders/{id}/status/ {accepted, prep 20}
    API->>DB: SET LOCAL app.user_id · UPDATE orders
    DB-->>DB: trigger checks placed→accepted, stamps accepted_at, logs
    Re->>API: PATCH … {preparing} then {ready_for_pickup}
    DB-->>DB: ready_at stamped · order appears on orders_job_board_idx
    loop every 15 s while online
        Ri->>API: GET /delivery/orders/available/
    end
    Ri->>API: POST /delivery/orders/{id}/accept/
    API->>DB: UPDATE orders SET delivery_partner_id, status=out_for_delivery WHERE delivery_partner_id IS NULL
    DB-->>DB: orders_rider_locked + status trigger · picked_up_at
    Ri->>API: POST /delivery/orders/{id}/deliver/
    API->>DB: UPDATE orders delivered (+ paid if COD) · delivery_partners.total_deliveries+1
    loop every 15 s while active
        Cu->>API: GET /orders/{id}/
    end
    Cu->>API: POST /orders/{id}/review/ {rating 5, delivery_rating 4}
    API->>DB: INSERT order_reviews (trigger: must be delivered) · update averages
    Ad->>API: GET /orders/admin/all/?status=delivered
```

### 7.2 Onboarding and approval

```mermaid
flowchart LR
    subgraph Restaurant
      R1[Register] -->|POST /auth/register/| U1[(users: restaurant_owner)]
      R2[Setup] -->|POST /restaurants/| RS[(restaurants: pending)]
    end
    subgraph Rider
      D1[Register] -->|POST /auth/register/| U2[(users: delivery_partner)]
      D2[Rider Setup] -->|POST /delivery/partners/me/| DP[(delivery_partners: unverified, offline)]
    end
    subgraph Admin
      A1[Restaurants] -->|POST approve / reject| RS
      A2[Delivery] -->|POST verify| DP
    end
    RS -->|approved → switch allowed| SW[is_accepting_orders]
    DP -->|verified → may go online| ON[status online]
```

### 7.3 Authentication (all apps)

```mermaid
flowchart TD
    Start([App start]) --> T{token on device?}
    T -->|no| L[Login / Phone entry]
    T -->|yes| ME[GET /auth/me/]
    ME -->|200 + right role| GATE{restaurant or rider profile needed?}
    ME -->|401| RF[POST /auth/token/refresh/]
    RF -->|ok| ME
    RF -->|fail| L
    GATE -->|customer / admin| HOME[Home / Dashboard]
    GATE -->|owner| GR[GET /restaurants/mine/] -->|none| SETUP1[Setup]
    GR -->|found| HOME
    GATE -->|rider| GP[GET /delivery/partners/me/] -->|404| SETUP2[Rider Setup]
    GP -->|found| HOME
```

---

## 8. Platform-wide recommendations

| # | Priority | Recommendation | Why |
|---|---|---|---|
| P1 | High | Build a **service layer** (`OrderService.place`, `OrderService.transition`, `RestaurantService.approve`, …) that every view calls. Each method sets `app.user_id`, opens one transaction and maps DB errors to section 1.3. | Order status is changed by four apps through five endpoints, and all of them must behave the same way |
| P2 | High | Replace polling (customer 15 s, restaurant 20 s, rider 15 s) with **push**. The schema already has `user_device_tokens` and `notifications`. Or use a WebSocket channel per order and per restaurant. | Cuts load and makes updates instant; the polling timers also never stop after logout in three apps |
| P3 | High | **Enforce roles on the server** for every endpoint. The restaurant and rider apps do no role check. | Any logged-in account could call the partner or rider endpoints |
| P4 | High | **Gate actions on approval and verification on the server**: switch on, order acceptance, rider online, job accept. The apps don't gate them. | The DB refuses a pending restaurant's switch and an unverified rider going online, but job acceptance still needs a server check |
| P5 | Medium | Add an `idempotency_key` to `POST /orders/` from the app, and return the existing order on a retry. | The schema already supports it, and it prevents double orders on a flaky network |
| P6 | Done | ~~Add the missing online-payment flow~~ — built: `payments` rows, Razorpay (create/confirm/webhook, §2.9 #67-69), Checkout + Order Detail's Complete/Retry Payment, an unpaid order hidden from the restaurant. | Refunds (`payment_refunds`) and an admin payments view are still open |
| P7 | Medium | Write `admin_audit_logs` in every admin action. | The table exists, but nothing writes to it |
| P8 | Medium | Add pagination to every admin list and the restaurant order list. | The old endpoints return one page only |
| P9 | Low | Use one shared "order card" serializer with role-based fields (customer phone visible only to the restaurant, the assigned rider and admins). | The same order is shown in four apps |
