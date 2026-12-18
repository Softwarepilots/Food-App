# Restaurant app: API files to delete and rewrite

**Status: DONE (2026-11-24).** `mock_db.dart` deleted. The 5 datasources are now empty shells: same method names, and every method throws "Not connected to the API yet." Backups are in `_backup_mock_api/` (renamed to `.dart.txt` so they aren't compiled). Sections 3–4 below are left for you to write from scratch.

Goal: remove the current mock API layer and write a new one from scratch that calls the FastAPI backend (`/api/v1`).

---

## 1. Files to DELETE (6 files)

| # | File | Lines | What it contains now |
|---|---|---|---|
| 1 | `lib/core/mock/mock_db.dart` | 255 | Fake in-memory database: seeded user, restaurants, foods, orders, business hours, dashboard numbers, plus `simulateLatency()` and `newMockId()` |
| 2 | `lib/features/auth/data/datasources/auth_remote_datasource.dart` | 34 | Mock auth: any email/password logs in as the seeded owner |
| 3 | `lib/features/dashboard/data/datasources/dashboard_remote_datasource.dart` | 9 | Mock dashboard numbers |
| 4 | `lib/features/menu/data/datasources/menu_remote_datasource.dart` | 39 | Mock dish list, add dish, availability toggle |
| 5 | `lib/features/orders/data/datasources/order_remote_datasource.dart` | 19 | Mock order list and status change |
| 6 | `lib/features/restaurant/data/datasources/restaurant_remote_datasource.dart` | 67 | Mock restaurant, create restaurant, open/close, business hours |

The folder `lib/core/mock/` is removed too, because it will be empty.

Nothing else in `lib/` or `test/` uses `MockDb`, `simulateLatency` or `newMockId`.

### ⚠️ Recovery warning

| File | In git? | Can it be restored after deletion? |
|---|---|---|
| `mock_db.dart` | **No (untracked)** | **No.** It's gone for good unless it's backed up first. |
| The 5 datasource files | Yes, but with uncommitted changes | `git checkout` brings back the **older committed version**, not the current mock version. |

**Proposed:** before deleting, copy all 6 files to `restaurant_app/_backup_mock_api/`, which is outside `lib/` so it isn't compiled. Delete that backup once the new API layer works.

---

## 2. Methods being removed, and what replaces each

The new files keep the **same file paths, class names and method signatures**, so repositories, providers and screens keep working unchanged. Only the method bodies change, from mock data to real HTTP calls.

| Datasource | Method | New real call | Backend ready? |
|---|---|---|---|
| Auth | `login(email, password)` | `POST /auth/login/` | ✅ |
| Auth | `register(email, phone, name, password)` | `POST /auth/register/` (adds `role: restaurant_owner`) | ✅ |
| Auth | `logout(refreshToken)` | `POST /auth/logout/` | ✅ |
| Auth | `getCurrentUser()` | `GET /auth/me/` | ✅ |
| Dashboard | `getDashboard(restaurantId)` | `GET /restaurants/{id}/dashboard/` | ❌ not built yet |
| Menu | `getFoods(restaurantId)` | `GET /menu/restaurants/{id}/foods/` | ❌ |
| Menu | `createFood(...)` | `POST /menu/restaurants/{id}/foods/` | ❌ |
| Menu | `setAvailability(...)` | `PATCH /menu/restaurants/{id}/foods/{foodId}/availability/` | ❌ |
| Orders | `getRestaurantOrders(page, status)` | `GET /orders/restaurant-orders/?page&status` | ❌ |
| Orders | `updateStatus(orderId, status, prepTime)` | `PATCH /orders/{id}/status/` | ❌ |
| Restaurant | `getMyRestaurants()` | `GET /restaurants/mine/` | ❌ |
| Restaurant | `createRestaurant(...)` | `POST /restaurants/` | ❌ |
| Restaurant | `updateStatus(...)` | `PATCH /restaurants/{id}/status/` | ❌ |
| Restaurant | `getBusinessHours(id)` | `GET /restaurants/{id}/business-hours/` | ❌ |
| Restaurant | `updateBusinessHours(id, entries)` | `PUT /restaurants/{id}/business-hours/` | ❌ |

**Effect:** after the switch, **login, register, logout and session restore work** against the backend. Every other screen shows an error ("not found") until its backend endpoint is built. There is no mock fallback, as requested.

---

## 3. Files to ADD (new shared network layer)

| File | Purpose |
|---|---|
| `lib/core/network/api_endpoints.dart` | Every URL in one place, plus the base URL (`--dart-define=API_URL=...`) |
| `lib/core/network/dio_client.dart` | One shared `Dio` instance (timeouts, JSON) and its Riverpod provider |
| `lib/core/network/auth_interceptor.dart` | Adds `Authorization: Bearer`. On a 401 it refreshes once, saves the new tokens and retries; if the refresh fails it logs out |
| `lib/core/network/api_error.dart` | Converts a failed `DioException` into the existing `AppException` types (`ValidationException` with field errors, `UnauthorizedException`, `NetworkException`, …) |

## 4. Files to EDIT (small changes only)

| File | Change |
|---|---|
| `pubspec.yaml` | Add the `dio` package |
| `features/auth/presentation/providers/auth_provider.dart` | Pass the shared `Dio` into `AuthRemoteDataSource(...)` |
| `features/dashboard/presentation/providers/dashboard_provider.dart` | Same |
| `features/menu/presentation/providers/menu_provider.dart` | Same |
| `features/orders/presentation/providers/order_list_provider.dart` | Same |
| `features/restaurant/presentation/providers/restaurant_provider.dart` | Same |

## 5. Kept unchanged

- Models (`data/models/*`), repositories, providers' logic and all screens and widgets
- `core/network/api_response.dart` (`ApiMeta`, `PaginatedResult`)
- `core/error/*` (`AppException`, `Failure`)
- `core/storage/secure_storage_service.dart` (token storage)

---

**Next step:** confirm this plan, including the backup in §1, and I'll do the deletion and the rewrite.
