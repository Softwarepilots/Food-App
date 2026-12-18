# Garuda Admin App (`admin_app/`) — Screen Flow & Navigation Map

> **Scope:** the Flutter admin console in `admin_app/` (`AppConstants.appName = 'Garuda Admin'`, tagline *"Manage restaurants, orders, and people across Garuda."*). Admins sign in, see platform statistics, approve or reject restaurants, activate or deactivate user accounts, verify delivery partners, and view orders. The layout is built for a wide browser window (left-side navigation rail, data tables).
> The customer (`mobile/`), restaurant partner (`restaurant_app/`) and rider (`delivery_app/`) apps are separate and have their own documents.
>
> **Method:** every statement was traced from source on branch `siva_newbackend1`. File references are `path:line`, relative to `admin_app/lib/`. Where something is *absent* (no route, no handler, no check), the document says so explicitly. Nothing was run; the two statements that depend on how Flutter lays out the tables are marked **⚠ confirm in a browser**.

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
| Entry point | `main()` → `ProviderScope(…)` → `MaterialApp.router(routerConfig: goRouterProvider)` | `main.dart`, `app.dart` |
| State management | Riverpod (`Notifier`, `AsyncNotifier`) | `features/*/presentation/providers/` |
| Router | `go_router ^14.6.2`: one global auth `redirect` plus `StatefulShellRoute.indexedStack` | `core/router/app_router.dart` |
| Primary navigation | Left **`NavigationRail`** with 5 sections (Dashboard, Restaurants, Users, Delivery, Orders) and a **Log out** icon at the bottom | `core/router/main_shell.dart` |
| Auth model | Email + password. **No self-registration**: admin accounts are created directly in the database (`auth_provider.dart:71-75`). | `features/auth/` |
| Role check | Enforced inside `login()` and session restore: any non-`admin` role is logged out immediately | `features/auth/presentation/providers/auth_provider.dart:59-63, 78-82` |
| Screen style | Each section is one page: app bar with a refresh button, a filter row, and a `DataTable` (Dashboard uses stat cards instead) | `features/*/presentation/screens/` |
| Live updates | **None.** No polling; data reloads only on refresh, filter change or *Try again*. | — |
| Data layer (current) | In-memory mock store `core/mock/mock_db.dart`; no network calls | `features/*/data/datasources/` |

**What the app does:** launch → splash → **Login** → **Dashboard**. From the rail the admin can open **Restaurants** (filter by approval status; *Approve* / *Reject with reason* for pending ones), **Users** (filter by role, search; *Activate* / *Deactivate*), **Delivery** (filter by verification; *Verify* / *Unverify*), and **Orders** (filter by status; read-only). **Log out** returns to Login.

The app is small: **7 routed screens, 1 dialog, no pushed detail screens.** Moving between screens is done only by the rail and the router redirect.

---

## 2. Screen inventory

| # | Screen | Purpose | File | Route | Reached by | Back button |
|---|---|---|---|---|---|---|
| S1 | **SplashScreen** | Logo while the stored session is checked. No buttons, no timer; left **only** by redirect. | `features/splash/presentation/screens/splash_screen.dart` | `/splash` (initial) | `initialLocation`; redirect while auth is `unknown` | none |
| S2 | **LoginScreen** | Email + password sign-in (centred card, max 420 px wide). | `features/auth/presentation/screens/login_screen.dart` | `/login` | redirect when unauthenticated (including after logout) | none |
| S3 | **MainShell** (container) | Navigation rail + page area. | `core/router/main_shell.dart` | wraps the 5 section routes | — | — |
| S4 | **DashboardHomeScreen** | 16 read-only stat cards in 4 groups: Users, Restaurants, Orders, Delivery. | `features/dashboard/presentation/screens/dashboard_home_screen.dart` | `/dashboard` | redirect after login; rail 0 | section root |
| S5 | **RestaurantsScreen** | Table of restaurants (name, city, approval, active, accepting orders) with an approval filter; *Approve* / *Reject* on pending rows. | `features/restaurants/presentation/screens/restaurants_screen.dart` | `/restaurants` | rail 1 | section root |
| S6 | **UsersScreen** | Table of all accounts (name, email/phone, role, status, joined) with role filter and search; *Activate* / *Deactivate* per row. | `features/users/presentation/screens/users_screen.dart` | `/users` | rail 2 | section root |
| S7 | **DeliveryPartnersScreen** | Table of riders (name, phone, vehicle, status, verified, deliveries, rating) with verification filter; *Verify* / *Unverify* per row. | `features/delivery_partners/presentation/screens/delivery_partners_screen.dart` | `/delivery-partners` | rail 3 (label "Delivery") | section root |
| S8 | **OrdersScreen** | Read-only table of orders (number, restaurant, customer, status, total, placed) with status filter. | `features/orders/presentation/screens/orders_screen.dart` | `/orders` | rail 4 | section root |

