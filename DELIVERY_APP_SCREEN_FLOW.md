# Garuda Rider App (`delivery_app/`) — Screen Flow & Navigation Map

> **Scope:** the Flutter delivery-partner app in `delivery_app/` (`AppConstants.appName = 'Garuda Rider'`, tagline *"Deliver orders on Garuda."*). Riders sign up, register their vehicle, go online, accept ready orders, mark them delivered, and book gig shifts.
> The customer (`mobile/`), restaurant partner (`restaurant_app/`) and admin (`admin_app/`) apps are separate and have their own documents.
>
> **Method:** every statement was traced from source on branch `siva_newbackend1`. File references are `path:line`, relative to `delivery_app/lib/`. Where something is *absent* (no route, no handler, no check), the document says so explicitly. Nothing was run.

---

## Table of contents

1. [Application overview](#1-application-overview)
2. [Screen inventory](#2-screen-inventory)
3. [Navigation architecture](#3-navigation-architecture)
4. [Complete screen redirection map](#4-complete-screen-redirection-map)
5. [User journey flows](#5-user-journey-flows)
6. [Button / action mapping](#6-button--action-mapping)
7. [Mermaid diagrams](#7-mermaid-diagrams)
8. [Navigation issues and recommendations](#8-navigation-issues-and-recommendations)
9. [Appendix A — Data dependencies per screen (backend contract)](#appendix-a--data-dependencies-per-screen-backend-contract)
10. [Appendix B — Shared state that crosses screens](#appendix-b--shared-state-that-crosses-screens)

---

## 1. Application overview

| Item | Value | Source |
|---|---|---|
| Entry point | `main()` → `ProviderScope(GarudaRiderApp)` | `main.dart` |
| Root widget | `MaterialApp.router(routerConfig: goRouterProvider)` | `app.dart` |
| State management | Riverpod (`Notifier`, `AsyncNotifier`) | `features/*/presentation/providers/` |
| Router | `go_router ^14.6.2`: one global `redirect` (auth **and** rider-profile gate) plus `StatefulShellRoute.indexedStack` | `core/router/app_router.dart` |
| Primary navigation | Bottom `NavigationBar`, 4 tabs: **Available**, **Gigs**, **Deliveries**, **Profile** | `core/router/main_shell.dart` |
| In-screen navigation | `TabBar` on Gigs (Available / My Gigs) and Deliveries (Active / History) | `gigs_screen.dart`, `my_deliveries_screen.dart` |
| Auth model | Email + password login; registration with name, email, phone, password | `features/auth/` |
| Onboarding gate | After login, a rider with no partner profile is held on **Rider Setup** (vehicle type, vehicle number, licence number) | `app_router.dart:52-59` |
| External actions | `url_launcher` `tel:` to call a customer (the only external launch) | `features/orders/presentation/widgets/delivery_order_card.dart:9-12` |
| Live updates | Available orders polled every 15 s while the rider is online. Nothing else polls. | `available_orders_provider.dart:56`; `core/constants/app_constants.dart:7` |
| Data layer (current) | In-memory mock store `core/mock/mock_db.dart`; no network calls | `features/*/data/datasources/` |

**What the app does:** launch → splash → (login or register) → (rider setup if there's no profile) → **Available** tab. A rider who is offline sees a *Go online* button. Once online, the tab lists orders that restaurants have marked *ready for pickup*. **Accept** claims one; it moves to **Deliveries › Active**, where the rider can call the customer and **Mark delivered**. **Gigs** lets the rider book time slots (lunch / evening / dinner) and cancel them. **Profile** shows verification status, an online/offline switch, rating, delivery count, vehicle details and **Log out**.

The app is small: **8 routed screens** and **no pushed detail screens, no dialogs, no bottom sheets**. Almost all movement between screens is done by the router redirect, not by buttons.

---

## 2. Screen inventory

| # | Screen | Purpose | File | Route | Reached by | Back button |
|---|---|---|---|---|---|---|
| S1 | **SplashScreen** | Animated logo + spinner while the session and rider profile load. No buttons, no timer; it is left **only** by redirect. | `features/splash/presentation/screens/splash_screen.dart` | `/splash` (initial) | `initialLocation`; redirect while auth is `unknown` **or** the profile is loading | none |
| S2 | **LoginScreen** | Email + password sign-in; link to sign up. | `features/auth/presentation/screens/login_screen.dart` | `/login` | redirect when unauthenticated (including after logout) | none |
| S3 | **RegisterScreen** | Create a rider account (name, email, phone, password). Shows server field errors under fields. | `features/auth/presentation/screens/register_screen.dart` | `/register` | `context.push('/register')` from Login | yes (AppBar) → Login |
| S4 | **PartnerSetupScreen** ("Set up your rider profile") | Vehicle type chips, vehicle number, licence number → *Submit for verification*. | `features/profile/presentation/screens/partner_setup_screen.dart` | `/setup` | redirect when authenticated with no partner profile | **none (dead end, see N1)** |
| S5 | **MainShell** (container) | Hosts 4 tab branches and the bottom bar. | `core/router/main_shell.dart` | wraps `/available`, `/gigs`, `/deliveries`, `/profile` | — | — |
| S6 | **AvailableOrdersScreen** (tab *Available*) | Offline: "You're offline" + **Go online**. Online: job board of ready, unclaimed orders with **Accept**. | `features/orders/presentation/screens/available_orders_screen.dart` | `/available` | redirect after login/setup; tab 0 | tab root |
| S7 | **GigsScreen** (tab *Gigs*) | Two inner tabs. *Available*: gig slots grouped into Lunch / Evening / Dinner with checkboxes and a floating **Book N gigs** button. *My Gigs*: booked slots with **Cancel**. | `features/gigs/presentation/screens/gigs_screen.dart` | `/gigs` | tab 1 | tab root |
| S8 | **MyDeliveriesScreen** (tab *Deliveries*) | Two inner tabs. *Active*: the rider's in-progress orders with 📞 and **Mark delivered**. *History*: delivered/cancelled orders, read-only (📞 still shown). | `features/orders/presentation/screens/my_deliveries_screen.dart` | `/deliveries` | tab 2 | tab root |
| S9 | **ProfileScreen** (tab *Profile*) | Avatar initial, name, phone, verification badge, **Go online** switch, rating, deliveries, vehicle/licence, **Log out**. | `features/profile/presentation/screens/profile_screen.dart` | `/profile` | tab 3 | tab root |

**Overlays:** only **SnackBars** (listed per screen in §6). There are **no** `showDialog`, `showModalBottomSheet`, pickers, drawers or `PopScope` handlers anywhere in `lib/` (verified by search).

**Shared widgets with interactions**

| Widget | File | Interactions |
|---|---|---|
| `DeliveryOrderCard` | `features/orders/presentation/widgets/delivery_order_card.dart` | Optional action button (*Accept* / *Mark delivered*); 📞 call button when `showCustomerInfo` and a phone exists. **The card itself is not tappable.** |
| `GigSessionCard` | `features/gigs/presentation/widgets/gig_session_card.dart` | Display only; each slot row renders a trailing widget passed in (checkbox, "Full" or *Cancel*). |

**Not present:** order detail screen, map or turn-by-turn navigation to the restaurant or customer, "picked up" step, earnings/payouts, COD cash reconciliation, notifications, edit profile or vehicle, document upload, forgot password, settings, help/support, 404 page.

**Defined but unused:** `core/utils/validators.dart` (no screen calls `Validators.*`), `RoutePaths` constants other than in the router (Login uses the string `'/register'`), `getMyDeliveries(status:)` filter parameter, `ShiftListNotifier.book` (only `bookMultiple` is used), `PartnerStatus.onDelivery` (parsed but nothing sets it or reacts to it).

---

## 3. Navigation architecture

### 3.1 Router configuration (`core/router/app_router.dart`)

```text
GoRouter
├─ initialLocation: /splash                                          (34)
├─ refreshListenable: GoRouterRefreshNotifier                        (18-27, 35)
│     fires when authProvider.status changes, or when
│     myPartnerProfileProvider's isLoading or value changes
├─ redirect: auth + profile gate                                     (36-64)
└─ routes
   ├─ /splash     SplashScreen                                       (66)
   ├─ /login      LoginScreen                                        (67)
   ├─ /register   RegisterScreen                                     (68)
   ├─ /setup      PartnerSetupScreen                                 (69)
   └─ StatefulShellRoute.indexedStack → MainShell                    (70-78)
       ├─ branch 0  /available   AvailableOrdersScreen
       ├─ branch 1  /gigs        GigsScreen
       ├─ branch 2  /deliveries  MyDeliveriesScreen
       └─ branch 3  /profile     ProfileScreen
```

No route takes parameters or `extra`, so every route survives a web refresh or deep link.

### 3.2 Redirect guard (`app_router.dart:36-64`)

Evaluated top to bottom; the first matching row wins.

| # | Auth status | Partner profile (`myPartnerProfileProvider`) | Current location | Result |
|---|---|---|---|---|
| 1 | `unknown` | — | `/splash` | stay |
| 1 | `unknown` | — | anything else | → `/splash` |
| 2 | `unauthenticated` | — | `/login` or `/register` | stay |
| 2 | `unauthenticated` | — | anything else | → `/login` |
| 3 | `authenticated` | **loading** | `/splash` | stay |
| 3 | `authenticated` | **loading** | anything else (**including any tab**) | → `/splash` |
| 4 | `authenticated` | `null` **or error** (`valueOrNull == null`) | `/setup` | stay |
| 4 | `authenticated` | `null` **or error** | anything else | → `/setup` |
| 5 | `authenticated` | present | `/splash`, `/login`, `/register`, `/setup` | → `/available` |
| 5 | `authenticated` | present | a tab | stay |

Consequences that are visible to the rider:
- **Rows 3 + 5:** whenever the profile provider goes back to *loading* (Profile pull-to-refresh, Profile *Try again*, or a rebuild after an auth change), the rider is sent to Splash and then to **Available**, whichever tab they were on (N2).
- **Row 4:** a failed profile fetch is treated the same as "no profile", so a network error sends an existing rider to the Setup form (N3).
- There is **no role check**: any authenticated account is treated as a rider (N10).
- `isVerified` is **not** part of the gate: an unverified rider gets the full app (N4).

### 3.3 State that drives the redirect

| Provider | Transitions | Source |
|---|---|---|
| `authProvider` | start `unknown` → `_restoreSession`: no token → `unauthenticated`; token → `getCurrentUser()` → `authenticated` (on failure, storage cleared → `unauthenticated`). `login` / `register` → `authenticated`. `logout` → `unauthenticated`. | `features/auth/presentation/providers/auth_provider.dart:42-89` |
| `myPartnerProfileProvider` (`AsyncNotifier`) | `build` **watches** `authProvider`: unauthenticated → `null`; authenticated → `getProfile()`. `refresh()` sets `AsyncValue.loading()` then fetches. `createProfile`, `goOnline`, `goOffline` set new data directly (no loading state). | `features/profile/presentation/providers/partner_provider.dart:14-56` |

### 3.4 Navigation methods in use (full search of `lib/`)

| Method | Call sites |
|---|---|
| GoRouter `redirect` | every screen change except Login → Register and the bottom bar: Splash → Login/Setup/Available, Register → Setup, Setup → Available, Login → Available/Setup, any → Login on logout, any tab → Splash → Available on profile reload |
| `context.push` | **1**: Login *Sign up* → `/register` (`login_screen.dart:83`) |
| `StatefulNavigationShell.goBranch` | bottom bar (`main_shell.dart:17`) |
| `DefaultTabController` / `TabBar` | Gigs (`gigs_screen.dart:60-72`), Deliveries (`my_deliveries_screen.dart:42-56`) |
| `launchUrl(tel:)` | 📞 on delivery cards (`delivery_order_card.dart:9-12, 86-94`) |
| `context.go`, `pushReplacement`, `Navigator.*`, named routes, dialogs, sheets, drawer | **not used** |

### 3.5 Bottom navigation (`core/router/main_shell.dart:13-23`)

| Index | Label | Icon | Route |
|---|---|---|---|
| 0 | Available | two-wheeler | `/available` |
| 1 | Gigs | work | `/gigs` |
| 2 | Deliveries | receipt | `/deliveries` |
| 3 | Profile | person | `/profile` |

`goBranch(index, initialLocation: index == currentIndex)`. No tab has pushed screens, so re-tapping a tab has no visible effect beyond rebuilding it. The inner `TabBar` position (e.g. *History*) is kept when switching bottom tabs because `indexedStack` keeps each branch alive.

---

## 4. Complete screen redirection map

| From | Trigger | Mechanism | To | Condition / notes | Source |
|---|---|---|---|---|---|
| (launch) | app start | `initialLocation` | Splash | | `app_router.dart:34` |
| Splash | session restore ends | redirect 2 | Login | no token, or `getCurrentUser` failed | `auth_provider.dart:49-63` |
| Splash | profile fetch ends | redirect 4 | Setup | no profile **or fetch error** | `app_router.dart:56-59` |
| Splash | profile fetch ends | redirect 5 | Available | profile exists | `app_router.dart:60-62` |
| Login | **Log in** / keyboard submit on password | `login()` → redirect 3 → Splash → 4/5 | Setup or Available | both fields non-empty; on error SnackBar and stay | `login_screen.dart:31-46, 73, 77` |
| Login | **Sign up** | `context.push('/register')` | Register | | `login_screen.dart:83` |
| Register | AppBar back | pop | Login | | `register_screen.dart:68` |
| Register | **Create account** / keyboard submit on password | `register()` → redirect 3 → Splash → 4 | Setup | validation below; on error SnackBar + server field errors, stay | `register_screen.dart:42-63, 108, 112` |
| Setup | **Submit for verification** | `createProfile()` → redirect 5 | Available | both text fields non-empty; on error SnackBar and stay. On success the button stays in loading state on purpose (prevents a double submit). | `partner_setup_screen.dart:36-57, 105` |
| Setup | (system back) | — | — | Setup was reached by redirect (`go`), so there is nothing to pop. **No logout here.** | — |
| Shell | bottom bar | `goBranch` | tab root | | `main_shell.dart:17` |
| Available | **Go online** | `goOnline()` | (stay) | list replaces the offline state; polling starts | `available_orders_screen.dart:26-37, 83` |
| Available | **Accept** | `accept()` | (stay) | order removed from the list; Deliveries list refreshed; SnackBar "Order accepted." | `available_orders_screen.dart:39-52, 113-118` |
| Gigs | inner tab *Available* / *My Gigs* | `TabBar` | (stay) | | `gigs_screen.dart:66` |
| Gigs › Available | checkbox | local selection | (stay) | floating **Book N gigs** appears when ≥ 1 selected | `gigs_screen.dart:103-114, 192-201` |
| Gigs › Available | **Book N gigs** | `bookMultiple()` | (stay) | SnackBar "Booked N gig(s)!" | `gigs_screen.dart:26-40, 122-136` |
| Gigs › My Gigs | **Cancel** | `cancel()` | (stay) | **no confirmation**; SnackBar "Gig cancelled." | `gigs_screen.dart:42-54, 167-173` |
| Deliveries | inner tab *Active* / *History* | `TabBar` | (stay) | | `my_deliveries_screen.dart:47` |
| Deliveries › Active | **Mark delivered** | `markDelivered()` | (stay) | **no confirmation**; order moves to History. No success SnackBar. | `my_deliveries_screen.dart:22-33, 77-83` |
| Deliveries (both tabs) | 📞 | `launchUrl(tel:phone)` | phone dialler (outside app) | shown when the customer phone is non-empty | `delivery_order_card.dart:86-94` |
| Profile | **Go online** switch | `goOnline()` / `goOffline()` | (stay) | Available tab updates (it watches the profile) | `profile_screen.dart:23-38, 128-131` |
| Profile | pull to refresh / **Try again** | `refresh()` → redirect 3 → Splash → 5 | **Available tab** | side effect of the redirect (N2) | `partner_provider.dart:25-28`; `profile_screen.dart:50, 77` |
| Profile | **Log out** | `logout()` → redirect 2 | Login | **no confirmation** | `profile_screen.dart:148-153` |
| any | auth → `unauthenticated` | redirect 2 | Login | | |
| any | unknown URL (web) | go_router default error page | error page | no `errorBuilder` | `app_router.dart` |

---

## 5. User journey flows

### J1 — New rider: sign up → first delivery
1. Launch → **Splash** → no token → **Login**.
2. **Sign up** → **Register** (pushed). Fill *Your full name*, *Email*, *Phone number*, *Password* (≥ 8 characters) → **Create account**.
3. `authenticated` → profile provider loads → **Splash** → no profile → **Setup**.
4. Choose a vehicle type (Bicycle / Motorcycle (default) / Scooter / Car), *Vehicle number*, *License number* → **Submit for verification**.
5. Profile created with `status: offline`, `is_verified: false` → **Available** tab showing "You're offline".
6. **Go online** → job board loads and refreshes every 15 s. (Nothing checks verification, see N4.)
7. **Accept** an order → it leaves the board; SnackBar "Order accepted."
8. **Deliveries** tab → *Active* → 📞 to call the customer if needed → **Mark delivered** → order moves to *History*.

### J2 — Returning rider
Launch → **Splash** → token valid → profile loads → **Available**. The online/offline state is whatever the server last stored.

### J3 — Existing rider logs in
**Login** → email + password → **Log in** → **Splash** → **Available** (or **Setup** if the profile fetch fails, N3).

### J4 — Book and cancel gigs
1. **Gigs** tab → *Available*: slots grouped under **Lunch Gigs** (11:00–15:00), **Evening Gigs** (15:00–19:00), **Dinner Gigs** (19:00–24:00), each showing time, ₹/hour range and ★ for peak slots. Full slots show "Full" instead of a checkbox.
2. Tick one or more → **Book N gigs** → booked one by one; if one fails, the earlier ones stay booked and the error is shown.
3. *My Gigs* → **Cancel** on a slot (immediate).

### J5 — Go offline / online
- From **Profile**: the *Go online* switch.
- From **Available**: only *Go online* (there is no *Go offline* on that tab).

### J6 — Log out
**Profile** → **Log out** (immediate) → **Login**.

---

## 6. Button / action mapping

### S1 Splash
No interactive elements. The logo, spinner and tagline animate (`splash_screen.dart:12-30`).

### S2 Login (`login_screen.dart`)
| Element | Validation | Result |
|---|---|---|
| Email field (`:62-67`) | non-empty only; **no format check** | |
| Password field (`:69-75`) | non-empty; keyboard submit = Log in | |
| **Log in** (`:77`) | form valid | `login()` → redirect; error → SnackBar; spinner while sending |
| **Sign up** (`:83`) | — | push `/register` |

No *forgot password*, no show/hide password toggle.

### S3 Register (`register_screen.dart`)
| Element | Validation | Result |
|---|---|---|
| AppBar back (`:68`) | — | pop to Login |
| Your full name (`:84-88`) | non-empty | |
| Email (`:90-95`) | non-empty; then the server's `email` error, if any | |
| Phone number (`:97-102`) | non-empty; then the server's `phone_number` error. **No format check** (`Validators.phone` exists but isn't used). | |
| Password (`:104-110`) | ≥ 8 characters; keyboard submit = Create account | |
| **Create account** (`:112`) | form valid | `register()` → redirect to Setup; error → SnackBar and field errors (`:55-60`) |
| Caption (`:114-117`) | — | "After signing up, you'll add your vehicle details next." (accurate) |

### S4 Rider Setup (`partner_setup_screen.dart`)
| Element | Validation | Result |
|---|---|---|
| Vehicle type chips (`:82-87`) | one of Bicycle / Motorcycle / Scooter / Car; default Motorcycle | |
| Vehicle number (`:91-96`) | non-empty; upper-case keyboard; **no format check** | |
| License number (`:98-102`) | non-empty; **no format check** | |
| **Submit for verification** (`:105`) | form valid | `createProfile()` → redirect to Available; error → SnackBar, button re-enabled |

There is no back button, logout or "wrong account" option.

### S5 Bottom bar
See §3.5.

### S6 Available (`available_orders_screen.dart`)
| State | Element | Result |
|---|---|---|
| Offline (`:64-89`) | **Go online** (`:83`) | `goOnline()`; error → SnackBar |
| Online, loading | spinner | |
| Online, error and empty list (`:95-97`) | **Try again** | `refresh()` |
| Online, empty (`:98-104`) | "No orders available right now" | no button; pull-to-refresh is **not** available in this state |
| Online, list (`:105-121`) | pull to refresh | `refresh()` |
| Online, list | **Accept** on a card (`:113-118`) | `accept()`; button shows a spinner for that card only; success/error SnackBar |
| (background) | — | `refresh()` every 15 s while online (`available_orders_provider.dart:56`) |

The card here shows order number, status, time, restaurant, delivery address, items, total and payment method. Customer name and phone are **not** shown before accepting.

### S7 Gigs (`gigs_screen.dart`)
| Inner tab | Element | Result |
|---|---|---|
| — | *Available* / *My Gigs* tabs (`:66`) | switch list |
| Available | checkbox per slot (`:192-201`) | add/remove from local selection. Full slots show "Full" (unless already selected). |
| Available | **Book N gigs** (floating, `:122-136`) | `bookMultiple()`; selection cleared on success |
| Available | pull to refresh, **Try again** | `refresh()` (both lists) |
| Available | empty | "No gigs available" — no button |
| My Gigs | **Cancel** per slot (`:167-173`) | `cancel()`; red, no confirmation |
| My Gigs | pull to refresh, **Try again** | `refresh()` |
| My Gigs | empty | "No gigs booked… check the Available tab." — text only, no button to switch tab |

Slot rows show time range, ₹ min–max per hour and ★ for peak. **No date is shown** (N7).

### S8 Deliveries (`my_deliveries_screen.dart`)
| Inner tab | Element | Result |
|---|---|---|
| — | *Active* / *History* tabs (`:47`) | switch list (split by `status.isActive`, `order_model.dart:77`) |
| Active | **Mark delivered** (`:80-81`) | `markDelivered()`; error → SnackBar; no success message |
| both | 📞 (`delivery_order_card.dart:86-94`) | `launchUrl(tel:…)`; errors are not caught |
| both | pull to refresh, **Try again** | `refresh()` |
| both | empty | "Nothing here" + message, no button |

Cards here also show the customer's name and phone.

### S9 Profile (`profile_screen.dart`)
| Element | Result |
|---|---|
| Verification badge (`:105`) | "Verified" or "Pending verification" — display only |
| **Go online** switch (`:128-131`) | `goOnline()` / `goOffline()`; disabled while saving; error → SnackBar |
| Rating, Deliveries tiles; Vehicle, Vehicle number, License number rows | display only — **not editable** |
| Pull to refresh (`:76-77`) / **Try again** (`:50`) | `refresh()` → **sends the rider to the Available tab** (N2) |
| **Log out** (`:148-153`) | `logout()` → Login (no confirmation) |
| `profile == null` branch (`:53-55`) | "Profile not found." with no retry. Not reachable in practice, because the redirect sends the rider to Setup first. |

---

## 7. Mermaid diagrams

### 7.1 Full screen map

```mermaid
flowchart TD
    Launch(["App launch"]) --> Splash["S1 Splash<br/>/splash"]
    Splash -->|"no session"| Login["S2 Login<br/>/login"]
    Splash -->|"no profile or fetch error"| Setup["S4 Rider Setup<br/>/setup"]
    Splash -->|"profile OK"| Avail

    Login -->|"Sign up · push"| Register["S3 Register<br/>/register"]
    Register -->|"back"| Login
    Login -->|"Log in OK → redirect"| Splash
    Register -->|"Create account OK → redirect"| Splash
    Setup -->|"Submit OK → redirect"| Avail

    subgraph Shell["S5 MainShell · bottom bar"]
        Avail["S6 Available<br/>/available"]
        Gigs["S7 Gigs<br/>/gigs"]
        Deliv["S8 Deliveries<br/>/deliveries"]
        Profile["S9 Profile<br/>/profile"]
    end

    Avail -->|"Accept → order appears in Active"| Deliv
    Deliv -->|"📞 tel:"| Dialler(["Phone dialler"])
    Profile -.->|"pull to refresh / Try again → redirect via Splash"| Avail
    Profile -->|"Log out → redirect"| Login
```

The *Accept* arrow is a data link, not navigation: the rider stays on Available and must switch to Deliveries themselves.

### 7.2 Router redirect decision

```mermaid
flowchart TD
    A(["Navigation, auth change or profile change"]) --> B{"authProvider.status"}
    B -->|"unknown"| C{"on /splash?"}
    C -->|"yes"| S1["stay"]
    C -->|"no"| S2["go /splash"]
    B -->|"unauthenticated"| D{"on /login or /register?"}
    D -->|"yes"| S3["stay"]
    D -->|"no"| S4["go /login"]
    B -->|"authenticated"| E{"profile loading?"}
    E -->|"yes"| F{"on /splash?"}
    F -->|"yes"| S5["stay"]
    F -->|"no"| S6["go /splash"]
    E -->|"no"| G{"profile value present?<br/>(error counts as absent)"}
    G -->|"no"| H{"on /setup?"}
    H -->|"yes"| S7["stay"]
    H -->|"no"| S8["go /setup"]
    G -->|"yes"| I{"on /splash, /login, /register or /setup?"}
    I -->|"yes"| S9["go /available"]
    I -->|"no"| S10["stay"]
```

### 7.3 Journey: new rider to first delivery (J1)

```mermaid
sequenceDiagram
    actor R as Rider
    participant L as Login
    participant RG as Register
    participant RT as Router
    participant SU as Rider Setup
    participant AV as Available
    participant DL as Deliveries

    R->>L: Sign up
    L->>RG: push /register
    R->>RG: name, email, phone, password · Create account
    RG->>RT: auth = authenticated, profile loading
    RT->>SU: /splash then /setup (no profile)
    R->>SU: vehicle type, number, licence · Submit
    SU->>RT: profile created (offline, unverified)
    RT->>AV: go /available
    R->>AV: Go online
    AV->>AV: poll every 15 s
    R->>AV: Accept order
    AV->>DL: myDeliveries refreshed (no navigation)
    R->>DL: switch to Deliveries tab · Mark delivered
    DL->>DL: order moves to History
```

### 7.4 Order status as the rider sees it

```mermaid
flowchart LR
    RP["ready_for_pickup<br/>(Available board)"] -->|"Accept"| OFD["out_for_delivery<br/>(Deliveries › Active)"]
    OFD -->|"Mark delivered"| D["delivered<br/>(History)"]
    OFD -.->|"set elsewhere"| X["cancelled<br/>(History)"]
```
In the mock, *Accept* jumps straight to `out_for_delivery` (`delivery_order_remote_datasource.dart` `acceptOrder`). There is no "arrived at restaurant" or "picked up" step. Earlier statuses (`placed` → `ready_for_pickup`) are set by the restaurant app.

### 7.5 Gig booking

```mermaid
flowchart TD
    G["Gigs › Available"] -->|"tick slots"| Sel{"≥ 1 selected?"}
    Sel -->|"yes"| Btn["Book N gigs"]
    Btn -->|"bookMultiple (one by one)"| Ok{"all succeeded?"}
    Ok -->|"yes"| Done["SnackBar 'Booked N gig(s)!' · selection cleared"]
    Ok -->|"no"| Part["earlier ones stay booked · error SnackBar · selection kept"]
    Done --> MG["My Gigs shows them"]
    MG -->|"Cancel"| Can["SnackBar 'Gig cancelled.'"]
```

---

## 8. Navigation issues and recommendations

Severity: **H** = blocking, **M** = wrong behaviour or data, **L** = polish or missing feature.

| # | Sev | Issue | Evidence | Recommendation |
|---|---|---|---|---|
| N1 | **H** | **Setup is a dead end.** A signed-in user without a rider profile is held on `/setup`, which has no back, no logout and no "not me". Signing in with the wrong account means filling in vehicle details to get out. | `app_router.dart:56-59`; `partner_setup_screen.dart` (no logout) | Add a *Log out* action to the Setup app bar. |
| N2 | **M** | **Refreshing Profile throws the rider onto the Available tab.** `refresh()` sets the profile provider to loading, the redirect sends any route to `/splash`, then on to `/available`. Same for Profile's *Try again*. | `partner_provider.dart:25-28`; `app_router.dart:53-55, 60-62` | Only send to Splash on the *first* load (`isLoading && !hasValue`), or refresh with `AsyncValue.loading().copyWithPrevious(state)` / `ref.invalidateSelf()` so the previous value is kept. |
| N3 | **M** | **A failed profile fetch is treated as "no profile"**, so a network or server error sends an existing rider to Setup, where submitting would try to create a second profile. | `app_router.dart:56` (`valueOrNull`) | Separate the error case: show an error screen with retry instead of `/setup`. |
| N4 | **M** | **Verification isn't enforced.** The Setup text says an admin must verify the rider before they can accept deliveries, but `isVerified` is only used for the Profile badge. An unverified rider can go online and accept orders. | `partner_setup_screen.dart` text (`:71-74`); grep shows `isVerified` only in `profile_screen.dart` | Block *Go online* / *Accept* (and enforce on the server) until verified; show a "pending verification" state on Available. |
| N5 | **M** | **No confirmation on irreversible actions:** *Mark delivered*, gig *Cancel* and *Log out* all act on one tap. *Mark delivered* also doesn't ask whether COD cash was collected. | `my_deliveries_screen.dart:22-33`; `gigs_screen.dart:42-54`; `profile_screen.dart:148-153` | Add confirmation dialogs; for COD, a "cash collected ₹x" step. |
| N6 | **M** | **My Deliveries never updates on its own.** It refreshes only on first load, pull-to-refresh and after *Accept*. An order cancelled or reassigned elsewhere stays in *Active* until the rider pulls to refresh. | `my_deliveries_provider.dart:33-36` | Poll while there are active orders, or use push updates from the new backend. |
| N7 | **M** | **Gigs don't show their date.** Slots for several days are grouped only by Lunch / Evening / Dinner; the mock seeds 3 days, so the same "11:00 AM – 1:00 PM" can appear up to 3 times with nothing to tell them apart. | `shift_model.dart` `groupShiftsBySession`; `gig_session_card.dart` (no date text); `mock_db.dart` shifts (3 days) | Group by date first, then by session. |
| N8 | **M** | **Gigs outside 11:00–24:00 disappear.** Grouping keeps only start hours 11–23; a morning slot from a real backend would be silently dropped from both tabs (current mock slots are all inside the range). | `shift_model.dart` `hourRange` / `groupShiftsBySession` | Add a "Morning" (or "Other") bucket. |
| N9 | **M** | **Already-booked gigs are still selectable in *Available*.** The list includes the rider's own bookings with a normal checkbox; booking one again does nothing (mock) or errors (likely on a real backend). | `shift_remote_datasource.dart` `getUpcomingShifts` (returns all); `gigs_screen.dart:192-201` (ignores `isBookedByMe`) | Show "Booked" instead of a checkbox when `isBookedByMe`. |
| N10 | M | **No role check.** Any authenticated account (customer, restaurant owner) is treated as a rider and sent to Setup. | `app_router.dart:36-64` | Reject non-`delivery_partner` roles after login with a clear message. |
| N11 | M | **Logout doesn't clear rider data.** `myDeliveriesProvider` and `shiftListProvider` don't depend on auth, so the next account sees the previous rider's deliveries and gigs until it refreshes. | `my_deliveries_provider.dart:33-36`; `shift_list_provider.dart:45-48` | Watch `authProvider` in those providers, or invalidate them on logout. |
| N12 | M | **"On delivery" status is invisible.** `PartnerStatus.onDelivery` makes `isOnline` false, so a rider on a delivery sees "You're offline" on Available and an *off* switch on Profile; pressing *Go online* would overwrite the status. | `partner_profile_model.dart` `isOnline`; `available_orders_provider.dart:46-52` | Treat `onDelivery` as its own state on both screens. |
| N13 | L | **Accepting doesn't take the rider to the delivery.** After *Accept* they stay on the job board and must find the order in Deliveries themselves. | `available_orders_screen.dart:39-52` | Switch to the Deliveries tab after accepting (`StatefulNavigationShell.goBranch(2)` or `context.go('/deliveries')`). |
| N14 | L | **No order detail, map or navigation.** Cards aren't tappable; there's no directions link to the restaurant or customer, no restaurant phone, no "picked up" step. | `delivery_order_card.dart` (no `onTap`) | Add an order detail route `/deliveries/:id` with map links (`url_launcher` `geo:`/maps URL) and status steps. |
| N15 | L | **📞 call errors aren't handled** (no `canLaunchUrl`, no try/catch). The call button also appears on finished orders in *History*. | `delivery_order_card.dart:9-12, 86-94`; `my_deliveries_screen.dart:77-83` | Wrap in try/catch with a SnackBar; hide the call button for history rows. |
| N16 | L | **Weak form validation.** Login email has no format check; Register phone has no format check (the unused `Validators.phone` would do it); vehicle and licence numbers accept anything. | `login_screen.dart:65`; `register_screen.dart:100`; `partner_setup_screen.dart:34` | Use `core/utils/validators.dart`, add email and vehicle-number patterns. |
| N17 | L | **Available orders polling runs for the whole session** while online, even when another tab is open (the provider is global). The empty state can't be pulled to refresh. | `available_orders_provider.dart:45-58, 83`; `available_orders_screen.dart:98-104` | Pause polling when the tab isn't visible; wrap the empty state in a scrollable `RefreshIndicator`. |
| N18 | L | **Dead-end empty states and missing features:** no *Go offline* on Available; My Gigs' empty state says "check the Available tab" with no button; no forgot password, edit profile or vehicle, earnings, notifications or 404 page. | screens listed in §6 | Add CTAs and the missing screens as the redesign requires. |
| N19 | L | **Latent crash risk in the router refresh listener.** It compares `previous?.value != next.value`; in Riverpod 2, `.value` rethrows on an error state (the redirect's own comment says so and uses `valueOrNull`). Today every error is reached via loading, so the `isLoading` check short-circuits first. | `app_router.dart:23-25` | Use `valueOrNull` there too. |

---

## Appendix A — Data dependencies per screen (backend contract)

The original endpoints come from the deleted `core/constants/api_constants.dart` (as of commit `e076c9d^`). The gig endpoints were added after the backend was removed, so they have **no original endpoint**; the paths below marked *(proposed)* are suggestions only. Today every method is served by `core/mock/mock_db.dart`.

| Screen / trigger | Datasource method | Original endpoint | Sent | Received |
|---|---|---|---|---|
| Login | `AuthRemoteDataSource.login` | `POST /auth/login/` | `email, password` | `{user, access, refresh}` |
| Register | `.register` | `POST /auth/register/` | `email, phone_number, full_name, password` | `{user, access, refresh}`; on 400, field errors keyed `email` / `phone_number` |
| App start | `.getCurrentUser` | `GET /auth/me/` | — | `UserModel` |
| Log out | `.logout` | `POST /auth/logout/` | `refresh` | — |
| Router gate, Profile | `PartnerRemoteDataSource.getProfile` | `GET /delivery/partners/me/` | — | `PartnerProfileModel` or *no profile* (null / 404) |
| Setup | `.createProfile` | `POST /delivery/partners/me/` | `vehicle_type (bicycle/motorcycle/scooter/car), vehicle_number, license_number` | `PartnerProfileModel` (`status: offline`, `is_verified: false`) |
| Go online / offline | `.updateStatus` | `PATCH /delivery/partners/me/status/` | `status (online/offline)` | `PartnerProfileModel` |
| Available | `DeliveryOrderRemoteDataSource.getAvailableOrders` | `GET /delivery/orders/available/` | — | `OrderModel[]` (status `ready_for_pickup`, no rider) |
| Accept | `.acceptOrder` | `POST /delivery/orders/{id}/accept/` | — | `OrderModel` (mock: `out_for_delivery`, rider set) |
| Deliveries | `.getMyDeliveries` | `GET /delivery/orders/mine/` | `status?` (never sent) | `OrderModel[]` |
| Mark delivered | `.markDelivered` | `POST /delivery/orders/{id}/deliver/` | — | `OrderModel` (mock: `delivered`, `payment_status: paid`, rider `total_deliveries + 1`) |
| Gigs (both tabs) | `ShiftRemoteDataSource.getUpcomingShifts` | none *(proposed `GET /delivery/shifts/`)* | — | `ShiftModel[]` (`date, start_time, end_time, rate_min_per_hour, rate_max_per_hour, is_peak, capacity, booked_count, is_full, is_booked_by_me`) |
| My Gigs | `.getMyShifts` | none *(proposed `GET /delivery/shifts/mine/`)* | — | `ShiftModel[]` |
| Book N gigs | `.bookShift` (called once per gig) | none *(proposed `POST /delivery/shifts/{id}/book/`, ideally a bulk endpoint)* | — | `ShiftModel` |
| Cancel gig | `.cancelShift` | none *(proposed `POST /delivery/shifts/{id}/cancel/`)* | — | `ShiftModel` |

Fields the order card reads: `order_number, status, created_at, restaurant_name, customer_name, customer_phone, delivery_address_text, items[{food_name, variant_name, quantity}], total_amount, payment_method (cod/online)`.

Defined in the old constants but **never called**: `tokenRefresh` (was used by the removed auth interceptor) and device register/unregister (removed push notifications).

**Mock-data behaviour:** any email/password logs in as the seeded rider, who already has a verified, **online** profile, so Setup is skipped. *Register* replaces the seeded user's details and deletes the profile, so Setup **is** shown. Gigs are seeded for today (slots that have already ended are skipped) and the next 2 days; two slots tomorrow are pre-booked. Orders only reach `ready_for_pickup` through the restaurant app, which keeps its own separate in-memory data, so the job board shows only the seeded orders.

---

## Appendix B — Shared state that crosses screens

All providers are global and **not** auto-disposed.

| Provider | Read / written by | Effect |
|---|---|---|
| `authProvider` | Router, Login, Register, Profile (logout), `myPartnerProfileProvider` | drives redirects; logout rebuilds the profile provider |
| `myPartnerProfileProvider` | Router, Setup, Available (*Go online*), Profile | its loading state sends the rider to Splash (N2); its value drives the Available tab's online/offline view |
| `availableOrdersProvider` | Available | **watches** the profile: rebuilds and starts/stops 15 s polling whenever the online state changes; *Accept* also refreshes `myDeliveriesProvider` |
| `myDeliveriesProvider` | Deliveries, Available (after Accept) | not tied to auth; survives logout (N11) |
| `shiftListProvider` | Gigs (both inner tabs) | one notifier holds both lists so a book/cancel updates both tabs; survives logout (N11) |
