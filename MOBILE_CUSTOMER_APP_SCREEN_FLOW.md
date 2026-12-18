# Customer Mobile App — Screen Flow & Navigation Map

**App:** Garuda (`mobile/`, Dart package `foodapp_customer`)
**Audience:** developers redesigning the backend and/or the frontend architecture.
**Method:** every statement below was verified by reading the source in `mobile/lib/`. Paths are relative to `mobile/lib/`; `file:line` points at the code. Behaviour that depends on the current in-memory mock data layer (the app no longer calls Django) is labelled **mock**. Where the code's runtime effect could not be confirmed without running it, the document says so instead of guessing.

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
9. [Appendix A: data each screen needs](#9-appendix-a-data-each-screen-needs)
10. [Appendix B: code that exists but no screen uses](#10-appendix-b-code-that-exists-but-no-screen-uses)

---

## 1. Application overview

| Item | Value | Source |
|---|---|---|
| Purpose | Customer food ordering: sign in with phone + OTP, browse and filter restaurants, view menus, customise dishes, keep a single-restaurant cart, check out with an address and payment method, track orders live, cancel or review orders, manage profile, addresses and favourites. | — |
| Entry point | `main()` → `ProviderScope` → `FoodApp` | `main.dart`, `app.dart` |
| App name | `Garuda` (tagline "Good Food. Fast. For You.") | `core/constants/app_constants.dart` |
| Router | **GoRouter** via `MaterialApp.router`, provided by Riverpod `goRouterProvider` | `core/router/app_router.dart` |
| State | **Riverpod** (`Notifier`, `FamilyNotifier`, `FutureProvider(.family)`) | `features/*/presentation/providers/` |
| Initial route | `/splash` | `app_router.dart:42` |
| Auth model | Phone number + 6-digit OTP. No password. An unknown number becomes a new account after OTP, and must give a name. | `phone_entry_screen.dart:14-15`, `otp_verify_screen.dart:107-121` |
| Roles | Customer only. The router does not check the role. | `app_router.dart:44-59` |
| Cart | Client-side only (`cartProvider`), single-restaurant rule, **not persisted** (lost on app restart) | `features/cart/presentation/providers/cart_provider.dart` |
| Live updates | Polling every **15 s** (`AppConstants.orderPollInterval`) for the order list and active order detail | `order_list_provider.dart:77-80`, `order_detail_provider.dart:22-33` |
| Data layer | **mock**: in-memory `core/mock/mock_db.dart`. Datasources keep the original API method signatures. | `features/*/data/datasources/` |

### Feature modules

| Module | Screens | Key providers |
|---|---|---|
| `splash` | SplashScreen | — |
| `auth` | PhoneEntryScreen, OtpVerifyScreen | `authProvider` |
| `home` | HomeScreen | `restaurantListProvider`, `restaurantCategoriesProvider` |
| `restaurants` | RestaurantListScreen, RestaurantDetailScreen, FavoritesScreen | `restaurantListProvider`, `restaurantDetailProvider(id)`, `favoritesProvider` |
| `menu` | FoodDetailsScreen | `restaurantMenuProvider(id)`, `foodSelectionProvider(food)`, `foodReviewsProvider(foodId)` |
| `cart` | CartScreen | `cartProvider` |
| `checkout` | CheckoutScreen, AddAddressScreen | `checkoutProvider`, `addressListProvider` |
| `orders` | OrderListScreen, OrderDetailScreen | `orderListProvider`, `orderDetailProvider(id)` |
| `profile` | ProfileScreen, EditProfileScreen, AddressListScreen | `authProvider`, `addressListProvider` |

---

## 2. Screen inventory

There are **15 page screens**, **1 modal bottom sheet** and **5 confirmation dialogs**.

| # | Screen | Route | How it is shown | File | Purpose |
|---|---|---|---|---|---|
| S1 | SplashScreen | `/splash` | Initial GoRoute | `features/splash/presentation/screens/splash_screen.dart` | Animated logo while the session is restored. No navigation code of its own; the router redirect moves the user on. |
| S2 | PhoneEntryScreen | `/phone-entry` | GoRoute (redirect target) | `features/auth/presentation/screens/phone_entry_screen.dart` | Enter a mobile number and request an OTP. |
| S3 | OtpVerifyScreen | `/otp-verify` (**`extra` map required**) | `context.push` | `features/auth/presentation/screens/otp_verify_screen.dart` | Enter the 6-digit OTP; new users also enter their full name. Resend OTP. |
| S4 | MainShell | — (wraps the 4 tabs) | `StatefulShellRoute.indexedStack` | `core/router/main_shell.dart` | Bottom navigation: Home, Orders, Cart (with item-count badge), Profile. |
| S5 | HomeScreen | `/home` | Tab 0 | `features/home/presentation/screens/home_screen.dart` | Greeting, search entry, veg filter, promo carousel, quick actions, category chips, top 8 restaurants. |
| S6 | OrderListScreen | `/orders` | Tab 1 | `features/orders/presentation/screens/order_list_screen.dart` | "My Orders" list, paginated, polls every 15 s. |
| S7 | CartScreen | `/cart` | Tab 2 | `features/cart/presentation/screens/cart_screen.dart` | Cart lines, quantity controls, bill summary, clear, proceed to checkout. |
| S8 | ProfileScreen | `/profile` | Tab 3 | `features/profile/presentation/screens/profile_screen.dart` | User header plus a menu: edit profile, addresses, orders, favourites, log out. |
| S9 | RestaurantListScreen | `/restaurants` (optional `extra`) | `context.push` | `features/restaurants/presentation/screens/restaurant_list_screen.dart` | Search, veg toggle, open-now filter, sort sheet, category chips, infinite list. |
| S10 | RestaurantDetailScreen | `/restaurants/:id` | `context.push` | `features/restaurants/presentation/screens/restaurant_detail_screen.dart` | Restaurant header, favourite heart, closed banner, menu tabs, veg filter, food grid, "View Cart" bar. |
| S11 | FoodDetailsScreen | `/food-details` (**`extra` map with a `FoodModel` required**) | `context.push` | `features/menu/presentation/screens/food_details_screen.dart` | Dish details, variant and add-on selection, notes, reviews (read-only), quantity, Add to cart. |
| S12 | CheckoutScreen | `/checkout` | `context.push` | `features/checkout/presentation/screens/checkout_screen.dart` | Choose an address, payment method and note, see the bill, place the order. |
| S13 | AddAddressScreen | `/checkout/add-address` | `context.push` (from Checkout **and** Address List) | `features/checkout/presentation/screens/add_address_screen.dart` | New address form. |
| S14 | OrderDetailScreen | `/orders/:id` | `context.push` / `context.pushReplacement` | `features/orders/presentation/screens/order_detail_screen.dart` | Live status timeline, route illustration, delivery partner, items, bill, cancel, review. |
| S15 | EditProfileScreen | `/profile/edit` | `context.push` | `features/profile/presentation/screens/edit_profile_screen.dart` | Edit name and phone. |
| S16 | AddressListScreen | `/profile/addresses` | `context.push` | `features/profile/presentation/screens/address_list_screen.dart` | List, set default and delete addresses; add new. |
| S17 | FavoritesScreen | `/favorites` | `context.push` | `features/restaurants/presentation/screens/favorites_screen.dart` | Favourite restaurants; un-favourite. |
| M1 | Restaurant sort sheet | — | `showModalBottomSheet<RestaurantSort>` | `features/restaurants/presentation/widgets/restaurant_sort_sheet.dart:43` | Relevance / Rating: High to low / Delivery time / Distance. |
| D1 | "Start a new cart?" | — | `showDialog<bool>` | `food_details_screen.dart:48-60` | Adding from a different restaurant clears the cart. |
| D2 | "Clear cart?" | — | `showDialog<bool>` | `cart_screen.dart:95-108` | Confirm clearing the cart. |
| D3 | "Cancel order?" | — | `showDialog<bool>` | `order_detail_screen.dart:47-58` | Confirm order cancellation. |
| D4 | "Delete address?" | — | `showDialog<bool>` | `address_list_screen.dart:15-27` | Confirm address deletion. |
| D5 | "Log out?" | — | `showDialog<bool>` | `profile_screen.dart:15-26` | Confirm log out. |

The app has **no** drawers, `Navigator.pushNamed` calls, `PopScope`/`WillPopScope` handlers, or bottom sheets other than M1.

---

## 3. Navigation architecture

### 3.1 Route table (`app_router.dart`, `route_paths.dart`)

| Path | Constant | Builder | In shell? | Arguments |
|---|---|---|---|---|
| `/splash` | `RoutePaths.splash` | `SplashScreen` | No | — |
| `/phone-entry` | `RoutePaths.phoneEntry` | `PhoneEntryScreen` | No | — |
| `/otp-verify` | `RoutePaths.otpVerify` | `OtpVerifyScreen(phoneNumber, isNewUser)` | No | `extra: {'phoneNumber': String, 'isNewUser': bool}`, **hard cast, required** |
| `/home` | `RoutePaths.home` | `HomeScreen` | Branch 0 | — |
| `/orders` | `RoutePaths.orders` | `OrderListScreen` | Branch 1 | — |
| `/cart` | `RoutePaths.cart` | `CartScreen` | Branch 2 | — |
| `/profile` | `RoutePaths.profile` | `ProfileScreen` | Branch 3 | — |
| `/restaurants` | `RoutePaths.restaurants` | `RestaurantListScreen(initialSearch?, initialCategory?)` | No | `extra` optional (`Map?`). **No caller passes it** (see §8 N11). |
| `/restaurants/:id` | `RoutePaths.restaurantDetail(id)` | `RestaurantDetailScreen(restaurantId)` | No | path param `id` |
| `/food-details` | `RoutePaths.foodDetails` | `FoodDetailsScreen(food, restaurantId, restaurantName)` | No | `extra: {'food': FoodModel, 'restaurantId': String, 'restaurantName': String}`, **required** |
| `/checkout` | `RoutePaths.checkout` | `CheckoutScreen` | No | — |
| `/checkout/add-address` | `RoutePaths.addAddress` | `AddAddressScreen` | No | — (declared as a flat path, not a nested child route) |
| `/orders/:id` | `RoutePaths.orderDetail(id)` | `OrderDetailScreen(orderId)` | No | path param `id` |
| `/profile/edit` | `RoutePaths.editProfile` | `EditProfileScreen` | No | — |
| `/profile/addresses` | `RoutePaths.addressList` | `AddressListScreen` | No | — |
| `/favorites` | `RoutePaths.favorites` | `FavoritesScreen` | No | — |

All non-tab routes are top-level routes **outside** the shell, so they render full-screen without the bottom navigation bar.

### 3.2 Navigation methods in use

| Method | Used for | Locations |
|---|---|---|
| Global `redirect` + `refreshListenable` | Splash → auth → home transitions on auth status change | `app_router.dart:28-35, 44-59` |
| `context.push(path)` | Almost every forward navigation. **Most call sites use string literals** (`'/restaurants'`, `'/checkout'`, …) rather than `RoutePaths` constants. | see §6 |
| `context.push(path, extra: …)` | OTP screen, Food Details | `phone_entry_screen.dart:41`, `restaurant_detail_screen.dart:28-35` |
| `context.pushReplacement('/orders/:id')` | Checkout → Order Detail after placing an order | `checkout_screen.dart:23` |
| `context.go(path)` | Restaurant Detail "View Cart" bar → `/cart`; Profile log out → `/phone-entry` | `restaurant_detail_screen.dart:62`, `profile_screen.dart:29` |
| `navigationShell.goBranch(i, initialLocation: i == current)` | Bottom tabs; re-tapping the active tab resets it to its root | `main_shell.dart:21-24` |
| `Navigator.of(context).pop()` | Close Food Details, Add Address, Edit Profile after success | `food_details_screen.dart:44,66`, `add_address_screen.dart:65`, `edit_profile_screen.dart:48` |
| `showDialog<bool>` | D1–D5 | §2 |
| `showModalBottomSheet<RestaurantSort>` | Sort sheet (M1) | `restaurant_sort_sheet.dart:43` |
| `ScaffoldMessenger.showSnackBar` | Feedback and **placeholder actions** (Notifications, Offers, Call, Message) | §6 |
| In-page tab state (`setState`) | Restaurant Detail menu tabs and veg filter chips. These are not routes. | `restaurant_detail_screen.dart:111-112, 260, 296` |

### 3.3 Redirect guard (`app_router.dart:44-59`)

| # | Condition | Result |
|---|---|---|
| 1 | `authState.status == unknown` (session restore in progress) | → `/splash` (stay if already there) |
| 2 | `unauthenticated` | `/phone-entry` and `/otp-verify` allowed; anything else → `/phone-entry` |
| 3 | `authenticated` and on `/splash`, `/phone-entry` or `/otp-verify` | → `/home` |
| 4 | otherwise | no redirect |

- `GoRouterRefreshNotifier` re-runs this only when `authProvider.status` changes (`app_router.dart:31-33`).
- **There is no role check and no profile-completeness check.** Any authenticated session reaches every route.
- Every non-auth route requires authentication. There is no guest browsing.

### 3.4 Session restore at launch (`auth_provider.dart`)

- `AuthNotifier.build()` calls `_restoreSession()` and returns `unknown`.
- `_restoreSession()` reads the access token from `flutter_secure_storage`:
  - **No token:** state becomes `unauthenticated`, and the redirect sends the user to Phone Entry.
  - **Token present:** `getCurrentUser()` runs. On success the state becomes `authenticated` (redirect to Home). On failure storage is cleared and the state becomes `unauthenticated`.
- Tokens persist across launches, so a returning user goes Splash → Home.

---

## 4. Complete screen redirection map

"Redirect" = moved by the router guard, not by code on the screen.

| From | Trigger | Condition | To | Mechanism |
|---|---|---|---|---|
| App launch | — | — | `/splash` | `initialLocation` |
| `/splash` | session restored | no / invalid token | `/phone-entry` | redirect rule 2 |
| `/splash` | session restored | valid token | `/home` | redirect rule 3 |
| `/phone-entry` | **Continue** / Enter key | phone valid + OTP request OK | `/otp-verify` (pushed, `extra` = phone + isNewUser) | `context.push` |
| `/phone-entry` | Continue | invalid phone / request fails | stays (field error / SnackBar) | — |
| `/otp-verify` | AppBar back / system back | — | `/phone-entry` | pop |
| `/otp-verify` | **Resend OTP** | — | stays; SnackBar "A new OTP has been sent." or the error | — |
| `/otp-verify` | **Verify & Continue** / Enter in name field | form valid + verify OK | `/home` | auth becomes authenticated → redirect rule 3 |
| `/otp-verify` | Verify & Continue | invalid / verify fails | stays (field errors / SnackBar) | — |
| Shell | tap another tab | — | that tab, previous state kept | `goBranch(i)` |
| Shell | tap the active tab | — | that tab's root | `goBranch(i, initialLocation: true)` |
| `/home` | location pill "Karaikal ▾" | — | `/profile` via `context.push` | see §8 N3 |
| `/home` | bell icon | — | stays; SnackBar "No new notifications" | placeholder |
| `/home` | search bar (tap) | — | `/restaurants` | `context.push` |
| `/home` | Veg / Non-veg toggle | — | stays; filters the home list | `updateFilters` |
| `/home` | promo carousel | — | not tappable (auto-advances every 4 s) | — |
| `/home` | Quick action **Offers** | — | stays; SnackBar "Offers are coming soon to Garuda" | placeholder |
| `/home` | Quick actions **Fast Delivery / Near Me / Popular** | — | `/restaurants` (**all three identical, no filter applied**) | `context.push` |
| `/home` | category chip | — | stays; toggles the category filter on the home list | `updateFilters` |
| `/home` | **See all** | — | `/restaurants` | `context.push` |
| `/home` | restaurant card | — | `/restaurants/:id` | `context.push` |
| `/home` | card heart | — | stays; toggles favourite (optimistic) | `toggleFavorite` |
| `/restaurants` | restaurant card | — | `/restaurants/:id` | `context.push` |
| `/restaurants` | **Sort** chip | — | M1 sort sheet → back with the chosen sort | `showModalBottomSheet` |
| `/restaurants` | search, ✕ clear, veg toggle, Open now, category chip, heart, scroll to end | — | stays (filters / paginates) | — |
| `/restaurants` | back | — | previous screen (Home or the pushing tab) | pop |
| `/restaurants/:id` | food tile / **ADD** button | — | `/food-details` (`extra` = food, restaurantId, restaurantName) | `context.push` |
| `/restaurants/:id` | **View Cart** bottom bar | cart non-empty **and** belongs to this restaurant | `/cart` tab, **whole stack replaced** | `context.go('/cart')` |
| `/restaurants/:id` | heart, menu tab, veg chips | — | stays | `setState` / `setFavorite` |
| `/restaurants/:id` | back | — | previous screen | pop |
| `/food-details` | **Add — ₹x** | `food.isOrderable`, cart empty or same restaurant | previous screen (pop) + SnackBar "<name> added to cart" | `Navigator.pop` |
| `/food-details` | Add | cart holds a **different** restaurant | D1 "Start a new cart?" | `showDialog` |
| D1 | **Start new cart** | — | cart cleared, item added → pop Food Details + SnackBar | — |
| D1 | **Cancel** / dismiss | — | stays on Food Details, cart unchanged | — |
| `/food-details` | back | — | previous screen, nothing added | pop |
| `/cart` | **Clear** (AppBar) | cart non-empty | D2 → **Clear** empties the cart / **Cancel** | `showDialog` |
| `/cart` | **Proceed to checkout** | cart non-empty | `/checkout` | `context.push('/checkout')` |
| `/checkout` | **+ Add new** / **Add delivery address** | — | `/checkout/add-address` | `context.push` |
| `/checkout` | **Place order** | address selected **and** cart non-empty | `/orders/:newId`, **replacing** Checkout | `context.pushReplacement` |
| `/checkout` | Place order | order creation fails | stays; SnackBar | — |
| `/checkout` | back | — | `/cart` | pop |
| `/checkout/add-address` | **Save address** | form valid + create OK | previous screen (Checkout **or** Address List), with the new address selected | `Navigator.pop` |
| `/checkout/add-address` | back | — | previous screen, nothing saved | pop |
| `/orders` | order card | — | `/orders/:id` | `context.push` |
| `/orders/:id` | **Cancel order** | status `placed` or `accepted` | D3 → **Yes, cancel** cancels + SnackBar / **No** | `showDialog` |
| `/orders/:id` | review **Submit** | status `delivered`, ≥1 restaurant star | stays; card becomes "Review submitted" | — |
| `/orders/:id` | partner **call** / **chat** icons | partner assigned | stays; SnackBar "Calling <name>..." / "Messaging is coming soon" | placeholder |
| `/orders/:id` | back | — | previous screen (Orders tab, or Cart if reached from Checkout) | pop |
| `/profile` | **Edit profile** | — | `/profile/edit` | `context.push` |
| `/profile` | **My addresses** | — | `/profile/addresses` | `context.push` |
| `/profile` | **My orders** | — | `/orders` via `context.push` | see §8 N3 |
| `/profile` | **My favorites** | — | `/favorites` | `context.push(RoutePaths.favorites)` |
| `/profile` | **Log out** | — | D5 → **Log out**: `logout()` then `context.go('/phone-entry')` / **Cancel** | `showDialog` |
| `/profile/edit` | **Save changes** | form valid + update OK | `/profile` (pop) + SnackBar "Profile updated" | `Navigator.pop` |
| `/profile/addresses` | AppBar **+** / FAB **Add address** | — | `/checkout/add-address` | `context.push` |
| `/profile/addresses` | address tile | — | stays; sets it as the default | `setDefault` |
| `/profile/addresses` | delete icon | — | D4 → **Delete** removes it / **Cancel** | `showDialog` |
| `/favorites` | restaurant card | — | `/restaurants/:id` | `context.push` |
| `/favorites` | heart | — | stays; un-favourites and reloads the list | `setFavorite(false)` + `invalidate` |

---

## 5. User journey flows

### J1 — First launch, new user: sign up and reach Home

1. **Splash** → no token → redirect to **Phone Entry**.
2. Enter a number (validator `^\+?[1-9]\d{7,14}$`) → **Continue** → `requestOtp` returns `isNewUser` → push **OTP Verify** with `{phoneNumber, isNewUser: true}`.
3. Enter the 6-digit OTP **and** full name (the name field only appears for new users) → **Verify & Continue**.
4. Tokens are saved and auth becomes authenticated → redirect to **Home**.

> **mock:** any number other than the seeded `+919876543210` is "new". Any 6 digits verify.

### J2 — Returning user

- **Cold start with a stored token:** Splash → Home.
- **After logging out:** Phone Entry → (known number, so no name field) OTP → Home.

### J3 — Browse → configure dish → cart → checkout → track (the core ordering flow)

1. **Home**: tap a restaurant card, or search / See all / quick action → **Restaurant List** → tap a card.
2. **Restaurant Detail**:
   - Menu tabs: "Recommended", "Bestsellers" (only if any), then one per category. Veg / Non-Veg / All chips filter the grid.
   - Tap a dish or **ADD**. ADD is hidden for unorderable dishes, but **the tile itself is still tappable**.
3. **Food Details**:
   - Pick a variant (radio; out-of-stock variants are disabled).
   - Add-ons: +/− up to each add-on's `maxQuantity`.
   - Special instructions; quantity 1–20.
   - **Add — ₹total**.
   - If the cart is from another restaurant: D1 → **Start new cart**.
   - The screen pops back to Restaurant Detail with a SnackBar. The **View Cart** bar appears at the bottom.
4. **View Cart** (`context.go('/cart')`) or the **Cart** tab → **Cart**: adjust quantities (− at quantity 1 removes the line) → **Proceed to checkout**.
5. **Checkout**:
   - The selected address defaults to: the last one chosen in this session, then the default address, then the first address.
   - Choose Cash on Delivery / Pay Online, add an optional note.
   - **Place order**.
   - The cart is cleared and Checkout is replaced by **Order Detail** (`/orders/:id`).
6. **Order Detail** polls every 15 s while the order is active:
   - The timeline updates.
   - At `out_for_delivery` a static route illustration appears.
   - When a partner is assigned, the partner card shows (its call/chat buttons are placeholders).
7. Back → **Cart** tab (now empty).

> "Pay Online" only sets `payment_method: online`. **There is no payment step or gateway screen** (§8 N8).

### J4 — First order with no saved address

Checkout shows "You have no saved addresses yet." → **Add delivery address** → **Add Address**:
- Pick a label chip: Home / Work / Other.
- Fill in line 1, line 2 (optional), city, state and pincode (4–10 digits).
- **Save address**.

The new address is auto-selected and you return to Checkout → **Place order** is now enabled.

### J5 — Track / cancel an existing order

**Orders** tab → order card → **Order Detail**:
- Status is `placed` or `accepted` → **Cancel order** → D3 → **Yes, cancel** → status Cancelled, SnackBar, polling stops.

### J6 — Rate a delivered order

**Order Detail** for a delivered order → "Rate your order":
- Food & restaurant stars (required).
- Delivery stars (only shown if a partner was assigned).
- Optional comment → **Submit** → "Review submitted".

### J7 — Favourites

- Heart on any restaurant card (Home / List) or the Restaurant Detail AppBar.
- **Profile → My favorites** lists them. Tap a card → Restaurant Detail; tap the heart → removed.

### J8 — Manage profile and addresses

- **Profile → Edit profile** → name (required) and phone (same validator as login) → **Save changes** → pops back with a SnackBar.
- **Profile → My addresses**:
  - Tap a tile to make it the default.
  - Trash icon → D4 to delete.
  - **+** / **Add address** → Add Address (shared with Checkout) → pops back here.

### J9 — Log out

**Profile → Log out** → D5 → **Log out** → tokens cleared → `context.go('/phone-entry')` (the redirect would also send the user there).

---

## 6. Button / action mapping

Legend: **Nav** = navigates · **State** = changes data, stays on screen · **UI** = local only · **Stub** = placeholder SnackBar, no real feature.

### 6.1 S1 Splash — `splash_screen.dart`
No interactive elements. Leaving the screen is entirely driven by the redirect.

### 6.2 S2 Phone Entry — `phone_entry_screen.dart`

| Element | Validation | Action | Result |
|---|---|---|---|
| Mobile number field (autofocus, hint `+919876543210`) | `Validators.phone`: required, `^\+?[1-9]\d{7,14}$` | Enter → submit | — |
| **Continue** | form valid | `authProvider.requestOtp(phone)` → `context.push('/otp-verify', extra: {...})` | **Nav**; SnackBar on error |
| Terms text | — | not tappable | — |

### 6.3 S3 OTP Verify — `otp_verify_screen.dart`

| Element | Validation | Action | Result |
|---|---|---|---|
| AppBar back | — | pop | **Nav** → Phone Entry |
| OTP field (6, numeric, centred) | `Validators.otp`: required, exactly 6 digits | — | — |
| **Resend OTP** | — | `requestOtp(phone)` (button shows "Sending..." and is disabled meanwhile) | **State**; SnackBar |
| Full name (only if `isNewUser`) | required | Enter → submit | — |
| **Verify & Continue** | form valid | `authProvider.verifyOtp(phone, otp, fullName?)` | **Nav** → Home via redirect; SnackBar on error |

There is no resend cooldown timer and no paste/auto-read of the OTP.

### 6.4 S4 MainShell — `main_shell.dart`

| Tab | Icon | Label | Route | Notes |
|---|---|---|---|---|
| 0 | home | Home | `/home` | — |
| 1 | receipt_long | Orders | `/orders` | — |
| 2 | shopping_cart + **badge** | Cart | `/cart` | Badge shows the total item quantity when > 0 |
| 3 | person | Profile | `/profile` | — |

### 6.5 S5 Home — `home_screen.dart`

| Element | Line | Action | Result |
|---|---|---|---|
| Location pill "Karaikal ▾" (hard-coded city) | 61-73 | `context.push('/profile')` | **Nav** (§8 N3, N4) |
| Bell icon | 76-80 | SnackBar "No new notifications" | **Stub** |
| Greeting "Hey <first name>, good food. fast. for you." | 90 | — | — |
| Search bar (fake field) | 99-100 | `context.push('/restaurants')` | **Nav**; the typed search is not carried over |
| Veg toggle (Veg / Non-veg segments; tap again to clear) | 129 | `updateFilters(vegFilter)` | **State** |
| Promo carousel (3 banners, auto-advances every 4 s) | 137 | — | not tappable |
| Quick action **Offers** | 145-147 | SnackBar "Offers are coming soon to Garuda" | **Stub** |
| Quick actions **Fast Delivery / Near Me / Popular** | 142-144 | `context.push('/restaurants')` | **Nav**, no filter applied (§8 N5) |
| Category chips ("What's on your mind?") | 160-164 | toggle `category` filter | **State** (filters the home list, does not navigate) |
| **See all** | 174-176 | `context.push('/restaurants')` | **Nav** |
| Restaurant card (first 8) | 216-218 | `context.push('/restaurants/:id')` | **Nav** |
| Card heart | 219 | `restaurantListProvider.toggleFavorite(id)` | **State** (optimistic) |
| Pull to refresh | 48-51 | invalidate categories + refresh list | **State** |
| **Try again** (error) | 198 | refresh list | **State** |

### 6.6 S9 Restaurant List — `restaurant_list_screen.dart`

| Element | Action | Result |
|---|---|---|
| Search field | 400 ms debounce → `updateFilters(search)` | **State** |
| ✕ in search (when text present) | clear + `updateFilters(search: '')` | **State** |
| Veg toggle | `updateFilters(vegFilter)` | **State** |
| **Open now** FilterChip | `updateFilters(onlyOpen)` | **State** |
| **Sort** ActionChip | opens M1; the label shows the chosen sort | **UI**. The sort is client-side and only covers loaded pages (`restaurant_sort_sheet.dart:23-25`). |
| Category ChoiceChips | `updateFilters(category)` | **State** |
| Scroll near the end (200 px) | `loadNextPage()` | **State** (pagination) |
| Restaurant card | `context.push('/restaurants/:id')` | **Nav** |
| Heart | `toggleFavorite` | **State** |
| Pull to refresh / **Try again** | `refresh()` | **State** |
| Empty state | "No restaurants found — Try adjusting your search or filters." | — |

### 6.7 M1 Sort sheet — `restaurant_sort_sheet.dart`
Radio list: **Relevance**, **Rating: High to low**, **Delivery time**, **Distance**. Selecting one pops with that value. Dismissing returns `null` and the sort is unchanged.

### 6.8 S10 Restaurant Detail — `restaurant_detail_screen.dart`

| Element | Shown when | Action | Result |
|---|---|---|---|
| AppBar back | always | pop | **Nav** |
| Heart (AppBar) | always | local optimistic toggle + `setFavorite` | **State** (local to this screen; §8 N12) |
| Closed banner | `!restaurant.isOpen` | "…cannot place an order." | display only (**not enforced**; §8 N7) |
| Menu tab labels | menu loaded | `setState(_selectedTab)` | **UI** |
| All / Veg / Non-Veg chips | menu loaded | `setState(_vegFilter)` | **UI** |
| Food tile | always (even when unavailable) | `context.push('/food-details', extra)` | **Nav** |
| **ADD** on tile | `food.isOrderable` | same as tile | **Nav** |
| **View Cart** bar ("N Items • ₹x") | cart non-empty **and** `cart.restaurantId == this id` | `context.go('/cart')` | **Nav** (replaces the stack) |
| **Try again** (detail or menu error) | error | invalidate provider | **State** |

### 6.9 S11 Food Details — `food_details_screen.dart`

| Element | Rule | Action |
|---|---|---|
| Variant radios ("Choose an option") | shown if the dish has variants; disabled + "Out of stock" if not orderable; default pre-selected | `selectVariant` |
| Add-on −/+ | − disabled at 0; + disabled at `maxQuantity`; unavailable add-ons are dimmed | `setAddonQuantity` |
| Special instructions | free text | `setNotes` |
| Ratings & Reviews | read-only list ("No reviews yet — be the first to rate this dish.") | — (**no way to write a dish review**; §10) |
| Quantity −/+ | range 1–20 | `decrement/incrementQuantity` |
| **Add — ₹total** | disabled if `!food.isOrderable` | `cartProvider.addItem` → pop + SnackBar, or D1 |
| D1 **Start new cart** / **Cancel** | — | `clear()` + `addItem` + pop / stay |

Price: a selected variant uses `variant.price + GST` (no discount re-applied); otherwise `pricing.finalPrice`. Add-ons are added on top, then multiplied by quantity (`food_selection_provider.dart:31-51`).

### 6.10 S7 Cart — `cart_screen.dart`, `widgets/cart_item_tile.dart`

| Element | Shown when | Action | Result |
|---|---|---|---|
| **Clear** (AppBar) | cart non-empty | D2 → `clear()` | **State** |
| "Ordering from <restaurant>" | cart non-empty | — | display |
| Line − | always | quantity > 1 → decrement; quantity 1 → **remove line (no confirm)** | **State** |
| Line + | always | increment (**no upper limit**, unlike the 1–20 limit on Food Details) | **State** |
| Bill summary | cart non-empty | — | display |
| **Proceed to checkout** | cart non-empty | `context.push('/checkout')` | **Nav** |
| Empty state | cart empty | "Your cart is empty — Browse restaurants…" (**no button**) | dead end (§8 N2) |

### 6.11 S12 Checkout — `checkout_screen.dart`

| Element | Action | Result |
|---|---|---|
| **+ Add new** | `context.push('/checkout/add-address')` | **Nav** |
| **Add delivery address** (no addresses) | same | **Nav** |
| Address tile | `selectAddress(id)` (session-only selection) | **State** |
| Payment radios: **Cash on Delivery**, **Pay Online** | `setPaymentMethod` | **State** |
| Note to restaurant | `setNotes` | **State** |
| Bill summary | display | — |
| **Place order** | enabled only if an address is selected and the cart is non-empty → `placeOrder` → `pushReplacement('/orders/:id')` | **Nav**; SnackBar on error |

### 6.12 S13 Add Address — `add_address_screen.dart`

| Field | Validation |
|---|---|
| Label chips Home / Work / Other (default Home) | — |
| Address line 1 | required |
| Address line 2 | optional |
| City | required |
| State | required |
| Pincode | `^\d{4,10}$` |

**Save address** → `createAddress` (latitude and longitude are always `0`, `add_address_screen.dart:60-61`) → pop. SnackBar on error.

### 6.13 S6 Order List — `order_list_screen.dart`

| Element | Action | Result |
|---|---|---|
| Order card | `context.push('/orders/:id')` | **Nav** |
| Scroll near the end | `loadNextPage()` | **State** |
| Pull to refresh / **Try again** | `refresh()` | **State** |
| Auto-refresh | every 15 s (page 1) | **State** |
| Empty state | "No orders yet — …" (no button) | — |

### 6.14 S14 Order Detail — `order_detail_screen.dart`

| Section / element | Shown when | Action |
|---|---|---|
| Header: restaurant, `#orderNumber`, date | always | — |
| Route illustration (static drawing, no map) | status `out_for_delivery` | — |
| Status timeline (or "This order was cancelled.") | always | — |
| Delivery partner card: **call** icon → SnackBar "Calling <name>..." (or "No phone number on file"); **chat** icon → "Messaging is coming soon" | `deliveryPartnerName != null` | **Stub** |
| Delivery address, items, bill (item total, delivery fee, taxes, discount, total paid) | always | — |
| **Cancel order** (outlined) | `placed` or `accepted` | D3 → `cancelOrder()` → SnackBar "Order cancelled" |
| Review card: restaurant stars (required), delivery stars (if partner), comment, **Submit** | `delivered` | `submitReview` → "Review submitted" |
| **Try again** | load error | `refresh()` |
| Auto-refresh | every 15 s while active | — |

### 6.15 S8 Profile — `profile_screen.dart`

| Element | Action | Result |
|---|---|---|
| Avatar, name, phone, email | display | — |
| **Edit profile** | `context.push('/profile/edit')` | **Nav** |
| **My addresses** | `context.push('/profile/addresses')` | **Nav** |
| **My orders** | `context.push('/orders')` | **Nav** (§8 N3) |
| **My favorites** | `context.push(RoutePaths.favorites)` | **Nav** |
| **Log out** (red) | D5 → `logout()` → `context.go('/phone-entry')` | **Nav** |

### 6.16 S15 Edit Profile — `edit_profile_screen.dart`
Full name (required) and phone (`Validators.phone`), pre-filled from the current user. **Save changes** → `updateProfile` → SnackBar "Profile updated" + pop. A phone change takes effect with **no OTP re-verification** (§8 N14).

### 6.17 S16 Address List — `address_list_screen.dart`

| Element | Action |
|---|---|
| AppBar **+** and FAB **Add address** (duplicates) | `context.push('/checkout/add-address')` |
| Address tile (the "selected" mark = default) | `setDefault(id)`, with no error handling (§8 N13) |
| Trash icon | D4 → `deleteAddress(id)` |
| Pull to refresh / **Try again** | `loadAddresses()` |
| Empty state | "No saved addresses — …" |

There is no edit-address action (§10).

### 6.18 S17 Favorites — `favorites_screen.dart`

| Element | Action |
|---|---|
| Restaurant card | `context.push('/restaurants/:id')` |
| Heart | `setFavorite(id, false)` then `invalidate(favoritesProvider)`; errors are unhandled |
| Pull to refresh / **Try again** | `invalidate(favoritesProvider)` |
| Empty state | "No favorites yet — Tap the heart on any restaurant to save it here." |

---

## 7. Mermaid diagrams

### 7.1 Overall screen navigation

```mermaid
flowchart TD
    Launch([App launch]) --> Splash["/splash<br/>Splash"]
    Splash -->|no / invalid token| Phone["/phone-entry<br/>Phone Entry"]
    Splash -->|valid token| Home

    Phone -->|"Continue (push + extra)"| OTP["/otp-verify<br/>OTP Verify"]
    OTP -->|back| Phone
    OTP -->|"Verify ✓ → redirect"| Home

    subgraph Shell["MainShell — bottom navigation"]
        Home["/home<br/>Home"]
        Orders["/orders<br/>My Orders"]
        Cart["/cart<br/>Cart"]
        Profile["/profile<br/>Profile"]
    end

    Home -->|"search / See all / quick actions"| RList["/restaurants<br/>Restaurant List"]
    Home -->|card| RDetail
    Home -.->|"location pill (push)"| Profile
    RList -->|card| RDetail["/restaurants/:id<br/>Restaurant Detail"]
    RList -->|Sort| Sort{{Sort sheet}}
    Sort --> RList

    RDetail -->|"food tile / ADD (push + extra)"| Food["/food-details<br/>Food Details"]
    Food -->|"Add ✓ (pop)"| RDetail
    Food -->|different restaurant| D1{{"Start a new cart?"}}
    D1 -->|"Start new cart → pop"| RDetail
    D1 -->|Cancel| Food
    RDetail -->|"View Cart (go)"| Cart

    Cart -->|Clear| D2{{"Clear cart?"}}
    D2 --> Cart
    Cart -->|"Proceed to checkout"| Checkout["/checkout<br/>Checkout"]
    Checkout -->|"+ Add new / Add delivery address"| AddAddr["/checkout/add-address<br/>Add Address"]
    AddAddr -->|"Save ✓ (pop)"| Checkout
    Checkout -->|"Place order (pushReplacement)"| ODetail["/orders/:id<br/>Order Detail"]

    Orders -->|card| ODetail
    ODetail -->|Cancel order| D3{{"Cancel order?"}}
    D3 --> ODetail

    Profile -->|Edit profile| Edit["/profile/edit<br/>Edit Profile"]
    Edit -->|"Save ✓ (pop)"| Profile
    Profile -->|My addresses| AList["/profile/addresses<br/>Address List"]
    AList -->|"+ / Add address"| AddAddr
    AddAddr -->|"Save ✓ (pop)"| AList
    AList -->|delete| D4{{"Delete address?"}}
    D4 --> AList
    Profile -.->|"My orders (push)"| Orders
    Profile -->|My favorites| Fav["/favorites<br/>Favorites"]
    Fav -->|card| RDetail
    Profile -->|Log out| D5{{"Log out?"}}
    D5 -->|"Log out → go"| Phone
    D5 -->|Cancel| Profile
```

Dashed arrows = `context.push` to a path that belongs to a shell tab (§8 N3).

### 7.2 Router redirect decision (`app_router.dart:44-59`)

```mermaid
flowchart TD
    Start([Navigation or auth status change]) --> A{auth status}
    A -->|unknown| S["→ /splash"]
    A -->|unauthenticated| B{"on /phone-entry or /otp-verify?"}
    B -->|yes| Stay1[stay]
    B -->|no| P["→ /phone-entry"]
    A -->|authenticated| C{"on /splash, /phone-entry or /otp-verify?"}
    C -->|yes| H["→ /home"]
    C -->|no| Stay2[stay]
```

### 7.3 Core ordering journey (J3) as a sequence

```mermaid
sequenceDiagram
    actor User
    participant Home
    participant RD as Restaurant Detail
    participant FD as Food Details
    participant Cart
    participant CO as Checkout
    participant OD as Order Detail

    User->>Home: tap restaurant card
    Home->>RD: push /restaurants/:id
    User->>RD: tap dish
    RD->>FD: push /food-details (extra: food)
    User->>FD: choose variant / add-ons / qty → Add
    FD-->>RD: pop + "added to cart"
    User->>RD: View Cart
    RD->>Cart: go /cart (stack replaced)
    User->>Cart: Proceed to checkout
    Cart->>CO: push /checkout
    User->>CO: pick address & payment → Place order
    CO->>OD: pushReplacement /orders/:id (cart cleared)
    loop every 15 s while active
        OD->>OD: refetch order
    end
```

### 7.4 Order status as the customer sees it

```mermaid
stateDiagram-v2
    [*] --> placed : Place order
    placed --> accepted
    placed --> cancelled : Cancel order (customer)
    accepted --> preparing
    accepted --> cancelled : Cancel order (customer)
    preparing --> ready_for_pickup
    ready_for_pickup --> out_for_delivery : route illustration shown
    out_for_delivery --> delivered : review card shown
    delivered --> [*]
    cancelled --> [*]
```

`canCancel` = `placed` or `accepted` (`order_model.dart:178`). Polling stops on `delivered`/`cancelled`.

### 7.5 Back-navigation map

```mermaid
flowchart LR
    OTP -->|pop| Phone[Phone Entry]
    RList[Restaurant List] -->|pop| Opener1["opener (Home tab)"]
    RDetail[Restaurant Detail] -->|pop| Opener2["opener (Home / List / Favorites)"]
    Food[Food Details] -->|pop| RDetail
    Checkout -->|pop| Cart
    AddAddr[Add Address] -->|pop| Opener3["Checkout or Address List"]
    ODetail[Order Detail] -->|pop| Opener4["Orders tab, or Cart (after checkout)"]
    Edit[Edit Profile] -->|pop| Profile
    AList[Address List] -->|pop| Profile
    Fav[Favorites] -->|pop| Profile
    Tabs["Tab roots, Phone Entry,<br/>Cart after 'View Cart' (go)"] -->|system back| Exit([OS default — exits app])
```

---

## 8. Navigation issues and recommendations

All verified in code. Severity: 🔴 breaks a flow, loses data or leaks data · 🟠 confusing or inconsistent · 🟡 polish.

### 8.1 Dead ends, stubs and missing destinations

| # | Sev | Issue | Evidence | Recommendation |
|---|---|---|---|---|
| N1 | 🟠 | **Placeholder actions that look real:** Notifications bell, Offers quick action, and the partner Call/Chat icons only show SnackBars. "Calling <name>..." implies a call is being placed. | `home_screen.dart:76-80,145-147`, `delivery_partner_card.dart:41-49` | Hide them until implemented, or wire `url_launcher` `tel:` for Call. |
| N2 | 🟡 | Empty states have no call to action: an empty Cart, Orders, Favorites or Address List gives no "Browse restaurants" button. | `cart_screen.dart:32-37`, `order_list_screen.dart:56-61` | Add a button to Home / Restaurant List. |
| N4 | 🟠 | The location pill shows a hard-coded "Karaikal ▾" (suggesting a city/location picker) but opens Profile. There is no location selection anywhere, and the restaurant query never sends `lat`/`lng`/`city`. | `home_screen.dart:61-73` | Build a location/address picker, or make the pill non-interactive. |
| N5 | 🟠 | Quick actions **Fast Delivery / Near Me / Popular** all open the same unfiltered list. | `home_screen.dart:142-144` | Pass `extra` (sort/filter) — `/restaurants` already accepts `initialSearch`/`initialCategory`. |
| N6 | 🟡 | Promo banners are not tappable. | `promo_banner_carousel.dart` | Link banners to offers or collections when they exist. |
| N8 | 🔴 | **"Pay Online" has no payment step.** The order is placed straight away with `payment_method: online`. There is no gateway screen, no failure or retry path, and no pending-payment state. | `checkout_provider.dart`, `checkout_screen.dart:19-30` | Add a payment route between Checkout and Order Detail. |

### 8.2 Routing correctness

| # | Sev | Issue | Evidence | Recommendation |
|---|---|---|---|---|
| N3 | 🟠 | **Tab destinations are reached with `context.push`.** Home's location pill pushes `/profile` and Profile → "My orders" pushes `/orders`. Both paths are shell-branch routes, so `push` does not behave like switching tabs (`goBranch` / `context.go`). The exact stacking and bottom-bar result depends on go_router's handling of pushing a `StatefulShellRoute` location and **was not verified at runtime**. | `home_screen.dart:63`, `profile_screen.dart:86` | Use `context.go('/orders')` (or `StatefulNavigationShell.of(context).goBranch(1)`) to switch tabs. |
| N9 | 🔴 | **Routes that crash without `extra`:** `/otp-verify` (`state.extra as Map<String, dynamic>`) and `/food-details` (needs a `FoodModel` object). A web refresh, browser back/forward or deep link loses `extra` and throws. | `app_router.dart:64-73, 105-115` | `/food-details` → `/restaurants/:rid/foods/:fid` (load by id). For OTP, keep the phone in a provider or a query param. |
| N10 | 🟡 | Hard-coded path strings everywhere (`'/restaurants'`, `'/checkout'`, `'/orders/${id}'`…) instead of the `RoutePaths` constants that already exist. | §6 | Use `RoutePaths.*`. |
| N11 | 🟡 | `/restaurants` accepts `extra` (`initialSearch`, `initialCategory`) but **no caller passes it**. | `app_router.dart:91-100` vs all `push('/restaurants')` calls | Use it (N5) or remove it. |
| N15 | 🟡 | "View Cart" uses `context.go('/cart')`, which discards the browsing stack. Back from Cart then exits the app instead of returning to the restaurant. | `restaurant_detail_screen.dart:62` | Acceptable as a tab switch; if the restaurant should be returnable, push Cart as a page instead. |
| N16 | 🟡 | `/checkout/add-address` is reused from Profile → Addresses, so its URL claims it is part of checkout. | `address_list_screen.dart:48,54` | Move it to `/addresses/new`. |

### 8.3 Business rules not enforced by the UI

| # | Sev | Issue | Evidence | Recommendation |
|---|---|---|---|---|
| N7 | 🔴 | **Closed restaurants can still be ordered from.** The banner says "cannot place an order", but Add depends only on `food.isOrderable`, and Place order only requires an address and a non-empty cart. | `restaurant_detail_screen.dart:190-201`, `food_details_screen.dart:179`, `checkout_screen.dart:125-127` | Disable Add and Place order when `!restaurant.isOpen`; the backend must reject it too. |
| N17 | 🟡 | Quantity limits differ: Food Details caps at 20, but the Cart **+** has no cap. | `food_selection_provider.dart:53`, `cart_item_tile.dart:72` | Enforce one shared limit. |
| N18 | 🟡 | Cart − at quantity 1 removes the line with no confirmation. | `cart_item_tile.dart:67` | Fine as-is, or add an undo SnackBar. |
| N19 | 🟠 | New addresses are saved with latitude/longitude `0, 0`, so distance and serviceability can never be computed. | `add_address_screen.dart:60-61` | Add a map/geocoding step. |
| N14 | 🟠 | Edit Profile lets the user change the phone number (the login identity) with no OTP verification. | `edit_profile_screen.dart:76-81` | Require OTP for a phone change. |

### 8.4 State that leaks across screens and sessions

| # | Sev | Issue | Evidence | Recommendation |
|---|---|---|---|---|
| N20 | 🔴 | **Logout clears only tokens and auth state.** The cart, addresses, order list, favourites, restaurant detail and food-selection providers are all non-`autoDispose` and are never invalidated. The next user who signs in on the device sees the previous user's cart, addresses and orders until each list re-fetches. | `auth_provider.dart:78-81`, `profile_screen.dart:27-30`; no `invalidate` on logout anywhere | Invalidate user-scoped providers on logout (or make them watch `authProvider`). |
| N21 | 🟠 | **Home and Restaurant List share one `restaurantListProvider`.** Filters set on one screen (search, Open now, category, veg) silently apply to the other. Re-opening Restaurant List starts with an **empty search box** even though the previous search filter is still active. | `restaurant_list_screen.dart:36-48, 88-99`; `home_screen.dart:27-36` | Give each screen its own filter state, or initialise the search box from the provider. |
| N12 | 🟠 | Favourite state is not synchronised. The Restaurant Detail heart uses local state seeded from a cached `restaurantDetailProvider`, the list cards use `restaurantListProvider`, and Favorites uses a cached `favoritesProvider`. Toggling on one screen does not update the others until they refetch. | `restaurant_detail_screen.dart:113-123`, `restaurant_list_provider.dart:167-183`, `favorites_screen.dart:17` | Keep a single favourite-IDs provider that all screens watch. |
| N22 | 🟠 | `foodSelectionProvider` is a non-`autoDispose` family keyed by the food. Reopening a dish restores the previous variant, add-ons, quantity and notes, while the notes text field shows empty. | `food_selection_provider.dart:104-106`, `food_details_screen.dart:134-138` | Make it `autoDispose`, or reset it after Add. |
| N23 | 🟠 | **Polling never stops and stops on the wrong thing.** The order list polls forever (including after logout) once Orders is opened. Each opened active order keeps its own 15 s timer alive for the app's lifetime (non-`autoDispose` family). Both timers are only rescheduled after a *successful* fetch, so one network error stops live updates silently. | `order_list_provider.dart:61-80`, `order_detail_provider.dart:22-33` | Use `autoDispose`, reschedule in `finally`, and stop on logout. Long term, use push or WebSocket. |
| N24 | 🟡 | Placing an order does not refresh the Orders tab; the new order appears on the next 15 s poll. | `checkout_provider.dart` | Invalidate `orderListProvider` after `placeOrder`. |
| N13 | 🟡 | `setDefault` (Address List) and the Favorites heart have no error handling, so failures are unhandled async errors. | `address_list_screen.dart:87`, `favorites_screen.dart:46-49` | Add `try/catch` + SnackBar. |
| N25 | 🟡 | The checkout address choice (`selectedAddressId`) is session-only and separate from the default. Choosing an address in Checkout does not make it the default, and Address List shows a different "selected" mark (the default). | `address_provider.dart:31-42, 80-82` | Clarify the UX: offer "set as default" from Checkout. |
| N26 | 🟡 | Cart is memory-only; killing the app loses it. | `cart_provider.dart:27-29` | Persist the cart locally or on the server. |

### 8.5 Back-navigation behaviour (as built)

- No screen intercepts the system back button (no `PopScope`/`WillPopScope`).
- Pushed pages pop to their opener (see §7.5).
- **Checkout is replaced by Order Detail**, so back from a new order goes to the (now empty) Cart, not to Checkout. This is good: it prevents re-submitting.
- **Tab roots, Phone Entry, and Cart reached via "View Cart"** have nothing beneath them, so system back falls through to the OS (on Android this exits the app).
- Switching tabs does not create history; back on a tab root does not return to the previous tab.

### 8.6 Mock-mode caveats (current build only)

- Any 6-digit OTP succeeds. Numbers other than `+919876543210` go through the new-user (name) path and overwrite the seeded customer's name and phone.
- Pagination returns everything as one page, so "load more" never triggers.
- Data resets on app restart. Tokens persist in secure storage, so the session is restored but the user record is reseeded.
- Product images load from Unsplash and need internet; without it the placeholder icon shows.

---

## 9. Appendix A: data each screen needs

The contracts a redesigned backend must satisfy so every existing screen keeps working. These are the datasource methods, now mocked, with their former REST paths from the removed `api_constants.dart`.

| Screen(s) | Datasource method | Former endpoint | Fields the UI reads |
|---|---|---|---|
| Phone Entry, OTP (resend) | `requestOtp(phone)` | `POST /auth/otp/request/` | `is_new_user` |
| OTP | `verifyOtp(phone, otp, fullName?)` | `POST /auth/otp/verify/` | `{user, access, refresh}` |
| Splash (restore), Edit Profile | `getCurrentUser()` / `updateProfile(fullName, phone)` | `GET` / `PATCH /auth/me/` | `id, email, phone_number, full_name, role, profile_image_url, is_*_verified, is_active, created_at` |
| Log out | `logout(refresh)` | `POST /auth/logout/` | — |
| Home, Restaurant List | `getRestaurants(page, city?, category?, cuisine?, search?, lat?, lng?, onlyOpen, vegFilter?)` | `GET /restaurants/` (paginated `{data, meta:{count,next,previous}}`) | `id, name, cover/primary_image_url, cuisine_tags, categories, address_line, city, avg_prep_time_minutes, average_rating, total_reviews, display_status, is_open_now, distance_km, images, is_favorite` |
| Home, Restaurant List | `getCategories()` | `GET /restaurants/categories/` | `id, slug, name, icon_url` |
| Restaurant Detail | `getRestaurantDetail(id)` | `GET /restaurants/{id}/` | as above + `business_hours` |
| Restaurant Detail | `getRestaurantMenu(id)` | `GET /menu/restaurants/{id}/menu/` | `restaurant_id, categories[{id,name,sort_order,foods[]}], uncategorized[]`; food: `id, name, description, image_url, primary_image_url, food_type, base_price, gst_rate, pricing{unit_price, discount_amount, price_after_discount, gst_rate, gst_amount, final_price}, is_available, is_bestseller, is_in_stock, is_orderable, calories, preparation_time_minutes, average_rating, total_reviews, variants[{id,name,price,is_default,is_available,is_in_stock,is_orderable}], addons[{id,name,price,is_available,max_quantity}]` |
| Food Details | `getFoodReviews(foodId)` | `GET /menu/foods/{id}/reviews/` | `id, user_name, rating, comment, created_at` |
| Hearts, Favorites | `setFavorite(id, bool)` / `getFavorites()` | `POST`/`DELETE /restaurants/{id}/favorite/`, `GET /restaurants/favorites/` | `is_favorite` / restaurant list |
| Checkout, Address List, Add Address | `getAddresses()`, `createAddress()`, `deleteAddress(id)`, `setDefault(id)` | `GET`/`POST /auth/addresses/`, `DELETE`/`PATCH /auth/addresses/{id}/` | `id, label (home/work/other), address_line1, address_line2, city, state, pincode, latitude, longitude, is_default` |
| Checkout | `createOrder(restaurantId, addressId, items[{food_id, variant_id?, addon_quantities{addonId:qty}, quantity, notes?}], paymentMethod (cod/online), notes?)` | `POST /orders/` | order (below) |
| Orders, Order Detail | `getOrders(page)` / `getOrderDetail(id)` | `GET /orders/`, `GET /orders/{id}/` | `id, order_number, restaurant_id, restaurant_name, restaurant_image_url, items[{id, food_name, variant_name, addon_names, quantity, unit_price, line_total, notes}], delivery_address_text, status, payment_status, payment_method, subtotal, delivery_fee, tax_amount, discount_amount, total_amount, notes, created_at, estimated_delivery_at, delivery_partner_name, delivery_partner_phone` |
| Order Detail | `cancelOrder(id, reason?)` | `POST /orders/{id}/cancel/` | order |
| Order Detail | `submitReview(orderId, rating, comment?, deliveryRating?)` | `POST /orders/{id}/review/` | — |

The removed constants also listed `PATCH /orders/{id}/status/`, `POST /payments/razorpay/verify/` and device-registration endpoints. **No screen calls them.**

---

## 10. Appendix B: code that exists but no screen uses

These were found while tracing. They are either features half-built in the data layer or leftovers; decide in the redesign whether they become screens.

| Item | Where | Status |
|---|---|---|
| `restaurantRatingsProvider` / `getRestaurantRatings` (rating breakdown) | `restaurant_detail_provider.dart:10`, datasource | Never watched by any widget |
| `submitFoodReview` (write a dish review) | menu repository/datasource | No UI; Food Details reviews are read-only |
| `updateAddress` (edit an address) | address repository/datasource | No edit-address screen |
| `AuthNotifier.refreshCurrentUser()` | `auth_provider.dart:83` | Never called |
| `FoodListTile` widget | `menu/presentation/widgets/food_list_tile.dart` | Never instantiated (the grid tile is used) |
| `/restaurants` `extra` (`initialSearch`, `initialCategory`) | `app_router.dart:91-100` | Supported but never passed |
| `cuisine`, `city`, `lat`, `lng` restaurant filters | `RestaurantListFilters` | No UI sets them |
| `RestaurantModel.businessHours`, `deliveryRadiusKm` | restaurant model | Parsed, never displayed |