| # | Overlay | Type | File | Opened from |
|---|---|---|---|---|
| O1 | **Reject restaurant** | `AlertDialog` with a *Reason* text field, **Cancel** / **Reject** | `restaurants_screen.dart:34-65` | Restaurants › *Reject* |
| O2 | SnackBars | error messages only (no success messages anywhere) | login, restaurants, users, delivery | see §6 |
| O3 | Filter dropdowns | `DropdownButton` menus | each section screen | see §6 |

**Not present** (verified by searching `lib/` for `context.push`, `Navigator.push`, `showModalBottomSheet`, `Drawer`, `PopScope`, `launchUrl`, `Timer`, date pickers): no detail pages for any restaurant, user, rider or order; no create/edit forms; no forgot password; no settings, admin profile or audit log; no date-range filters, export or pagination controls; no 404 page.

**Clickable-looking but inert:** Dashboard stat cards and every table row (`DataRow` has no `onSelectChanged`) — nothing happens on click.

**Defined but unused:** `core/utils/validators.dart`, `core/utils/debouncer.dart` is used only by Users search; `AppTextField` widget (screens use plain `TextFormField` / `TextField`); old endpoint `pendingApprovalRestaurants` (the *Pending* filter on the general list is used instead).

---

## 3. Navigation architecture

### 3.1 Router configuration (`core/router/app_router.dart`)

```text
GoRouter
├─ initialLocation: /splash                                     (29)
├─ refreshListenable: GoRouterRefreshNotifier                   (16-22, 30)
│     re-runs redirect when authProvider.status changes
├─ redirect: auth guard                                         (31-49)
└─ routes
   ├─ /splash   SplashScreen                                    (51)
   ├─ /login    LoginScreen                                     (52)
   └─ StatefulShellRoute.indexedStack → MainShell               (53-62)
       ├─ branch 0  /dashboard          DashboardHomeScreen
       ├─ branch 1  /restaurants        RestaurantsScreen
       ├─ branch 2  /users              UsersScreen
       ├─ branch 3  /delivery-partners  DeliveryPartnersScreen
       └─ branch 4  /orders             OrdersScreen
```

No route takes parameters or `extra`, so every route survives a browser refresh, back/forward and bookmarks.

### 3.2 Redirect guard (`app_router.dart:31-49`)

| # | Auth status | Current location | Result |
|---|---|---|---|
| 1 | `unknown` | `/splash` | stay |
| 1 | `unknown` | anything else | → `/splash` |
| 2 | `unauthenticated` | `/login` | stay |
| 2 | `unauthenticated` | anything else | → `/login` |
| 3 | `authenticated` | `/splash` or `/login` | → `/dashboard` |
| 3 | `authenticated` | a section | stay |

The router itself has no role check; it relies on `authProvider` never reaching `authenticated` for a non-admin (comment at `app_router.dart:43-44`).

Because the guard does not remember where the admin was going, opening a bookmarked URL such as `/orders` while signed out ends on **Dashboard** after login, not on Orders (N8).

### 3.3 Auth state transitions (`features/auth/presentation/providers/auth_provider.dart`)

