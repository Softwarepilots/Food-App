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

All 61 endpoints the four apps call, plus the 4 gig endpoints P1–P4 (proposed at first, now built). **App** column: C = customer, R = restaurant, D = rider, A = admin.

### 2.1 Auth and account

| # | Method | Endpoint | App | Request body / query | Response `data` |
|---|---|---|---|---|---|
| 1 | POST | `/auth/otp/request/` | C | `{ "phone_number": "+919876543210" }` | `{ "is_new_user": true }` |
| 2 | POST | `/auth/otp/verify/` | C | `{ "phone_number", "otp": "482913", "full_name"? }` | `{ "user": User, "access", "refresh" }` |
| 3 | POST | `/auth/register/` | R, D | `{ "email", "phone_number", "full_name", "password", "role": "restaurant_owner" \| "delivery_partner" }` | `{ "user", "access", "refresh" }` |
| 4 | POST | `/auth/login/` | R, D, A | `{ "email", "password", "role"? }` | `{ "user", "access", "refresh" }`. Optional `role` (`restaurant_owner` / `delivery_partner` / `admin`): if the account has another role → 403 `permission_denied`, no tokens. Checked after the password, so a wrong password is still 401. R sends `"restaurant_owner"`, A sends `"admin"`. |
| 5 | POST | `/auth/token/refresh/` | all | `{ "refresh" }` | `{ "access", "refresh" }` |
| 6 | POST | `/auth/logout/` | all | `{ "refresh" }` | `null` |
| 7 | GET | `/auth/me/` | all | — | `User` |
| 8 | PATCH | `/auth/me/` | C | `{ "full_name", "phone_number", "otp"? }` | `User`. A **different** `phone_number` needs `otp`: the code #1 sent to the new number (checked like #2: attempts, expiry, single use). Missing → 400 `details.otp`; number taken → 400 `details.phone_number`. |

`User` = `{ id, email, phone_number, full_name, role, profile_image_url, is_phone_verified, is_email_verified, is_active, created_at }`

### 2.2 Customer addresses

| # | Method | Endpoint | Request | Response `data` |
|---|---|---|---|---|
| 9 | GET | `/auth/addresses/` | — | `Address[]` |
| 10 | POST | `/auth/addresses/` | `{ label, address_line1, address_line2?, city, state, pincode, latitude?, longitude?, is_default? }` | `Address` |
| 11 | PATCH | `/auth/addresses/{id}/` | `{ "is_default": true }` (the app sends only this) | `Address` |
| 12 | DELETE | `/auth/addresses/{id}/` | — | `null` |

`Address` = `{ id, label: home|work|other, address_line1, address_line2, city, state, pincode, latitude, longitude, is_default }`

### 2.3 Restaurants (customer side)

| # | Method | Endpoint | Request | Response `data` |
|---|---|---|---|---|
| 13 | GET | `/restaurants/` | `?page&search&category&cuisine&city&lat&lng&only_open&veg` | `RestaurantCard[]` + `meta` |
| 14 | GET | `/restaurants/categories/` | — | `[{ id, slug, name, icon_url }]` |
| 15 | GET | `/restaurants/{id}/` | — | `RestaurantCard` + `business_hours[]`, `description`, `delivery_radius_km` |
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

`Food` = `{ id, name, description, image_url, primary_image_url, food_type, base_price, gst_rate, pricing:{ unit_price, discount_amount, price_after_discount, gst_rate, gst_amount, final_price }, is_available, is_in_stock, is_bestseller, is_orderable, calories, preparation_time_minutes, average_rating, total_reviews, variants:[{ id, name, price, is_default, is_available, is_in_stock, is_orderable }], addons:[{ id, name, price, is_available, max_quantity }] }`

### 2.5 Orders

