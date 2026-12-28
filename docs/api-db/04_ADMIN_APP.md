# Admin Panel (`admin_app/`, "Garuda Admin") — Screen → API → Database

The shared envelope, error codes, endpoint numbers (#) and the transaction pattern are in [README.md](README.md).

**App facts that apply to every screen:**
- Email and password sign-in. Admin accounts are created directly in the database; there is no sign-up.
- Non-admin roles are logged out straight away.
- A left navigation rail with five sections.
- Every section is a data table. There is no polling and no pagination.

---

## A1 · Splash

| # | Item | Detail |
|---|---|---|
| 1 | Screen | SplashScreen, `/splash` |
| 2 | Purpose | Check the stored session and its role |
| 3 | Layout | Logo only |
| 4 | User actions | None |
| 5–6 | API | **GET** `/auth/me/` (#7) |
| 7 | Request | Bearer token |
| 8 | Response | `User` with `"role":"admin"` |
| 9 | Backend | Load the user. The app checks `role == admin`; the server must check it on every admin endpoint too. |
| 10 | Tables | `users` |
| 11 | Columns read | `id, role, full_name, email, is_active` |
| 12–14 | Insert / update / FK | — |
| 15 | Validation | Valid token and the admin role |
| 16 | Business rules | A non-admin token is logged out |
| 17 | Data flow | Token → #7 → role check → `/dashboard` or `/login` |
| 18 | Errors | Any error → storage cleared → Login |
| 19 | Loading | Whole screen |
| 20 | Success | Dashboard |
| 21 | Sequence | `App→API: GET /auth/me/` · `API→DB: SELECT users` · `App: role==admin?` · `Router→/dashboard` |
| 22 | Recommendations | Remember the requested URL and return to it after login (N8) |

---

## A2 · Login

The same endpoint as Restaurant R2 (#4), sent with `"role":"admin"`. Same email-format check, 👁 show/hide and **Forgot password?** → Reset password flow as R2 (#77/#78 with `"role":"admin"`). **The server refuses non-admins** with 403 `permission_denied` ("This account does not have access to this app.") and issues no tokens, so the app just shows the SnackBar; there is nothing to log out. The role is checked after the password: a wrong password is still 401. Tables: `users` (R, U `last_login_at` on success only) and `refresh_tokens` (I on success only).

---

## A3 · Main shell (navigation rail)

Dashboard, Orders, Restaurants, Food Menus (A12), Delivery Partners, Customers, Gigs, Coupons, Banners, plus a **Log out** icon at the bottom: **POST** `/auth/logout/` (#6), which sets `refresh_tokens.revoked_at`, with no confirmation. Every section keeps its filters while switching (indexedStack).

---

## A4 · Dashboard

| # | Item | Detail |
|---|---|---|
| 1 | Screen | DashboardHomeScreen, `/dashboard` |
| 2 | Purpose | Platform health at a glance |
| 3 | Layout | AppBar with **Refresh**. Top summary cards: **Total Delivered Revenue** (with Admin Commission as a sub-metric), **Total Orders**, **Active Restaurants**, **Active Delivery Partners Online** (with registered customers as a sub-metric). Below, 16 stat cards in 4 groups as before. **Users:** Total, Customers, Restaurant Owners, Delivery Partners, Admins. **Restaurants:** Total, Pending Approvals, Approved, Rejected. **Orders:** Active, Today's Orders, Today's Revenue, Total. **Delivery:** Online Riders, Unverified Riders, Total Riders. A **Top Performing Partners** table: rank, restaurant + owner phone, cuisine, city, rating, commission %, completed orders, active ✓/✗ (read-only; edit the commission from A5). |
| 4 | User actions | Refresh; Try again |
| 5–6 | API | **GET** `/dashboard/stats/` (#44) |
| 7 | Request | — |
| 8 | Response | `{"data":{"users":{"total":1520,"customer":1400,"restaurant_owner":80,"delivery_partner":38,"admin":2},"restaurants":{"total":80,"pending":6,"approved":70,"rejected":4},"orders":{"active":23,"today_count":310,"today_revenue":"128450.00","total":48210},"delivery":{"online":17,"unverified":5,"total":38},"revenue":{"total_delivered":"4821000.00","total_commission":"723150.00"},"top_restaurants":[{"id":"r-9","name":"Hotel Saravana","owner_phone":"+919800000001","cuisine_tags":["South Indian"],"city":"Karaikal","average_rating":"4.50","commission_rate_percent":"15.00","completed_orders":312,"is_active":true}]}}` |
| 9 | Backend | Admin check → `SELECT * FROM admin_dashboard_stats` (one row) → reshape the flat columns into the groups, plus a `restaurants ⋈ users ⋈ orders` query (`top_restaurants(db, limit=10)`) ranked by delivered-order count |
| 10 | Tables | `admin_dashboard_stats` (view over `users`, `restaurants`, `orders`, `delivery_partners`), plus `restaurants`, `users`, `orders` for the leaderboard |
| 11 | Columns read | `users.role`; `restaurants.approval_status, commission_rate_percent`; `orders.status, created_at, delivered_at, total_amount, subtotal`; `delivery_partners.status, is_verified` |
| 12–14 | Insert / update / FK | — |
| 15 | Validation | Admin role |
| 16 | Business rules | Today's revenue = orders **delivered** today (`delivered_at`, Asia/Kolkata). Active = not delivered and not cancelled. Online riders = status ≠ offline. All-time delivered revenue and commission are not limited to today. Commission = Σ (`orders.subtotal` × `restaurants.commission_rate_percent` / 100) over delivered orders. The leaderboard only lists `approval_status = 'approved'` restaurants. |
| 17 | Data flow | Open → #44 → `dashboardStatsProvider` → cards + table |
| 18 | Errors | ErrorView |
| 19 | Loading | **Refresh blanks the whole page** behind a spinner (N9) |
| 20 | Success | Cards + table |
| 21 | Sequence | `App→API: GET /dashboard/stats/` · `API→DB: SELECT * FROM admin_dashboard_stats; SELECT restaurants ⋈ users ⋈ orders ORDER BY completed_orders DESC LIMIT 10` · `API→App` |
| 22 | Recommendations | ~~Keep the previous values while refreshing~~ (done, N9). Invalidate after admin actions (N6). Make the cards open the filtered list. Cache the view for 30–60 s once the data is large (16+ sub-queries). |
| 23 | Status | **Built (backend).** #44 is real: `admin_dashboard_stats` plus `revenue` and `top_restaurants`. The revenue cards and Top Performing Partners table are not wired into this screen yet — pending Flutter work. Admins only. |

---

## A5 · Restaurants (and the Reject dialog)

| # | Item | Detail |
|---|---|---|
| 1 | Screen | RestaurantsScreen, `/restaurants`, plus dialog O1 |
| 2 | Purpose | Review and approve new restaurants |
| 3 | Layout | AppBar with Refresh. A **Status** dropdown (All / Pending / Approved / Rejected). A table: Name, City, Approval badge, Active ✓/✗, Accepting orders ✓/✗, **Commission %** (inline-editable), Actions (**Approve** / **Reject** on pending rows, "—" otherwise). Dialog: a *Reason* field, **Cancel** / **Reject**. |
| 4 | User actions | Filter; Approve; Reject with a reason; edit commission % |
| 5–6 | API | **GET** `/restaurants/admin/all/?approval_status=pending` (#45); **POST** `/restaurants/{id}/approve/` (#46); **POST** `/restaurants/{id}/reject/` (#47); **PATCH** `/restaurants/{id}/commission/` (#63) |
| 7 | Request | #47: `{"reason":"FSSAI number does not match the licence copy"}`. #63: `{"commission_rate_percent":12.5}` |
| 8 | Response | `{"data":{"id":"r-9","name":"Hotel Saravana","city":"Karaikal","approval_status":"rejected","is_active":true,"is_accepting_orders":false,"rejection_reason":"FSSAI number does not match the licence copy","commission_rate_percent":"15.00"}}` |
| 9 | Backend | **Built** (`modules/restaurants/`, admin only; others get 403). Deciding a non-pending row → 409, unknown id → 404, blank reason → 400 `details.reason`. Audit `action` = `restaurant.approve` / `restaurant.reject` / `restaurant.commission`. **#45:** `restaurants [WHERE approval_status=$1] ORDER BY created_at DESC` (`restaurants_approval_idx`). **#46 / #47 (one transaction):** the row must be pending (else 409) → `UPDATE restaurants SET approval_status, rejection_reason, reviewed_by=caller, reviewed_at=now()` → `INSERT admin_audit_logs (admin_id, action, entity_type='restaurant', entity_id, old_values, new_values, reason)`. **#63 (one transaction):** locks the row (`FOR UPDATE`) → `UPDATE restaurants SET commission_rate_percent` → `INSERT admin_audit_logs` |
| 10 | Tables | `restaurants`, `admin_audit_logs` |
| 11 | Columns read | `restaurants.id, name, city, approval_status, is_active, is_accepting_orders, rejection_reason, commission_rate_percent, created_at` |
| 12 | Columns inserted | `admin_audit_logs.admin_id, action, entity_type, entity_id, old_values, new_values, reason, ip_address` |
| 13 | Columns updated | `restaurants.approval_status, rejection_reason, reviewed_by, reviewed_at, commission_rate_percent, updated_at` |
| 14 | FKs | `restaurants.reviewed_by → users` (SET NULL); `admin_audit_logs.admin_id → users` (SET NULL) |
| 15 | Validation | DB `restaurants_rejection_has_reason` and the commission `CHECK (BETWEEN 0 AND 100)`. App: **an empty reason closes the dialog and does nothing, with no message** (N4). |
| 16 | Business rules | Only pending restaurants can be decided. Approval allows the owner to switch on ordering. Commission defaults to 15.00% and can be changed at any approval status. |
| 17 | Data flow | Approve → #46 → UPDATE + audit → the row is updated, or drops out of the Pending filter. Commission edit → #63 → the row's % updates in place. |
| 18 | Errors | SnackBar; that row's buttons are disabled while saving |
| 19 | Loading | Table spinner |
| 20 | Success | The row changes; **no success message** |
| 21 | Sequence | `App→Dialog: reason` · `App→API: POST /restaurants/r-9/reject/` · `API→DB: BEGIN; UPDATE restaurants … WHERE approval_status='pending'; INSERT admin_audit_logs; COMMIT` · `API→App` |
| 22 | Recommendations | Add a restaurant detail page (owner, address, PAN/FSSAI/GST, documents). Add Suspend / Reactivate (`is_active`) and "back to pending". Show the reason. Add pagination and vertical scrolling (N2). |
| 23 | Status | **Built.** #45–#47 and #63 are real. The Commission % column with its inline edit (#63) is wired into this screen. |
| 24 | Documents | **Built.** A **Documents** column: **View** opens a dialog with the FSSAI / PAN / GSTIN files (number, expiry, review status, file name, size). **GET** `/restaurants/admin/{id}/documents/` (#55) reads `restaurant_documents` and signs each file in the private `documents` bucket. `file_url` opens the file, `download_url` saves it as `<type>-<number>.<ext>`. Links last 5 minutes; an open dialog renews them after 4. |
| 25 | Document review | **Built.** **Approve** (#56) and **Reject** with a reason (#57) on each file. One transaction: lock the row → update `restaurant_documents.verification_status, rejection_reason, reviewed_by, reviewed_at` → `INSERT admin_audit_logs` (`restaurant_document.approve` / `.reject`). A decision can be changed later. The app sends back `updated_at`, so a file the owner replaced meanwhile gives 409 and the dialog reloads. Separate from approving the restaurant (#46), which does not check the documents. |

---

## A6 · Users

| # | Item | Detail |
|---|---|---|
| 1 | Screen | UsersScreen, `/users` |
| 2 | Purpose | Find and enable or disable accounts |
| 3 | Layout | AppBar with Refresh. A **Role** dropdown (All / Customer / Restaurant Owner / Delivery Partner / Admin). A **Search** field (400 ms debounce). A table: Name, Email / Phone, Role, Status, Joined, **Deactivate** (red) or **Activate** (green). |
| 4 | User actions | Filter; search; toggle active |
| 5–6 | API | **GET** `/auth/admin/users/?role=&search=` (#48); **PATCH** `/auth/admin/users/{id}/status/` (#49) |
| 7 | Request | `{"is_active":false}` |
| 8 | Response | `{"data":{"id":"u-5","full_name":"Arun","email":null,"phone_number":"+919800000001","role":"customer","is_active":false,"created_at":"…"}}` |
| 9 | Backend | **#48:** `users [WHERE role=$1] [AND (full_name||' '||coalesce(email,'')||' '||phone_number) ILIKE '%'||$2||'%'] ORDER BY created_at DESC` (`users_search_trgm_idx`, `users_created_at_idx`). **Built** (`modules/admin/`, admin only). **#49 (one transaction):** refuse when `id = caller` → 409 `conflict` → `UPDATE users SET is_active` → the trigger `protect_last_admin` (advisory lock) refuses the last active admin → on deactivate, revoke all `refresh_tokens` → INSERT `admin_audit_logs` |
| 10 | Tables | `users`, `refresh_tokens`, `admin_audit_logs` |
| 11 | Columns read | `users.id, full_name, email, phone_number, role, is_active, created_at` |
| 12 | Columns inserted | `admin_audit_logs.*` |
| 13 | Columns updated | `users.is_active, updated_at`; `refresh_tokens.revoked_at` |
| 14 | FKs | `refresh_tokens.user_id → users` |
| 15 | Validation | DB: last-admin protection. App: none. |
| 16 | Business rules | A deactivated user can't log in or refresh a token. An admin should never deactivate themself (N1). |
| 17 | Data flow | Search → debounce → #48 → table. Toggle → #49 → the row is updated. |
| 18 | Errors | SnackBar ("Cannot deactivate or demote the last active admin" → 409) |
| 19 | Loading | Table spinner; the row's button is disabled |
| 20 | Success | The status badge changes |
| 21 | Sequence | `App→API: PATCH /auth/admin/users/u-5/status/` · `API→DB: BEGIN; UPDATE users; trigger protect_last_admin; UPDATE refresh_tokens; INSERT admin_audit_logs; COMMIT` |
| 22 | Recommendations | Hide the action on the current admin's own row. Confirm deactivation. Add pagination. |

---

## A7 · Delivery (rider verification)

| # | Item | Detail |
|---|---|---|
| 1 | Screen | DeliveryPartnersScreen, `/delivery-partners` |
| 2 | Purpose | Verify riders before they can work |
| 3 | Layout | AppBar with Refresh. A **Verification** dropdown (All / Verified / Unverified). A table: Name, Phone, Vehicle (type · number), Status, Verified icon, Deliveries, Rating, **Verify** (green) or **Unverify** (red). The licence number is not shown (N5). |
| 4 | User actions | Filter; Verify or Unverify |
| 5–6 | API | **GET** `/delivery/admin/partners/?is_verified=false` (#50); **POST** `/delivery/admin/partners/{id}/verify/` (#51) |
| 7 | Request | `{"is_verified":true}` |
| 8 | Response | `{"data":{"user_id":"u-9","full_name":"Karthik","phone_number":"+919811112222","vehicle_type":"motorcycle","vehicle_number":"PY02 AB 1234","status":"offline","is_verified":true,"total_deliveries":0,"rating_avg":"0.00"}}` |
| 9 | Backend | **#50:** `delivery_partners ⋈ users [WHERE is_verified=$1] ORDER BY created_at DESC` (`delivery_partners_verified_idx`). **#51:** verify → `SET is_verified=true, verified_by=caller, verified_at=now()`. Unverify → `SET is_verified=false, status='offline'` (required by `delivery_partners_verified_to_work`), after checking there's no active delivery. Then INSERT `admin_audit_logs`. |
| 10 | Tables | `delivery_partners`, `users`, `admin_audit_logs` |
| 11 | Columns read | `delivery_partners.user_id, vehicle_type, vehicle_number, status, is_verified, total_deliveries, rating_avg, created_at`; `users.full_name, phone_number` |
| 12 | Columns inserted | `admin_audit_logs.*` |
| 13 | Columns updated | `delivery_partners.is_verified, verified_by, verified_at, status, updated_at` |
| 14 | FKs | `delivery_partners.verified_by → users` (SET NULL) |
| 15 | Validation | DB: an unverified rider must be offline |
| 16 | Business rules | Only verified riders can go online. The DB guarantees this for the status; the API must also check it on job accept. |
| 17 | Data flow | Verify → #51 → UPDATE + audit → the row is updated, or leaves the filter |
| 18 | Errors | SnackBar (409 if the rider is on a delivery) |
| 19 | Loading | Table spinner; the row's button is disabled |
| 20 | Success | The row changes; no message |
| 21 | Sequence | `App→API: POST /delivery/admin/partners/u-9/verify/` · `API→DB: UPDATE delivery_partners; INSERT admin_audit_logs` · `API→App` |
| 22 | Recommendations | Show the licence number and documents. Confirm Unverify. Add a rider detail page with delivery history. |
| 23 | Status | **Built.** #50 and #51 are real. Verify stamps `verified_by`/`verified_at`; unverify clears them and forces `offline`; a rider with an `out_for_delivery` order gives 409. Sending the current value again changes nothing and writes no audit row. The app loads one page of 100. |
| 24 | Documents | **Built.** A **Documents** column: **View** opens a dialog with the rider's vehicle, licence number, bank account, IFSC and Setup files (View / Download). **GET** `/delivery/admin/partners/{id}/documents/` (#61) reads `delivery_partners`, `rider_bank_accounts`, `rider_documents`. Verify (#51) stays a separate click. |

---

## A8 · Orders

| # | Item | Detail |
|---|---|---|
| 1 | Screen | OrdersScreen, `/orders` |
| 2 | Purpose | Read-only view of every order |
| 3 | Layout | AppBar with Refresh. A **Status** dropdown (All plus the 7 statuses). A table: Order #, Restaurant, Customer, Status, Total, Placed. No actions. |
| 4 | User actions | Filter; refresh |
| 5–6 | API | **GET** `/orders/admin/all/?status=` (#52) |
| 7 | Request | Query `status` |
| 8 | Response | `[{"id":"o-1","order_number":"GRD-1001","restaurant_name":"Spice Garden","customer_name":"Priya","status":"delivered","total_amount":"282.00","created_at":"…"}]` |
| 9 | Backend | `orders [WHERE status=$1] ORDER BY created_at DESC` (`orders_status_idx`) ⋈ `restaurants.name` ⋈ `users.full_name` |
| 10 | Tables | `orders`, `restaurants`, `users` |
| 11 | Columns read | `orders.id, order_number, status, total_amount, created_at, restaurant_id, customer_id`; `restaurants.name`; `users.full_name` |
| 12–13 | Insert / update | — |
| 14 | FKs | `orders.restaurant_id → restaurants`; `orders.customer_id → users` |
| 15 | Validation | `status` must be an `order_status` enum value |
| 16 | Business rules | Admins can't change orders in this app. The schema allows an admin to cancel at any active stage (the trigger permits `→ cancelled` from every non-final status). |
| 17 | Data flow | Filter → #52 → table |
| 18 | Errors | ErrorView |
| 19 | Loading | Table spinner |
| 20 | Success | Table |
| 21 | Sequence | `App→API: GET /orders/admin/all/?status=placed` · `API→DB: SELECT orders ⋈ restaurants ⋈ users` · `API→App` |
| 22 | Recommendations | Add an order detail page (items, history timeline from `order_status_history`, payment, rider). Add admin cancel and refund (`payment_refunds`) and rider reassignment. Note that `orders_rider_locked` would currently block reassignment, so it needs an admin-only path. Add search, date range and pagination. |
| 23 | Status | **Built.** #52 is real: newest first, `?status` must be one of the 7 statuses (else 400), paged (the app loads 100). Rows carry only the table columns. Admins only. |

---

## A9 · Coupons

| # | Item | Detail |
|---|---|---|
| 1 | Screen | CouponsScreen, `/coupons` |
| 2 | Purpose | Create and manage discount codes customers can apply at Checkout |
| 3 | Layout | AppBar with "New coupon". A table: Code, Discount, Min order, Usage (used/limit), Valid until, Active, Actions (edit, enable/disable). A create/edit dialog with the coupon fields. |
| 4 | User actions | Create; edit any field; toggle active |
| 5–6 | API | **GET** `/coupons/admin/all/?page=` (#55) · **POST** `/coupons/admin/` (#56) · **PATCH** `/coupons/admin/{id}/` (#57) |
| 7 | Request | #56/#57: `{code, description?, discount_type, discount_value, max_discount_amount?, min_order_value?, usage_limit?, valid_from?, valid_until?, is_active?}` |
| 8 | Response | `Coupon` (§2.10 of the shared README) |
| 9 | Backend | `coupons` table CRUD; `code` is `citext` (case-insensitive, unique) |
| 10 | Tables | `coupons`, `admin_audit_logs` |
| 11 | Columns read | all `coupons` columns |
| 12–13 | Insert / update | #56 inserts; #57 updates only the sent fields |
| 14 | FKs | `coupons.created_by → users` |
| 15 | Validation | `coupons_percentage_in_range` (a `percentage` coupon's `discount_value` ≤ 100), `coupons_valid_window` (`valid_until > valid_from`) — mirrored in `CouponCreateIn` so the app gets a field error |
| 16 | Business rules | Applying a coupon (#24) locks the row and checks: active, inside the valid window, under `usage_limit`, subtotal ≥ `min_order_value`; the discount is capped by `max_discount_amount` (percentage) or the subtotal (flat) |
| 17 | Data flow | Create/edit dialog → #56/#57 → table refresh |
| 18 | Errors | Field errors in the dialog (400 `details`); ErrorView on list load |
| 19 | Loading | Table spinner |
| 20 | Success | Table + SnackBar |
| 21 | Sequence | `App→API: POST /coupons/admin/ {code, discount_type, discount_value}` · `API→DB: INSERT coupons + admin_audit_logs` · `API→App` |
| 22 | Recommendations | Add per-coupon usage history (which orders used it) once the A8 Orders screen gets a detail page. |
| 23 | Status | **Built (backend).** #53–#57 are real. This admin screen is not built yet — pending Flutter work. |

---

## A10 · Banners

| # | Item | Detail |
|---|---|---|
| 1 | Screen | BannersScreen, `/banners` |
| 2 | Purpose | Manage the promo banners shown in the customer app's Home carousel |
| 3 | Layout | AppBar with "New banner". A table: Preview (image if set, else icon+colour tile), Title, Subtitle, Sort order, Active, Actions (edit, delete). A create/edit dialog with an "Upload image" button and a pasteable Image URL field, both with a live preview. **When tapped, open** (migration 0014): Nothing / A restaurant (approved and active, from #45) / A category (from #88) / Offers screen; each card shows "Opens: …". |
| 4 | User actions | Create; edit any field; upload or paste a banner image; toggle active; delete |
| 5–6 | API | **GET** `/banners/admin/all/?page=` (#59) · **POST** `/banners/admin/` (#60) · **PATCH** `/banners/admin/{id}/` (#61) · **DELETE** `/banners/admin/{id}/` (#62) · **POST** `/banners/admin/image/` (#65, multipart) |
| 7 | Request | #60/#61: `{title, subtitle?, icon_name?, background_color?, image_url?, sort_order?, is_active?}`. #65: multipart `file` (PNG/JPEG/WEBP/GIF, ≤5 MB) |
| 8 | Response | `Banner` (§2.10 of the shared README). #65 → `{ url }` |
| 9 | Backend | `banners` table CRUD; #65 uploads to Supabase Storage (public `banners` bucket, service-role key, auto-created on first use) |
| 10 | Tables | `banners`, `admin_audit_logs` (#65 touches no table) |
| 11 | Columns read | all `banners` columns |
| 12–13 | Insert / update | #60 inserts; #61 updates only the sent fields; #62 hard-deletes (banners aren't money-sensitive like coupons) |
| 14 | FKs | `banners.created_by → users` |
| 15 | Validation | `icon_name` must be one of the fixed set the apps ship; `background_color` must be `#RRGGBB`; `image_url` ≤2048 chars (hosted link only — pasting a data URI/base64 image fails validation, use #65 instead); #65 rejects non-image content types and files over 5 MB |
| 16 | Business rules | Only `is_active` banners, ordered by `sort_order`, appear on the customer Home carousel (#58). When `image_url` is set, apps render it instead of the icon+colour tile. |
| 17 | Data flow | Create/edit dialog → (optional) #65 upload fills the Image URL field → #60/#61 → table refresh; delete → confirm dialog → #62 |
| 18 | Errors | Field errors in the dialog (400 `details`); upload failures (wrong type, too large, storage unreachable) surface as a SnackBar; ErrorView on list load |
| 19 | Loading | Table spinner; upload button shows a spinner while #65 runs |
| 20 | Success | Table + SnackBar |
| 21 | Sequence | `App→API: POST /banners/admin/image/ (file)` · `API→Storage: upload` · `API→App: {url}` · `App→API: POST /banners/admin/ {title, image_url}` · `API→DB: INSERT banners + admin_audit_logs` · `API→App` |
| 22 | Recommendations | None open. |
| 23 | Status | **Built.** #58–#62 and #65 are real; this admin screen (including image upload) is built. |

---

## A11 · Gigs (rider shift slots)

Sidebar → USERS & FLEET → Gigs. Lists upcoming gigs (date, time, rate, booked/capacity, peak) and creates new ones.

| Action | Endpoint | Data |
|---|---|---|
| Open / refresh | #73 `GET /delivery/admin/shifts/` | `shifts` read |
| Create gig | #74 `POST /delivery/admin/shifts/` | `shifts` insert + `admin_audit_logs` (`shift.create`) |

Riders see new gigs on D7 (P1). There is no edit or delete yet.

---

## A12 · Food Menus (restaurant menus and dish photos)

Sidebar → MANAGEMENT → Food Menus (`/food-menus`), or the **Menu** button on any A5 Restaurants row (`/food-menus?restaurant=<id>`).

| # | Item | Detail |
|---|---|---|
| 1 | Screen | FoodMenusScreen: restaurant picker without `?restaurant`, menu editor with it |
| 2 | Purpose | Let admins build and fix any restaurant's menu, including dish photos |
| 3 | Layout | Picker: search box (name or city, client-side) + restaurant cards with approval badge. Editor: "All restaurants" back link, header with Refresh and **Add dish**, a counts line (dishes, available, without a photo), then one section per category (+ "No category") of dish cards: photo (tap to add/replace), veg/non-veg dot, price after discount with the struck-through base price, Bestseller, description, availability switch, edit, delete |
| 4 | User actions | Search/pick a restaurant; add a dish (dialog: photo, name, price, discount, GST %, type, category with "New category", description, available, bestseller); edit a dish (only changed fields are sent); upload or replace a photo; toggle availability; delete (confirm dialog) |
| 5–6 | API | Picker: **GET** `/restaurants/admin/all/?page_size=100` (#45). Editor: **GET** `/menu/admin/restaurants/{id}/foods/` (#79) · **POST** same path (#80) · **PATCH** `/menu/admin/foods/{foodId}/` (#81) · **DELETE** same (#82) · **POST** `/menu/admin/foods/{foodId}/image/` (#83, multipart) · **POST** `/menu/admin/restaurants/{id}/categories/` (#84) |
| 7 | Request | #80 `{name, base_price, discount_amount, gst_rate, food_type, description, category_id, is_available, is_bestseller}` (decimals sent as strings); #81 only the changed keys; #83 multipart `file`; #84 `{name}` |
| 8 | Response | `AdminMenu` / `AdminFood` (§2.4 of the shared README) |
| 9 | Backend | `modules/menu/` admin section; images via `core/storage.upload_image` into the public `foods` bucket |
| 10 | Tables | `foods`, `menu_categories`, `restaurants`, `admin_audit_logs` |
| 12–13 | Insert / update | #80 inserts `foods`; #81 updates the sent columns; #82 deletes; #83 sets `image_url`; #84 inserts `menu_categories`. Every write adds an `admin_audit_logs` row in the same transaction (`food.create`, `food.update`, `food.delete`, `food.image`, `menu_category.create`) |
| 15 | Validation | Form mirrors the DB CHECKs: name required, price > 0 (2 decimals), discount < price, GST 0–28 %; server repeats them (400 `details`) and checks the category belongs to the restaurant; duplicate category name → 409 |
| 16 | Business rules | Any restaurant, approved or not. A dish marked unavailable stays listed for customers but can't be ordered. Deleting a dish never changes past orders (they keep their own name and price) |
| 17 | Data flow | Add: dialog → #80 → (if a photo was picked) #83 → card appears. If the photo fails the dish is still saved and a SnackBar says so; retry from the card |
| 18 | Errors | SnackBar for write failures (loaded menu stays); ErrorView when the first load fails |
| 19 | Loading | Spinner on first load; per-dish spinner on its photo while a request for it runs; Add dish button spinner |
| 23 | Status | **Built.** The owner-side photo upload (#85) is wired into R8 in the restaurant app. A **Home categories** button opens the category picker (#86/#87; also on each A5 Restaurants row as a category icon): FilterChips of the seeded categories, Save replaces the set. These are the customer Home "What's on your mind?" tiles. Tagging is optional: a tile also finds restaurants whose dishes match its keywords; tagging adds restaurants the keywords miss |

---

## A13 · Home Categories ("What's on your mind?")

Sidebar → MARKETING & CONFIG → Home Categories (`/home-categories`). Manages the round tiles on the customer Home screen.

| Action | Endpoint | Data |
|---|---|---|
| Open / refresh | #88 `GET /restaurants/admin/categories/` | `restaurant_categories` read (+ link counts) |
| Upload / replace photo (tap the circle) | #92 `POST /restaurants/admin/categories/{id}/image/` | Supabase Storage `categories` bucket; `icon_url` update + `admin_audit_logs` (`category.image`) |
| Add category | #89 `POST /restaurants/admin/categories/` | insert + audit (`category.create`) |
| Rename / reorder | #90 `PATCH /restaurants/admin/categories/{id}/` | update `name`/`sort_order` + audit |
| Delete (confirm dialog) | #91 `DELETE /restaurants/admin/categories/{id}/` | delete (links cascade) + audit |

Cards show the photo (or "Upload photo"), name, display order and how many restaurants are tagged (#87); a banner counts categories still without a photo. Tiles without a photo show an emoji in the customer app. A new category's tile finds restaurants by its name in dish names until restaurants are tagged.

---

## A14 · Billing & Rates (Dec 2026, migration 0011)

- **GET/PUT** `/billing/admin/settings/` (#108/#109): minimum order, food GST %, service GST %, rider base pay, base distance (km), rider ₹/km, and 1–10 delivery slabs `{ max_distance_km, fee }` (fee includes GST; the last slab is the delivery area). PUT replaces everything in one transaction, field errors in `details` (`details.slabs` for the table), audited as `billing.settings`. Applies to new bills only.
- A5 Restaurants: #63 takes an optional `packing_charge` (₹0–500) next to the commission; #45 rows include `packing_charge`.
- A8 Orders: #52 rows add `bill`, `packing_charge`, `round_off`, `restaurant_payout`, `commission_amount`, `commission_gst`, `rider_pay` (bill/payout null on older orders; `rider_pay` falls back to `delivery_fee`).
- A4 Dashboard: `revenue.total_commission` = Σ `coalesce(orders.commission_amount, subtotal × current rate)` (commission without its GST).

## A15 · Payouts (Dec 2026, migration 0012)

- **Wallets tab:** **GET** `/wallet/admin/balances/?party=restaurant|rider&search=&page` (#113), largest |balance| first, with UPI ID and bank (last 4). "Record cash deposit" (riders) / "Adjustment" (± amount, note required) → **POST** `/wallet/admin/entries/` (#114), audited.
- **Statements tab:** **GET** `/wallet/admin/statements/?status=unpaid|paid|all&party=` (#115) with `payout_to` (UPI and the FULL account number + IFSC). "Create last week's statements" → **POST** `/wallet/admin/statements/generate/` (#116; the Monday 01:00 UTC cron does the same; safe to repeat). "Mark paid" → **POST** `/wallet/admin/statements/{id}/pay/` `{ reference }` (#117; can't be undone; idempotent). "Download CSV" → **GET** `/wallet/admin/statements/export/?status=unpaid` (#118, `text/csv`, formula cells prefixed with `'`).
- **Billing & Rates (A14)** gains `rider_cash_limit` (₹, 0–50000) on #108/#109.

## Admin app: recommendations summary

1. Check the admin role on the server for every `/admin/` and dashboard endpoint.
2. Write `admin_audit_logs` inside every admin action's transaction.
3. Use confirmations, success messages, pagination and detail pages throughout.
4. Protect the admin's own account in the UI. The DB already protects the last admin.
