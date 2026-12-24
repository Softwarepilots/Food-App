# Restaurant Partner App (`restaurant_app/`, "Garuda Partner") — Screen → API → Database

The shared envelope, error codes, endpoint numbers (#) and the transaction pattern are in [README.md](README.md). For a plain-language version written for business readers, see [../../RESTAURANT_APP_API_DB_FLOW.md](../../RESTAURANT_APP_API_DB_FLOW.md).

**App facts that apply to every screen:**
- Email and password sign-in.
- Each owner has one restaurant.
- The router sends an owner who has no restaurant to Setup.
- There are four tabs: Home, Orders, Menu, Settings.
- The Orders tab polls every 20 s.

> **Garuda Partner redesign (Dec 2026, backend ready):** owners move to **phone + Firebase OTP** login, like
> Garuda Pilot. The screen sections below still describe the email build until the app is rebuilt. Backend
> contract for the new screens (details in [README.md](README.md) §2.1, §2.6, §2.12):
>
> | Screen | API | Notes |
> |---|---|---|
> | Login with mobile / OTP | **POST** `/auth/firebase/` (#66) `{"id_token","role":"restaurant_owner"}` | Unknown number → **404 `not_found`** ("No Garuda Partner account for this number. Please register first.") → show "Register here". Number of another role → 403. Email owners can still use #4, or OTP if their stored phone matches exactly. |
> | Sign up (name, gender) | **POST** `/auth/firebase/` (#66) `{"id_token","role":"restaurant_owner","full_name","gender"?}` | Creates the `restaurant_owner` user with no email/password (migration 0009) and a `welcome` notification; then Setup (#32, #53/#54) as before. |
> | Earnings (Today / This Week / This Month, chart) | **GET** `/restaurants/{id}/earnings/?period=today\|week\|month` (#98) | `RestaurantEarnings` in README §2.6: `total` = payout after commission (`sales − commission`), `completed_orders`, `previous_total`, `change_percent` (null when previous is 0), `daily` = 7 days of payout + order count. Commission uses the same formula as the admin dashboard. |
> | Create Offers / Discount Coupons | **GET** `/restaurants/{id}/coupons/` (#99), **POST** (#100), **PATCH** `/restaurants/{id}/coupons/{couponId}/` (#101) | `Coupon` in README §2.10 with `restaurant_id` set. The offer only works on this restaurant's orders: customers see it in #53 with `?restaurant_id`, #54 / #24 refuse it for any other restaurant (400 `details.code`). Codes are unique across Garuda: a taken code → 400 `details.code`. #101 edits `description, is_active, valid_until, usage_limit, min_order_value, max_discount_amount` only; another restaurant's or a platform coupon → 404. Table `coupons.restaurant_id` (migration 0010). |
> | Analytics (7 / 30 / 90 days) | **GET** `/restaurants/{id}/analytics/?range=7d\|30d\|90d` (#102) | `RestaurantAnalytics` in README §2.6: orders and earnings (payout, #98's formula) vs the previous window of the same length; `buckets` = 7 or 30 daily, or 13 weekly (Monday `start_date`). Bad range → 400 `details.range`. |
> | Wallet & Payouts: bank details | **GET** / **PUT** `/restaurants/{id}/bank-account/` (#103/#104) | `RestaurantBankAccount` = `{ account_holder_name, account_last4, ifsc_code, bank_name, updated_at }`, or `null` before one is saved. Same number/IFSC rules as the rider's #60; the full number is never returned. Table `restaurant_bank_accounts` (migration 0010). |
> | Wallet & Payouts: transactions | **GET** `/restaurants/{id}/payouts/?page&page_size` (#105) | `PayoutRow[]` = `{ order_id, order_number, delivered_at, sales, commission, payout }`, newest delivered first, + `meta`. An earnings ledger, **not** a paid-out balance: no payout system exists, so the app must not show a "withdrawable" figure. |
> | Settings: Delivery radius | **PATCH** `/restaurants/{id}/delivery-radius/` (#106) `{"delivery_radius_km": 5}` or `null` | `OwnerRestaurant` (also returned by #31) now has `delivery_radius_km` (JSON number or `null` = no limit). 1–30 km, one decimal. #13 then hides the restaurant from customers further away (only when the app sends `lat`/`lng`). |
> | Settings: Auto accept orders | — | On-device setting in the app only; no server change. |
> | Notifications (bell + list) | #94 list, #95 unread count, #96 read one, #97 read all | Types the owner gets: `welcome`, `order_received`, `order_cancelled`, `rider_picked_up`, `order_delivered` (tap → `data.order_id`), `restaurant_approved`, `restaurant_rejected` (`data.restaurant_id`), `document_approved`, `document_rejected` (`data.restaurant_id`, `data.document_id`). An online order only notifies once it is paid. |

---

## R1 · Splash

| # | Item | Detail |
|---|---|---|
| 1 | Screen | SplashScreen, `/splash` |
| 2 | Purpose | Restore the session and load the owner's restaurant, then route to Login, Setup or Dashboard |
| 3 | Layout | Animated logo, a "PARTNER" label and a spinner. No header, buttons or forms. |
| 4 | User actions | None |
| 5–6 | API | **GET** `/auth/me/` (#7); **GET** `/restaurants/mine/` (#31) |
| 7 | Request | Bearer token only |
| 8 | Response | `#31`: `{"data":[{"id":"r-1","name":"Spice Garden","cover_image_url":"…","address_line":"4 Market St","city":"Karaikal","average_rating":"4.40","total_reviews":128,"is_active":true,"is_accepting_orders":true,"approval_status":"approved","display_status":"open"}]}` |
| 9 | Backend | Load the user → `restaurants WHERE owner_id=caller` (unique, so 0 or 1 rows) → work out `display_status` (`restaurant_is_open_now`, approval, `is_active`) |
| 10 | Tables | `users`, `restaurants`, `business_hours` |
| 11 | Columns read | `users.id, role, full_name, email, phone_number, is_active`; `restaurants.id, name, cover_image_url, address_line, city, average_rating, total_reviews, is_active, is_accepting_orders, approval_status` |
| 12–13 | Inserted / updated | — |
| 14 | FKs | `restaurants.owner_id → users.id` (UNIQUE, RESTRICT) |
| 15 | Validation | Valid token |
| 16 | Business rules | One restaurant per owner. The app does **not** check `role` or approval (N13). |
| 17 | Data flow | Token → #7 → `authenticated` → #31 → `myRestaurantProvider` → redirect: none → `/setup`; found → `/dashboard` |
| 18 | Errors | No or invalid token → `/login`. **A failed #31 is treated as "no restaurant" → `/setup`** (N6). |
| 19 | Loading | The whole screen, while auth is unknown or the restaurant is loading |
| 20 | Success | Dashboard |
| 21 | Sequence | `App→API: GET /auth/me/` · `App→API: GET /restaurants/mine/` · `API→DB: SELECT restaurants WHERE owner_id` · `Router→/dashboard` |
| 22 | Recommendations | Show an error-and-retry screen for a failed #31 instead of Setup. Reject non-`restaurant_owner` roles. |

---

## R2 · Login

| # | Item | Detail |
|---|---|---|
| 1 | Screen | LoginScreen, `/login` |
| 2 | Purpose | Owner sign-in |
| 3 | Layout | Logo and title. A form: Email (format checked), Password (hidden, 👁 show/hide). Button **Log in** (spinner). A text button **Sign up** → Register. **Forgot password?** under the password opens Reset password (`/forgot-password`, email pre-filled): Email → **Send code** (#77, always succeeds) → 6-digit code + new password + confirm (show/hide eyes) → **Reset password** (#78) → back to Login with a SnackBar. Wrong/expired code shows under the code field; **Resend code** and **Use a different email** links. Register's fields are validated in the app too: name (letters, ≤100), email format, phone (`+` and 8–15 digits), password 8–128. |
| 4 | User actions | Log in; Sign up |
| 5–6 | API | **POST** `/auth/login/` (#4); Reset password: **POST** `/auth/password/forgot/` (#77), **POST** `/auth/password/reset/` (#78) |
| 7 | Request | `{"email":"owner@spicegarden.in","password":"••••••••"}` |
| 8 | Response | `{"data":{"user":{…,"role":"restaurant_owner"},"access":"…","refresh":"…"}}` |
| 9 | Backend | Find the user by email (citext) → verify the password hash → `is_active` must be true → `UPDATE last_login_at` → issue tokens → INSERT `refresh_tokens` |
| 10 | Tables | `users`, `refresh_tokens` |
| 11 | Columns read | `users.email, password_hash, role, is_active` |
| 12 | Columns inserted | `refresh_tokens.user_id, token_hash, expires_at` |
| 13 | Columns updated | `users.last_login_at` |
| 14 | FKs | `refresh_tokens.user_id → users` |
| 15 | Validation | App: both fields non-empty. Server: the credentials match. |
| 16 | Business rules | Wrong credentials return one generic message (don't reveal which part is wrong). Inactive accounts get 403. |
| 17 | Data flow | Log in → #4 → tokens saved → `authenticated` → Splash → #31 → Dashboard or Setup |
| 18 | Errors | 400 or 403 → SnackBar |
| 19 | Loading | Button spinner |
| 20 | Success | Redirect |
| 21 | Sequence | `App→API: POST /auth/login/` · `API→DB: SELECT users WHERE email` · `UPDATE last_login_at` · `INSERT refresh_tokens` · `API→App: tokens` |
| 22 | Recommendations | Add forgot-password; rate-limit login |

---

## R3 · Register

| # | Item | Detail |
|---|---|---|
| 1 | Screen | RegisterScreen, `/register` (pushed) |
| 2 | Purpose | Create a restaurant-owner account |
| 3 | Layout | AppBar with back. A form: full name, email, phone, password (≥ 8). Button **Create account**. A caption (wrongly says "from Settings", N7). |
| 4 | User actions | Fill in; Create account |
| 5–6 | API | **POST** `/auth/register/` (#3) |
| 7 | Request | `{"full_name":"Ravi Kumar","email":"owner@spicegarden.in","phone_number":"+919812345678","password":"••••••••","role":"restaurant_owner"}` |
| 8 | Response | Success as #4. Error: `{"success":false,"error":{"code":"validation_error","message":"…","details":{"email":["Already registered."]}}}` |
| 9 | Backend | Validate → hash the password → INSERT `users` → issue tokens → INSERT `refresh_tokens` |
| 10 | Tables | `users`, `refresh_tokens` |
| 11 | Columns read | — |
| 12 | Columns inserted | `users.role, full_name, email, phone_number, password_hash`; `refresh_tokens.*` |
| 13 | Columns updated | — |
| 14 | FKs | — |
| 15 | Validation | App: all fields required; password ≥ 8. DB: `email` UNIQUE (citext); `phone_number` UNIQUE + regex; `users_password_roles_have_credentials` (an owner needs an email and a password). |
| 16 | Business rules | The role is fixed to `restaurant_owner` by this app; the server must not accept `admin` |
| 17 | Data flow | Create → #3 → `users` I → tokens → Splash → #31 (empty) → Setup |
| 18 | Errors | Field errors under email or phone. **After one server error, the field stays invalid forever** (N14). |
| 19 | Loading | Button spinner |
| 20 | Success | Setup |
| 21 | Sequence | `App→API: POST /auth/register/` · `API→DB: INSERT users` (a unique violation → 400 details) · `INSERT refresh_tokens` · `API→App` |
| 22 | Recommendations | Clear the server field error when the field is edited. Map `23505` on `users_email_key` / `users_phone_number_key` to `details`. |

---

## R4 · Restaurant Setup

| # | Item | Detail |
|---|---|---|
| 1 | Screen | RestaurantSetupScreen, `/setup` (reached only by redirect) |
| 2 | Purpose | Register the owner's restaurant for admin approval |
| 3 | Layout | AppBar (no back, no logout). A form: name, description, **Restaurant location** (tap → full-screen OpenStreetMap that opens on the phone's live location, a storefront pin to drag, **Use current location**, **Confirm location**), address (pre-filled from the pin), city (pre-filled), PAN, FSSAI, shop licence, GST (optional). Button **Register restaurant**. |
| 4 | User actions | Fill in; submit |
| 5–6 | API | **POST** `/restaurants/` (#32) |
| 7 | Request | `{"name":"Spice Garden","description":"South Indian tiffin","address_line":"4 Market St","city":"Karaikal","latitude":10.9254,"longitude":79.838,"pan_number":"ABCDE1234F","fssai_number":"12345678901234","shop_license_number":"KKL/2024/118","gst_number":"34ABCDE1234F1Z5"}` |
| 8 | Response | `OwnerRestaurant` with `"approval_status":"pending","is_accepting_orders":false` |
| 9 | Backend | Role must be `restaurant_owner` → validate the formats → `INSERT restaurants (owner_id = caller)` → a unique violation on `owner_id` → 409 |
| 10 | Tables | `restaurants` |
| 11 | Columns read | — |
| 12 | Columns inserted | `owner_id, name, description, address_line, city, latitude, longitude, pan_number, fssai_number, shop_license_number, gst_number` (defaults: `approval_status=pending`, `is_active=true`, `is_accepting_orders=false`, `avg_prep_time_minutes=30`, `delivery_radius_km=10`, ratings 0) |
| 13 | Columns updated | — |
| 14 | FKs | `restaurants.owner_id → users.id` (UNIQUE) |
| 15 | Validation | App and DB: PAN `^[A-Z]{5}[0-9]{4}[A-Z]$`; FSSAI 14 digits; GST `^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][0-9]Z[A-Z0-9]$`; non-blank name and shop licence; lat −90..90, lng −180..180 |
| 16 | Business rules | A new restaurant is pending and cannot take orders (`restaurants_accepting_requires_approval`) |
| 17 | Data flow | Submit → #32 → INSERT → `myRestaurantProvider` gets the data → redirect `/dashboard` |
| 18 | Errors | 400 → SnackBar and the button is enabled again; 409 when a restaurant already exists |
| 19 | Loading | **The button stays loading after success** on purpose (stops a double submit) |
| 20 | Success | Dashboard; Settings shows "Pending admin approval" |
| 21 | Sequence | `App→API: POST /restaurants/` · `API→DB: INSERT restaurants` · `API→App: pending` · `Router→/dashboard` |
| 22 | Recommendations | Add a **Log out** action (the screen is a trap, N3). ~~Add a map pin instead of typing lat/lng~~ (done: the location picker; the pin is required, and the address text comes from OpenStreetMap Nominatim, editable). Add document uploads for the admin to check. |

---

## R5 · Main shell

Bottom tabs: Home `/dashboard`, Orders `/orders`, Menu `/menu`, Settings `/settings`. **No API.** Each tab keeps its state.

---

## R6 · Dashboard

| # | Item | Detail |
|---|---|---|
| 1 | Screen | DashboardScreen, `/dashboard` |
| 2 | Purpose | Today's performance and the order-taking switch |
| 3 | Layout | A status card ("Accepting Orders" / "Restaurant is currently offline") with a **Switch**. Stat cards (not tappable): Today's Orders, Today's Sales, Pending, Completed. Performance rows: Orders, Average order value, Cancellation %, Rating. Pull to refresh. |
| 4 | User actions | Flip the switch; refresh |
| 5–6 | API | **GET** `/restaurants/{id}/dashboard/` (#33); **PATCH** `/restaurants/{id}/status/` (#34) |
| 7 | Request | #34: `{"is_accepting_orders":true}` |
| 8 | Response | #33: `{"data":{"restaurant_name":"Spice Garden","display_status":"open","today_orders_count":18,"pending_orders_count":2,"completed_orders_count":14,"cancellation_rate_percent":"5.6","rating":"4.40","today_sales":"6420.00","average_order_value":"458.57"}}` |
| 9 | Backend | #33: ownership check → `SELECT * FROM restaurant_today_stats WHERE restaurant_id=$1`. #34: ownership (another owner's id → 404) → turning on while not approved/active → 409 `conflict` "Your restaurant can accept orders once an admin approves it." (checked in the service; the DB CHECK is the final guard) → `UPDATE restaurants SET is_accepting_orders=$1`. |
| 10 | Tables | `restaurant_today_stats` (view over `restaurants` and `orders`), `restaurants` |
| 11 | Columns read | `orders.status, total_amount, created_at, restaurant_id`; `restaurants.name, average_rating` |
| 12 | Columns inserted | — |
| 13 | Columns updated | `restaurants.is_accepting_orders, updated_at` |
| 14 | FKs | `orders.restaurant_id → restaurants` |
| 15 | Validation | DB `restaurants_accepting_requires_approval`: the switch turns on only if the restaurant is approved and active |
| 16 | Business rules | "Today" means Asia/Kolkata. Pending counts every `placed` order, from any day. Sales and AOV use today's delivered orders. |
| 17 | Data flow | Open → #33 → cards. Switch → #34 → `myRestaurantProvider` updated → the Settings switch matches → #33 refetched. |
| 18 | Errors | #33: ErrorView with Retry; another owner's id → 404. #34: switch disabled until approved; a failure shows a SnackBar and the switch stays put. |
| 19 | Loading | Spinner first; pull-to-refresh indicator |
| 20 | Success | The label changes |
| 21 | Sequence | `App→API: PATCH /restaurants/r-1/status/` · `API→DB: UPDATE restaurants` (CHECK) · `API→App` · `App→API: GET dashboard` · `API→DB: SELECT restaurant_today_stats` |
| 22 | Recommendations | Catch the #34 error and disable the switch while pending. Refresh after order actions (N19). Make the stat cards link to Orders. |

---

## R7 · Orders (and R7a prep-time sheet)

| # | Item | Detail |
|---|---|---|
| 1 | Screen | OrderListScreen, `/orders`, plus the prep-time bottom sheet |
| 2 | Purpose | Receive and move along incoming orders |
| 3 | Layout | Tabs **Active** / **History**. Order cards: `#GRD-1001`, status chip, time, customer name · phone, address, item lines, note, prep time, total, payment. A countdown "Accept within mm:ss" (red under 30 s). Buttons by status: placed → **Reject**, **Accept order**; accepted → **Reject**, **Start preparing**; preparing → **Mark ready for pickup**. The sheet: chips 15/20/25/30/40/45 or **Custom** (1–180), then **Accept order**. |
| 4 | User actions | Accept (pick a prep time), start, mark ready, reject; refresh. A new order plays a sound. |
| 5–6 | API | **GET** `/orders/restaurant-orders/` (#29), every 20 s; **PATCH** `/orders/{id}/status/` (#30) |
| 7 | Request | `{"status":"accepted","prep_time_minutes":20}` · `{"status":"preparing"}` · `{"status":"ready_for_pickup"}` · `{"status":"cancelled"}` |
| 8 | Response | `Order` with `customer_name, customer_phone, accept_deadline, estimated_prep_minutes` |
| 9 | Backend | **#29:** `orders WHERE restaurant_id = caller's restaurant ORDER BY created_at DESC` (`orders_restaurant_idx`) + items + add-ons + `users` (customer). **#30:** ownership → the API allows only `accepted, preparing, ready_for_pickup, cancelled` → `SET LOCAL app.user_id` → `UPDATE orders SET status, estimated_prep_minutes` → the trigger checks the transition and stamps `accepted_at` / `ready_at` / `cancelled_at` / `cancelled_by`, then writes history. An exception → 409. |
| 10 | Tables | `orders`, `order_items`, `order_item_addons`, `users`, `order_status_history` |
| 11 | Columns read | `orders.id, order_number, status, payment_status, payment_method, total_amount, notes, created_at, estimated_prep_minutes, accept_deadline, delivery_address_text, customer_id`; `order_items.food_name, variant_name, quantity, line_total, notes`; `order_item_addons.addon_name`; `users.full_name, phone_number` |
| 12 | Columns inserted | `order_status_history.order_id, from_status, to_status, changed_by, note` (trigger) |
| 13 | Columns updated | `orders.status, estimated_prep_minutes, accepted_at, ready_at, cancelled_at, cancelled_by, cancellation_reason, updated_at` |
| 14 | FKs | `orders.customer_id → users`; `order_status_history.order_id → orders`, `changed_by → users` (SET NULL) |
| 15 | Validation | App: custom prep time 1–180. DB: `estimated_prep_minutes BETWEEN 1 AND 180`; `orders_accepted_has_prep_time`; transitions placed→accepted|cancelled, accepted→preparing|cancelled, preparing→ready_for_pickup|cancelled. |
| 16 | Business rules | The restaurant cannot set out_for_delivery or delivered (riders do that). Reject is irreversible. A ready order appears on the rider job board (`orders_job_board_idx`). |
| 17 | Data flow | Poll #29 → `orderListProvider` → a new placed id → sound. Accept → sheet → minutes → #30 → UPDATE + trigger → card updated. |
| 18 | Errors | 409 (already cancelled by the customer, or an invalid move) → SnackBar and reload. Both buttons are disabled while the order is updating. |
| 19 | Loading | Spinner first; a spinner on the card's button (`isUpdating`) |
| 20 | Success | The card changes status, or moves to History |
| 21 | Sequence | `App→API: PATCH /orders/o-1/status/ {accepted,20}` · `API→DB: SET LOCAL app.user_id; UPDATE orders` · `trigger: check placed→accepted, accepted_at, INSERT history` · `API→App: Order` |
| 22 | Recommendations | Add a confirmation and reason on Reject (the API already accepts `reason` → `cancellation_reason`). Expire orders past `accept_deadline` with a server job (accepting late is allowed today). Start polling (or push) when the shell opens, not only on the Orders tab (N16). Add an order detail route. |
| 23 | Status | **Built.** #29 and #30 are real. The restaurant may move placed→accepted (prep time required) → preparing → ready_for_pickup, and reject (cancel) only from placed or accepted; cancelling later is admin-only. A wrong step is 409, another restaurant's order 404. #29 returns one page of 100, newest first. |

---

## R8 · Menu

| # | Item | Detail |
|---|---|---|
| 1 | Screen | MenuListScreen, `/menu` |
| 2 | Purpose | View dishes and switch them on or off |
| 3 | Layout | A list of dish rows (image, name, price) with a **Switch**. FAB **+**. Empty state "No dishes yet". Rows are not tappable. |
| 4 | User actions | Toggle availability; tap a dish's thumbnail to add or replace its photo (file picker); + → Add Dish; refresh |
| 5–6 | API | **GET** `/menu/restaurants/{id}/foods/` (#21); **PATCH** `/menu/restaurants/{id}/foods/{foodId}/availability/` (#23); **POST** `/menu/restaurants/{id}/foods/{foodId}/image/` (#85, multipart `file`, PNG/JPEG/WEBP/GIF ≤5 MB → Supabase Storage `foods` bucket) |
| 7 | Request | `{"is_available":false}` |
| 8 | Response | `[{"id":"f-1","name":"Masala Dosa","image_url":"…","base_price":"120.00","food_type":"veg","is_available":true,"is_bestseller":true,"average_rating":"4.6","total_reviews":40}]` |
| 9 | Backend | **Built** (`modules/menu/`). Ownership (other owner's restaurant → 404) → `foods WHERE restaurant_id ORDER BY sort_order, created_at`; PATCH → `UPDATE foods SET is_available WHERE id AND restaurant_id` (dish not in this restaurant → 404 `not_found`). Response also carries `description, gst_rate, is_in_stock, sort_order`; pricing/variants/add-ons are only in the customer menu (#19) |
| 10 | Tables | `foods` |
| 11 | Columns read | `id, name, image_url, base_price, food_type, is_available, is_bestseller, average_rating, total_reviews, sort_order` |
| 12 | Columns inserted | — |
| 13 | Columns updated | `is_available, image_url, updated_at` |
| 14 | FKs | `foods.restaurant_id → restaurants` |
| 15 | Validation | The food must belong to the path's restaurant |
| 16 | Business rules | An unavailable dish is still listed for customers but can't be ordered (`is_orderable=false`) |
| 17 | Data flow | Switch → optimistic flip → #23 → UPDATE → keep, or revert with a SnackBar |
| 18 | Errors | Revert and show a SnackBar (verified) |
| 19 | Loading | List spinner |
| 20 | Success | The switch stays |
| 21 | Sequence | `App→API: PATCH …/foods/f-1/availability/` · `API→DB: UPDATE foods` · `API→App: Food` |
| 22 | Recommendations | Add owner-side edit and delete for dishes, categories, variants and add-ons (admins can already edit and delete dishes and add categories from A12; owners can set photos via #85) |

---

## R9 · Add Dish

| # | Item | Detail |
|---|---|---|
| 1 | Screen | AddFoodScreen (pushed with Navigator, no route) |
| 2 | Purpose | Create a dish |
| 3 | Layout | AppBar with back. A form: Dish name, Price (₹), a Type dropdown (veg / non_veg / egg / vegan). Button **Add dish**. |
| 4 | User actions | Fill in; Add |
| 5–6 | API | **POST** `/menu/restaurants/{id}/foods/` (#22) |
| 7 | Request | `{"name":"Masala Dosa","base_price":120,"food_type":"veg"}` |
| 8 | Response | `Food` |
| 9 | Backend | **Built** (`modules/menu/`). Ownership (other owner's restaurant → 404) → `INSERT foods (restaurant_id, name, base_price, food_type, description)` → 201 `Food` (owner shape, as #21) |
| 10 | Tables | `foods` |
| 11 | Columns read | — |
| 12 | Columns inserted | `restaurant_id, name, base_price, food_type` (defaults: `is_available`, `is_in_stock` true, `discount_amount` 0, `gst_rate` 5, `sort_order` 0) |
| 13 | Columns updated | — |
| 14 | FKs | `foods.restaurant_id → restaurants` (CASCADE) |
| 15 | Validation | App: name required; price must be a number > 0. API (Pydantic, mirrors the CHECKs): non-blank name ≤ 200, `base_price > 0` with ≤ 2 decimals, `food_type` enum. DB: `base_price > 0`, non-blank name, `discount_amount < base_price`, `gst_rate 0–28`. |
| 16 | Business rules | A new dish is visible to customers straight away |
| 17 | Data flow | Add → #22 → INSERT → `menuProvider` appends it → pop |
| 18 | Errors | 400 `validation_error` with `details.base_price` / `details.name` → SnackBar; 404 for another owner's restaurant |
| 19 | Loading | Button spinner |
| 20 | Success | Back on the Menu with the new row |
| 21 | Sequence | `App→API: POST …/foods/` · `API→DB: INSERT foods` (CHECK) · `API→App` · `pop` |
| 22 | Recommendations | Validate price > 0 in the form. Add description, image, category and variants. Make the route `/menu/add`. |

---

## R10 · Settings

| # | Item | Detail |
|---|---|---|
| 1 | Screen | RestaurantSettingsScreen, `/settings` |
| 2 | Purpose | Account and restaurant controls |
| 3 | Layout | Owner name and email. A restaurant card: name, "address, city", a badge **Approved** / **Pending admin approval**. **Accepting orders** switch. **Restaurant location** tile → `/restaurant-location`: the saved pin (tap → the same map picker, opening on the saved pin), address and city (pre-filled from a new pin), **Save location** (#72). **Business hours** tile. **Log out** (red) → dialog. |
| 4 | User actions | Switch; open Business hours; Log out → confirm |
| 5–6 | API | **PATCH** `/restaurants/{id}/status/` (#34); **PATCH** `/restaurants/{id}/location/` (#72); **POST** `/auth/logout/` (#6) |
| 7 | Request | `{"is_accepting_orders":false}`; `{"refresh":"…"}` |
| 8 | Response | `OwnerRestaurant`; `null` |
| 9 | Backend | As R6 for #34; logout sets `refresh_tokens.revoked_at` |
| 10 | Tables | `restaurants`, `users`, `refresh_tokens` |
| 11 | Columns read | `users.full_name, email`; `restaurants.name, address_line, city, approval_status` |
| 12 | Columns inserted | — |
| 13 | Columns updated | `restaurants.is_accepting_orders`; `restaurants.address_line, city, latitude, longitude` (#72); `refresh_tokens.revoked_at` |
| 14 | FKs | — |
| 15 | Validation | As R6 |
| 16 | Business rules | The rejection reason is stored (`rejection_reason`) but not shown |
| 17 | Data flow | Log out → #6 → storage cleared → `unauthenticated` → `/login` |
| 18 | Errors | Switch: disabled until approved; a failed #34 shows a SnackBar and the switch stays put. Logout: a failed #6 still logs out locally (storage cleared). |
| 19 | Loading | — |
| 20 | Success | Login screen |
| 21 | Sequence | `App→API: POST /auth/logout/` · `API→DB: UPDATE refresh_tokens SET revoked_at` · `Router→/login` |
| 22 | Recommendations | Show `rejection_reason` and a "resubmit" path. Stop order polling on logout. |

---

## R11 · Business Hours

| # | Item | Detail |
|---|---|---|
| 1 | Screen | BusinessHoursScreen, `/business-hours` (needs `extra: restaurantId`) |
| 2 | Purpose | Set weekly opening hours |
| 3 | Layout | AppBar with back. Seven rows (Mon–Sun): an open/closed **Switch**, opening- and closing-time buttons (time picker). Button **Save hours**. |
| 4 | User actions | Edit the draft; Save |
| 5–6 | API | **GET** `/restaurants/{id}/business-hours/` (#35); **PUT** the same path (#36) |
| 7 | Request | `{"entries":[{"day_of_week":0,"opening_time":"09:00:00","closing_time":"22:00:00","is_closed":false}, … 7 rows]}` |
| 8 | Response | `[{"day_of_week":0,"opening_time":"09:00:00","closing_time":"22:00:00","is_closed":false}, …]` |
| 9 | Backend | Ownership → validate there are 7 unique days → one transaction: `INSERT … ON CONFLICT (restaurant_id, day_of_week) DO UPDATE SET opening_time, closing_time, is_closed` → return all rows |
| 10 | Tables | `business_hours` |
| 11 | Columns read | `restaurant_id, day_of_week, opening_time, closing_time, is_closed` |
| 12 | Columns inserted | The same (for days not stored yet) |
| 13 | Columns updated | `opening_time, closing_time, is_closed` |
| 14 | FKs | `business_hours.restaurant_id → restaurants` (CASCADE); PK `(restaurant_id, day_of_week)` |
| 15 | Validation | DB: `day_of_week 0–6`; `business_hours_order`: on an open day, opening ≠ closing. Overnight hours (18:00→02:00) are allowed. |
| 16 | Business rules | **PUT replaces the whole week** (the only PUT in the platform). Missing days show as "Closed 09:00–22:00". The hours feed `restaurant_is_open_now`. |
| 17 | Data flow | Open → #35 → draft. Save → #36 → upsert → SnackBar "Business hours updated"; the screen stays open. |
| 18 | Errors | 400 (equal times) → SnackBar. Back discards unsaved edits without warning (N5). |
| 19 | Loading | Spinner first; button spinner |
| 20 | Success | SnackBar |
| 21 | Sequence | `App→API: PUT /restaurants/r-1/business-hours/` · `API→DB: BEGIN; 7× INSERT … ON CONFLICT DO UPDATE; COMMIT` · `API→App: week` |
| 22 | Recommendations | Use the path `/settings/business-hours` so a refresh doesn't crash (N8). Warn about unsaved changes. Check in the form that opening ≠ closing. |

---

## Billing and payout (Dec 2026, migration 0011)

- `Order` (#29/#30) now carries `bill` (the customer's `Bill`, README §2.5), `packing_charge`, `round_off`, and — for the owner only — `restaurant_payout`, `commission_amount`, `commission_gst` (null on orders placed before 0011). Payout = item total + packing charge − the restaurant's own offer − commission − 18% GST on the commission. Garuda's platform coupons never reduce it.
- #98 / #102 / #105 use those frozen numbers (older orders fall back to subtotal × the current commission rate): `commission` includes its GST, and payout is no longer `sales − commission`. #105 rows add `commission_gst` (null for older orders) and `restaurant_discount`.
- The packing charge is set by the admin with the commission (#63); the owner can't change it.

## Wallet & weekly payouts (Dec 2026, migration 0012)

- Wallet & Payouts now shows a real balance: **GET** `/restaurants/{id}/wallet/` (#111) → `Wallet` (README §2.13). `balance` > 0 = "Garuda owes you ₹X", < 0 = "You owe Garuda ₹X" (adjustments can make it negative). Paid every Monday for the previous Mon–Sun week (Asia/Kolkata).
- Each delivered order (#43) posts an `earning` entry = the order's frozen `restaurant_payout` (older orders: subtotal minus commission at the current rate). Admin adjustments (#114) and paid statements (`payout`, note = the UTR reference, #117) appear in `recent`.
- Statement detail: **GET** `/wallet/statements/{id}/` (#112), the statement and its entries; another partner's id → 404.
- Optional UPI ID: **GET**/**PUT** `/restaurants/{id}/upi/` (#119) `{ upi_id|null }`; bad ID → 400 `details.upi_id`. #103/#104 (bank account) and #105 (per-order ledger, "Order earnings") are unchanged. The old rule "never say balance/paid" no longer applies.

## Restaurant app: recommendations summary

1. Treat a failed restaurant fetch as an error, not as "no restaurant" (N6). Add logout to Setup (N3).
2. Catch switch errors. The DB **will** refuse the switch for pending restaurants.
3. Set `accept_deadline` on order creation and expire overdue orders with a scheduled job.
4. Replace 20 s polling with push. Stop all timers on logout.
5. Extend menu management to every field the schema already holds.