| # | Method | Endpoint | App | Request | Response `data` |
|---|---|---|---|---|---|
| 24 | POST | `/orders/` | C | see below | `Order` |
| 25 | GET | `/orders/` | C | `?page` | `Order[]` + `meta` |
| 26 | GET | `/orders/{id}/` | C | — | `Order` |
| 27 | POST | `/orders/{id}/cancel/` | C | `{ "reason"? }` | `Order` |
| 28 | POST | `/orders/{id}/review/` | C | `{ rating, delivery_rating?, comment? }` | `null` |
| 29 | GET | `/orders/restaurant-orders/` | R | `?page&page_size` (the app asks for 100) | `Order[]` + `meta` (with `customer_name`, `customer_phone`, `accept_deadline`) |
| 30 | PATCH | `/orders/{id}/status/` | R | `{ "status": "accepted", "prep_time_minutes": 20 }`; reject: `{ "status": "cancelled", "reason"? }` | `Order` |

Place-order request (`POST /orders/`):
```json
{
  "restaurant_id": "8b1c…",
  "address_id": "f02a…",
  "payment_method": "cod",
  "notes": "Less spicy please",
  "idempotency_key": "6f3e…",
  "items": [
    { "food_id": "a1…", "variant_id": "v2…", "quantity": 2,
      "addon_quantities": { "ad9…": 1 }, "notes": "No onion" }
  ]
}
```
`idempotency_key` is **built**: the app sends one per attempt; a retry with the same key returns the first order (200, not 201).
#24 is **built**. The server prices every line from the DB: unit = (variant `price` or `food_pricing.price_after_discount`) + add-ons; `tax_amount` = Σ round(line_total × `gst_rate`/100, 2); `delivery_fee` = the `DELIVERY_FEE` setting (flat, default 30.00); `discount_amount` = 0. A dish with sizes needs a `variant_id`. `payment_method: "online"` is refused with 400 until payments exist (P6).

#26 also returns `status_history:[{ to_status, changed_at }]` (built from `order_status_history`; lists leave it `[]`). #27 works only while `placed`/`accepted` (else 409). #28 needs a delivered order (else 409), replaces the one review per order, ignores `delivery_rating` when no rider was assigned, and recomputes `restaurants.average_rating/total_reviews` and `delivery_partners.rating_avg`.

`Order` = `{ id, order_number:"GRD-1001", restaurant_id, restaurant_name, restaurant_image_url, items:[{ id, food_name, variant_name, addon_names[], quantity, unit_price, line_total, notes }], delivery_address_text, status, payment_status, payment_method, subtotal, delivery_fee, tax_amount, discount_amount, total_amount, notes, created_at, accept_deadline, estimated_prep_minutes, estimated_delivery_at, delivery_partner_name, delivery_partner_phone, customer_name, customer_phone }`

### 2.6 Restaurant management (partner)