| Event | Effect | Lines |
|---|---|---|
| App start (`_restoreSession`) | no token → `unauthenticated`. Token → `getCurrentUser()`; role ≠ `admin` → logout → `unauthenticated`; else `authenticated`. Any error → storage cleared → `unauthenticated`. | 50-69 |
| `login(email, password)` | role ≠ `admin` → logout, `unauthenticated`, throws `UnauthorizedException('This account does not have admin access.')` (shown as a SnackBar). Admin → `authenticated` → redirect to Dashboard. | 76-84 |
| `logout()` | repository logout → `unauthenticated` → redirect to Login. | 86-89 |

### 3.4 Navigation methods in use (full search of `lib/`)

| Method | Call sites |
|---|---|
| GoRouter `redirect` | Splash → Login / Dashboard; Login → Dashboard; any → Login on logout or session failure |
| `StatefulNavigationShell.goBranch` | navigation rail (`main_shell.dart:23`) |
| `showDialog` | 1: Reject restaurant (`restaurants_screen.dart:36`) |
| `Navigator.of(context).pop([value])` | the two dialog buttons (`restaurants_screen.dart:47, 49`) |
| `DropdownButton` | 4 filter menus (Restaurants, Users, Delivery, Orders) |
| `context.go` / `push`, named routes, bottom bar, drawer, bottom sheets | **not used** |

### 3.5 Navigation rail (`core/router/main_shell.dart:21-66`)

| Index | Label | Icon | Route |
|---|---|---|---|
| 0 | Dashboard | dashboard | `/dashboard` |
| 1 | Restaurants | storefront | `/restaurants` |
| 2 | Users | people | `/users` |
| 3 | Delivery | two-wheeler | `/delivery-partners` |
| 4 | Orders | receipt | `/orders` |
| trailing | (icon only, tooltip "Log out") | logout | calls `logout()` (`:32-37`) |

- `goBranch(index, initialLocation: index == currentIndex)`. No section has sub-pages, so re-clicking a section has no visible effect.
- `indexedStack` keeps every visited section alive, so filters, search text and loaded rows are kept when switching sections.
- The rail is always shown at full width with labels (`labelType: all`); there is no collapsed or phone layout.

---

## 4. Complete screen redirection map

| From | Trigger | Mechanism | To | Condition / notes | Source |
|---|---|---|---|---|---|
| (launch) | app start | `initialLocation` | Splash | | `app_router.dart:29` |
| Splash | session restore ends | redirect 2 | Login | no token, non-admin role, or error | `auth_provider.dart:50-69` |
| Splash | session restore ends | redirect 3 | Dashboard | valid admin session | |
| Login | **Log in** / Enter in password field | `login()` → redirect 3 | Dashboard | both fields non-empty; non-admin or error → SnackBar, stay | `login_screen.dart:30-45, 82, 86` |
| Shell | rail item | `goBranch` | that section | | `main_shell.dart:23` |
| Shell | rail **Log out** icon | `logout()` → redirect 2 | Login | **no confirmation** | `main_shell.dart:32-37` |
| Dashboard | **Refresh** icon / *Try again* / pull to refresh | `refresh()` | (stay) | whole page shows a spinner while loading | `dashboard_home_screen.dart:23-27, 35, 38` |
| Restaurants | **Status** dropdown | `setFilter()` | (stay) | reloads list | `restaurants_screen.dart:98-107` |
| Restaurants | **Approve** (pending rows) | `approve()` | (stay) | **no confirmation**; row updated or removed (if it no longer matches the filter) | `restaurants_screen.dart:23-32, 167-170`; `restaurant_admin_provider.dart:99-120` |
| Restaurants | **Reject** (pending rows) | `showDialog` | O1 | | `restaurants_screen.dart:171-175` |
| O1 | **Reject** with a reason | pop(reason) → `reject()` | Restaurants | row updated or removed | `restaurants_screen.dart:48-64` |
| O1 | **Reject** with an empty reason | pop('') | Restaurants | **nothing happens, no message** (N4) | `restaurants_screen.dart:55` |
| O1 | **Cancel** / click outside | pop(null) | Restaurants | nothing happens | `restaurants_screen.dart:47, 55` |
| Users | **Role** dropdown | `setRoleFilter()` | (stay) | reloads | `users_screen.dart:70-76` |
| Users | **Search** field | debounced 400 ms → `setSearch()` | (stay) | reloads | `users_screen.dart:78-89` |
| Users | **Activate / Deactivate** | `setActive()` | (stay) | **no confirmation**; available on every row including admins and the signed-in admin (N1) | `users_screen.dart:34-45, 132-138` |
| Delivery | **Verification** dropdown | `setFilter()` | (stay) | reloads | `delivery_partners_screen.dart:61-70` |
| Delivery | **Verify / Unverify** | `setVerified()` | (stay) | **no confirmation**; row updated or removed (filter) | `delivery_partners_screen.dart:23-34, 125-131`; `delivery_partner_admin_provider.dart:95-104` |
| Orders | **Status** dropdown | `setStatusFilter()` | (stay) | reloads | `orders_screen.dart:44-51` |
| any section | **Refresh** icon / *Try again* | `refresh()` | (stay) | | each screen's AppBar |
| any | auth → `unauthenticated` | redirect 2 | Login | | |
| any | unknown URL | go_router default error page | error page | no `errorBuilder`; no link back | `app_router.dart` |

