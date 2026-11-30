# Restaurant Partner App — Screen Flow & Navigation Map

**App:** Garuda Partner (`restaurant_app/`, Dart package `garuda_partner`)
**Audience:** developers redesigning the backend and/or the frontend architecture.
**Method:** every statement below was verified by reading the source in `restaurant_app/lib/`. File references use `path:line`. Nothing here is inferred from screenshots or naming. Where behaviour depends on the current mock data layer (the app no longer talks to Django), that is called out explicitly.

---

## Contents

1. [Application overview](#1-application-overview)
2. [Screen inventory](#2-screen-inventory)
3. [Navigation architecture](#3-navigation-architecture)
4. [Complete screen redirection map](#4-complete-screen-redirection-map)
5. [User journey flows](#5-user-journey-flows)
6. [Button / action mapping](#6-button--action-mapping)
7. [Mermaid diagrams](#7-mermaid-diagrams)
8. [Navigation issues and recommendations](#8-navigation-issues-and-recommendations)
9. [Appendix: data each screen needs](#9-appendix-data-each-screen-needs)

---

## 1. Application overview

| Item | Value | Source |
|---|---|---|
| Purpose | Lets a restaurant owner sign up, register one restaurant, and run it: see today's stats, accept and progress incoming orders, manage the menu, set business hours, and pause ordering. | — |
| Entry point | `main()` → `ProviderScope` → `GarudaPartnerApp` | `lib/main.dart`, `lib/app.dart` |
| Router | **GoRouter** (`MaterialApp.router`), provided by Riverpod (`goRouterProvider`) | `lib/core/router/app_router.dart` |
| State management | **Riverpod** (`Notifier`, `AsyncNotifier`, `FamilyAsyncNotifier`) | `features/*/presentation/providers/` |
| Initial route | `/splash` | `app_router.dart:35` |
| Users | One role only: restaurant owner (`role: restaurant_owner`). The app never checks the role. | `features/auth/data/datasources/auth_remote_datasource.dart` |
| Restaurants per owner | One. The app uses the first restaurant returned. | `restaurant_provider.dart:12-17` |
| Data layer | In-memory mock (`lib/core/mock/mock_db.dart`). Datasources keep the old API method signatures. | `features/*/data/datasources/` |

### Feature modules

| Module | Screens | Providers |
|---|---|---|
| `splash` | SplashScreen | — |
| `auth` | LoginScreen, RegisterScreen | `authProvider` |
| `restaurant` | RestaurantSetupScreen, RestaurantSettingsScreen, BusinessHoursScreen | `myRestaurantProvider`, `businessHoursProvider(id)` |
| `dashboard` | DashboardScreen | `dashboardProvider` |
| `orders` | OrderListScreen (+ prep-time bottom sheet) | `orderListProvider` |
| `menu` | MenuListScreen, AddFoodScreen | `menuProvider(restaurantId)` |

---

## 2. Screen inventory

There are **10 screens** (9 full pages and 1 modal bottom sheet) plus **2 system pickers/dialogs**.

| # | Screen | Route | How it is shown | File | Purpose |
|---|---|---|---|---|---|
| S1 | SplashScreen | `/splash` | GoRoute (initial) | `features/splash/presentation/screens/splash_screen.dart` | Animated logo + spinner while auth and restaurant state load. **No navigation code of its own.** The router redirect moves the user on. |
| S2 | LoginScreen | `/login` | GoRoute | `features/auth/presentation/screens/login_screen.dart` | Email + password sign-in. Link to sign up. |
| S3 | RegisterScreen | `/register` | GoRoute, opened with `context.push` | `features/auth/presentation/screens/register_screen.dart` | Create an owner account (name, email, phone, password). |
| S4 | RestaurantSetupScreen | `/setup` | GoRoute (reached only by redirect) | `features/restaurant/presentation/screens/restaurant_setup_screen.dart` | Register the owner's restaurant: details, location, Indian compliance IDs (PAN, FSSAI, shop licence, optional GST). |
| S5 | MainShell | — (wraps `/dashboard`, `/orders`, `/menu`, `/settings`) | `StatefulShellRoute.indexedStack` | `core/router/main_shell.dart` | Bottom navigation bar with 4 tabs. Not a page itself. |
| S6 | DashboardScreen | `/dashboard` | Shell tab 0 "Home" | `features/dashboard/presentation/screens/dashboard_screen.dart` | Restaurant status card with accepting-orders switch; today's stats and performance. |
| S7 | OrderListScreen | `/orders` | Shell tab 1 "Orders" | `features/orders/presentation/screens/order_list_screen.dart` | Active / History tabs of order cards. Accept, reject and progress orders. Polls every 20 s. |
| S7a | Prep-time sheet | — | `showModalBottomSheet` | `features/orders/presentation/widgets/prep_time_picker.dart` | Choose preparation time before accepting an order. |
| S8 | MenuListScreen | `/menu` | Shell tab 2 "Menu" | `features/menu/presentation/screens/menu_list_screen.dart` | List of dishes with an availability switch. FAB to add a dish. |
| S9 | AddFoodScreen | — (no route) | `Navigator.of(context).push(MaterialPageRoute)` | `features/menu/presentation/screens/add_food_screen.dart` | Add a dish: name, price, type. |
| S10 | RestaurantSettingsScreen | `/settings` | Shell tab 3 "Settings" | `features/restaurant/presentation/screens/restaurant_settings_screen.dart` | Owner info, restaurant card with approval badge, accepting-orders switch, business-hours link, log out. |
| S11 | BusinessHoursScreen | `/business-hours` (needs `extra: restaurantId`) | GoRoute **outside** the shell, opened with `context.push` | `features/restaurant/presentation/screens/business_hours_screen.dart` | Per-weekday open/closed switch and opening/closing times. |
| D1 | Log-out confirmation | — | `showDialog<bool>` (`AlertDialog`) | `restaurant_settings_screen.dart:18-31` | "Log out?" with Cancel / Log out. |
| D2 | Time picker | — | `showTimePicker` | `business_hours_screen.dart:34-41` | Material time picker for opening/closing time. |

There are **no** drawers, named routes (`Navigator.pushNamed`), tab-level sub-routes, deep-link parameters, or `PopScope`/`WillPopScope` back-button handlers anywhere in the app.

---

## 3. Navigation architecture

### 3.1 Route table

Declared in `core/router/route_paths.dart` and `core/router/app_router.dart:66-84`.

| Path | Constant | Builder | Inside shell? | Arguments |
|---|---|---|---|---|
| `/splash` | `RoutePaths.splash` | `SplashScreen` | No | — |
| `/login` | `RoutePaths.login` | `LoginScreen` | No | — |
| `/register` | `RoutePaths.register` | `RegisterScreen` | No | — |
| `/setup` | `RoutePaths.setup` | `RestaurantSetupScreen` | No | — |
| `/business-hours` | `RoutePaths.businessHours` | `BusinessHoursScreen(restaurantId: state.extra as String)` | No | **`extra` (String) is required.** The cast fails without it. |
| `/dashboard` | `RoutePaths.dashboard` | `DashboardScreen` | Yes, branch 0 | — |
| `/orders` | `RoutePaths.orders` | `OrderListScreen` | Yes, branch 1 | — |
| `/menu` | `RoutePaths.menu` | `MenuListScreen` | Yes, branch 2 | — |
| `/settings` | `RoutePaths.settings` | `RestaurantSettingsScreen` | Yes, branch 3 | — |

`AddFoodScreen` has **no route**. It is pushed imperatively onto the Menu branch's own navigator.

### 3.2 Navigation methods in use

| Method | Where | Effect |
|---|---|---|
| GoRouter **global `redirect`** | `app_router.dart:37-65` | The only way the user moves between splash, login, setup and dashboard. Screens never call `go()` for these transitions. |
| `refreshListenable` (`GoRouterRefreshNotifier`) | `app_router.dart:19-28` | Re-runs `redirect` whenever `authProvider.status` changes, or `myRestaurantProvider` changes loading state or value. |
| `context.push('/register')` | `login_screen.dart:83` | Pushes Register on top of Login. Hard-coded string, not `RoutePaths.register`. |
| `context.push(RoutePaths.businessHours, extra: restaurant.id)` | `restaurant_settings_screen.dart:98` | Pushes Business Hours above the whole shell (no bottom bar). |
| `StatefulShellRoute.indexedStack` + `navigationShell.goBranch` | `app_router.dart:75-82`, `main_shell.dart:17` | Bottom-tab switching. Each tab keeps its state (IndexedStack). Tapping the **current** tab calls `goBranch(index, initialLocation: true)`, which resets that branch to its root path. |
| `Navigator.of(context).push(MaterialPageRoute(...))` | `menu_list_screen.dart:32` | Opens Add Dish on the Menu branch's navigator, so the bottom bar stays visible. |
| `Navigator.of(context).pop()` | `add_food_screen.dart:40` | Returns to Menu after a dish is saved. |
| `showModalBottomSheet<int>` | `prep_time_picker.dart:11-18` | Returns the chosen minutes, or `null` if dismissed. |
| `showDialog<bool>` | `restaurant_settings_screen.dart:18` | Returns `true` to log out. |
| `showTimePicker` | `business_hours_screen.dart:37` | Returns a `TimeOfDay`, or `null`. |
| `TabBar` / `TabBarView` (`DefaultTabController`) | `order_list_screen.dart:49-63` | In-page "Active" / "History" tabs. Not routes. |
| AppBar implicit back arrow | Register, Add Dish, Business Hours | Pops the pushed page. |

### 3.3 The redirect guard (the core of the app's flow)

`app_router.dart:37-65`, run on every navigation and on every `refreshListenable` notification:

| # | Condition | Result |
|---|---|---|
| 1 | `authState.status == unknown` (session still being restored) | Go to `/splash` (stay if already there). |
| 2 | `authState.status == unauthenticated` | Allow `/login` and `/register`; anything else goes to `/login`. |
| 3 | Authenticated and `myRestaurantProvider` **is loading** | Go to `/splash` (stay if already there). |
| 4 | Authenticated and the restaurant is `null`. **This includes when the restaurant fetch failed**, because `valueOrNull` is `null` on error. | Go to `/setup` (stay if already there). |
| 5 | Authenticated with a restaurant, currently on `/splash`, `/login`, `/register` or `/setup` | Go to `/dashboard`. |
| 6 | Otherwise | No redirect. |

Consequences, verified from the code:

- **Every authenticated route needs a restaurant.** The only exception is `/setup`, and the guard *forces* the user there if they have none.
- Approval status is **not** part of the guard. A restaurant with `approval_status: pending` gets the full shell. The only sign of approval in the UI is the badge on Settings.
- There is **no role check**. Any authenticated user who has a restaurant gets in.

### 3.4 How session state is decided at launch

- `AuthNotifier.build()` starts `_restoreSession()` and returns `unknown`. It reads the access token from `flutter_secure_storage`.
  - **No token:** state becomes `unauthenticated`.
  - **Token present:** `getCurrentUser()` runs. On success the state becomes `authenticated`. On failure storage is cleared and the state becomes `unauthenticated`.
- `MyRestaurantNotifier.build()` watches `authProvider`. It returns `null` while unauthenticated. Otherwise it fetches `getMyRestaurants()` and keeps the first one.
- **Tokens persist across launches** (secure storage), so a user who logged in once lands straight on the Dashboard on the next launch.

---

## 4. Complete screen redirection map

Every way to leave each screen. "Redirect" means the router guard moved the user, not code on the screen.

| From | Trigger | Condition | To | Mechanism |
|---|---|---|---|---|
| App launch | — | always | `/splash` | `initialLocation` |
| `/splash` | Session restore finishes, no token or invalid token | unauthenticated | `/login` | Redirect rule 2 |
| `/splash` | Session restore succeeds, restaurant still loading | authenticated + loading | stays on `/splash` | Redirect rule 3 |
| `/splash` | Restaurant fetched, none exists (or fetch failed) | authenticated + `null` | `/setup` | Redirect rule 4 |
| `/splash` | Restaurant fetched | authenticated + restaurant | `/dashboard` | Redirect rule 5 |
| `/login` | "Sign up" text button | always | `/register` (pushed) | `context.push('/register')` |
| `/login` | "Log in" button / Enter in password field | form valid + login succeeds | `/splash` → `/dashboard` or `/setup` | Auth becomes authenticated → redirect rules 3 to 5 |
| `/login` | "Log in" | form invalid | stays; inline field errors | `Form.validate()` |
| `/login` | "Log in" | login throws | stays; SnackBar with the error message | `try/catch` |
| `/register` | AppBar back arrow / system back | always | `/login` | Pop |
| `/register` | "Create account" / Enter in password field | form valid + register succeeds | `/splash` → `/setup` (new owner) or `/dashboard` | Auth becomes authenticated → redirect |
| `/register` | "Create account" | form invalid / register throws | stays; field errors or SnackBar | — |
| `/setup` | "Register restaurant" | form valid + create succeeds | `/dashboard` | `myRestaurantProvider` gets data → redirect rule 5 |
| `/setup` | "Register restaurant" | form invalid / create throws | stays; field errors or SnackBar | — |
| `/setup` | Back | — | **No exit.** No back arrow (it is a redirect target, not a push), and no log-out control. | — |
| Shell (any tab) | Bottom-nav tap on another tab | always | that tab, with its previous state kept | `goBranch(i)` |
| Shell (any tab) | Bottom-nav tap on the current tab | always | that tab's root path | `goBranch(i, initialLocation: true)` |
| `/dashboard` | Accepting-orders switch | — | stays (updates restaurant) | `setAcceptingOrders` |
| `/dashboard` | Pull to refresh / "Try again" | — | stays | `dashboardProvider.refresh()` |
| `/orders` | "Accept order" | status `placed` | Prep-time sheet (S7a) | `showPrepTimePicker` |
| S7a | "Accept order" (sheet button) | preset chosen, or custom value 1–180 | back to `/orders`; order becomes `accepted` | `Navigator.pop(minutes)` |
| S7a | "Accept order" | custom value invalid | stays; SnackBar "Enter minutes between 1 and 180" | — |
| S7a | "Accept order" | nothing selected | stays (button does nothing) | `_confirm` no-op |
| S7a | Swipe down / tap outside / back | — | back to `/orders`; **status unchanged** | sheet returns `null` |
| `/orders` | Start preparing / Mark ready / Reject | per status, see §6.6 | stays (card updates or moves to History) | `advanceStatus` |
| `/menu` | FAB "+" | restaurant loaded | Add Dish (S9) | `Navigator.push` |
| `/menu` | Availability switch | — | stays | `toggleAvailability` (optimistic) |
| S9 Add Dish | "Add dish" | form valid + create succeeds | back to `/menu` (new dish appended) | `Navigator.pop()` |
| S9 Add Dish | Back arrow | — | `/menu`, nothing saved | Pop |
| `/settings` | "Business hours" tile | restaurant loaded | `/business-hours` | `context.push(..., extra: id)` |
| `/settings` | "Log out" tile | — | Dialog D1 | `showDialog` |
| D1 | "Cancel" / tap outside | — | `/settings` | `pop(false)` / dismiss |
| D1 | "Log out" | — | `/login` | `authProvider.logout()` → unauthenticated → redirect rule 2 |
| `/business-hours` | Opening / closing time button | day is open | Time picker D2 → back with the time updated in the draft | `showTimePicker` |
| `/business-hours` | "Save hours" | — | **stays**; SnackBar "Business hours updated" or the error | `businessHoursProvider.save` |
| `/business-hours` | Back arrow | — | `/settings` (unsaved edits are discarded) | Pop |

---

## 5. User journey flows

### J1 — First launch, new owner: sign up → set up restaurant → dashboard

1. **Splash** (`/splash`). No token in storage, so auth becomes `unauthenticated` → redirect to **Login**.
2. **Login**: tap **Sign up** → **Register** is pushed.
3. **Register**: fill in full name, email, phone (hint `+919876543210`) and password (min 8 chars). Tap **Create account**.
   - Tokens are saved to secure storage. Auth becomes `authenticated`.
   - `myRestaurantProvider` re-runs (it watches auth) and enters *loading* → redirect to **Splash**.
   - Result is `null` (no restaurant) → redirect to **Setup**.
4. **Setup**: fill in name, optional description, address, city, latitude, longitude, PAN, FSSAI, shop licence and optional GST. Tap **Register restaurant**.
   - The restaurant is created with `approval_status: pending`. `myRestaurantProvider` gets the data → redirect to **Dashboard**.
   - The button deliberately stays in its loading state after success, to prevent a double submit (`restaurant_setup_screen.dart:98-103`).
5. **Dashboard** (shell tab 0). Settings shows the badge "Pending admin approval".

> **Mock-mode note:** the mock `getMyRestaurants()` always returns the seeded "Spice Garden", and mock `register()` reuses the seeded owner. In the current mock build, step 3 goes **straight to Dashboard** and the Setup screen cannot be reached.

### J2 — Returning owner, cold start

Splash → (token found → `getCurrentUser` succeeds → restaurant loading → Splash) → **Dashboard**. Login is skipped entirely.

### J3 — Owner logs in

Login → **Log in** → (Splash) → **Dashboard**, or **Setup** if the account has no restaurant.

### J4 — Handle a new order end to end

1. Bottom nav → **Orders** (`/orders`), **Active** tab.
   - The first visit creates `orderListProvider`, which starts a 20-second polling timer (`order_list_provider.dart:11,44`).
   - If a poll finds a new `placed` order that was not there on the previous poll, a system alert sound plays. The very first load is skipped.
2. A `placed` card shows an "Accept within mm:ss" countdown (turns red under 30 s, "Expiring…" at 0) and two buttons: **Reject** and **Accept order**.
3. **Accept order** → **Prep-time sheet** → pick 15/20/25/30/40/45 min, or Custom (1–180) → **Accept order** → status `accepted`, and the card shows "Preparation time: N min".
4. **Start preparing** → `preparing`. The Reject button disappears.
5. **Mark ready for pickup** → `ready_for_pickup`. No more buttons: pickup and delivery belong to the delivery-partner app.
6. When the delivery app sets `delivered` (or anyone sets `cancelled`), the order moves to the **History** tab on the next poll or pull-to-refresh.

Rejecting (available while `placed` or `accepted`) sets `cancelled` **immediately, with no confirmation** → the card moves to History.

### J5 — Pause / resume taking orders

- **Dashboard** status-card switch, **or** **Settings** → "Accepting orders" switch.
- Both call `myRestaurantProvider.setAcceptingOrders`. Both screens watch the same provider, so they stay in sync. The Dashboard also refetches its stats, because `dashboardProvider` watches `myRestaurantProvider`.

### J6 — Add a dish / toggle availability

- **Menu** → FAB **+** → **Add Dish** → name, price (must parse as a number), type (Vegetarian / Non-Vegetarian / Contains Egg / Vegan, default Vegetarian) → **Add dish** → pop back to Menu with the dish appended.
- **Menu** → per-dish **Switch** → availability changes immediately (optimistic) and is reverted with a SnackBar if the save fails.

### J7 — Edit business hours

**Settings** → **Business hours** → (pushed, no bottom bar) → per day: switch open/closed, tap the opening or closing time → time picker → **Save hours** → SnackBar, still on the same screen → back arrow → Settings.
Days missing from the server response are filled in as **Closed 09:00–22:00** (`business_hours_screen.dart:26-32`).

### J8 — Log out

**Settings** → **Log out** → dialog → **Log out** → tokens cleared, auth becomes `unauthenticated` → redirect to **Login**. The shell and its tab states are discarded.

---

## 6. Button / action mapping

Legend: **Nav** = navigates; **State** = changes data, stays on screen; **UI** = local UI only.

### 6.1 S1 SplashScreen — `splash_screen.dart`
No interactive elements. A 1.1 s logo fade/scale animation, the "PARTNER" label, and a spinner. Leaving the screen is driven entirely by the redirect (§3.3).

### 6.2 S2 LoginScreen — `login_screen.dart`

| Element | Type | Validation | Action | Result |
|---|---|---|---|---|
| Email | `TextFormField` | Required (non-blank) | — | — |
| Password | `TextFormField` (obscured) | Required | Enter → `_submit` | as Log in |
| **Log in** | `AppButton` (shows spinner while submitting) | Form must validate | `authProvider.login(email, password)` | **Nav** by redirect (§4); SnackBar on error |
| **Sign up** | `TextButton` | — | `context.push('/register')` | **Nav** → Register |

### 6.3 S3 RegisterScreen — `register_screen.dart`

| Element | Type | Validation | Action | Result |
|---|---|---|---|---|
| AppBar back | implicit | — | pop | **Nav** → Login |
| Your full name | `TextFormField` | Required | — | — |
| Email | `TextFormField` | Required, plus a server field error for `email` (if any) | — | — |
| Phone number | `TextFormField` (phone keyboard) | Required, plus a server field error for `phone_number` (if any) | — | — |
| Password | `TextFormField` (obscured) | Min 8 characters | Enter → `_submit` | as Create account |
| **Create account** | `AppButton` | Form must validate | `authProvider.register(...)` | **Nav** by redirect; on error stores field errors + SnackBar |
| Caption | Text | — | — | Says "add your restaurant details from **Settings**". The actual flow is the **Setup** screen (see §8 issue N7). |

### 6.4 S4 RestaurantSetupScreen — `restaurant_setup_screen.dart`

| Field | Validation |
|---|---|
| Restaurant name | Required |
| Description | Optional (3 lines) |
| Address | Required |
| City | Required |
| Latitude / Longitude | Required, must parse as `double` |
| PAN number | Required, `^[A-Z]{5}[0-9]{4}[A-Z]$` (upper-cased first) |
| FSSAI licence number | Required, exactly 14 digits |
| Shop / trade licence number | Required |
| GST number | Optional; if present `^\d{2}[A-Z]{5}\d{4}[A-Z]\d[Z][A-Z\d]$` |

| Element | Action | Result |
|---|---|---|
| **Register restaurant** | `myRestaurantProvider.createRestaurant(...)` | Success: **Nav** → Dashboard by redirect (button stays loading). Error: SnackBar, button re-enabled. |

There is no back arrow, no log-out control, and no "skip" (see §8 N3).

### 6.5 S5 MainShell — `main_shell.dart`

| Tab | Index | Icon | Label | Route |
|---|---|---|---|---|
| 1 | 0 | `dashboard` | Home | `/dashboard` |
| 2 | 1 | `receipt_long` | Orders | `/orders` |
| 3 | 2 | `restaurant_menu` | Menu | `/menu` |
| 4 | 3 | `settings` | Settings | `/settings` |

Tapping another tab switches with its state preserved. Tapping the current tab resets that branch to its root.

### 6.6 S6 DashboardScreen — `dashboard_screen.dart`

| Element | Type | Action | Result |
|---|---|---|---|
| Status card **Switch** | `Switch` | `setAcceptingOrders(value)` | **State**: label changes between "Accepting Orders" and "Restaurant is currently offline". No error handling (§8 N9). |
| Pull to refresh | `RefreshIndicator` | `dashboardProvider.refresh()` | **State** |
| **Try again** (error state) | `ErrorView` button | `dashboardProvider.refresh()` | **State** |
| Stat cards: Today's Orders, Today's Sales, Pending, Completed | display only | — | **Not tappable** |
| Performance rows: Orders, Average order value, Cancellation %, Rating | display only | — | Not tappable |

Sales and average order value show "—" when the backend sends `null`. Per the model docs, that is how the API hides financial figures from staff-role users.

### 6.7 S7 OrderListScreen + OrderCard — `order_list_screen.dart`, `widgets/order_card.dart`

| Element | Shown when | Action | Result |
|---|---|---|---|
| **Active** / **History** tabs | always | switch `TabBarView` | **UI**. Active = not delivered/cancelled; History = delivered or cancelled. |
| Pull to refresh | list has items | `orderListProvider.refresh()` | **State** |
| **Try again** | load failed and no cached orders | `refresh()` | **State** |
| Countdown chip | `status == placed` and `acceptDeadline != null` | display (1 s timer) | — |
| **Reject** (outlined, red) | status `placed` or `accepted` | `advanceStatus(id, cancelled)` | **State**, no confirmation |
| **Accept order** | status `placed` | opens the Prep-time sheet → `advanceStatus(id, accepted, prepTimeMinutes)` | **Nav** to the sheet, then **State** |
| **Start preparing** | status `accepted` | `advanceStatus(id, preparing)` | **State** |
| **Mark ready for pickup** | status `preparing` | `advanceStatus(id, readyForPickup)` | **State** |
| (no buttons) | `ready_for_pickup`, `out_for_delivery`, `delivered`, `cancelled` | — | — |
| Card body | always | — | **Not tappable**; there is no order-detail screen |

While one order is updating, both of its buttons are disabled (`isUpdating`). Errors show in a SnackBar.

Card content: `#orderNumber`, status chip, relative time, customer name · phone, address, item lines (`qty x name (variant)`), note, prep time, total, payment ("Cash on delivery" / "Paid online").

### 6.8 S7a Prep-time bottom sheet — `widgets/prep_time_picker.dart`

| Element | Action |
|---|---|
| Chips 15 / 20 / 25 / 30 / 40 / 45 min | Select a preset |
| **Custom** chip | Shows a "Minutes" field (autofocus) |
| **Accept order** | Custom: must be an integer 1–180, else SnackBar. Preset: pops with the minutes. Nothing selected: does nothing. |
| Dismiss (drag / outside / back) | Returns `null`, so the order is **not** accepted |

### 6.9 S8 MenuListScreen — `menu_list_screen.dart`

| Element | Action | Result |
|---|---|---|
| FAB **+** | `Navigator.push(AddFoodScreen(restaurantId))` | **Nav** → Add Dish |
| Availability **Switch** per dish | `toggleAvailability(foodId, value)`. Optimistic, reverts on error and shows a SnackBar. | **State** |
| Pull to refresh / **Try again** | `menuProvider.refresh()` | **State** |
| Dish row (image, name, price) | — | **Not tappable**; no edit, delete or detail |
| Empty state | "No dishes yet — Tap + to add your first menu item." | — |
| No-restaurant fallback | "Set up your restaurant first." (no FAB) | Not normally reachable; the guard prevents it |

### 6.10 S9 AddFoodScreen — `add_food_screen.dart`

| Element | Validation | Action |
|---|---|---|
| Dish name | Required | — |
| Price (₹) | Required, must parse as a number (0 and negatives are accepted) | — |
| Type dropdown | Default `veg`; options `veg` / `non_veg` / `egg` / `vegan` | — |
| **Add dish** | Form must validate | `menuProvider.addFood(...)` → `Navigator.pop()`; SnackBar on error |
| Back arrow | — | Pop without saving |

### 6.11 S10 RestaurantSettingsScreen — `restaurant_settings_screen.dart`

| Element | Action | Result |
|---|---|---|
| Owner name + email | display | — |
| Restaurant card: name, "address, city", badge **Approved** / **Pending admin approval** | display | — |
| **Accepting orders** `SwitchListTile` | `setAcceptingOrders(value)` | **State** (same provider as the Dashboard switch) |
| **Business hours** `ListTile` | `context.push('/business-hours', extra: restaurant.id)` | **Nav** → Business Hours |
| **Try again** (restaurant load failed) | `myRestaurantProvider.refresh()` | **State** |
| **Log out** `ListTile` (red) | Dialog D1 | see below |
| D1 **Cancel** | `pop(false)` | Stays |
| D1 **Log out** | `authProvider.logout()` | **Nav** → Login (redirect) |

### 6.12 S11 BusinessHoursScreen — `business_hours_screen.dart`

| Element | Action | Result |
|---|---|---|
| Per-day **Switch** (on = open) | Toggle `isClosed` in the local draft | **UI** (not saved yet) |
| Opening time / closing time `TextButton` (only when the day is open) | `showTimePicker` → update the draft | **UI** |
| **Save hours** | `businessHoursProvider(id).save(draft)` | **State**; SnackBar "Business hours updated" or the error; **stays on screen** |
| **Try again** (load failed) | `ref.invalidate(businessHoursProvider(id))` | **State** |
| Back arrow | Pop | **Nav** → Settings; unsaved draft is lost silently |

There is no check that the closing time is after the opening time.

---

## 7. Mermaid diagrams

### 7.1 Overall screen navigation

```mermaid
flowchart TD
    Launch([App launch]) --> Splash["/splash<br/>SplashScreen"]

    Splash -->|unauthenticated| Login["/login<br/>LoginScreen"]
    Splash -->|authenticated, no restaurant| Setup["/setup<br/>RestaurantSetupScreen"]
    Splash -->|authenticated + restaurant| Dash

    Login -->|"Sign up (push)"| Register["/register<br/>RegisterScreen"]
    Register -->|back| Login
    Login -->|"Log in ✓ → redirect"| Splash
    Register -->|"Create account ✓ → redirect"| Splash

    Setup -->|"Register restaurant ✓ → redirect"| Dash

    subgraph Shell["MainShell — bottom navigation (StatefulShellRoute.indexedStack)"]
        Dash["/dashboard<br/>DashboardScreen"]
        Orders["/orders<br/>OrderListScreen"]
        Menu["/menu<br/>MenuListScreen"]
        Settings["/settings<br/>RestaurantSettingsScreen"]
        AddFood["AddFoodScreen<br/>(Navigator.push, no route)"]
        Dash <-->|tab| Orders
        Orders <-->|tab| Menu
        Menu <-->|tab| Settings
        Menu -->|"FAB +"| AddFood
        AddFood -->|"Add dish ✓ / back (pop)"| Menu
    end

    Orders -->|"Accept order"| Prep{{"Prep-time<br/>bottom sheet"}}
    Prep -->|"minutes / dismissed"| Orders

    Settings -->|"Business hours (push, extra=id)"| Hours["/business-hours<br/>BusinessHoursScreen<br/>(outside shell)"]
    Hours -->|back| Settings
    Hours -->|time button| TP{{showTimePicker}}
    TP --> Hours

    Settings -->|"Log out"| Dlg{{"Log out? dialog"}}
    Dlg -->|Cancel| Settings
    Dlg -->|"Log out → redirect"| Login
```

### 7.2 Router redirect decision (`app_router.dart:37-65`)

```mermaid
flowchart TD
    Start([Any navigation or<br/>auth / restaurant change]) --> A{auth status?}
    A -->|unknown| S1["→ /splash"]
    A -->|unauthenticated| B{"on /login or /register?"}
    B -->|yes| Stay1[stay]
    B -->|no| L["→ /login"]
    A -->|authenticated| C{myRestaurant loading?}
    C -->|yes| S2["→ /splash"]
    C -->|no| D{"restaurant != null?<br/>(error counts as null)"}
    D -->|no| SU["→ /setup"]
    D -->|yes| E{"on /splash, /login,<br/>/register or /setup?"}
    E -->|yes| DB["→ /dashboard"]
    E -->|no| Stay2[stay]
```

### 7.3 Order status lifecycle as seen by this app

```mermaid
stateDiagram-v2
    [*] --> placed : customer places order
    placed --> accepted : Accept order + prep time
    placed --> cancelled : Reject
    accepted --> preparing : Start preparing
    accepted --> cancelled : Reject
    preparing --> ready_for_pickup : Mark ready for pickup
    ready_for_pickup --> out_for_delivery : (delivery app)
    out_for_delivery --> delivered : (delivery app)
    delivered --> [*]
    cancelled --> [*]

    note right of ready_for_pickup
        No further actions in the partner app.
        Order stays in the Active tab until
        delivered or cancelled.
    end note
```

### 7.4 Journey J1 (new owner) as a sequence

```mermaid
sequenceDiagram
    actor Owner
    participant Router as GoRouter redirect
    participant Auth as authProvider
    participant Rest as myRestaurantProvider

    Owner->>Router: launch
    Router-->>Owner: /splash
    Auth-->>Router: unauthenticated (no token)
    Router-->>Owner: /login
    Owner->>Owner: tap "Sign up" (push /register)
    Owner->>Auth: Create account
    Auth-->>Router: authenticated
    Rest-->>Router: loading
    Router-->>Owner: /splash
    Rest-->>Router: null (no restaurant)
    Router-->>Owner: /setup
    Owner->>Rest: Register restaurant
    Rest-->>Router: data(restaurant, pending)
    Router-->>Owner: /dashboard
```

### 7.5 Back-navigation map

```mermaid
flowchart LR
    Register -->|pop| Login
    AddFood -->|pop| Menu
    BusinessHours -->|pop| Settings
    Prep[Prep-time sheet] -->|dismiss| Orders
    Dialog[Log-out dialog] -->|dismiss| Settings
    ShellTabs["Shell tab roots<br/>(Dashboard/Orders/Menu/Settings)"] -->|system back| Exit([OS default — exits app])
    Login -->|system back| Exit
    Setup -->|system back| Exit
```

---

## 8. Navigation issues and recommendations

Every issue was verified in the current code. **Severity:** 🔴 can break a flow or lose data · 🟠 confusing or inconsistent · 🟡 polish.

### 8.1 Dead ends and screens with no destination

| # | Sev | Issue | Evidence | Recommendation |
|---|---|---|---|---|
| N1 | 🟠 | **Orders have no detail screen.** Cards are not tappable, so a full itemisation, customer contact actions or a status timeline cannot be shown. | `order_card.dart` (no `onTap`) | Add `/orders/:id` as a child route of the Orders branch. |
| N2 | 🟠 | **Dishes cannot be edited or deleted.** Menu rows are not tappable. Add Dish only captures name, price and type: no description, image, category, variants or add-ons (the customer app displays all of these). | `menu_list_screen.dart:56-89`, `add_food_screen.dart` | Add `/menu/:foodId/edit` and extend the form. |
| N3 | 🔴 | **The Setup screen is a trap.** It is a redirect target, so there is no back arrow, and there is no log-out control. A user who signed in with the wrong account cannot leave without registering a restaurant. | `restaurant_setup_screen.dart:108` (AppBar without actions) | Add a log-out action to the Setup AppBar. |
| N4 | 🟡 | Dashboard stat cards (Pending, Completed, …) look like shortcuts but do nothing. | `dashboard_screen.dart:58-83` | Make them navigate to `/orders` (optionally with a pre-selected tab). |
| N5 | 🟡 | Saving business hours keeps the user on the screen, and the back arrow silently discards unsaved edits. | `business_hours_screen.dart:43-56` | Pop after a successful save, or warn about unsaved changes with `PopScope`. |

### 8.2 Redirect and routing correctness

| # | Sev | Issue | Evidence | Recommendation |
|---|---|---|---|---|
| N6 | 🔴 | **A failed restaurant fetch sends the owner to Setup.** The guard treats `AsyncError` as "no restaurant" (`valueOrNull == null`), so a transient network error shows the "register a restaurant" form to an owner who already has one, inviting a duplicate. | `app_router.dart:53-60` | Handle `hasError` separately (an error screen with retry). Only route to `/setup` on a successful empty result. |
| N7 | 🟠 | Register's caption says restaurant details are added "from Settings", but the app actually forces the Setup screen. | `register_screen.dart:114-115` | Change the copy to describe the Setup step. |
| N8 | 🔴 | **`/business-hours` crashes without `extra`.** `state.extra as String` throws on deep links, a web page refresh, or browser back/forward, because `extra` is not kept in the URL. | `app_router.dart:73` | Use a path parameter (`/settings/business-hours` reading the id from `myRestaurantProvider`, or `/restaurants/:id/hours`). |
| N9 | 🟠 | The accepting-orders switches (Dashboard and Settings) have no error handling. A failed update is an unhandled async error, with no SnackBar and no revert. | `dashboard_screen.dart:168`, `restaurant_settings_screen.dart:89`, `restaurant_provider.dart:67-74` | Wrap the call in `try/catch` and show a SnackBar, as the menu switch does. |
| N10 | 🟠 | `MenuListScreen` reads `myRestaurantProvider.value`, which **rethrows** when the provider is in an error state. The router comment explicitly warns against this pattern. | `menu_list_screen.dart:21` vs `app_router.dart:50-52` | Use `valueOrNull`. |
| N11 | 🟡 | Login uses the literal `'/register'` instead of `RoutePaths.register`. | `login_screen.dart:83` | Use the constant. |
| N12 | 🟡 | Add Dish is pushed imperatively with no route: it is not URL-addressable, and the bottom bar stays visible over a form. | `menu_list_screen.dart:32` | Declare it as a child GoRoute (`/menu/add`). |
| N13 | 🟡 | No role check: any authenticated user (customer, rider) who owns a restaurant record gets the shell. Approval status does not gate anything either; a pending restaurant can toggle "Accepting orders". | `app_router.dart:37-65` | Decide on the policy in the redesign. Gate on `role == restaurant_owner`, and decide what a pending restaurant may do. |

### 8.3 Form and state bugs found while tracing

| # | Sev | Issue | Evidence | Recommendation |
|---|---|---|---|---|
| N14 | 🔴 | **Register gets stuck after a server field error.** The validators return the stored server error *regardless of new input*, and `_fieldErrors` is only cleared *after* `validate()` passes. Once the backend rejects an email or phone, every later submit fails client validation. | `register_screen.dart:35-47,93,100` | Clear the relevant server error in `onChanged`, or clear `_fieldErrors` before validating. |
| N15 | 🟠 | Reject has no confirmation, and cancelling a customer's order is irreversible. | `order_list_screen.dart:88` | Add a confirm dialog, ideally with a reason. |
| N16 | 🟠 | Order polling (20 s) and the new-order sound start only after the Orders tab is opened once. They keep running for the app's lifetime, including after logout, because the provider is not `autoDispose`. An owner who stays on the Dashboard never hears new orders. | `order_list_provider.dart:41-47,82` | Start polling when the shell mounts. Stop it on logout (watch `authProvider`, or use `autoDispose` + `keepAlive` scoped to the shell). Long term, use push or WebSocket. |
| N17 | 🟡 | The countdown reaches "Expiring…" but the Accept and Reject buttons stay enabled. Expiry is left to the backend. | `accept_countdown.dart`, `order_card.dart:126-141` | Disable Accept after the deadline, or refresh the order. |
| N18 | 🟡 | Business hours: no check that closing time is after opening time. Add Dish accepts a price of 0 or negative. | `business_hours_screen.dart`, `add_food_screen.dart:71-74` | Add validators. |
| N19 | 🟡 | The Dashboard does not refresh when order statuses change on the Orders tab, so counts go stale until pull-to-refresh. | `dashboard_provider.dart` (depends only on `myRestaurantProvider`) | Invalidate `dashboardProvider` after `advanceStatus`. |

### 8.4 Back-navigation behaviour (as built)

- No screen intercepts the system back button (no `PopScope`/`WillPopScope` in the codebase).
- **Pushed pages** (Register, Add Dish, Business Hours) pop to their opener.
- **Shell tab roots, Login and Setup** are the only page on their stack, so system back falls through to the OS default and exits the app on Android.
- Switching tabs does not add history entries; back from a tab root does not return to the previously selected tab.

### 8.5 Mock-mode caveats (current build only)

- Sign in accepts **any** email and password. Register overwrites the seeded owner's name, email and phone.
- Because mock `getMyRestaurants()` always returns "Spice Garden", **J1 skips Setup**; `/setup` is unreachable without code changes. Restaurants created on Setup are stored but ignored (the first one is always used).
- Tokens are still written to secure storage, so after the first login the app restores the session on every launch.
- Mock data resets on app restart. Seed orders cover every status, including a `placed` order with a ~4-minute accept deadline.

---

## 9. Appendix: data each screen needs

The contracts a redesigned backend must satisfy so that every existing screen keeps working. These are the datasource methods, now mocked, with their former REST paths.

| Screen | Datasource call | Former endpoint | Key response fields used by the UI |
|---|---|---|---|
| Splash / guard | `AuthRemoteDataSource.getCurrentUser()` | `GET /auth/me/` | `id, email, phone_number, full_name, role` |
| Splash / guard | `RestaurantRemoteDataSource.getMyRestaurants()` | `GET /restaurants/mine/` | first item: `id, name, cover_image_url, address_line, city, average_rating, total_reviews, is_active, is_accepting_orders, approval_status, display_status` |
| Login | `login(email, password)` | `POST /auth/login/` | `{user, access, refresh}` |
| Register | `register(email, phone, fullName, password)` (role `restaurant_owner`) | `POST /auth/register/` | `{user, access, refresh}`; on 400, `details.{email,phone_number}` field errors |
| Settings → Log out | `logout(refresh)` | `POST /auth/logout/` | — |
| Setup | `createRestaurant(name, description, address_line, city, latitude, longitude, pan_number, fssai_number, shop_license_number, gst_number?)` | `POST /restaurants/` | restaurant object (`approval_status: pending`) |
| Dashboard | `getDashboard(restaurantId)` | `GET /restaurants/{id}/dashboard/` | `restaurant_name, display_status, today_orders_count, pending_orders_count, completed_orders_count, cancellation_rate_percent, rating, today_sales?, average_order_value?` |
| Dashboard / Settings switch | `updateStatus(restaurantId, isAcceptingOrders)` | `PATCH /restaurants/{id}/status/` | restaurant object |
| Orders | `getRestaurantOrders()` | `GET /orders/restaurant-orders/` | `id, order_number, items[{food_name, variant_name, addon_names, quantity, line_total, notes}], customer_name, customer_phone, delivery_address_text, status, payment_status, payment_method, total_amount, notes, created_at, estimated_prep_minutes, accept_deadline` |
| Orders actions | `updateStatus(orderId, status, prepTimeMinutes?)` | `PATCH /orders/{id}/status/` | order object |
| Menu | `getFoods(restaurantId)` | `GET /menu/restaurants/{id}/foods/` | `id, name, primary_image_url / image_url, base_price, food_type, is_available, is_bestseller, average_rating, total_reviews` |
| Add Dish | `createFood(restaurantId, name, basePrice, foodType)` | `POST /menu/restaurants/{id}/foods/` | food object |
| Menu switch | `setAvailability(restaurantId, foodId, isAvailable)` | `PATCH /menu/restaurants/{id}/foods/{foodId}/availability/` | food object |
| Business Hours | `getBusinessHours(restaurantId)` / `updateBusinessHours(restaurantId, entries)` | `GET` / `PUT /restaurants/{id}/business-hours/` | `[{day_of_week (0=Mon), opening_time "HH:MM:SS", closing_time, is_closed}]`; PUT body `{entries:[...]}` |

The former API constants also listed staff, pause and resume endpoints (`/restaurants/{id}/staff/`, `/pause/`, `/resume/`). **No screen used them**, so there is no UI for staff management or timed pauses.
