# Delivery Rider App (`delivery_app/`, "Garuda Rider") — Screen → API → Database

The shared envelope, error codes, endpoint numbers (#) and the transaction pattern are in [README.md](README.md).

**App facts that apply to every screen:**
- Email and password sign-in.
- The router holds a rider who has no partner profile on Setup.
- There are four tabs: Available, Gigs, Deliveries, Profile.
- The Available tab polls every 15 s while the rider is online.
- The gig endpoints P1–P4 were proposed (they never existed in the old app) and are now built.

> **Garuda Pilot (Dec 2026, backend ready):** the app is being renamed **Garuda Pilot** and moves to
> **phone + Firebase OTP** login. The screen sections below still describe the email build until the app
> is rebuilt. Backend contract for the new screens (details in [README.md](README.md) §2.1, §2.7, §2.12):
>
> | Screen | API | Notes |
> |---|---|---|
> | Login with mobile / OTP | **POST** `/auth/firebase/` (#66) `{"id_token","role":"delivery_partner"}` | Unknown number → **404 `not_found`** → show "Register here". Number of another role → 403. Email riders can still use #4. |
> | Sign up (name, gender) | **POST** `/auth/firebase/` (#66) `{"id_token","role":"delivery_partner","full_name","gender"?}` | Creates the `delivery_partner` user with no email/password (migration 0008) and a `welcome` notification; then Setup (#58–#60, #38) as before. `gender`: `male` \| `female` \| `other`. |
> | Profile / Settings | #7 / **PATCH** `/auth/me/` (#8) | `User.gender`; #8 accepts `gender`. |
> | Earnings | **GET** `/delivery/partners/me/earnings/?period=today\|week\|month` (#93) | Pay per order = its `delivery_fee`. `Earnings` shape in README §2.7. `incentives`/`tips` are always `"0.00"`. |
> | Notifications (bell + list) | #94 list, #95 unread count, #96 read one, #97 read all | Types the rider gets: `order_available`, `delivery_completed`, `account_verified`, `welcome`. Tap `order_available` / `delivery_completed` → `data.order_id`. |

---

## D1 · Splash

| # | Item | Detail |
|---|---|---|
| 1 | Screen | SplashScreen, `/splash` |
| 2 | Purpose | Restore the session and load the rider profile |
| 3 | Layout | Logo, a spinner and the tagline "Deliver orders on Garuda." No controls. |
| 4 | User actions | None |
| 5–6 | API | **GET** `/auth/me/` (#7); **GET** `/delivery/partners/me/` (#37) |
| 7 | Request | Bearer token |
| 8 | Response | `#37`: `{"data":{"user_id":"u-9","vehicle_type":"motorcycle","vehicle_number":"PY02 AB 1234","license_number":"PY0220190012345","status":"offline","is_verified":true,"rating_avg":"4.70","total_deliveries":312}}`, or `404` when there is no profile |
| 9 | Backend | `delivery_partners WHERE user_id = caller` |
| 10 | Tables | `users`, `delivery_partners` |
| 11 | Columns read | `delivery_partners.user_id, vehicle_type, vehicle_number, license_number, status, is_verified, rating_avg, total_deliveries` |
| 12–13 | Inserted / updated | — |
| 14 | FKs | `delivery_partners.user_id → users.id` (PK, CASCADE) |
| 15 | Validation | Valid token |
| 16 | Business rules | There is no role check in the app (N10) |
| 17 | Data flow | Token → #7 → #37 → `myPartnerProfileProvider` → none → `/setup`; found → `/available` |
| 18 | Errors | **A fetch error is treated as "no profile" → Setup** (N3) |
| 19 | Loading | Whole screen. It also shows again whenever the profile reloads (N2). |
| 20 | Success | Available |
| 21 | Sequence | `App→API: GET /auth/me/` · `GET /delivery/partners/me/` · `API→DB: SELECT delivery_partners` · `Router→/available` |
| 22 | Recommendations | ~~Separate the error case from "no profile"~~ (done: only a 404 means Setup; other errors stay on Splash with Retry, N3). ~~Reject non-`delivery_partner` roles~~ (done: login sends `role`, the server answers 403, N10). ~~Splash on every reload~~ (done: a reload keeps the old profile, N2). |
| 23 | Status | **Built.** #7 and #37 are real (login #4, register #3 and logout #6 too, so a real session exists). #37 has no name/phone; the app takes them from #7. Setup (#38) is built (D4); the online switch (#39), orders (#40–43) and gigs (P1–P4) are `not_implemented` until built. |

---

## D2 · Login and D3 · Register

These are the same as Restaurant R2 and R3, with `"role":"delivery_partner"`. Differences:
- Same validation as R2/R3 (email format, password 8–128 on Register, name, phone), the 👁 show/hide on passwords, and the same **Forgot password?** → Reset password flow (#77/#78, `"role":"delivery_partner"`).
- Register leads to **Rider Setup**.

| Item | Login (#4) | Register (#3) |
|---|---|---|
| Request | `{"email","password"}` | `{"full_name","email","phone_number","password","role":"delivery_partner"}` |
| Tables | `users` R U (`last_login_at`), `refresh_tokens` I | `users` I, `refresh_tokens` I |
| DB rules | Active account | Unique email and phone; phone regex; email and password required |
| Error | SnackBar | SnackBar + field errors |
| Next | Splash → Setup or Available | Splash → Setup |
| Status | **Built** (email build). Real #4 with `"role":"delivery_partner"` (other roles → 403, no tokens). Being replaced by phone + OTP via #66 in Garuda Pilot (see the note at the top). | **Built.** Real #3. Server field errors (`email`, `phone_number`, `full_name`, `password`) show under their fields as well as in the SnackBar. |

---

## D4 · Rider Setup

| # | Item | Detail |
|---|---|---|
| 1 | Screen | PartnerSetupScreen, `/setup` |
| 2 | Purpose | Create the rider profile for admin verification |
| 3 | Layout | Title "Set up your rider profile" and a note that an admin must verify. Vehicle-type chips: Bicycle / Motorcycle (default) / Scooter / Car. A form: Vehicle number (upper-case keyboard), Licence number. Button **Submit for verification**. No back or logout. |
| 4 | User actions | Choose a type; fill in; submit |
| 5–6 | API | **POST** `/delivery/partners/me/` (#38) |
| 7 | Request | `{"vehicle_type":"motorcycle","vehicle_number":"PY02 AB 1234","license_number":"PY0220190012345"}` |
| 8 | Response | `Partner` with `"status":"offline","is_verified":false` |
| 9 | Backend | Role must be `delivery_partner` → `INSERT delivery_partners (user_id = caller)`; a PK conflict → 409 |
| 10 | Tables | `delivery_partners` |
| 11 | Columns read | — |
| 12 | Columns inserted | `user_id, vehicle_type, vehicle_number, license_number` (defaults: `status=offline`, `is_verified=false`, `rating_avg=0`, `total_deliveries=0`) |
| 13 | Columns updated | — |
| 14 | FKs | `delivery_partners.user_id → users` |
| 15 | Validation | App: both text fields non-empty. DB: `vehicle_type` enum; non-blank vehicle and licence numbers. |
| 16 | Business rules | A new rider is offline and unverified. `delivery_partners_verified_to_work` keeps the status `offline` until an admin verifies. |
| 17 | Data flow | Submit → #38 → INSERT → provider data → redirect `/available` |
| 18 | Errors | SnackBar; the button is enabled again |
| 19 | Loading | The button stays loading after success (stops a double submit) |
| 20 | Success | Available ("You're offline") |
| 21 | Sequence | `App→API: POST /delivery/partners/me/` · `API→DB: INSERT delivery_partners` · `Router→/available` |
| 22 | Recommendations | ~~Add a Log out action (N1)~~ (done: AppBar **Log out**). Validate the Indian vehicle and licence formats. ~~Add document uploads~~ (done, row 24). Show the files and bank account to admins before they verify. |
| 23 | Status | **Built.** #38 is real. Both numbers are trimmed and upper-cased by the server (max 30 chars). A second submit is 409 (`INSERT … ON CONFLICT DO NOTHING`), a blank number is a field error. |
| 24 | Documents and bank | **Built.** Identity proof (Aadhaar **or** Voter ID), PAN card, driving licence, live selfie (front camera, no gallery) and bank account number (entered twice) + IFSC. Each file uploads when chosen (#59); #58 restores them if Setup is reopened. Submit → #60, then #38, which the server refuses while anything is missing. Nothing can be changed once an admin has verified the rider (409). |

---

## D5 · Main shell

Tabs: Available `/available`, Gigs `/gigs`, Deliveries `/deliveries`, Profile `/profile`. **No API.**

---

## D6 · Available (job board)

| # | Item | Detail |
|---|---|---|
| 1 | Screen | AvailableOrdersScreen, `/available` |
| 2 | Purpose | Go online and claim ready orders |
| 3 | Layout | **Offline:** a "You're offline" card and a **Go online** button. **Online:** a list of order cards (`#GRD-1001`, status, time, restaurant, delivery address, items, total, payment; **no customer details**) each with **Accept**. Empty state "No orders available right now". |
| 4 | User actions | Go online; Accept; pull to refresh (list only) |
| 5–6 | API | **PATCH** `/delivery/partners/me/status/` (#39); **GET** `/delivery/orders/available/` (#40), every 15 s; **POST** `/delivery/orders/{id}/accept/` (#41) |
| 7 | Request | #39 `{"status":"online"}`; #41 no body |
| 8 | Response | #40 `[{"id":"o-1","order_number":"GRD-1001","status":"ready_for_pickup","restaurant_name":"Spice Garden","delivery_address_text":"…","items":[…],"total_amount":"282.00","payment_method":"cod","created_at":"…"}]`; #41 `Order` with `"status":"out_for_delivery"` and the customer's name and phone |
| 9 | Backend | **#39:** `UPDATE delivery_partners SET status='online' WHERE user_id=caller`; a CHECK failure (unverified) → 403. **#40:** the caller must be online and verified → `orders WHERE status='ready_for_pickup' AND delivery_partner_id IS NULL ORDER BY created_at` (`orders_job_board_idx`). **#41 (one transaction):** `SET LOCAL app.user_id` → `UPDATE orders SET delivery_partner_id=caller, status='out_for_delivery' WHERE id=$1 AND status='ready_for_pickup' AND delivery_partner_id IS NULL RETURNING *` → 0 rows → 409 "Already taken" → the trigger stamps `picked_up_at` and logs history → `UPDATE delivery_partners SET status='on_delivery'`. |
| 10 | Tables | `delivery_partners`, `orders`, `order_items`, `restaurants`, `order_status_history`, `users` |
| 11 | Columns read | `delivery_partners.status, is_verified`; `orders.id, order_number, status, created_at, delivery_address_text, total_amount, payment_method, delivery_partner_id, restaurant_id`; `restaurants.name`; `order_items.food_name, variant_name, quantity` |
| 12 | Columns inserted | `order_status_history` (trigger) |
| 13 | Columns updated | `delivery_partners.status`; `orders.delivery_partner_id, status, picked_up_at` |
| 14 | FKs | `orders.delivery_partner_id → delivery_partners.user_id` (RESTRICT) |
| 15 | Validation | DB: `delivery_partners_verified_to_work`; `orders_rider_when_dispatched` (out_for_delivery needs a rider); `orders_rider_locked` (one rider only); transition ready_for_pickup → out_for_delivery |
| 16 | Business rules | First come, first served: the conditional UPDATE makes the claim atomic. Accept skips a separate "picked up" step (verified). |
| 17 | Data flow | Go online → #39 → profile updated → `availableOrdersProvider` starts polling #40. Accept → #41 → the card is removed → `myDeliveriesProvider` refreshed → SnackBar. |
| 18 | Errors | #39 403 (unverified) → SnackBar. #41 409 (taken) → SnackBar and refresh. |
| 19 | Loading | List spinner; a spinner on that card's Accept button only |
| 20 | Success | "Order accepted." |
| 21 | Sequence | `App→API: POST /delivery/orders/o-1/accept/` · `API→DB: BEGIN; SET LOCAL app.user_id; UPDATE orders … WHERE delivery_partner_id IS NULL RETURNING` · `trigger: picked_up_at, history` · `UPDATE delivery_partners status` · `COMMIT` · `API→App` |
| 22 | Recommendations | ~~Block Go online and Accept for unverified riders in the UI too (N4)~~ (done: "Waiting for verification" instead of Go online). Switch to the Deliveries tab after Accept (N13). Add "arrived" and "picked up" steps. Filter jobs by distance using `delivery_partner_locations`. |
| 23 | Status | **Built.** #39, #40 and #41 are real. #40: online + verified only (403), oldest first, `customer_name`/`customer_phone` are `null` until claimed (§7). #41 locks the rider and the order, sets `out_for_delivery` + `on_delivery` in one transaction and publishes after commit; taken → 409; while on a delivery, #40/#41 → 409. The board shows "You're on a delivery" then. |

---

## D7 · Gigs

| # | Item | Detail |
|---|---|---|
| 1 | Screen | GigsScreen, `/gigs` |
| 2 | Purpose | Book and cancel work slots |
| 3 | Layout | Tabs **Available** / **My Gigs**. Available: session cards (Lunch 11–15, Evening 15–19, Dinner 19–24) with slot rows (time, ₹min–max/hour, ★ peak) and a checkbox, or "Full". A floating **Book N gigs** button. My Gigs: booked rows with **Cancel**. **No date is shown** (N7). |
| 4 | User actions | Tick slots; Book; Cancel; refresh |
| 5–6 | API | **GET** `/delivery/shifts/` (P1); **GET** `/delivery/shifts/mine/` (P2); **POST** `/delivery/shifts/{id}/book/` (P3), called once per slot; **POST** `/delivery/shifts/{id}/cancel/` (P4) |
| 7 | Request | No body |
| 8 | Response | `[{"id":"s-1","date":"2026-11-23","start_time":"11:00","end_time":"13:00","rate_min_per_hour":"80.00","rate_max_per_hour":"120.00","is_peak":true,"capacity":10,"booked_count":7,"is_full":false,"is_booked_by_me":false}]` |
| 9 | Backend | **P1:** `shifts WHERE shift_date >= today (Asia/Kolkata)` (`shifts_upcoming_idx`), plus `is_booked_by_me` from `shift_bookings`. **P3:** only `INSERT shift_bookings (shift_id, partner_id)`. The trigger increments `booked_count` and raises "Shift is full" (→ 409). A duplicate active booking → unique violation → 409. **P4:** `UPDATE shift_bookings SET status='cancelled', cancelled_at=now() WHERE shift_id AND partner_id AND status='booked'`; the trigger decrements. |
| 10 | Tables | `shifts`, `shift_bookings` |
| 11 | Columns read | `shifts.id, shift_date, start_time, end_time, rate_min_per_hour, rate_max_per_hour, is_peak, capacity, booked_count`; `shift_bookings.partner_id, status` |
| 12 | Columns inserted | `shift_bookings.shift_id, partner_id` (`status` booked, `booked_at`) |
| 13 | Columns updated | `shift_bookings.status, cancelled_at`; `shifts.booked_count` (trigger only) |
| 14 | FKs | `shift_bookings.shift_id → shifts` (CASCADE); `partner_id → delivery_partners` (CASCADE) |
| 15 | Validation | DB: `shifts_capacity` (0 ≤ booked ≤ capacity); `shift_bookings_one_active`; `shift_bookings_cancelled_at_consistent` |
| 16 | Business rules | **The API must never update `booked_count` itself**; the trigger does it. Booking several slots one by one can leave a partial result. |
| 17 | Data flow | Tick → local selection → Book → P3 × N → `shiftListProvider` refresh → SnackBar "Booked N gig(s)!" |
| 18 | Errors | 409 (full or already booked) → SnackBar; earlier bookings stay |
| 19 | Loading | List spinner; the Book button spinner |
| 20 | Success | The slots move to My Gigs |
| 21 | Sequence | `App→API: POST /delivery/shifts/s-1/book/` · `API→DB: INSERT shift_bookings` · `trigger: UPDATE shifts SET booked_count+1 WHERE booked_count<capacity` · `API→App: Shift` |
| 22 | Recommendations | Add a bulk endpoint `POST /delivery/shifts/book/ {shift_ids:[…]}` in one transaction (all or nothing). Group slots by date. Show "Booked" when `is_booked_by_me`. Add a Morning bucket. Confirm before Cancel. Add an admin screen to create slots (none exist yet). |
| 23 | Status | **Built.** P1–P4 are real. A slot is listed until it ends (Asia/Kolkata). Booking needs a verified rider (403) and a slot that hasn't started (409); full and double booking → 409 with a clear message; the trigger still guards the race for the last place. `booked_count` is only ever changed by the trigger. After a partial "Book N gigs" the list reloads, so the slots that did book show up. |

---

## D8 · Deliveries

| # | Item | Detail |
|---|---|---|
| 1 | Screen | MyDeliveriesScreen, `/deliveries` |
| 2 | Purpose | Finish active deliveries; see history |
| 3 | Layout | Tabs **Active** / **History**. Cards include the customer's name and phone, a 📞 button (`tel:`) and, on Active, **Mark delivered**.; **Map** (D10) while out for delivery; **Chat** with the customer (`/deliveries/{id}/chat`: bubbles, quick replies "I'm on my way" / "I've arrived" / "Please come to the gate" / "Can't find the address, please call me", read-only after delivery) |
| 4 | User actions | Call the customer; Mark delivered (no confirmation); refresh |
| 5–6 | API | **GET** `/delivery/orders/mine/` (#42); **POST** `/delivery/orders/{id}/deliver/` (#43); Chat: **GET** `/orders/{id}/messages/?after=` (#75) every 4 s while open, **POST** `/orders/{id}/messages/` (#76) |
| 7 | Request | No body |
| 8 | Response | `Order` with `"status":"delivered","payment_status":"paid"` |
| 9 | Backend | **#42:** `orders WHERE delivery_partner_id=caller ORDER BY created_at DESC` (`orders_partner_idx`) + customer. **#43 (one transaction):** `SET LOCAL app.user_id` → `UPDATE orders SET status='delivered', payment_status = CASE WHEN payment_method='cod' THEN 'paid' ELSE payment_status END WHERE id AND delivery_partner_id=caller` → the trigger stamps `delivered_at` and logs → `UPDATE delivery_partners SET total_deliveries=total_deliveries+1, status='online'` |
| 10 | Tables | `orders`, `order_items`, `users`, `restaurants`, `delivery_partners`, `order_status_history` |
| 11 | Columns read | `orders.*` card columns; `users.full_name, phone_number` (customer) |
| 12 | Columns inserted | `order_status_history` (trigger) |
| 13 | Columns updated | `orders.status, payment_status, delivered_at`; `delivery_partners.total_deliveries, status` |
| 14 | FKs | `orders.delivery_partner_id → delivery_partners` |
| 15 | Validation | The transition out_for_delivery → delivered (trigger); only the assigned rider (WHERE clause) |
| 16 | Business rules | COD counts as paid on delivery. Delivered is final. |
| 17 | Data flow | Open → #42 → split by `status.isActive`. Mark delivered → #43 → the card moves to History. |
| 18 | Errors | 409 (cancelled meanwhile) → SnackBar. 📞 errors are not caught (N15). |
| 19 | Loading | Spinner; button spinner |
| 20 | Success | The card moves to History (no SnackBar) |
| 21 | Sequence | `App→API: POST /delivery/orders/o-1/deliver/` · `API→DB: UPDATE orders delivered` · `trigger` · `UPDATE delivery_partners +1` · `API→App` |
| 22 | Recommendations | Confirm and record the COD amount collected. Poll or push active orders (N6). ~~Hide 📞 on History~~ (done: #42/#43 send `customer_phone: null` once the order isn't `out_for_delivery`, so the button disappears). Send `delivery_partner_locations` updates while on delivery. Catch 📞 launch errors (N15). |
| 23 | Status | **Built.** #42 and #43 are real. #43 locks the rider then the order (same order as #41), only the assigned rider (else 404), only from `out_for_delivery` (else 409); COD → `paid`; rider `total_deliveries + 1` and back `online`; publishes after commit. The app reloads the profile, so the board resumes. |

---

## D10 · Delivery map

| # | Item | Detail |
|---|---|---|
| 1 | Screen | DeliveryMapScreen, `/deliveries/:id/map` (full screen, above the tabs). Opened by **Map** on an active D8 card |
| 2 | Purpose | See the restaurant, the drop-off and yourself; hand off turn-by-turn; share your position with the customer |
| 3 | Layout | OpenStreetMap (`flutter_map`) with three pins (store, home, bike) and a line from the rider to the drop-off. Below: the sharing status ("updated 5 s ago", or the error) and **Navigate** (Google Maps directions via `url_launcher`); **Allow location** when permission is off |
| 4 | User actions | Navigate; Allow location (asks again, or opens Settings when denied for good) |
| 5–6 | API | **GET** `/orders/{id}/tracking/` (#71) once per visit; **PUT** `/delivery/partners/me/location/` (#70) every 5 s while an order is out for delivery — from `LocationSharingNotifier`, kept alive by D5 (Main shell), so on any tab while the app is open |
| 7 | Request | #70 `{"latitude":"10.920123","longitude":"79.831200","heading":"45.00"}` (heading omitted when the device doesn't know it) |
| 8 | Response | #70 `{ order_id, recorded_at }`; #71 `OrderTracking` (README §2.5) |
| 9 | Backend | **#70:** the rider's `out_for_delivery` order, else 409 → upsert `delivery_partner_locations` → commit → publish `rider_location` on `/ws/orders/{id}`. Per-rider rate limit 30/min. **#71:** order + restaurant + the rider's point (joined only while out for delivery), filtered to the assigned rider (else 404) |
| 10 | Tables | `orders`, `restaurants`, `delivery_partner_locations` |
| 15 | Validation | Latitude −90…90, longitude −180…180, heading 0…<360 (schema = table CHECKs) |
| 16 | Business rules | Foreground only ("while in use" permission, no background service): sharing stops when the app is closed or the phone is locked. Only during a delivery. |
| 18 | Errors | Location off / denied → message + **Allow location**. #70 409 (delivered or cancelled elsewhere) → sharing stops and D8 reloads. Network errors keep listening; the next point retries |
| 23 | Status | **Built.** Packages `flutter_map`, `latlong2`, `geolocator` (approved Dec 2026). Android `ACCESS_FINE/COARSE_LOCATION`, iOS `NSLocationWhenInUseUsageDescription`. |

---

## D9 · Profile

| # | Item | Detail |
|---|---|---|
| 1 | Screen | ProfileScreen, `/profile` |
| 2 | Purpose | Rider status and account |
| 3 | Layout | Avatar initial, name, phone. A badge **Verified** / **Pending verification**. A **Go online** switch. Tiles: Rating, Deliveries. Rows: Vehicle, Vehicle number, Licence number (read-only). **Log out**. |
| 4 | User actions | Switch online or offline; refresh; Log out (no confirmation) |
| 5–6 | API | **GET** `/delivery/partners/me/` (#37); **PATCH** `/delivery/partners/me/status/` (#39); **POST** `/auth/logout/` (#6) |
| 7 | Request | `{"status":"offline"}` |
| 8 | Response | `Partner` |
| 9 | Backend | As D6 #39. `offline` is always allowed; `online` needs `is_verified`. |
| 10 | Tables | `delivery_partners`, `users`, `refresh_tokens` |
| 11 | Columns read | `delivery_partners.*`; `users.full_name, phone_number` |
| 12 | Columns inserted | — |
| 13 | Columns updated | `delivery_partners.status`; `refresh_tokens.revoked_at` |
| 14 | FKs | — |
| 15 | Validation | `delivery_partners_verified_to_work` |
| 16 | Business rules | `on_delivery` is shown as "offline" (N12); switching on would overwrite it |
| 17 | Data flow | Switch → #39 → provider → the Available tab reacts. **Refresh → provider loading → redirect via Splash → Available** (N2). |
| 18 | Errors | SnackBar; the switch is disabled while saving |
| 19 | Loading | Pull-to-refresh replaces the screen, sending the rider through Splash |
| 20 | Success | The switch state |
| 21 | Sequence | `App→API: PATCH /delivery/partners/me/status/ {offline}` · `API→DB: UPDATE delivery_partners` · `API→App` |
| 22 | Recommendations | ~~Refresh without the loading state~~ (done in D1, N2). ~~Treat `on_delivery` as its own state~~ (done: the switch is locked with "On a delivery"; the API answers 409, N12). Add edit-vehicle and earnings screens. Confirm Log out and clear rider data (N11). |
| 23 | Status | **Built.** #6, #37 and #39 are real. #39 accepts only `online`/`offline`; online needs `is_verified` (403); no change while `on_delivery` (409); no profile is 404. The switch is disabled for unverified riders (N4). |

---

## Rider pay (Dec 2026, migration 0011)

- Every `Order` a rider sees (#40–#43) carries `rider_pay` = ₹20 base + ₹6/km beyond 2 km of the restaurant → customer distance (estimated: straight line × 1.3), frozen when the order is placed (rates are admin-editable, #108/#109). Older orders fall back to their `delivery_fee`. `restaurant_payout`/`commission_*` are always null for riders.
- #93 sums `coalesce(rider_pay, delivery_fee)`; the field is still called `delivery_fees` (= trip pay). The "New order available" and "Delivery completed" notifications show the same amount.

## Wallet & cash limit (Dec 2026, migration 0012)

- **GET** `/delivery/partners/me/wallet/` (#110) → `Wallet` (README §2.13) with `cash_limit` (admin-set `rider_cash_limit`, default ₹2,000). Each delivery (#43) posts `rider_earning` (+`rider_pay`) and, for COD, `cash_collected` (−order total), so a rider carrying cash usually has a negative balance ("You owe Garuda ₹X — cash you collected"). Admins record cash handed over as `cash_deposit` (#114). Statements (#112) are made weekly when the balance is positive; debt carries forward.
- **#41** refuses a **cash** order with 409 code `cash_limit` when the cash held (−balance) ≥ the limit; the message is ready to show. Online orders are never blocked. #40 rows carry `payment_method`.
- **#43** refuses an online order whose payment isn't in (409 `conflict`).
- Optional UPI ID: **PUT** `/delivery/partners/me/upi/` (#120) `{ upi_id|null }`; #37 returns `upi_id`. Editable after verification (unlike #60).

## Rider app: recommendations summary

1. Enforce verification on the server for #39 (the DB does it) and #40 / #41 (the API must).
2. Claim orders atomically with the conditional UPDATE. `orders_rider_locked` is the second guard.
3. Build the gig endpoints with **inserts only** into `shift_bookings`, and add a bulk booking endpoint.
4. Add COD reconciliation and push in place of polling. ~~Location updates~~ (done: #70, D10).