---

## 5. User journey flows

### J1 — Sign in
1. Launch → **Splash** → no session → **Login**.
2. Email + password → **Log in**.
3. Admin account → **Dashboard**. Non-admin account → SnackBar "This account does not have admin access.", stay on Login.

### J2 — Returning admin
Launch → **Splash** → valid admin token → **Dashboard**. (A token belonging to a non-admin is logged out → **Login**.)

### J3 — Approve or reject a new restaurant
1. **Dashboard** shows *Pending Approvals* (the card isn't clickable).
2. Rail → **Restaurants** → **Status: Pending**.
3. **Approve** → row disappears from the Pending list (status `approved`).
   or **Reject** → dialog → type a reason → **Reject** → row disappears (status `rejected`, reason stored).
4. The Dashboard numbers stay unchanged until its **Refresh** is pressed (N6).
5. The restaurant owner sees the result in the partner app's Settings (that app shows the status but not the reason).

### J4 — Verify a new rider
Rail → **Delivery** → **Verification: Unverified** → **Verify** → row disappears from that filter. (The rider app does not currently enforce verification; see `delivery_app/DELIVERY_APP_SCREEN_FLOW.md` N4.)

### J5 — Find and deactivate a user
Rail → **Users** → choose a role and/or type in **Search** (name, email or phone) → **Deactivate** on the row → status badge turns *inactive*; button becomes **Activate**.

### J6 — Review orders
Rail → **Orders** → choose a status (All, or one of the 7 statuses) → read the table. No action is possible.

### J7 — Log out
Rail → **Log out** icon (bottom) → **Login** (immediate).

---

## 6. Button / action mapping

### S1 Splash
No interactive elements.

### S2 Login (`login_screen.dart`)
| Element | Validation | Result |
|---|---|---|
| Email field (`:71-76`) | non-empty only; **no format check** | |
| Password field (`:78-84`) | non-empty; Enter = Log in | |
| **Log in** (`:86`) | form valid | `login()` → Dashboard; error or non-admin → SnackBar; spinner while sending |

No forgot password, no "show password", no sign-up link (by design).

### S3 Navigation rail
See §3.5.

### S4 Dashboard (`dashboard_home_screen.dart`)
| Element | Result |
|---|---|
| **Refresh** icon (`:23-27`) | reload stats; **the whole page is replaced by a spinner** while loading |
| *Try again* on error (`:35`) | reload |
| Pull to refresh (`:38`) | reload |
| Stat cards (`:47-81`) | display only |

Cards: **Users** — Total, Customers, Restaurant Owners, Delivery Partners, Admins. **Restaurants** — Total, Pending Approvals, Approved, Rejected. **Orders** — Active, Today's Orders, Today's Revenue, Total. **Delivery** — Online Riders, Unverified Riders, Total Riders.

### S5 Restaurants (`restaurants_screen.dart`)
| Element | Shown when | Result |
|---|---|---|
| **Refresh** icon (`:81-85`) | always | reload |
| **Status** dropdown (`:98-107`) | always | All / Pending / Approved / Rejected → reload |
| **Approve** (`:167-170`) | row is pending | approve; both buttons disabled for that row while saving; error → SnackBar |
| **Reject** (`:171-175`) | row is pending | dialog O1 |
| "—" (`:178`) | approved or rejected | **no actions** (can't reverse, suspend or re-review) |
| *Try again* (`:123`) | load failed | reload |
| Empty state (`:125-131`) | no rows | "No restaurants match this filter." |

Columns: Name, City, Approval (badge), Active (✓/✗), Accepting orders (✓/✗), Actions. **The rejection reason is not shown.**

### O1 Reject restaurant dialog (`restaurants_screen.dart:36-54`)
| Element | Result |
|---|---|
| *Reason* field (autofocus, 3 lines) | free text, **no validation** |
| **Cancel** | close, nothing happens |
| **Reject** | close; if the reason is empty, nothing happens and no message is shown; otherwise `reject()` |

### S6 Users (`users_screen.dart`)
| Element | Result |
|---|---|
| **Refresh** icon (`:55-59`) | reload |
| Role dropdown (`:70-76`) | All roles / Customer / Restaurant Owner / Delivery Partner / Admin → reload |
| Search field (`:78-89`) | after 400 ms of no typing → reload with search (name, email or phone). No clear (✕) button. |
| **Deactivate** (red) / **Activate** (green) (`:132-138`) | toggle `is_active`; disabled for that row while saving; error → SnackBar |
| *Try again* (`:105`), empty state (`:107-109`) | reload / "No users match this filter." |

Columns: Name, Email / Phone, Role, Status (active/inactive), Joined, Actions. No role change, no delete, no password reset.

### S7 Delivery (`delivery_partners_screen.dart`)
| Element | Result |
|---|---|
| **Refresh** icon (`:44-48`) | reload |
| Verification dropdown (`:61-70`) | All / Verified / Unverified → reload |
| **Verify** (green) / **Unverify** (red) (`:125-131`) | toggle `is_verified`; disabled for that row while saving; error → SnackBar |
| *Try again* (`:86`), empty state (`:88-94`) | reload / "No delivery partners match this filter." |

Columns: Name, Phone, Vehicle (type · number), Status (offline / online / on_delivery), Verified (icon), Deliveries, Rating, Actions. **The licence number is not shown**, although it is collected at rider setup and is what an admin would check (N5).

### S8 Orders (`orders_screen.dart`)
| Element | Result |
|---|---|
| **Refresh** icon (`:27-31`) | reload |
| Status dropdown (`:44-51`) | All / Placed / Accepted / Preparing / Ready for pickup / Out for delivery / Delivered / Cancelled → reload |
| *Try again* (`:67`), empty state (`:69-75`) | reload / "No orders match this filter." |

Columns: Order #, Restaurant, Customer, Status, Total, Placed. **No actions** — the file's own comment says status changes belong to the restaurant and rider apps (`orders_screen.dart:13-15`). No search, no date filter, no rider column, no order detail.

### Shared table behaviour (all four sections)
Each table is a `DataTable` inside a **horizontal** `SingleChildScrollView`, inside a `RefreshIndicator`, inside an `Expanded` (e.g. `restaurants_screen.dart:132-137`). From Flutter's layout rules:
- **⚠ confirm in a browser:** there is no vertical scroll, so with more rows than fit on screen the lower rows are cut off (an overflow) rather than scrollable (N2).
- **⚠ confirm in a browser:** `RefreshIndicator` only reacts to vertical scrolling, so pull-to-refresh doesn't fire on the tables. The app-bar **Refresh** button still works.

---

## 7. Mermaid diagrams

### 7.1 Full screen map

```mermaid
flowchart TD
    Launch(["App launch"]) --> Splash["S1 Splash<br/>/splash"]
    Splash -->|"no / invalid / non-admin session"| Login["S2 Login<br/>/login"]
    Splash -->|"admin session"| Dash
    Login -->|"Log in OK (admin) → redirect"| Dash
    Login -->|"non-admin or error · SnackBar"| Login

    subgraph Shell["S3 MainShell · navigation rail"]
        Dash["S4 Dashboard<br/>/dashboard"]
        Rest["S5 Restaurants<br/>/restaurants"]
        Users["S6 Users<br/>/users"]
        Deliv["S7 Delivery<br/>/delivery-partners"]
        Orders["S8 Orders<br/>/orders"]
    end

    Rest -->|"Reject"| RejDlg{{"O1 Reject restaurant<br/>reason"}}
    RejDlg -->|"Reject / Cancel"| Rest
    Shell -->|"rail Log out → redirect"| Login
```

All five sections are siblings: the rail moves between any two of them directly. None of them opens another screen.

### 7.2 Router redirect and role check

```mermaid
flowchart TD
    A(["Navigation or auth change"]) --> B{"authProvider.status"}
    B -->|"unknown"| C{"on /splash?"}
    C -->|"yes"| S1["stay"]
    C -->|"no"| S2["go /splash"]
    B -->|"unauthenticated"| D{"on /login?"}
    D -->|"yes"| S3["stay"]
    D -->|"no"| S4["go /login"]
    B -->|"authenticated"| E{"on /splash or /login?"}
    E -->|"yes"| S5["go /dashboard"]
    E -->|"no"| S6["stay"]

    L(["login() or session restore"]) --> R{"role == admin?"}
    R -->|"no"| X["logout · unauthenticated<br/>(login: SnackBar 'no admin access')"]
    R -->|"yes"| Y["authenticated"]
```

### 7.3 Journey: approve or reject a restaurant (J3)

```mermaid
sequenceDiagram
    actor A as Admin
    participant D as Dashboard
    participant R as Restaurants
    participant DL as Reject dialog

    A->>D: sees "Pending Approvals: n"
    A->>R: rail → Restaurants
    A->>R: Status = Pending
    alt approve
        A->>R: Approve
        R->>R: row removed (now approved)
    else reject
        A->>R: Reject
        R->>DL: showDialog
        A->>DL: type reason · Reject
        DL-->>R: pop(reason)
        R->>R: row removed (now rejected)
    end
    Note over D: counts unchanged until Dashboard Refresh
```

### 7.4 Restaurant approval states controlled here

```mermaid
flowchart LR
    P["pending<br/>(created in partner app)"] -->|"Approve"| AP["approved"]
    P -->|"Reject + reason"| RJ["rejected"]
    AP -.->|"no action available"| AP
    RJ -.->|"no action available"| RJ
```

### 7.5 Other admin toggles

```mermaid
flowchart LR
    subgraph Users
        UA["active"] -->|"Deactivate"| UI["inactive"]
        UI -->|"Activate"| UA
    end
    subgraph Riders
        RU["unverified"] -->|"Verify"| RV["verified"]
        RV -->|"Unverify"| RU
    end
```

---

## 8. Navigation issues and recommendations

Severity: **H** = data loss, lock-out or blocking, **M** = wrong behaviour or data, **L** = polish or missing feature.

| # | Sev | Issue | Evidence | Recommendation |
|---|---|---|---|---|
| N1 | **H** | **An admin can deactivate themself (or any other admin) with one click.** The signed-in admin's own account appears in the Users table (`user-admin` is seeded in `MockDb.users`) with a *Deactivate* button and no confirmation. On a real backend this could lock the only admin out. | `users_screen.dart:132-138`; `mock_db.dart` users list (`user-admin`) | Hide or disable the action for the current user; confirm before deactivating anyone; block deactivating the last admin on the server. |
| N2 | **H** | **Long tables can't be scrolled vertically (⚠ confirm in a browser).** Each `DataTable` sits in a horizontal-only scroll view inside an `Expanded`, so rows beyond the window height are cut off, and the lists load only one page (no pagination). | `restaurants_screen.dart:132-137`; same pattern in `users_screen.dart:110-115`, `delivery_partners_screen.dart:95-100`, `orders_screen.dart:76-81` | Wrap the table in a vertical scroll view as well (or use `PaginatedDataTable`), and add page controls backed by the API's pagination. |
| N3 | M | **No confirmation on any action:** Approve, Verify/Unverify, Activate/Deactivate and Log out all act on one click; there's also no success message. | `restaurants_screen.dart:167-170`; `delivery_partners_screen.dart:125-131`; `users_screen.dart:132-138`; `main_shell.dart:32-37` | Confirm destructive actions; show a short success SnackBar. |
| N4 | M | **Rejecting with an empty reason silently does nothing.** The dialog closes and the restaurant stays pending, with no message. | `restaurants_screen.dart:55` | Disable *Reject* until a reason is typed, or show a validation error inside the dialog. |
| N5 | M | **Not enough information to decide.** No detail pages: restaurants show no owner, address, FSSAI/GST or documents; riders show no licence number; rejected restaurants don't show the reason. Rows and stat cards aren't clickable. | tables in §6; no detail routes in `app_router.dart` | Add detail routes (`/restaurants/:id`, `/users/:id`, `/delivery-partners/:id`, `/orders/:id`) opened from rows; make Dashboard cards link to the matching filtered list. |
| N6 | M | **Dashboard numbers go stale.** Its stats are loaded once and kept; approving, verifying or deactivating elsewhere doesn't update them until *Refresh*. | `dashboard_provider.dart:10-20` | Invalidate `dashboardStatsProvider` after each admin action, or refresh it when the Dashboard section is opened. |
| N7 | M | **Approval decisions can't be reversed.** Approved or rejected restaurants show "—": no suspend, deactivate or re-review. | `restaurants_screen.dart:162-178` | Add *Suspend* / *Reactivate* (the `is_active` column already exists) and *Move back to pending*. |
| N8 | L | **Deep links are lost at login.** Opening `/orders` (or any section) while signed out ends on Dashboard after logging in. | `app_router.dart:39-47` | Pass the original location as a query parameter (`/login?from=/orders`) and return there after login. |
| N9 | L | **Dashboard refresh blanks the page.** `refresh()` sets a plain loading state, so all cards vanish behind a spinner. | `dashboard_provider.dart:16-19` | Keep the previous value while reloading (`AsyncValue.loading().copyWithPrevious(state)`) or use `ref.invalidateSelf()`. |
| N10 | L | **Orders is view-only with no search.** No search by order number or customer, no date range, no rider column, no admin cancel/refund. | `orders_screen.dart` | Add search, date range and an order detail page; decide which admin interventions (cancel, refund, reassign rider) the new backend should support. |
| N11 | L | **Users search can show out-of-order results.** Each debounced search starts a new request without cancelling the previous one, so a slow earlier response can overwrite a newer one. The field has no clear button. | `users_screen.dart:87`; `admin_users_provider.dart:79-94` | Ignore responses for an outdated search term; add a ✕ button. |
| N12 | L | **Login email has no format check; no forgot-password flow.** | `login_screen.dart:74` | Add an email check and a password-reset path (or document that resets are done in the database). |
| N13 | L | **Layout is desktop-only.** The rail is always fully expanded and the tables are wide; the project also has Android/iOS folders, where this layout will be cramped. | `main_shell.dart:21-27` | Collapse the rail (or switch to a drawer) below a width breakpoint. |
| N14 | L | **No 404 page; logout keeps filters.** Unknown URLs show go_router's default error page with no way back; section state (filters, search) survives logout. | `app_router.dart` (no `errorBuilder`); providers in Appendix B | Add an `errorBuilder` with a link to Dashboard; invalidate section providers on logout. |
| N15 | L | **Minor:** the Reject dialog's `TextEditingController` is never disposed. | `restaurants_screen.dart:35` | Dispose it after the dialog closes. |

---

## Appendix A — Data dependencies per screen (backend contract)

Original endpoints come from the deleted `core/constants/api_constants.dart` (as of commit `e076c9d^`). Today every method is served by `core/mock/mock_db.dart`.

| Screen / trigger | Datasource method | Original endpoint | Sent | Received |
|---|---|---|---|---|
| Login | `AuthRemoteDataSource.login` | `POST /auth/login/` | `email, password` | `{user (incl. role), access, refresh}` |
| App start | `.getCurrentUser` | `GET /auth/me/` | — | `UserModel` (`role` must be `admin`) |
| Log out | `.logout` | `POST /auth/logout/` | `refresh` | — |
| Dashboard | `DashboardRemoteDataSource.getStats` | `GET /dashboard/stats/` | — | `{users{total, customer, restaurant_owner, delivery_partner, admin}, restaurants{total, pending, approved, rejected}, orders{active, today_count, today_revenue, total}, delivery{online, unverified, total}}` |
| Restaurants | `RestaurantAdminRemoteDataSource.getRestaurants` | `GET /restaurants/admin/all/` | `approval_status?` | `RestaurantAdminModel[]` (`name, city, approval_status, is_active, is_accepting_orders, rejection_reason`) |
| Approve | `.approve` | `POST /restaurants/{id}/approve/` | — | `RestaurantAdminModel` |
| Reject | `.reject` | `POST /restaurants/{id}/reject/` | `reason` | `RestaurantAdminModel` |
| Users | `AdminUsersRemoteDataSource.getUsers` | `GET /auth/admin/users/` | `role?, search?` | `AdminUserModel[]` (`full_name, email, phone_number, role, is_active, created_at`) |
| Activate / Deactivate | `.setActive` | `PATCH /auth/admin/users/{id}/status/` | `is_active` | `AdminUserModel` |
| Delivery | `DeliveryPartnerAdminRemoteDataSource.getPartners` | `GET /delivery/admin/partners/` | `is_verified?` | `DeliveryPartnerAdminModel[]` (`full_name, phone_number, vehicle_type, vehicle_number, status, is_verified, total_deliveries, rating_avg`) |
| Verify / Unverify | `.setVerified` | `POST /delivery/admin/partners/{id}/verify/` | `is_verified` | `DeliveryPartnerAdminModel` |
| Orders | `AdminOrderRemoteDataSource.getOrders` | `GET /orders/admin/all/` | `status?` | `AdminOrderModel[]` (`order_number, restaurant_name, customer_name, status, total_amount, created_at`) |

Defined in the old constants but **never called**: `pendingApprovalRestaurants`, `tokenRefresh` (was used by the removed auth interceptor), and device register/unregister (removed push notifications). All list calls ask for one page only.

**Mock-data behaviour:** any email/password signs in as the seeded admin (`admin@garuda.app`), so the non-admin path can't currently be reached. The admin's data is separate from the other three apps' in-memory data, so actions here (e.g. approving a restaurant) are not seen in those apps while running on mocks.

---

## Appendix B — Shared state that crosses screens

All providers are global and **not** auto-disposed; with `indexedStack` each section keeps its state for the whole session.

| Provider | Used by | Effect |
|---|---|---|
| `authProvider` | Router, Login, rail Log out | drives every redirect; holds the role check |
| `dashboardStatsProvider` | Dashboard | loaded once; not refreshed by actions in other sections (N6) |
| `restaurantAdminListProvider` | Restaurants | filter + rows; approve/reject update or drop the row in place |
| `adminUsersListProvider` | Users | role filter, search, rows |
| `deliveryPartnerAdminListProvider` | Delivery | filter + rows; verify/unverify update or drop the row |
| `adminOrderListProvider` | Orders | status filter + rows |
