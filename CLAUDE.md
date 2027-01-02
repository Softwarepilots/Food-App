# CLAUDE.md: Garuda Food Delivery Platform

Garuda is Karaikal's food delivery platform: four Flutter apps plus one FastAPI backend in a single repo.
**Read this whole file before every task.** These rules are mandatory. If a request conflicts with a rule,
stop and ask; never break a rule silently. If this file disagrees with the code, the code wins: say so and update this file.

---

## 1. Repository layout

```
Food-App/
├── mobile/            Flutter: CUSTOMER app        (package: foodapp_customer)  phone + OTP login
├── restaurant_app/    Flutter: RESTAURANT partner  (package: garuda_partner)    email + password
├── delivery_app/      Flutter: RIDER app "Garuda Pilot" (package: garuda_delivery) phone + OTP login
├── admin_app/         Flutter: ADMIN console (web-first)                         email + password
├── backend/           FastAPI modular monolith ("Garuda API"), Postgres (Supabase) + Redis + arq worker
├── docs/api-db/       API + DB contract: README.md (shared), 01_CUSTOMER … 04_ADMIN per-app screens
├── *_SCREEN_FLOW.md   Per-app screen flow specs (root)
├── RESTAURANT_APP_API_DB_FLOW.md
├── DATABASE_SCHEMA_UPDATED.sql   Reference copy of the schema (source of truth = backend/migrations/sql)
└── CLAUDE.md
```

**Sources of truth, in order:** the code, then `docs/api-db/README.md` (endpoint numbers #1–#52, envelope,
error codes), then `backend/migrations/sql/0001_baseline.sql` (tables, enums, triggers), then the `*_SCREEN_FLOW.md` files.

**Each app is independent.** Never import from one Flutter app into another (no `../../mobile/...`).
The four apps share an identical `core/` skeleton by copy, not by package. If you change a shared
`core/` file (e.g. `app_exception.dart`, `api_response.dart`, the network layer), apply the **same change
to all four apps** in the same task, or ask first. Never create a shared Dart package without approval.

---

## 2. Pre-flight checklist (BEFORE writing any code)

1. **Name the target folder and layer**, e.g. "This belongs in `delivery_app/lib/features/orders/presentation/providers/`".
2. **Open 1–2 sibling files of the same kind** in that folder and mirror their structure, naming, imports and comment style.
3. **Check dependencies** (`pubspec.yaml` / `backend/pyproject.toml`). Use what's there. **Never add a package without asking.**
4. **Search before creating.** Look for an existing widget, model, provider, endpoint or helper. No duplicates.
5. **Check the contract.** For any API work, find the endpoint in `docs/api-db/README.md` §2 (by number) and its
   tables in §5. Use the exact paths, field names and enum strings listed there.
6. **State the plan** in 2–5 lines: files to create/modify and why each is the right home. Then write code.

After coding, run the post-flight checklist (§10).

---

## 3. Current state (Nov 2026): read before touching data code