| # | Method | Endpoint | Request | Response `data` |
|---|---|---|---|---|
| 31 | GET | `/restaurants/mine/` | — | `OwnerRestaurant[]` (the app uses item 0) |
| 32 | POST | `/restaurants/` | `{ name, description?, address_line, city, latitude, longitude, pan_number, fssai_number, shop_license_number, gst_number? }` | `OwnerRestaurant` |
| 33 | GET | `/restaurants/{id}/dashboard/` | — | `{ restaurant_name, display_status, today_orders_count, pending_orders_count, completed_orders_count, cancellation_rate_percent, rating, today_sales, average_order_value }` |
| 34 | PATCH | `/restaurants/{id}/status/` | `{ "is_accepting_orders": true }` | `OwnerRestaurant` |
| 35 | GET | `/restaurants/{id}/business-hours/` | — | `[{ day_of_week, opening_time:"09:00:00", closing_time, is_closed }]` |
| 36 | **PUT** | `/restaurants/{id}/business-hours/` | `{ "entries": [ 7 × { day_of_week, opening_time, closing_time, is_closed } ] }` | same as 35 |
| 53 | GET | `/restaurants/{id}/documents/` | — | `RestaurantDocument[]` (FSSAI, PAN, GSTIN; another owner's id → 404) |
| 54 | POST | `/restaurants/{id}/documents/` | **multipart/form-data**: `document_type` (`fssai_license` \| `pan_card` \| `gstin_certificate`), `document_number`, `expiry_date` (`YYYY-MM-DD`, FSSAI only, must be in the future), `file` (PDF/JPG/PNG, ≤ 5 MB) | `RestaurantDocument` (201). Same type again replaces the file and goes back to `pending` |

`OwnerRestaurant` = `{ id, name, cover_image_url, address_line, city, average_rating, total_reviews, is_active, is_accepting_orders, approval_status, display_status }`
`RestaurantDocument` = `{ id, document_type, document_number, original_filename, content_type, file_size_bytes, expiry_date, verification_status: pending|approved|rejected, rejection_reason, reviewed_at, created_at, updated_at, file_url, download_url }`. Files live in the private Supabase Storage bucket `documents`; the table `restaurant_documents` (migration 0002) stores the object path only. `file_url` is a signed link valid for `SIGNED_URL_SECONDS` (300 s): open it right away, never store it. The number must match the restaurant's own `fssai_number` / `pan_number` / `gst_number` when that is set.

### 2.7 Delivery (rider)

| # | Method | Endpoint | Request | Response `data` |
|---|---|---|---|---|
| 37 | GET | `/delivery/partners/me/` | — | `Partner` or `404` (no profile) |
| 38 | POST | `/delivery/partners/me/` | `{ vehicle_type, vehicle_number, license_number }` | `Partner`. Documents (#59) or bank account (#60) missing → 400 that names them |
| 39 | PATCH | `/delivery/partners/me/status/` | `{ "status": "online" }` | `Partner` |
| 40 | GET | `/delivery/orders/available/` | `?page&page_size` | `Order[]` + `meta` (ready, unclaimed, oldest first; `customer_name`/`customer_phone` are `null`) |
| 41 | POST | `/delivery/orders/{id}/accept/` | — | `Order` |
| 42 | GET | `/delivery/orders/mine/` | `?page&page_size` | `Order[]` + `meta` (newest first; `customer_phone` only while `out_for_delivery`) |
| 43 | POST | `/delivery/orders/{id}/deliver/` | — | `Order` |
| 58 | GET | `/delivery/partners/me/documents/` | — | `RiderDocument[]` (the Setup files uploaded so far) |
| 59 | POST | `/delivery/partners/me/documents/` | **multipart/form-data**: `document_type` (`aadhaar` \| `voter_id` \| `pan_card` \| `driving_licence` \| `selfie`), `file` (PDF/JPG/PNG, ≤ 5 MB; the selfie must be a photo) | `RiderDocument` (201). Same type again replaces the file. Verified rider → 409 |
| 60 | PUT | `/delivery/partners/me/bank-account/` | `{ account_number, ifsc_code }` (9–18 digits; IFSC like `SBIN0001234`) | `{ account_last4, ifsc_code }`: never the full number. Verified rider → 409 |
| P1 | GET | `/delivery/shifts/` | `?page&page_size` | `Shift[]` + `meta` (slots that haven't ended, soonest first) |
| P2 | GET | `/delivery/shifts/mine/` | — | `Shift[]` (my active bookings that haven't ended) |
| P3 | POST | `/delivery/shifts/{id}/book/` | — | `Shift` (verified riders only; full, already booked or started → 409) |
| P4 | POST | `/delivery/shifts/{id}/cancel/` | — | `Shift` (before the slot starts; not booked → 404) |

`Partner` = `{ user_id, vehicle_type, vehicle_number, license_number, status: offline|online|on_delivery, is_verified, rating_avg, total_deliveries }`
`RiderDocument` = `{ document_type, original_filename, content_type, file_size_bytes, updated_at }`. Tables `rider_documents` and `rider_bank_accounts` (migration 0004); files under `riders/<user_id>/` in the private `documents` bucket. No Aadhaar number is stored.
`Shift` = `{ id, date, start_time, end_time, rate_min_per_hour, rate_max_per_hour, is_peak, capacity, booked_count, is_full, is_booked_by_me }`

### 2.8 Admin

| # | Method | Endpoint | Request | Response `data` |
|---|---|---|---|---|
| 44 | GET | `/dashboard/stats/` | — | `{ users{total, customer, restaurant_owner, delivery_partner, admin}, restaurants{total, pending, approved, rejected}, orders{active, today_count, today_revenue, total}, delivery{online, unverified, total} }` |
| 45 | GET | `/restaurants/admin/all/` | `?approval_status` | `[{ id, name, city, approval_status, is_active, is_accepting_orders, rejection_reason }]` |
| 46 | POST | `/restaurants/{id}/approve/` | — | same row |
| 47 | POST | `/restaurants/{id}/reject/` | `{ "reason": "FSSAI number does not match the licence copy" }` | same row |
| 48 | GET | `/auth/admin/users/` | `?role&search` | `[{ id, full_name, email, phone_number, role, is_active, created_at }]` |
| 49 | PATCH | `/auth/admin/users/{id}/status/` | `{ "is_active": false }` | same row |
| 50 | GET | `/delivery/admin/partners/` | `?is_verified` | `[{ user_id, full_name, phone_number, vehicle_type, vehicle_number, status, is_verified, total_deliveries, rating_avg }]` |
| 51 | POST | `/delivery/admin/partners/{id}/verify/` | `{ "is_verified": true }` | same row |
| 61 | GET | `/delivery/admin/partners/{id}/documents/` | — | `RiderKyc` = `{ license_number, account_number, ifsc_code, documents: [RiderDocument + file_url, download_url] }`. Links last 5 minutes; bank fields are `null` when never given; no profile → 404 |
| 52 | GET | `/orders/admin/all/` | `?status&page&page_size` | `[{ id, order_number, restaurant_name, customer_name, status, total_amount, created_at }]` + `meta` |
| 55 | GET | `/restaurants/admin/{id}/documents/` | — | `RestaurantDocument[]` of any restaurant (empty when nothing was uploaded; unknown id → 404) |
| 56 | POST | `/restaurants/admin/{id}/documents/{documentId}/approve/` | `{ "updated_at": "<as received>" }` | `RestaurantDocument`. Replaced since it was loaded, or already approved → 409 |
| 57 | POST | `/restaurants/admin/{id}/documents/{documentId}/reject/` | `{ "updated_at": "<as received>", "reason": "The photo is blurry" }` | `RestaurantDocument`. Same 409s; blank reason → 400 |
| 70 | GET | `/delivery/admin/shifts/` | `?page&page_size` | `Shift[]` + `meta` (gigs that haven't ended, soonest first) |
| 71 | POST | `/delivery/admin/shifts/` | `{ date, start_time, end_time, rate_min_per_hour, rate_max_per_hour, capacity, is_peak?, city? }` (Karaikal time; `city` defaults to `Karaikal`) | `Shift` (201). Start in the past → 400; same city, date and start time → 409 |

### 2.9 Request-type usage

- **GET** reads. 23 endpoints, plus 2 proposed.
- **POST** creates or performs an action, such as cancel, accept, approve or book. 19 endpoints, plus 2 proposed.
- **PATCH** changes one or two fields. 7 endpoints: the profile, an address's default flag, the accepting-orders switch, dish availability, order status (restaurant), rider status, and the admin's user activate/deactivate.
- **PUT** replaces a whole set. **Only one:** business hours.
- **DELETE** removes. 2 endpoints: an address and a favourite.

---

## 3. Database mapping

What each table is, who writes it, and which endpoints touch it.

| Table / view | Purpose | Written by (endpoint #) | Read by (endpoint #) |
|---|---|---|---|
| `users` | Every account, one role each | 2, 3, 4 (`last_login_at`), 8, 49 | 2, 4, 7, 29 (customer name), 40–43, 45–52 |
| `otp_requests` | Hashed OTP codes, attempt counts | 1 (insert), 2 (`attempts`, `consumed_at`) | 1 (rate limit), 2 |
| `refresh_tokens` | Revocable refresh tokens | 2, 3, 4, 5 (rotate), 6 (`revoked_at`) | 5 |
| `addresses` | Customer delivery addresses | 10, 11, 12 | 9, 24 (snapshot) |
| `restaurant_categories`, `restaurant_category_links` | Home and list category chips | admin/seed only | 13, 14 |
| `restaurants` | Restaurant profile, compliance, approval, switches | 32, 34, 46, 47 | 13, 15, 16, 24, 31, 33, 45 |
| `restaurant_images` | Picture gallery | not written by any app | 13, 15 |
| `business_hours` | One row per weekday | 36 | 13 (`only_open`), 15, 35 |
| `favorites` | Customer ↔ restaurant | 17, 18 | 13, 15, 16 (`is_favorite`) |
| `menu_categories` | Menu tabs | not written by any app | 19 |
| `foods` | Dishes | 22, 23 | 19, 21, 24 |
| `food_variants`, `food_addons` | Sizes and extras | not written by any app | 19, 24 |
| `food_pricing` (view) | Price after discount and GST | — | 19, 24 |
| `orders` | One row per order | 24, 27, 30, 41, 43 | 25, 26, 29, 33, 40, 42, 44, 52 |
| `order_items`, `order_item_addons` | Lines and extras, with prices copied in | 24 | 25, 26, 29, 40, 42 |
| `order_status_history` | Every status change and its actor (written by trigger) | 24, 27, 30, 41, 43 (via trigger) | 26 (timeline) |
| `payments`, `payment_refunds`, `payment_webhook_events` | Online payment attempts and refunds | none today (no payment screen) | — |
| `order_reviews` | One review per delivered order | 28 | 15 (rating) |
| `food_reviews` | Per-dish reviews | none (no UI writes them) | 20 |
| `delivery_partners` | Rider profile, verification, status | 38, 39, 43 (`total_deliveries`), 51 | 26 (partner name), 37, 44, 50 |
| `delivery_partner_locations` | Rider's latest position | none today | — |
| `shifts`, `shift_bookings` | Gig slots and bookings (`booked_count` kept by trigger) | P3, P4 | P1, P2 |
| `restaurant_today_stats` (view) | Partner dashboard figures | — | 33 |
| `admin_dashboard_stats` (view) | The 16 admin figures | — | 44 |
| `admin_audit_logs` | Admin actions, with before/after values | 46, 47, 49, 51 (designed) | none today |
| `notifications`, `user_device_tokens` | In-app and push notifications | none today (push was removed) | — |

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
| | C12 Checkout | 9, 24 |
| | C13 Add Address | 10 |
| | C14 Order Detail | 26, 27, 28 |
| | C15 Edit Profile | 8 |
| | C16 Address List | 9, 11, 12 |
| | C17 Favorites | 16, 18 |
| Restaurant | R1 Splash | 7, 31 |
| | R2 Login | 4 |
| | R3 Register | 3 |
| | R4 Setup | 32 |
| | R6 Dashboard | 33, 34 |
| | R7 Orders (+ R7a prep sheet) | 29, 30 |
| | R8 Menu | 21, 23 |
| | R9 Add Dish | 22 |
| | R10 Settings | 34, 6 |
| | R11 Business Hours | 35, 36 |
| Rider | D1 Splash | 7, 37 |
| | D2 Login | 4 |
| | D3 Register | 3 |
| | D4 Rider Setup | 38 |
| | D6 Available | 39, 40, 41 |
| | D7 Gigs | P1, P2, P3, P4 |
| | D8 Deliveries | 42, 43 |
| | D9 Profile | 37, 39, 6 |
| Admin | A1 Splash | 7 |
| | A2 Login | 4 |
| | A4 Dashboard | 44 |
| | A5 Restaurants (+ reject dialog) | 45, 46, 47 |
| | A6 Users | 48, 49 |
| | A7 Delivery | 50, 51 |
| | A8 Orders | 52 |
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
| 7 | GET me | users R |
| 8 | PATCH me | users U (`full_name`, `phone_number`) |
| 9 | GET addresses | addresses R |
| 10 | POST addresses | addresses I (and U the old default if `is_default`) |
| 11 | PATCH address | addresses U (clear the old default, then set the new one, in one transaction) |
| 12 | DELETE address | addresses D (past orders keep their text snapshot; `orders.delivery_address_id` → NULL) |
| 13 | GET restaurants | restaurants R · restaurant_category_links R · restaurant_images R · business_hours R (`restaurant_is_open_now`) · favorites R |
| 14 | GET categories | restaurant_categories R |
| 15 | GET restaurant | restaurants R · restaurant_images R · business_hours R · favorites R |
| 16 | GET favorites | favorites R ⋈ restaurants R |
| 17/18 | POST/DELETE favorite | favorites I / D |
| 19 | GET menu | menu_categories R · foods R · food_pricing R · food_variants R · food_addons R |
| 20 | GET food reviews | food_reviews R ⋈ users R (`full_name` → `user_name`) |
| 21 | GET owner foods | foods R |
| 22 | POST food | foods I |
| 23 | PATCH availability | foods U (`is_available`) |
| 24 | POST orders | restaurants R · business_hours R · addresses R · foods R · food_variants R · food_addons R · orders I · order_items I · order_item_addons I · order_status_history I (T) |
| 25 | GET orders | orders R · order_items R · order_item_addons R · restaurants R · delivery_partners ⋈ users R |
| 26 | GET order | as #25 + order_status_history R |
| 27 | POST cancel | orders U (`status`, `cancellation_reason`; T stamps `cancelled_at` and `cancelled_by`) · order_status_history I (T) |
| 28 | POST review | order_reviews I/U (T checks the order is delivered) · restaurants U (`average_rating`, `total_reviews`) · delivery_partners U (`rating_avg`) |
| 29 | GET restaurant orders | orders R · order_items R · order_item_addons R · users R (customer) |
| 30 | PATCH order status | orders U (`status`, `estimated_prep_minutes`; T stamps) · order_status_history I (T) |
| 31 | GET my restaurant | restaurants R |
| 32 | POST restaurant | restaurants I |
| 33 | GET dashboard | restaurant_today_stats R (← orders, restaurants) |
| 34 | PATCH restaurant status | restaurants U (`is_accepting_orders`) |
| 35 | GET hours | business_hours R |
| 36 | PUT hours | business_hours D + I (or `INSERT … ON CONFLICT (restaurant_id, day_of_week) DO UPDATE`) |
| 37 | GET partner | delivery_partners R |
| 38 | POST partner | delivery_partners I |
| 39 | PATCH partner status | delivery_partners U (`status`) |
| 40 | GET available jobs | orders R (`orders_job_board_idx`) · order_items R · restaurants R |
| 41 | POST accept | orders U (`delivery_partner_id`, `status` → out_for_delivery; T stamps `picked_up_at`) · order_status_history I (T) · delivery_partners U (`status` → on_delivery) |
| 42 | GET my deliveries | orders R · order_items R · restaurants R · users R (customer) |
| 43 | POST deliver | orders U (`status` → delivered, `payment_status` → paid for COD; T stamps `delivered_at`) · order_status_history I (T) · delivery_partners U (`total_deliveries` + 1, `status`) |
| P1/P2 | GET shifts | shifts R · shift_bookings R |
| P3 | POST book | shift_bookings I (T updates `shifts.booked_count`) |
| P4 | POST cancel | shift_bookings U (`status`, `cancelled_at`; T updates `shifts.booked_count`) |
| 44 | GET stats | admin_dashboard_stats R (← users, restaurants, orders, delivery_partners) |
| 45 | GET admin restaurants | restaurants R |
| 46 | POST approve | restaurants U (`approval_status`, `reviewed_by`, `reviewed_at`) · admin_audit_logs I |
| 47 | POST reject | restaurants U (+ `rejection_reason`) · admin_audit_logs I |
| 48 | GET admin users | users R (`users_search_trgm_idx`) |
| 49 | PATCH user status | users U (`is_active`; T protects the last admin) · refresh_tokens U (revoke on deactivate, designed) · admin_audit_logs I |
| 50 | GET admin partners | delivery_partners R ⋈ users R |
| 51 | POST verify | delivery_partners U (`is_verified`, `verified_by`, `verified_at`; `status` → offline on unverify) · admin_audit_logs I |
| 52 | GET admin orders | orders R ⋈ restaurants R ⋈ users R |
| 70 | GET admin gigs | shifts R · shift_bookings R |
| 71 | POST admin gig | shifts I · admin_audit_logs I |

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
| P6 | Medium | Add the missing online-payment flow: `payments` rows, a gateway screen, and webhook handling. | "Pay Online" currently skips payment entirely |
| P7 | Medium | Write `admin_audit_logs` in every admin action. | The table exists, but nothing writes to it |
| P8 | Medium | Add pagination to every admin list and the restaurant order list. | The old endpoints return one page only |
| P9 | Low | Use one shared "order card" serializer with role-based fields (customer phone visible only to the restaurant, the assigned rider and admins). | The same order is shown in four apps |
