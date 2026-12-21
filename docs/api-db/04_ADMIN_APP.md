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

The same endpoint as Restaurant R2 (#4), sent with `"role":"admin"`. **The server refuses non-admins** with 403 `permission_denied` ("This account does not have access to this app.") and issues no tokens, so the app just shows the SnackBar; there is nothing to log out. The role is checked after the password: a wrong password is still 401. Tables: `users` (R, U `last_login_at` on success only) and `refresh_tokens` (I on success only).

---

## A3 · Main shell (navigation rail)

Dashboard, Restaurants, Users, Delivery, Orders, plus a **Log out** icon at the bottom: **POST** `/auth/logout/` (#6), which sets `refresh_tokens.revoked_at`, with no confirmation. Every section keeps its filters while switching (indexedStack).

---

## A4 · Dashboard

| # | Item | Detail |
|---|---|---|
| 1 | Screen | DashboardHomeScreen, `/dashboard` |
| 2 | Purpose | Platform health at a glance |
| 3 | Layout | AppBar with **Refresh**. 16 stat cards (not clickable) in 4 groups. **Users:** Total, Customers, Restaurant Owners, Delivery Partners, Admins. **Restaurants:** Total, Pending Approvals, Approved, Rejected. **Orders:** Active, Today's Orders, Today's Revenue, Total. **Delivery:** Online Riders, Unverified Riders, Total Riders. |
| 4 | User actions | Refresh; Try again |
| 5–6 | API | **GET** `/dashboard/stats/` (#44) |
| 7 | Request | — |
| 8 | Response | `{"data":{"users":{"total":1520,"customer":1400,"restaurant_owner":80,"delivery_partner":38,"admin":2},"restaurants":{"total":80,"pending":6,"approved":70,"rejected":4},"orders":{"active":23,"today_count":310,"today_revenue":"128450.00","total":48210},"delivery":{"online":17,"unverified":5,"total":38}}}` |
| 9 | Backend | Admin check → `SELECT * FROM admin_dashboard_stats` (one row) → reshape the flat columns into the four groups |
| 10 | Tables | `admin_dashboard_stats` (view over `users`, `restaurants`, `orders`, `delivery_partners`) |
| 11 | Columns read | `users.role`; `restaurants.approval_status`; `orders.status, created_at, delivered_at, total_amount`; `delivery_partners.status, is_verified` |
| 12–14 | Insert / update / FK | — |
| 15 | Validation | Admin role |
| 16 | Business rules | Today's revenue = orders **delivered** today (`delivered_at`, Asia/Kolkata). Active = not delivered and not cancelled. Online riders = status ≠ offline. |
| 17 | Data flow | Open → #44 → `dashboardStatsProvider` → cards |
| 18 | Errors | ErrorView |
| 19 | Loading | **Refresh blanks the whole page** behind a spinner (N9) |
| 20 | Success | Cards |
| 21 | Sequence | `App→API: GET /dashboard/stats/` · `API→DB: SELECT * FROM admin_dashboard_stats` · `API→App` |
| 22 | Recommendations | ~~Keep the previous values while refreshing~~ (done, N9). Invalidate after admin actions (N6). Make the cards open the filtered list. Cache the view for 30–60 s once the data is large (16 sub-queries). |
| 23 | Status | **Built.** #44 is real: one `SELECT * FROM admin_dashboard_stats`, flat columns grouped by prefix; `today_revenue` always has 2 decimals. Admins only. |

---

## A5 · Restaurants (and the Reject dialog)

| # | Item | Detail |
|---|---|---|
| 1 | Screen | RestaurantsScreen, `/restaurants`, plus dialog O1 |
| 2 | Purpose | Review and approve new restaurants |
| 3 | Layout | AppBar with Refresh. A **Status** dropdown (All / Pending / Approved / Rejected). A table: Name, City, Approval badge, Active ✓/✗, Accepting orders ✓/✗, Actions (**Approve** / **Reject** on pending rows, "—" otherwise). Dialog: a *Reason* field, **Cancel** / **Reject**. |
| 4 | User actions | Filter; Approve; Reject with a reason |
| 5–6 | API | **GET** `/restaurants/admin/all/?approval_status=pending` (#45); **POST** `/restaurants/{id}/approve/` (#46); **POST** `/restaurants/{id}/reject/` (#47) |
| 7 | Request | #47: `{"reason":"FSSAI number does not match the licence copy"}` |
| 8 | Response | `{"data":{"id":"r-9","name":"Hotel Saravana","city":"Karaikal","approval_status":"rejected","is_active":true,"is_accepting_orders":false,"rejection_reason":"FSSAI number does not match the licence copy"}}` |
| 9 | Backend | **Built** (`modules/restaurants/`, admin only; others get 403). Deciding a non-pending row → 409, unknown id → 404, blank reason → 400 `details.reason`. Audit `action` = `restaurant.approve` / `restaurant.reject`. **#45:** `restaurants [WHERE approval_status=$1] ORDER BY created_at DESC` (`restaurants_approval_idx`). **#46 / #47 (one transaction):** the row must be pending (else 409) → `UPDATE restaurants SET approval_status, rejection_reason, reviewed_by=caller, reviewed_at=now()` → `INSERT admin_audit_logs (admin_id, action, entity_type='restaurant', entity_id, old_values, new_values, reason)` |
| 10 | Tables | `restaurants`, `admin_audit_logs` |
| 11 | Columns read | `restaurants.id, name, city, approval_status, is_active, is_accepting_orders, rejection_reason, created_at` |
| 12 | Columns inserted | `admin_audit_logs.admin_id, action, entity_type, entity_id, old_values, new_values, reason, ip_address` |
| 13 | Columns updated | `restaurants.approval_status, rejection_reason, reviewed_by, reviewed_at, updated_at` |
| 14 | FKs | `restaurants.reviewed_by → users` (SET NULL); `admin_audit_logs.admin_id → users` (SET NULL) |
| 15 | Validation | DB `restaurants_rejection_has_reason`. App: **an empty reason closes the dialog and does nothing, with no message** (N4). |
| 16 | Business rules | Only pending restaurants can be decided. Approval allows the owner to switch on ordering. |
| 17 | Data flow | Approve → #46 → UPDATE + audit → the row is updated, or drops out of the Pending filter |
| 18 | Errors | SnackBar; that row's buttons are disabled while saving |
| 19 | Loading | Table spinner |
| 20 | Success | The row changes; **no success message** |
| 21 | Sequence | `App→Dialog: reason` · `App→API: POST /restaurants/r-9/reject/` · `API→DB: BEGIN; UPDATE restaurants … WHERE approval_status='pending'; INSERT admin_audit_logs; COMMIT` · `API→App` |
| 22 | Recommendations | Add a restaurant detail page (owner, address, PAN/FSSAI/GST). Add Suspend / Reactivate (`is_active`) and "back to pending". Show the reason. Add pagination and vertical scrolling (N2). |
| 23 | Documents | **Built.** A **Documents** column: **View** opens a dialog with the FSSAI / PAN / GSTIN files (number, expiry, review status, file name, size). **GET** `/restaurants/admin/{id}/documents/` (#55) reads `restaurant_documents` and signs each file in the private `documents` bucket. `file_url` opens the file, `download_url` saves it as `<type>-<number>.<ext>`. Links last 5 minutes; an open dialog renews them after 4. |
| 24 | Document review | **Built.** **Approve** (#56) and **Reject** with a reason (#57) on each file. One transaction: lock the row → update `restaurant_documents.verification_status, rejection_reason, reviewed_by, reviewed_at` → `INSERT admin_audit_logs` (`restaurant_document.approve` / `.reject`). A decision can be changed later. The app sends back `updated_at`, so a file the owner replaced meanwhile gives 409 and the dialog reloads. Separate from approving the restaurant (#46), which does not check the documents. |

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

## A9 · Gigs (rider shift slots)

Navigation rail → Gigs. Lists upcoming gigs (date, time, rate, booked/capacity, peak) and creates new ones.

| Action | Endpoint | Data |
|---|---|---|
| Open / refresh | #70 `GET /delivery/admin/shifts/` | `shifts` read |
| Create gig | #71 `POST /delivery/admin/shifts/` | `shifts` insert + `admin_audit_logs` (`shift.create`) |

Riders see new gigs on D7 (P1). There is no edit or delete yet.

---

## Admin app: recommendations summary

1. Check the admin role on the server for every `/admin/` and dashboard endpoint.
2. Write `admin_audit_logs` inside every admin action's transaction.
3. Use confirmations, success messages, pagination and detail pages throughout.
4. Protect the admin's own account in the UI. The DB already protects the last admin.