| Part | State |
|---|---|
| `backend/` | **Done:** auth (#1–8) + #77/#78 (`POST /auth/password/forgot/` + `/reset/`: partner/admin forgot password, 6-digit code by email via Resend (`RESEND_API_KEY`, `MAIL_FROM`; logged locally without a key), hashed in Redis, resets sign out every session; wired into the restaurant, rider and admin login screens) + #66 (`POST /auth/firebase/`, customer login via Firebase Phone Auth ID token exchange, `firebase-admin`; full replacement of #1/#2 for login — #1 is still used by Edit Profile's phone-change flow, #2 is unused by any app but left in place), addresses (#9–12), restaurants #31 (`GET /restaurants/mine/`) + #32 (`POST /restaurants/`) + #33 (`GET /restaurants/{id}/dashboard/`) + #34 (`PATCH /restaurants/{id}/status/`) + #72 (`PATCH /restaurants/{id}/location/`, the owner moves the address and map pin from Settings; `OwnerRestaurant` now carries `latitude`/`longitude`) + #35/#36 (`GET`/`PUT /restaurants/{id}/business-hours/`) + #53/#54 (`GET`/`POST /restaurants/{id}/documents/`, FSSAI/PAN/GSTIN files in the private Supabase `documents` bucket via `modules/restaurants/storage.py`) + #55–57 (`GET /restaurants/admin/{id}/documents/`, `POST .../{documentId}/approve/`, `/reject/`: the admin views and decides on those files; numbered on a separate branch, so these overlap the coupon numbers below) + admin approvals #45–47 (`GET /restaurants/admin/all/`, `POST /restaurants/{id}/approve/`, `/reject/`) + customer browse #13/#14 (`GET /restaurants/`, `/restaurants/categories/`) + favourites #17/#18 (`POST`/`DELETE /restaurants/{id}/favorite/`) + detail #15 (`GET /restaurants/{id}/`) + favourites list #16 (`GET /restaurants/favorites/`), menu #19 (`GET /menu/restaurants/{id}/menu/`) + #20 (`GET /menu/foods/{id}/reviews/`) + #21/#22 (`GET`/`POST /menu/restaurants/{id}/foods/`) + #23 (`PATCH .../foods/{foodId}/availability/`) + #126 (`PATCH .../foods/{foodId}/`, the owner edits name/price/type/description; Partner Menu has a pencil per dish, whole-rupee prices up to ₹9999, and the Type box follows the Veg / Non-Veg tab; the customer menu provider is autoDispose so each restaurant visit refetches #19) + #85 (`POST .../foods/{foodId}/image/`, the owner's dish photo) + admin menus #79–84 (`GET`/`POST /menu/admin/restaurants/{id}/foods/`, `PATCH`/`DELETE /menu/admin/foods/{id}/`, `POST .../foods/{id}/image/`, `POST /menu/admin/restaurants/{id}/categories/`; every write audited; photos in Supabase Storage's public `foods` bucket via `core/storage.upload_image`), admin users (#48–49), admin dashboard #44 (`GET /dashboard/stats/`), riders #37/#38 (`GET`/`POST /delivery/partners/me/`) + #58–60 (`GET`/`POST .../me/documents/`, `PUT .../me/bank-account/`: KYC files and payout account, required before #38) + #39 (`PATCH /delivery/partners/me/status/`) + #40/#41 (`GET /delivery/orders/available/`, `POST .../{id}/accept/`) + #42/#43 (`GET /delivery/orders/mine/`, `POST .../{id}/deliver/`) + #50/#51 (`GET /delivery/admin/partners/`, `POST .../{id}/verify/`) + #70 (`PUT /delivery/partners/me/location/`, the rider's live GPS point while out for delivery; upserts `delivery_partner_locations`, pushes `rider_location` on the order WebSocket) + #61 (`GET .../{id}/documents/`, the rider's KYC files and bank account), orders #24 (`POST /orders/`, server-priced, idempotent, optional `coupon_code`) + #25 (`GET /orders/`) + #26–28 (`GET /orders/{id}/`, `POST .../cancel/`, `POST .../review/`; every `Order` now carries the customer's `review` or `null`) + #29 (`GET /orders/restaurant-orders/`) + #30 (`PATCH /orders/{id}/status/`) + #52 (`GET /orders/admin/all/`) + #71 (`GET /orders/{id}/tracking/`, map pins for the order's customer or assigned rider) + #75/#76 (`GET`/`POST /orders/{id}/messages/`, customer ↔ rider chat in `order_messages`, migration 0006; open while a rider is assigned and the order isn't finished, read-only after), gigs P1–P4 (`GET /delivery/shifts/`, `/mine/`, `POST .../{id}/book/`, `/cancel/`) + admin gigs #73/#74 (`GET`/`POST /delivery/admin/shifts/`, admins open gig slots for riders to book), restaurant commission #63 (`PATCH /restaurants/{id}/commission/`) + #64 (`GET /restaurants/admin/top/`) + #86/#87 (`GET`/`PUT /restaurants/admin/{id}/categories/`: the admin picks which Home "What's on your mind?" categories a restaurant is under; the list is seeded by migration 0007; #14 returns all of them and #13 `?category=` also matches dish names via `CATEGORY_KEYWORDS`) + #88–92 (`/restaurants/admin/categories/` CRUD + `.../{id}/image/`: admins manage the Home tiles and upload their photos to the public `categories` bucket; all audited), coupons #53–57 (`GET /coupons/`, `POST /coupons/validate/`, `GET /coupons/admin/all/`, `POST /coupons/admin/`, `PATCH /coupons/admin/{id}/`), banners #58–62 (`GET /banners/`, `GET /banners/admin/all/`, `POST /banners/admin/`, `PATCH`/`DELETE /banners/admin/{id}/`) + #65 (`POST /banners/admin/image/`, multipart upload to Supabase Storage's public `banners` bucket via `SUPABASE_URL`/`SUPABASE_SERVICE_ROLE_KEY`, bucket auto-created on first use), payments #67–69 (`POST /payments/{order_id}/create/` + `/confirm/`, `POST /payments/webhook/`; Razorpay, async `httpx`, no SDK — see `docs/api-db/README.md` §2.9), WebSocket order channel, arq worker. `admin_dashboard_stats` now also returns all-time delivered revenue + commission, and #44 adds a `top_restaurants` leaderboard. #24 now accepts `payment_method: "online"` the same as `"cod"`; #29/#30 hide/block an unpaid online order from the restaurant until #67-69 mark it paid. Garuda Pilot (Dec 2026): #66 takes `role`/`gender` (riders by phone OTP), `users.gender` + relaxed credentials CHECK (migration 0008), #93 (`GET /delivery/partners/me/earnings/`), notifications #94–97 (`GET /notifications/`, `/unread-count/`, `POST /{id}/read/`, `/read-all/`) written by hooks on ready_for_pickup, delivered, rider verified and Pilot sign-up. Garuda Partner (Dec 2026): #66 also takes `role: restaurant_owner` (migration 0009 lets an owner exist without email/password; email owners keep #4/#77/#78), #98 (`GET /restaurants/{id}/earnings/?period=`, payout = delivered `subtotal` minus commission at the restaurant's current rate), owner notifications (order_received, order_cancelled, rider_picked_up, order_delivered, restaurant/document approved/rejected, welcome). Partner round 2 (Dec 2026, migration 0010): restaurant-owned coupons #99–101 (`GET`/`POST /restaurants/{id}/coupons/`, `PATCH .../coupons/{couponId}/`; `coupons.restaurant_id`, null = platform coupon; #53 `?restaurant_id=` adds that restaurant's offers, #54/#24 refuse a restaurant coupon at another restaurant), #102 (`GET /restaurants/{id}/analytics/?range=7d|30d|90d`, same formula as #98; 90d = 13 Monday-based weeks), #103/#104 (`GET`/`PUT /restaurants/{id}/bank-account/`, `restaurant_bank_accounts` with RLS, only the last 4 digits are returned), #105 (`GET /restaurants/{id}/payouts/`, per-order sales/commission/payout ledger, no payout system behind it), #106 (`PATCH /restaurants/{id}/delivery-radius/`, 1–30 km or null = no limit; #13 with `lat`/`lng` hides out-of-radius restaurants, #24 doesn't check it yet). 0010 reset the unused baseline default of 10 km to null on every row. Billing (Dec 2026, migration 0011, ported from a Django `billing.py`): `orders/billing.py` prices every order in integer paise: min order, packing (`restaurants.packing_charge`), flat food GST (5%), all-in distance slabs (`delivery_slabs`, fee incl. 18% GST; distance = straight line x 1.3; beyond the last slab or the restaurant's radius = can't order; address needs a map pin), restaurant coupon before GST vs Garuda coupon after, round to the rupee; payout = food − commission − 18% GST on commission; rider pay = base + per km after base distance. #107 (`POST /orders/quote/`), #24 freezes `bill`/`rates_used`/`restaurant_payout`/`commission_*`/`rider_pay` and takes `expected_payable` (409 `price_changed`), #108/#109 (`GET`/`PUT /billing/admin/settings/`, `billing_settings` + slabs, audited), #63 takes `packing_charge`. Old orders fall back to the old formulas. Wallets (Dec 2026, migration 0012, ported from the same project's `wallet.py`): append-only `wallet_entries` (#43 deliver posts restaurant earning, rider trip pay and, for COD, −cash collected; online unpaid can't be delivered), #41 refuses COD orders when the rider holds ≥ `rider_cash_limit` (409 `cash_limit`), weekly `payout_statements` (arq cron Monday 01:00 UTC + admin button; only when Garuda owes; marked paid with a UPI/bank reference, which posts a payout entry — no money moves automatically), #110–#120 (rider/restaurant wallets, statement detail, admin balances/entries/statements/generate/pay/CSV export, UPI IDs). Only orders delivered after 0012 are in wallets. Terms (Dec 2026, migration 0013): the three apps show their terms with an agreement card before the first OTP / Register, and #66 `terms_version` records the acceptance in append-only `terms_acceptances` (user, document, version, IP, time). Offers + banner links (Dec 2026, migration 0014): #121 (`GET /coupons/offers/`, every live coupon with its restaurant, for the customer Offers screen) and `banners.link_type`/`link_value` (restaurant / category / offers; checked on save; the admin picks it per banner). #122 (`GET /auth/addresses/geocode/`): Google Geocoding on the server (`GOOGLE_MAPS_API_KEY`, Redis-cached), because OpenStreetMap misses Karaikal villages; the customer app tries it first and falls back to Nominatim; GPS now waits up to 12 s for a fix within 30 m, refuses Android "Approximate" location and ignores last-known points older than 5 min. Push (Dec 2026, no migration): #123 (`POST /notifications/devices/`, the phone's FCM token into `user_device_tokens`); `notifications/push.py` sends every `notifications` row by FCM after commit (session `after_commit` hook) and customer order-status pushes from `orders.service.publish_status`; Android channels `garuda_alert` (eagle), `garuda_cancel`, `garuda_general`. Pickup handover (Dec 2026, migration 0015, Swiggy/Zomato style): #41 accept now only assigns the rider and sets a 4-digit `orders.pickup_code` (order stays `ready_for_pickup`); #124 (`POST /delivery/orders/{id}/arrived/`, `rider_arrived_at`, owner told "<name> has arrived") and #125 (`POST .../pickup/ {code}`, the code the Partner app shows → `out_for_delivery`; 5 wrong codes lock it 15 min). Pilot Order Details shows Arrived → code box; Partner shows the rider card with call + code. Geofence (Dec 2026, no migration): #124 Arrived and #43 Delivered now require `{latitude, longitude}` and refuse with 409 `too_far` beyond `RIDER_GEOFENCE_M` (default 200 m) of the restaurant / customer pin; the Pilot app sends a fresh fix (`DeviceLocationDataSource.currentFix`, mocked GPS refused). Old Pilot APKs can no longer mark arrived/delivered. Multi-order (Dec 2026, no migration): a Pilot may carry up to `RIDER_MAX_ORDERS` (default 2) orders, all from one restaurant and added before the first pickup (#40 lists only that restaurant then; #41 refuses others; #43 sets the rider back online only when nothing else is held; #70 moves every held order's map). `Order` carries `restaurant_address`/`restaurant_latitude`/`restaurant_longitude`. Pilot New Order Request: map with Pilot + restaurant pins and a dashed route, Deny, Estimated Earnings, Pickup/Drop km, Pick up block, numbered drops for 2 orders, swipe to accept; "Rider ID" now reads "Pilot ID". Default hours (Dec 2026, migration 0016): #32 saves 09:00–23:00 every day and 0016 backfills restaurants with no hours (they showed Closed to customers while the owner saw Active); the Partner Home pill reads "Outside hours" when switched on but outside business hours. Finished orders (Dec 2026, no migration): non-admins get `customer_phone`/`delivery_partner_phone` masked (`+91 ******4457`, rider gets null) and the three apps show "contact Garuda support" (support number is still the `# ponytail:` placeholder). Customer menu: floating cart bar above the phone's nav buttons, "View Cart" opens `/view-cart` on top of the menu. Order sounds: a poll in the first 20 s back on screen doesn't replay a sound the push already played (shared `order_sounds.dart`). Nearby dispatch (Dec 2026, migration 0017): #40 takes the Pilot's `lat`/`lng` (orders within `RIDER_JOB_RADIUS_KM` = 5, nearest first; alerts only to nearby Pilots); #70 is shared from accept; an arq job every minute releases a Pilot who accepted but didn't move `RIDER_MOVE_M` in `RIDER_IDLE_RELEASE_MIN` (10) min and isn't at the restaurant (`order_rider_releases`; `orders_rider_locked` now allows back-to-NULL before Arrived; `orders.rider_assigned_at`). #13 also caps at `CUSTOMER_EXPLORE_KM` = 20. Customer: restaurant detail is autoDispose and Home's list reloads on return after 2 min (stale Open/Closed); the menu cart bar opens the cart only from its button and hides while scrolling down. Pilot: Rate Card & Incentives + Offer Conditions screens and a Home Daily Minimum Guarantee card, display only (`earnings/data/incentive_rate_card.dart`, `# ponytail:`; no automatic incentive payouts). Rate card (Dec 2026, migration 0018): customer delivery slabs 0–2 km ₹20 … 10–12 km ₹100, 12–20 km ₹130 (beyond 20 km can't order); Pilot trip pay per slab (`delivery_slabs.rider_pay`, ₹22 … ₹78, ₹100 for 12–20 km; null = the old base + per-km formula); ₹5 platform fee and ₹10 small-order fee below ₹149 (both GST inside, `billing_settings.platform_fee`/`small_order_fee`/`small_order_below`, own bill lines, `orders.extra_fees` + new `orders_total_matches`), minimum order 0; all editable in admin Billing & Rates (#109, up to 20 slabs). Peak/rain pricing isn't built. Jan 2027 (migration 0019): Partner Business Hours are 4 meal slots (Breakfast/Lunch/Evening/Dinner, same every open day) + open weekdays (#128/#129, `business_hour_slots`; `business_hours` keeps the open days and the day's span; #36 deletes the slots), Additional Options: holidays and special timings (#130–#132, `restaurant_special_days`, a date replaces the usual hours), Temporary Closure and Busy Mode (#133, `restaurants.closed_until`/`busy_until`), all enforced by `restaurant_is_open_now`; Auto Close After Hours is just how open-now always works. Pilot Deny/timeout calls #127 (`order_rider_releases` reason `declined`; #40 and alerts skip that Pilot). The late-Pilot release now fires 10 min after accept whenever the Pilot hasn't arrived, moving or not. Pilot map/Order Details show only the current leg (restaurant before pickup, customer after); Navigate opens Google Maps straight to it. Customer menu: a dish tap opens a quick-view sheet (photo, details, ADD/stepper); dishes with sizes/add-ons still open the full page. Pilot Home follows the rate-card design (Online pill header, guarantee, today's earnings, incentive strip). **Partial:** `restaurants`, `menu`, `orders`, `riders` (other endpoints still TODO). **Stubs:** `reviews`. Each stub `router.py` lists its endpoints in a TODO comment. |
| `restaurant_app/` | **Dec 2026 Garuda Partner redesign:** login is phone + Firebase OTP via #66 (`role: restaurant_owner`; 404 = Register with name + gender) **or** email + password (#4, Forgot password #77/#78) on a Mobile/Email switch; tabs Home/Orders/Menu/Profile; new New Order Request sheet, Order Details, Order History filters, Earnings (#98), Notifications (#94–97), Settings, Documents (read-only #53). Round 2 (Dec 2026): cream "Restaurant Login" card on the chef artwork (Mobile/Email switch kept, "Login with Support" dials `AppConstants.supportPhone`), Home 2x3 quick actions, Offers + Create Offer (#99–101), Analytics (#102), Wallet & Payouts (earnings #98 + bank account #103/#104 + ledger #105; never says "balance"/"paid"), Support (WhatsApp/Call) + Help Center (static placeholder copy, `# ponytail:`), Settings: Business Hours, Delivery Radius (#106), Auto Accept Orders (on-device setting, only while the app is open; prep time falls back to 30 min because #31 doesn't return it). Home's top section is the chef hero artwork (`partner_home_hero.jpg`, `dashboard/.../widgets/home_hero.dart`): bell, restaurant photo menu (Restaurant details / Settings), Welcome Back + name + an Active/Offline pill that is the #34 open/close toggle (it replaced the old header and status card); below it Orders Today / Earnings Today / Rating cards (↑/↓ % = today vs yesterday from #102's 7-day buckets), the 2x3 actions, Recent Orders (newest 3 from #29) and the Grow Your Business banner (opens Offers). Bottom bar: maroon, five tabs Home/Analytics/Orders/Menu/Profile (Analytics is a shell tab now). Order Details shows the frozen payout breakdown; Wallet & Payouts now shows the real wallet balance (#111), weekly statements (#112) and an optional UPI ID (#119). iOS borrows the customer app's Firebase iOS registration. **Mock removed.** `core/mock/` deleted. Datasources call the API (see the HTTP client row); methods without an endpoint yet throw `ServerException('Not connected to the API yet.', code: 'not_implemented')`. Backups in `_backup_mock_api/*.dart.txt` (not compiled). Plan: `restaurant_app/API_DELETION_PLAN.md`. |
| `admin_app/` | **Mock removed.** `core/mock/` deleted; backups in `_backup_mock_api/*.dart.txt`. Every datasource is real: Auth, Dashboard (#44), Users, Restaurants (incl. commission #63/#64), Delivery partners (#50, #51), Orders (#52), Coupons (#55–57), Banners (#59–62, #65), Gigs (#73 list, #74 create), Home Categories (#88–92, A13: the customer "What's on your mind?" tiles and their photos) and Food Menus (#79–84: any restaurant's dishes, categories and dish photos; sidebar entry + a "Menu" button on each Restaurants row). The dashboard's hero revenue/commission cards and Top Performing Partners table (#64), the Restaurants screen's Commission % column/editor, and the Coupons and Banners screens (full CRUD, banner image upload via #65 or a pasted URL) are all built — see §5.2 and `docs/api-db/04_ADMIN_APP.md` A9/A10. Billing & Rates (#108/#109: min order, GST %, rider pay, cash limit, delivery slabs), packing charge in the commission dialog, an order detail dialog with the bill and settlement, and Payouts (#113–#118: wallet balances, cash deposits/adjustments, weekly statements, mark paid, CSV download). |
| `mobile/` | **Mock removed.** `core/mock/` and `test/mock_datasources_test.dart` deleted; backups in `_backup_mock_api/*.dart.txt`. Logged-out users land straight on Phone Entry (Dec 2026 artwork, no social login); the Welcome screen (`RoutePaths.welcome`) is no longer shown. Login is Firebase Phone Auth (`firebase_core`/`firebase_auth`, Dec 2026 full replacement): Phone Entry/OTP Verify call the Firebase SDK client-side, then exchange the ID token via #66; Edit Profile's phone-change flow still uses #1/`/auth/me/` (#8), unchanged. Addresses and restaurant browse, detail and favourites (#13–18), the menu with dish reviews (#19, #20), placing an order (#24), My Orders (#25), Order Detail with cancel and rating (#26–28), and the home carousel's `GET /banners/` (#58) are real; restaurant ratings and dish-review writing throw `not_implemented` until they exist. Checkout's coupons are real: the Apply coupon sheet lists platform + the cart restaurant's offers (#53 `?restaurant_id=`), validates via #54 (discount line display-only) and sends `coupon_code` with #24. Checkout's bill comes from #107 (debounced quote; GST line = food GST, delivery fee shown incl. GST) and #24 sends `expected_payable`; Order Detail shows the frozen `bill`. |
| `delivery_app/` | **Mock removed.** `core/mock/` and `test/mock_datasources_test.dart` deleted; backups in `_backup_mock_api/*.dart.txt`. Auth (#3, #4, #6, #7) and the rider profile (#37 read, #38 Setup, #39 online switch) the job board (#40 list, #41 accept) deliveries (#42 list, #43 deliver) and gigs (P1–P4) are real; nothing is `not_implemented` any more. | **Dec 2026 Garuda Pilot redesign:** renamed (display name only; bundle IDs unchanged), login is phone + Firebase OTP via #66 (`role: delivery_partner`; 404 `not_found` = no account → Register with name + gender); email login/forgot-password removed from the app (#3/#4/#77/#78 stay for restaurant/admin). New: Home dashboard, New Order Request, Order Details, Earnings (#93, rider pay = delivery fee; incentives/tips 0), Notifications (#94–97), Support, Settings, More. iOS borrows the customer app's Firebase iOS registration until a Pilot iOS app is registered (`firebase_options.dart`). Riders see `rider_pay` as "Trip pay"; Wallet (#110, statements #112, cash held vs limit, #41 `cash_limit` dialog) and an optional UPI ID (#120).
| HTTP client | **`restaurant_app` has it** (§5.4 layer in `core/network/`, `dio` ^5.11). `AuthRemoteDataSource.login` (#4), `.register` (#3) and `.logout` (#6), `RestaurantRemoteDataSource.getMyRestaurants` (#31), `.createRestaurant` (#32), `.updateStatus` (#34), `.updateLocation` (#72; map picker via `DeviceLocationDataSource` + `GeocodingRemoteDataSource`), `.getBusinessHours` (#35) and `.updateBusinessHours` (#36), `DashboardRemoteDataSource.getDashboard` (#33), `MenuRemoteDataSource.getFoods` (#21), `.createFood` (#22), `.setAvailability` (#23) and `.uploadImage` (#85, tap a dish thumbnail on R8), `OrderRemoteDataSource.getRestaurantOrders` (#29) and `.updateStatus` (#30) are real; its other methods are still `not_implemented` shells. **`admin_app` has it too** (same §5.4 files): `AuthRemoteDataSource.login` (#4), `.getCurrentUser` (#7) and `.logout` (#6), `AdminUsersRemoteDataSource.getUsers` (#48) and `.setActive` (#49), `RestaurantAdminRemoteDataSource.getRestaurants` (#45), `.approve` (#46), `.reject` (#47), `.setCommission` (#63) and `.getDocuments`, `.approveDocument`, `.rejectDocument` (#55–57), `DeliveryPartnerAdminRemoteDataSource.getPartners` (#50), `.getKyc` (#61) and `.setVerified` (#51), `DashboardRemoteDataSource.getStats` (#44, now including `revenue` and `top_restaurants` #64) and `AdminOrderRemoteDataSource.getOrders` (#52), `CouponAdminRemoteDataSource.getCoupons` (#55), `.create` (#56) and `.update` (#57), `BannerAdminRemoteDataSource.getBanners` (#59), `.create` (#60), `.update` (#61), `.delete` (#62) and `.uploadImage` (#65), `FoodMenuAdminRemoteDataSource` (#79–84) are real; none are `not_implemented` any more. **`mobile/` has it too** (same §5.4 files): `AuthRemoteDataSource.firebaseLogin` (#66), `.requestOtp` (#1, Edit Profile only), `.logout` (#6), `.getCurrentUser` (#7) and `.updateProfile` (#8) are real, alongside a separate `FirebasePhoneAuthDataSource` (`features/auth/data/datasources/`) wrapping the `firebase_auth` SDK's `verifyPhoneNumber`/`signInWithCredential` — not a Dio/`ApiEndpoints` call, since it talks to Firebase directly, not the Garuda API. `AddressRemoteDataSource` too (#9–12), and `RestaurantRemoteDataSource.getRestaurants` (#13), `.getCategories` (#14), `.getRestaurantDetail` (#15), `.getFavorites` (#16), `.setFavorite` (#17/#18), and `MenuRemoteDataSource.getRestaurantMenu` (#19), `.getFoodReviews` (#20), `BannerRemoteDataSource.getBanners` (#58), and `OrderRemoteDataSource` is fully real (#24–28, plus `.getTracking` #71 for Order Detail's live map and `.getChat`/`.sendMessage` #75/#76 for the rider chat, polled every 4 s); the rest are `not_implemented` shells. Local dev: #1's OTP is logged as `DEV OTP for <phone>: <code>` in the API terminal; needs Redis (OTP routes fail closed). #66 needs `FIREBASE_SERVICE_ACCOUNT_PATH`/`FIREBASE_PROJECT_ID` set (service account key from the Firebase console, never committed) or it 500s. **`delivery_app` has it too** (same §5.4 files): `AuthRemoteDataSource` is fully real (#3, #4, #6, #7) and `PartnerRemoteDataSource.getProfile` (#37), `.createProfile` (#38), `.getDocuments`/`.uploadDocument` (#58, #59), `.saveBankAccount` (#60), `.updateStatus` (#39), `DeliveryOrderRemoteDataSource` (#40–43, plus `.shareLocation` #70, `.getTracking` #71 and `.getChat`/`.sendMessage` #75/#76 for the customer chat; GPS via `DeviceLocationDataSource` wrapping `geolocator`) and `ShiftRemoteDataSource` (P1–P4) are fully real; no `not_implemented` shells remain. |

**Mock-removal rules**
- Do **not** add new mock data, new `MockDb` fields, or mock fallbacks. When an endpoint isn't built, the datasource
  throws the `not_implemented` `ServerException` (copy the restaurant_app pattern).
- When replacing mocks, **keep the datasource file path, class name and method signatures unchanged**, so repositories,
  providers and screens don't change. Only method bodies change.
- Before deleting mock files, back them up to `<app>/_backup_mock_api/` as `.dart.txt` (some are untracked in git) and ask.

---

## 4. Backend standards (`backend/`)

**Stack:** Python 3.13, FastAPI, SQLAlchemy 2 async + asyncpg, Pydantic v2 + pydantic-settings, Alembic, Redis,
arq (worker), argon2 + PyJWT. Package manager: **uv** (`uv.lock`). No `requirements.txt`.

### 4.1 Structure

```
backend/app/
├── main.py              create_app(): middleware, exception handlers, router registration, /health. Nothing else.
├── core/                shared plumbing ONLY
│   ├── config.py        Settings (env only), `settings` singleton
│   ├── database.py      engine, SessionLocal, Base, get_session, set_actor()
│   ├── deps.py          get_db, get_redis, get_current_user, require_role(): routers import deps from HERE
│   ├── exceptions.py    AppError hierarchy + handlers → error envelope
│   ├── responses.py     ok(), Page, page_params, page_meta
│   ├── security.py      argon2 passwords, OTP hashing, JWT access tokens, refresh token hashing
│   ├── rate_limit.py    hit(), limit_by_ip(), client_ip()
│   ├── redis.py         redis_client, get_redis
│   └── logging.py       JSON logs + request_id contextvar
├── middleware/          request_id.py, security_headers.py
├── modules/<area>/      one folder per domain area (see 4.2)
├── realtime/ws.py       /ws/orders/{id} + publish_order_event()
└── workers/             worker.py (WorkerSettings), tasks.py (arq jobs)
backend/migrations/      Alembic. versions/*.py + sql/*.sql
backend/tests/           pytest (conftest, unit + integration)
```

### 4.2 Module layout: follow `modules/auth/` exactly

```
modules/<area>/
├── router.py      HTTP only: parse input, Depends(auth/role/db), call service, return ok(Schema)
├── service.py     business rules, ownership checks, transactions, commit
├── repository.py  SQL/queries only (select/update helpers), no commit, no rules
├── schemas.py     Pydantic In/Out models (XxxIn, XxxOut, XxxPatch)
└── models.py      SQLAlchemy mappings of EXISTING tables (no create_all, create_type=False on enums)
```

| You are writing… | It goes in… |
|---|---|
| A new endpoint | `modules/<area>/router.py` (thin) |
| A business rule, ownership check, transaction | `modules/<area>/service.py` |
| A reusable query | `modules/<area>/repository.py` |
| Request/response shape | `modules/<area>/schemas.py` |
| Table mapping | `modules/<area>/models.py` |
| A cross-cutting helper (auth, errors, paging) | `core/` (ask first) |
| Background job / cron | `workers/tasks.py` + register in `workers/worker.py` |
| Live push to apps | `realtime/ws.py` → `publish_order_event()` |
| Table, column, index, trigger, enum value | a **new Alembic migration** (§4.5) |

Module areas map to the API doc: `auth` (2.1), `users` (addresses, 2.2), `restaurants` (2.3, 2.6, admin approvals + commission),
`menu` (2.4), `orders` (2.5), `riders` (2.7 delivery), `gigs` (rider shifts), `coupons` (2.10), `banners` (2.10),
`payments`, `reviews`, `notifications`, `admin` (2.8).
Note: `users/` and `admin/` currently query directly in `service.py`. New modules should use `repository.py` like `auth/`.

### 4.3 API rules

- **Prefix** `/api/v1` (from `settings.api_prefix`, added in `main.py`; never hard-code it in routers).
- **Paths match `docs/api-db/README.md` exactly, with a trailing slash**: `/auth/otp/request/`, `/orders/{id}/status/`.
- **Every response uses the envelope**: `return ok(data)` / `ok(list, page_meta(request, page, total))`.
  ```json
  { "success": true, "data": {...}, "meta": {"count": 42, "next": "...?page=2", "previous": null} }
  { "success": false, "error": { "code": "validation_error", "message": "...", "details": {"field": ["msg"]} } }
  ```
- **Errors**: raise `AppError` subclasses from `core/exceptions.py` (`ValidationFailed`, `NotAuthenticated`, `TokenExpired`,
  `PermissionDenied`, `NotFound`, `Conflict`, `Throttled`). Never raise `HTTPException` in services; never build error JSON by hand.
  Error codes are lowercase snake_case. `ValidationFailed(msg, {"field": ["..."]})` gives the apps field errors.
- **Pagination**: `page: Page = Depends(page_params)` (`page`, `page_size` ≤100) + `page_meta()`.
- **Auth**: `Depends(get_current_user)` or `Depends(require_role("customer"|"restaurant_owner"|"delivery_partner"|"admin"))`.
  Roles are exactly these four strings (`user_role` enum).
- **Ownership**: check in the service by filtering on the owner (`... WHERE user_id = :me`). If not owned, return **404**
  (never 403), so existence doesn't leak. See `users/service._owned()`.
- **Rate limits**: auth-like and money-costing routes add `dependencies=[Depends(limit_by_ip(name, n, window))]`;
  per-phone/email limits use `hit(...)` in the service. SMS/OTP uses `fail_open=False`.
- **Admin actions** must write an `AdminAuditLog` row (old/new values, `client_ip(request)`) in the same transaction.
- Customers and Garuda Pilots (riders) log in by **phone + OTP** (#66, Pilots send `role: "delivery_partner"`; migration 0008 lets a
  `delivery_partner` exist without email/password). Restaurant owners by **phone + OTP** (#66 `role: "restaurant_owner"`, migration 0009)
  or **email + password**; admins by **email + password**. Admins are never self-registered.

### 4.4 Orders, money, realtime (non-negotiable)

- **Prices and totals are computed on the server from DB rows.** Never trust amounts, totals or statuses sent by an app.
- **Order status** values: `placed → accepted → preparing → ready_for_pickup → out_for_delivery → delivered`, and
  `cancelled` from any non-final state. The DB trigger `orders_status_change` enforces the order of steps, stamps
  timestamps and writes `order_status_history`. **The API decides WHO may make each change.** Invalid transitions raise
  `P0001` → mapped to 409 `conflict` automatically.
- **Every write to `orders.status`**: call `await set_actor(session, user.id)` **in the same transaction**, commit,
  **then** `publish_order_event(order_id, {...})`. Never publish before commit.
- Claiming an order (rider accept) and anything touching payments: `SELECT … FOR UPDATE` (`with_for_update=True`).
- **Money is `numeric(10,2)` INR → `Decimal` in Python.** Never `float` for money in the backend.
- **Payments**: verify the gateway signature on the raw body **before** parsing; dedupe via `payment_webhook_events`;
  never mark paid from an app callback.
- `POST /orders/` should accept an idempotency key and return the existing order on retry (schema supports it).

### 4.5 Database & migrations

- Schema is owned by **`migrations/`**, never by SQLAlchemy. **Never call `create_all()`.** Models only map tables.
- New change: `uv run alembic revision -m "..."`, then write raw SQL in `upgrade()`. **Never edit an applied migration**
  (including `0001_baseline` and `sql/0001_baseline.sql`).
- Conventions (match the baseline): tables plural `snake_case`; UUID PK `gen_random_uuid()` (log/history tables use
  `Identity` bigints); `created_at timestamptz default now()`; mutable tables get `updated_at` + the `*_updated_at` trigger;
  statuses are Postgres ENUMs whose values are the exact strings the apps send; constraints (`CHECK`, `UNIQUE`, FKs) are the final guard.
- Keep Pydantic validation in sync with DB `CHECK`s (e.g. `Phone` regex = `users.phone_number` CHECK) so apps get field errors, not 400 "Invalid or duplicate value".
- Supabase: app uses the **pooler** URL (6543); migrations use the **direct** URL (5432) via `MIGRATION_DATABASE_URL`.
  Only the backend can read tables: Supabase's `anon`/`authenticated` roles have no table grants (checked Dec 2026).
  RLS (no policies) is enabled only on the document tables (0002/0004); the baseline never enabled it elsewhere — see §9.
  New tables: `ENABLE ROW LEVEL SECURITY` in their migration. Flutter apps **never** talk to Supabase directly.
- Never run migrations against production, drop tables, or delete data without explicit approval.

### 4.6 Code style

- Fully async: `AsyncSession`, `redis.asyncio`, no blocking I/O in request paths.
- Type hints everywhere; Python 3.13 syntax (`X | None`, `list[str]`). Ruff: line length 110, rules `E,F,I,B,UP,S`.
- Short comments explain **why** (see existing code). `# ponytail:` marks known shortcuts/TODOs to revisit; keep using it.
- `logging.getLogger(__name__)`, **never `print`**. Never log tokens, OTPs (except the local-only DEV OTP line), passwords or secrets.
- Config only via `core/config.py` (env vars). No secrets in code; `.env` is never committed. Add new settings to `.env.example`.
- Tests: `tests/`, pytest-asyncio (auto mode). Unit tests always run; integration tests skip without `TEST_DATABASE_URL`.
  Add tests for every service rule and every new endpoint's auth/ownership.

**Commands** (from `backend/`):
```bash
uv sync && cp .env.example .env
docker compose up -d postgres redis && uv run alembic upgrade head
uv run uvicorn app.main:app --reload            # API :8000, docs /docs (non-prod only)
uv run arq app.workers.worker.WorkerSettings     # worker
uv run pytest
uv run ruff check . && uv run ruff format --check .
```

---

## 5. Flutter standards (all four apps)

**Stack (identical in every app):** Dart SDK ^3.10.8, `flutter_riverpod` ^2.6 (Notifier/AsyncNotifier, **no codegen**),
`go_router` ^14, `flutter_secure_storage`, `equatable`, `intl`, `cached_network_image`, `shimmer`, `google_fonts`,
`flutter_lints` ^6. Extras: `mobile` has `uuid`, `flutter_map` + `latlong2` (C14 live map, OpenStreetMap tiles), `geolocator` (C13 Add Address "use my current location", foreground only); `delivery_app` has `firebase_core` + `firebase_auth` (Garuda Pilot phone OTP, #66), `url_launcher`, `file_picker` (Setup ID cards, from the photo gallery only) and `camera` (the live selfie, camera only), `flutter_map` + `latlong2` + `geolocator` (D10 delivery map, foreground location sharing); `restaurant_app` has `url_launcher` (Support / Login with Support), `firebase_core` + `firebase_auth` (Garuda Partner phone OTP, #66), `file_picker` (Setup documents, dish photos), `flutter_map` + `latlong2` + `geolocator` (restaurant location picker on Setup and Settings); `admin_app` has `url_launcher` (open and download documents) and `file_picker` (banner and dish image upload). `mobile`, `restaurant_app` and `delivery_app` also have `firebase_messaging` + `flutter_local_notifications` (Dec 2026, push: identical `core/push/push_notifications.dart`, per-app `core/push/push_routes.dart`, sounds in `android/app/src/main/res/raw/garuda_*.m4a`; compileSdk 37 + core library desugaring for the notifications plugin) and `audioplayers` (Dec 2026): the order accepted / cancelled sounds (`assets/sounds/order_*.m4a`, played by the identical `core/providers/order_sounds.dart`, once per order and status, only while the app is open).
All four apps also have `shared_preferences` (Dec 2026) for one thing only: `core/storage/api_cache.dart` (`ApiCache`, identical in every app), the last server reply for each screen's main read. Datasources save the raw envelope (`_cache.write(key, res.data)`, key = endpoint path + any query that changes the reply, page 1 only) and expose `cachedX()` parsed by the same code; providers show it first and swap in the fresh reply (`cachedThenFresh` in an `AsyncNotifier.build`, `cachedStream` in a `StreamProvider`, list `Notifier`s seed their state with `isLoading: true` so alerts/sounds wait for a real poll; `quietRefresh` for refresh without a spinner). `main.dart` opens it before `runApp`; `SecureStorageService.clear()` wipes it on logout/expiry. Never cache money calculations (quotes, coupons), live tracking/chat, signed document URLs or rider available jobs; admin (web = localStorage) persists only non-personal data (dashboard without owner phones, billing, categories, banners, coupons).
Riverpod is the only state management. **No Bloc, Provider, GetX, freezed, json_serializable, or build_runner** unless approved.

### 5.1 Folder structure (`lib/`): the real one; do not invent `app/` or `core/config/`

```
lib/
├── main.dart                  WidgetsFlutterBinding + runApp(ProviderScope(child: <App>())). Nothing else.
├── app.dart                   MaterialApp.router (theme, goRouterProvider)
├── core/
│   ├── constants/             app_constants.dart (AppConstants), storage_keys.dart
│   ├── error/                 app_exception.dart (data layer), failure.dart (UI layer)
│   ├── network/               api_response.dart (ApiMeta, PaginatedResult) + future HTTP layer (5.4)
│   ├── providers/             core_providers.dart (secureStorageServiceProvider)
│   ├── router/                app_router.dart (goRouterProvider), route_paths.dart (RoutePaths), main_shell.dart
│   ├── storage/               secure_storage_service.dart (tokens + cached user)
│   ├── theme/                 app_colors.dart, app_text_styles.dart, app_theme.dart
│   ├── utils/                 formatters.dart, validators.dart, debouncer.dart: pure functions only
│   ├── widgets/               AppButton, AppTextField, AppNetworkImage, ErrorView, EmptyView, LoadingIndicator, LogoBadge
│   └── mock/                  being removed (§3). Don't add to it.
└── features/<feature>/
    ├── data/
    │   ├── datasources/       <x>_remote_datasource.dart: the ONLY place that does I/O
    │   ├── models/            <x>_model.dart: fromJson / toJson, snake_case JSON keys
    │   └── repositories/      <x>_repository_impl.dart (where a domain contract exists)
    ├── domain/repositories/   abstract <X>Repository (where used)
    └── presentation/
        ├── providers/         <x>_provider.dart: Notifier/AsyncNotifier + state classes + DI providers
        ├── screens/           <x>_screen.dart: full pages
        └── widgets/           widgets used only by this feature
```

**Layering per app.** Match the feature you're in; don't add or remove layers on the side.
- `mobile/`: full clean layering for data features (datasource → repository impl ↔ domain repository → provider).
  Datasource/repository DI providers live in `presentation/providers/<x>_repository_provider.dart` or at the top of the feature's provider file.
- `restaurant_app/`, `delivery_app/`, `admin_app/`: only `auth` has domain/repository. Other features: **provider → datasource directly**.
  The datasource provider is declared at the top of the feature's provider file.

### 5.2 Feature map per app (put code in the existing feature)

| App | Features | Scope |
|---|---|---|
| `mobile/` | auth, splash, home, restaurants, menu, cart, checkout, orders, profile | Customer only: browse, favourites, cart (single-restaurant), checkout, addresses, orders, reviews, profile |
| `restaurant_app/` | auth, splash, dashboard, earnings, offers, analytics, wallet, support, notifications, settings, menu, orders, restaurant | Owner (Garuda Partner): phone-OTP or email login, register (name, gender), earnings (#98), notifications, settings, restaurant setup gate, order queue + status, menu + availability, open/close, business hours |
| `delivery_app/` | auth, splash, home, earnings, notifications, support, settings, gigs, orders, profile | Garuda Pilot (rider): phone-OTP login/register (name, gender), dashboard + new-order alerts, earnings (#93), notifications (#94–97), support, local settings; partner-profile gate, online/offline, available orders, accept, my deliveries, deliver, shifts |
| `admin_app/` | auth, splash, dashboard, restaurants, food_menus, home_categories, users, delivery_partners, orders, coupons, banners, gigs, billing, payouts | Admin: stats + revenue/commission + top partners, restaurant approvals + commission rate, restaurant menus (dishes, categories, photos), Home category tiles + photos, users, rider verification, all orders, coupons CRUD, banners CRUD, create rider gigs |

Never put customer logic in partner apps or vice versa. Admin-only calls go to admin endpoints only.

### 5.3 Where code goes

| You are writing… | It goes in… |
|---|---|
| A full page | `features/<f>/presentation/screens/<name>_screen.dart` |
| A widget used by one feature | `features/<f>/presentation/widgets/` |
| A widget used by 2+ features in the same app | `core/widgets/` (check the existing ones first) |
| UI state + actions | `features/<f>/presentation/providers/<name>_provider.dart` |
| JSON model | `features/<f>/data/models/<name>_model.dart` |
| Any network call | `features/<f>/data/datasources/<name>_remote_datasource.dart` |
| A route | path constant in `core/router/route_paths.dart` + `GoRoute` in `core/router/app_router.dart` |
| Colors / text styles / theme | `core/theme/` (`AppColors`, `AppTextStyles`, `AppTheme`) |
| Magic numbers (poll intervals, page size, currency) | `core/constants/app_constants.dart` |
| Formatting money/dates | `core/utils/formatters.dart` (`Formatters.currency`, `.dateTime`, `.relative`) |
| Form validation | `core/utils/validators.dart` |

### 5.4 Network layer (planned; build it this way when asked)

Agreed in `restaurant_app/API_DELETION_PLAN.md`. Same files in each app when its turn comes:

| File | Purpose |
|---|---|
| `core/network/api_endpoints.dart` | Every path in one place; base URL from `--dart-define=API_URL=...`; default is the live backend (`https://api.191.215.53.171.sslip.io/api/v1`), `--dart-define=USE_LOCAL=true` switches to local (emulator `http://10.0.2.2:8000/api/v1`, web `http://localhost:8000/api/v1`) |
| `core/network/dio_client.dart` | One shared `Dio` (timeouts: connect 15 s, send/receive 20 s; JSON) + its Riverpod provider |
| `core/network/auth_interceptor.dart` | Adds `Authorization: Bearer <access>`. On 401: **one** shared `POST /auth/token/refresh/` `{refresh}`, save the new tokens, retry once; if refresh fails, clear storage → logged out |
| `core/network/api_error.dart` | `DioException`/envelope error → existing `AppException` types (`ValidationException` with `details`, `UnauthorizedException`, `NetworkException`, `TimeoutAppException`, `ServerException(code:)`) |

- Adding `dio` to `pubspec.yaml` is pre-approved **only** as part of building this layer. Every other package needs approval.
- Datasources receive `Dio` via constructor from their provider; they unwrap `data`/`meta` and return models / `PaginatedResult<T>`.
- Datasources throw `AppException`s. Providers convert with `Failure.fromException(e)`. Widgets only see `Failure`.
- Refresh tokens rotate (each works once). Always persist **both** new tokens after a refresh.
- Live order updates: WebSocket `/api/v1/ws/orders/{id}`, first message `{"token": "<access>"}` within 5 s (never put the token in the URL).
  Polling (`AppConstants.*PollInterval`) is the current fallback; timers must be cancelled in `ref.onDispose`.

### 5.5 State & UI rules

- State classes: immutable, `extends Equatable`, `copyWith(...)` with a `clearFailure` flag, fields `isLoading`, `failure`, data.
  Copy the pattern from `order_list_provider.dart` / `address_provider.dart`.
- Use `Notifier`/`AsyncNotifier` + `NotifierProvider`/`AsyncNotifierProvider`; `FutureProvider` for simple read-only fetches.
  Initial load via `Future.microtask(load)` in `build()`. Use `ref.watch` in `build`, `ref.read` in methods.
- **No API calls, business logic or JSON parsing inside widgets.** Widgets watch providers and call notifier methods.
- Every async screen handles **loading** (`LoadingIndicator`), **error** (`ErrorView(failure:, onRetry:)` when no data,
  SnackBar when data is cached), **empty** (`EmptyView`), and **success**. Lists have pull-to-refresh and keep old data during refresh.
- `AppButton` shows a spinner and is disabled while its request runs.
- Navigation: GoRouter only. Use `RoutePaths` constants/helpers, never raw strings for new code. The auth redirect and
  setup gates (restaurant setup, rider profile) live in `app_router.dart`'s `redirect`.
- Styling: **no hard-coded `Color(0x…)`, font sizes or `TextStyle(...)` in features.** Use `AppColors`, `AppTextStyles`, theme.
  Brand: maroon `#800020` / gold `#D4AF37`, Poppins via google_fonts.
- Money: parse with the model's `_parseDecimal` (API may send strings), display with `Formatters.currency`. Never compute
  authoritative totals client-side; the cart subtotal is display-only.
- JSON: snake_case keys matching the API doc; enum values are the exact backend strings (`'cod'`, `'ready_for_pickup'`,
  `'restaurant_owner'`). Map them in the model, not in widgets.
- Tokens only via `SecureStorageService`. **No secrets, keys or base URLs hard-coded in Dart.**
- Naming: files `snake_case.dart`; classes `PascalCase`; providers `camelCaseProvider`; notifiers `XxxNotifier`; states `XxxState`;
  models `XxxModel`; private `_prefixed`. Prefer `const` constructors. Split widget files over ~300 lines into `widgets/`.
- Doc comments (`///`) explain **why**, as the existing code does.
- No `print` / `debugPrint` left in code.

**Commands** (inside each app folder): `flutter pub get`, `dart format .`, `flutter analyze` (zero new issues), `flutter test`.

---

## 6. Cross-app contract changes

When an endpoint's path, request or response changes:
1. Update `docs/api-db/README.md` (and the per-app doc) in the same task.
2. Update the backend schema **and** the model + datasource in **every app that calls it** (App column in the API doc).
3. List every touched file in the summary.

Enum strings are shared across DB ↔ backend ↔ all apps. Never rename one in only one place.

---

## 7. Security rules (all folders)

- Never commit `.env`, `.env.prod`, keystores, `google-services.json`/`GoogleService-Info.plist` with secrets, or certs.
- Server enforces role + ownership + approval/verification on every endpoint. Never rely on the app to hide a button.
- Customer phone numbers are visible only to the restaurant, the assigned rider and admins.
- Don't weaken existing protections (rate limits, refresh-token reuse detection, timing-safe login, security headers, CORS allowlist).

---

## 8. Git & scope

- Keep changes scoped to the task. No drive-by refactors, renames or reformatting of unrelated files.
- Don't delete files, drop tables or run destructive commands without explicit approval.
- Commit format: `type(scope): summary`. Types: `feat, fix, refactor, docs, test, chore`.
  Scopes: `mobile`, `restaurant`, `delivery`, `admin`, `backend`, `db`, `docs`.
  e.g. `feat(backend): add GET /restaurants/mine/ (#31)`, `fix(delivery): cancel poll timer on logout`.

---

## 9. Known gaps (don't "fix" silently; ask or note them)

- Polling timers don't stop after logout in three apps (API doc P2).
- Role check at login (P3): restaurant, admin and rider apps send `role` to #4, so the server refuses other roles with 403.
- Online payments (#67–69, Razorpay) are built backend-side and wired into `mobile/`'s Checkout and Order Detail, but cancelling a paid online order doesn't refund it yet — `payment_refunds` stays empty (no admin refund flow). SMS provider is not wired (`# ponytail:` in `sms.py`). FCM push works on Android only: iOS needs an APNs key uploaded to Firebase (and the Push Notifications capability in Xcode) before the apps' `core/push/` turns it on there. A push plays its sound once (Android can't loop it), so the ringtones are as long as the ring: Partner new order `garuda_order_ring` (the Garuda team's tone x3, 3 min) and Pilot new job `garuda_job_ring` (40 s); opening the app clears the tray, which stops it, and the app rings instead. In the app the Partner ring loops up to 3 min until the order stops being `placed` (accepted, rejected, cancelled); the Pilot's New Order Request counts down 40 s and then closes itself as a deny (the order stays open for other Pilots; no server-side expiry). Ring file and time per app: `AppConstants.newOrderSoundFile`/`newOrderRingFor`; channels: `push_routes.dart`'s `appPushChannels` (new sound = new channel id). The cancel sound still rings 30 s, in the app only.
- The delivery fee comes from the distance slabs (0011); distance is an estimate (straight line x 1.3), not road distance. The old `DELIVERY_FEE` setting in `core/config.py`/`.env.example` is unused. GST treatment (5% food, 18% on delivery and commission) should be confirmed with a CA before launch.
- Weekly payout statements run on the arq worker's Monday cron; if the worker isn't running, use the admin's "Create statements" button. Marking a statement paid only records a payment made outside the app.
- RLS is off on the 33 baseline/commerce tables (only the 3 document tables have it). Not an exposure today (the Supabase API roles have no grants on them), but a defence-in-depth gap: enabling it needs a new migration (`ALTER TABLE … ENABLE ROW LEVEL SECURITY` per table), approved before it runs on Supabase.
- Live tracking (#70/#71) uses OpenStreetMap's public tile server (`AppConstants.mapTileUrl`), which is fine for development but not for heavy production traffic: switch to a hosted tile provider (or self-hosted tiles) before launch. Rider location is shared only while the rider app is open (foreground), by design. The customer map polls #71 every 10 s and both chat screens poll #75 every 4 s; the WebSocket's `rider_location` and `chat_message` pushes aren't used by the apps (no `web_socket_channel`).
- Add Address (C13) pre-fills the form from the map pin via OpenStreetMap Nominatim's public reverse geocoder (`AppConstants.reverseGeocodeUrl`, called straight from `mobile/` and `restaurant_app/` (its restaurant location picker), each with its own `Dio` without the auth interceptor). Same caveat as the tiles: its policy is max 1 request/s, so switch to a hosted geocoder before launch.
- `mobile/ios/Runner/GoogleService-Info.plist` exists on disk (fetched via `firebase apps:sdkconfig`) but is **not added to the Xcode project** (`project.pbxproj` has no reference to it) — needs a macOS/Xcode step (drag into the Runner target, "Copy items if needed" + target membership) that can't be done from this repo's usual (Windows) dev environment. iOS Firebase Phone Auth won't fully work until that's done.
- Firebase Phone Auth (#66) works on Flutter web too (Dec 2026): `firebase_options.dart` has the web app's config, and `FirebasePhoneAuthDataSource` uses `signInWithPhoneNumber` (invisible reCAPTCHA) on web instead of `verifyPhoneNumber`. The page's origin must be in Firebase Authentication → Authorized domains (`localhost` is by default).

---

## 10. Post-flight checklist (verify before saying "done")

- [ ] Code is in the correct app, feature and layer per §4.2 / §5.3, and matches sibling files' patterns.
- [ ] No new package (except `dio` for the §5.4 layer). No new mock data.
- [ ] Backend: router thin, rules in service, SQL in repository, `ok()` envelope, `AppError`s, role + ownership checks, trailing-slash path from the API doc.
- [ ] Order status writes use `set_actor` in-transaction and publish after commit. Money is `Decimal`. No client-trusted totals.
- [ ] Schema change = new migration (never edited old ones). Pydantic rules match DB checks.
- [ ] Flutter: loading / error / empty / success handled; no logic or I/O in widgets; theme + constants used.
- [ ] Shared `core/` changes applied to all four apps (or explicitly scoped and stated).
- [ ] API change reflected in docs + every calling app.
- [ ] `ruff check` + `ruff format --check` + `pytest` / `flutter analyze` + `flutter test` pass, with tests added for new rules.
- [ ] No secrets, `print`s or debug leftovers.

**Final response format:** every file created/modified with its path, one line on why it lives there, which checks were
run, and any rule you couldn't follow (with the reason).
