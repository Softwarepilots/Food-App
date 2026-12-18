# Restaurant Partner App — How Each Screen Works, From Tap to Database

**App:** Garuda Partner (the app restaurant owners use to run their restaurant)
**Based on:** `RESTAURANT_APP_SCREEN_FLOW.md` (what each screen does) and `DATABASE_SCHEMA_UPDATED.sql` (where the data is kept).

This document follows every screen from what the owner taps, to the message the app sends to the server, to the information that is saved or looked up, and back to what the owner sees.

---

## How to read this document

Each screen has the same parts:

- **What the owner sees and does**
- **What the app asks the server.** Each request has a *type* and an *address*. The address is listed for the developers.
- **What is sent and what comes back**
- **Where the information lives.** This lists the stored record (the *table*) and the fields (the *columns*) that are looked up or changed.
- **Rules that are checked**
- **The full story** from tap to result, in a few steps

### The four kinds of request

| Request type | In plain words | Used in this app for |
|---|---|---|
| **GET** | "Show me." It only looks things up and never changes anything. | Opening the dashboard, the order list, the menu, business hours, and the owner's account |
| **POST** | "Create this" or "do this." It adds something new or carries out an action. | Signing up, logging in, logging out, registering the restaurant, adding a dish |
| **PUT** | "Replace the whole set." It overwrites everything in one go. | Saving business hours (all seven days at once). This is the only screen that uses PUT. |
| **PATCH** | "Change just this one thing." | The accepting-orders switch, moving an order to its next step, the dish availability switch |

### Who checks what

Every request passes three checkpoints:

1. **The screen** checks the form before sending, for example "name is required".
2. **The server** checks who is asking (are they logged in, is this their restaurant) and decides whether the action is allowed for them.
3. **The database** is the final safety net. It refuses anything that breaks a business rule, even if the screen or the server missed it. For example, it refuses a dish priced at ₹0, or an order that skips a step.

### The stored records this app touches

| Record (table) | What it holds | Connected to |
|---|---|---|
| `users` | Every account: name, email, phone, password, role | One owner has one restaurant |
| `refresh_tokens` | The "stay logged in" pass for each device | Belongs to one user |
| `restaurants` | The restaurant's details, licences, approval and open/closed switches | Belongs to one owner, and has many dishes, orders and opening-hour rows |
| `business_hours` | One row per weekday: opening time, closing time, closed or not | Belongs to one restaurant |
| `foods` | Each dish: name, price, type, availability | Belongs to one restaurant |
| `orders` | Each order: status, money, address, timings | Belongs to one customer and one restaurant, and later one rider |
| `order_items`, `order_item_addons` | The dishes and extras inside an order, with prices copied at the time of ordering | Belong to one order |
| `order_status_history` | A log of every step an order went through, and who made each change | Belongs to one order |
| `restaurant_today_stats` | A ready-made summary of today's numbers for each restaurant. It is calculated from orders and stored nowhere. | Reads restaurants and orders |

```mermaid
erDiagram
    users ||--o| restaurants : "owns one"
    users ||--o{ refresh_tokens : "logged in on"
    restaurants ||--o{ business_hours : "opens on"
    restaurants ||--o{ foods : "sells"
    restaurants ||--o{ orders : "receives"
    users ||--o{ orders : "places (customer)"
    orders ||--|{ order_items : "contains"
    order_items ||--o{ order_item_addons : "has extras"
    orders ||--o{ order_status_history : "logs every step"
```

---

## Screen 1 — Splash (loading screen)

**What the owner sees and does:** the Garuda logo and a spinner while the app works out where to send them. The owner does nothing on this screen.

**What the app asks the server:**

| # | Type | Address | Purpose |
|---|---|---|---|
| 1 | GET | `/auth/me/` | "Who is logged in on this phone?" |
| 2 | GET | `/restaurants/mine/` | "Which restaurant does this owner have?" |

**What is sent and what comes back:**
- **Sent:** the saved login pass from the phone. No form data.
- **Back from request 1:** the owner's name, email, phone and role.
- **Back from request 2:** the restaurant's name, address, city, picture, rating, approval status and whether it is accepting orders. If the owner has no restaurant, an empty list comes back.

**Where the information lives:**

| Table | Columns looked up |
|---|---|
| `users` | `id`, `full_name`, `email`, `phone_number`, `role`, `is_active` |
| `restaurants` (found by `owner_id`) | `id`, `name`, `address_line`, `city`, `cover_image_url`, `average_rating`, `total_reviews`, `approval_status`, `is_active`, `is_accepting_orders` |

**Rules that are checked:**
- If the login pass is missing, expired or cancelled, the owner is sent to **Login**.
- If the account has been switched off by an admin (`is_active` is off), the server refuses entry.
- Each owner can have **only one** restaurant. The database enforces this.

**The full story:**
1. The app opens and finds a saved login pass on the phone.
2. It asks the server who the pass belongs to, and the server looks up the account.
3. It asks for the owner's restaurant, and the server looks up the restaurant linked to that owner.
4. The app then sends the owner to one of three places:
   - **Login** if there is no valid pass
   - **Restaurant Setup** if the owner has no restaurant yet
   - **Dashboard** if everything is in place

---

## Screen 2 — Login

**What the owner sees and does:** enters their email and password, then taps **Log in**. They can also tap **Sign up** to create a new account.

**What the app asks the server:**

| Type | Address | Purpose |
|---|---|---|
| POST | `/auth/login/` | "Here are my email and password. Let me in." |

**What is sent and what comes back:**
- **Sent:** email and password.
- **Back:** the owner's account details, plus two passes:
  - a short-lived pass for each request
  - a longer-lived pass to stay logged in

**Where the information lives:**

| Table | Looked up | Changed |
|---|---|---|
| `users` | `email`, `password_hash`, `role`, `is_active` | `last_login_at` is set to now |
| `refresh_tokens` | — | A new row is added for this device (`user_id`, `token_hash`, `expires_at`) |

**Rules that are checked:**
- **Screen:** email and password must not be empty.
- **Server:**
  - The password must match the one on file. The database stores only a scrambled version, never the real password.
  - The account must be active.
- **Database:** email comparison ignores capital letters, so `Owner@Shop.com` and `owner@shop.com` are the same account.

**The full story:**
1. The owner types their details and taps **Log in**.
2. The server finds the account by email and checks the password.
3. The server records the login time and creates a stay-logged-in pass for this phone.
4. The app saves the pass and goes back through the Splash check, which leads to the Dashboard, or to Setup if there is no restaurant yet.
5. If the details are wrong, a message appears and the owner stays on the Login screen.

---

## Screen 3 — Register (sign up)

**What the owner sees and does:** enters their full name, email, phone number and a password of at least 8 characters, then taps **Create account**.

**What the app asks the server:**

| Type | Address | Purpose |
|---|---|---|
| POST | `/auth/register/` | "Create a restaurant-owner account for me." |

**What is sent and what comes back:**
- **Sent:** full name, email, phone number and password. The role is always "restaurant owner".
- **Back on success:** the new account and the two login passes, so the owner is logged in straight away.
- **Back on failure:** a message attached to the field that is wrong, for example "email already in use".

**Where the information lives:**

| Table | Changed |
|---|---|
| `users` | A new row is added: `role` = restaurant owner, `full_name`, `email`, `phone_number`, `password_hash` (scrambled password). `is_active` starts on. |
| `refresh_tokens` | A new row is added for this device. |

**Rules that are checked:**
- **Screen:**
  - all fields are required
  - the password must have at least 8 characters
- **Database:**
  - The email must not already be used by another account (capital letters are ignored).
  - The phone number must not already be used, and it must look like a real number: 8 to 15 digits, with an optional `+`, not starting with 0.
  - A restaurant owner **must** have both an email and a password. Only customers can sign in without a password.

**The full story:**
1. The owner fills in the form and taps **Create account**.
2. The server stores a scrambled copy of the password and creates the account.
3. If the email or phone number is already taken, the database refuses, and the app shows the error under that field.
4. On success, the owner is logged in. They have no restaurant yet, so the app sends them to **Restaurant Setup**.

---

## Screen 4 — Restaurant Setup

**What the owner sees and does:** fills in the restaurant's details and taps **Register restaurant**:
- name and description
- address and city
- map location (latitude and longitude)
- PAN, FSSAI licence and shop licence (required)
- GST number (optional)

**What the app asks the server:**

| Type | Address | Purpose |
|---|---|---|
| POST | `/restaurants/` | "Register this restaurant under my account." |

**What is sent and what comes back:**
- **Sent:** all the form fields.
- **Back:** the new restaurant, with its approval status set to **Pending**.

**Where the information lives:**

| Table | Changed |
|---|---|
| `restaurants` | A new row is added. The owner's form fills in `owner_id` (the logged-in owner), `name`, `description`, `address_line`, `city`, `latitude`, `longitude`, `pan_number`, `fssai_number`, `shop_license_number` and `gst_number`. Some fields start with fixed values: `approval_status` = pending, `is_accepting_orders` = off, `is_active` = on, rating = 0. |

**Rules that are checked:**

| Rule | Checked by |
|---|---|
| Name, address and city are required | Screen and database (the name cannot be blank) |
| Latitude and longitude must be real map positions, between −90 and 90 and between −180 and 180 | Screen (must be a number) and database (range) |
| PAN must look like `ABCDE1234F` | Screen and database |
| FSSAI must be exactly 14 digits | Screen and database |
| GST, if given, must be in the official 15-character format | Screen and database |
| Shop licence cannot be blank | Screen and database |
| **One restaurant per owner.** A second registration is refused. | Database |
| A new restaurant cannot take orders until an admin approves it | Database (see Screen 6) |

**The full story:**
1. The owner fills in the details and taps **Register restaurant**.
2. The server links the restaurant to the logged-in owner and saves it as **Pending approval**.
3. The database checks every licence number's format and makes sure this owner doesn't already have a restaurant.
4. The app moves to the **Dashboard**, and Settings shows the badge "Pending admin approval".
5. An admin later approves or rejects the restaurant in the admin app. This updates `approval_status`, `reviewed_by` and `reviewed_at`, and a rejection must include a reason.

---

## Screen 5 — Bottom tab bar

There are four tabs: **Home**, **Orders**, **Menu** and **Settings**. Switching tabs sends nothing to the server by itself. Each tab loads its own information, as described below.

---

## Screen 6 — Dashboard (Home)

**What the owner sees and does:**
- A status card with an **Accepting orders** switch.
- Today's numbers:
  - orders
  - sales
  - pending orders
  - completed orders
  - average order value
  - cancellation rate
  - rating
- The owner can pull down to refresh the numbers, or flip the switch.

**What the app asks the server:**

| # | Type | Address | Purpose |
|---|---|---|---|
| 1 | GET | `/restaurants/{id}/dashboard/` | "Give me today's numbers." |
| 2 | PATCH | `/restaurants/{id}/status/` | "Turn order-taking on or off." Sent when the switch is flipped. |

**What is sent and what comes back:**
- **Request 1:** nothing is sent. Back come today's numbers and the restaurant's status.
- **Request 2:** sent is "accepting orders: yes" or "no". Back comes the updated restaurant.

**Where the information lives:**

| Table | Looked up | Changed |
|---|---|---|
| `restaurant_today_stats` (calculated on request) | `today_orders_count`, `pending_orders_count`, `completed_orders_count`, `cancellation_rate_percent`, `today_sales`, `average_order_value`, `rating` | — |
| …built from `orders` | `status`, `total_amount`, `created_at`, `restaurant_id` | — |
| …and `restaurants` | `name`, `average_rating` | — |
| `restaurants` (switch) | — | `is_accepting_orders`, with `updated_at` set to now |

**How each number is worked out (Indian time, Asia/Kolkata):**

| Number on screen | How it is calculated |
|---|---|
| Today's orders | Orders placed since midnight today |
| Pending | All orders still waiting for the restaurant to accept, **including ones from earlier days** |
| Completed | Today's orders that have been delivered |
| Today's sales | The total value of today's delivered orders |
| Average order value | Today's sales ÷ today's delivered orders |
| Cancellation rate | Today's cancelled orders ÷ today's orders × 100 |
| Rating | The restaurant's average customer rating |

**Rules that are checked:**
- **Server:** only the owner of this restaurant can see its numbers or flip its switch.
- **Database:** the switch can only be turned **on** if the restaurant is **approved** and **not suspended** by an admin. A pending restaurant's switch is refused.

**The full story:**
1. The owner opens Home, and the server counts today's orders for their restaurant.
2. The numbers appear on the cards.
3. The owner flips **Accepting orders** on. The server checks that the restaurant is approved, then saves the change.
4. Customers can now see the restaurant as open, but only during its business hours (Screen 11).
5. If the restaurant is still pending, the database refuses the change.

---

## Screen 7 — Orders

**What the owner sees and does:**
- Two tabs:
  - **Active:** orders still in progress
  - **History:** delivered or cancelled orders
- Each order card shows:
  - the order number and status
  - the customer's name and phone number
  - the delivery address
  - the items and any notes
  - the total and the payment method
- A new order also shows an "Accept within mm:ss" countdown.
- The buttons change with the order's stage:

| Order stage | Buttons shown |
|---|---|
| New (placed) | **Reject**, **Accept order** |
| Accepted | **Reject**, **Start preparing** |
| Preparing | **Mark ready for pickup** |
| Ready, on the way, delivered or cancelled | None. A rider takes over from this point. |

The list refreshes itself every 20 seconds and plays a sound when a new order arrives.

**What the app asks the server:**

| # | Type | Address | Purpose |
|---|---|---|---|
| 1 | GET | `/orders/restaurant-orders/` | "Show me my restaurant's orders." Sent on opening the tab and every 20 seconds after. |
| 2 | PATCH | `/orders/{id}/status/` | "Move this order to its next step." Sent for Accept, Start preparing, Mark ready and Reject. |

**What is sent and what comes back:**
- **Request 1:** nothing is sent. Back comes the list of orders with everything shown on the cards.
- **Request 2:** sent is the new stage, plus the preparation time when accepting. Back comes the updated order.

**Where the information lives (request 1, the list):**

| Table | Columns looked up | Connection |
|---|---|---|
| `orders` | `order_number`, `status`, `total_amount`, `payment_method`, `payment_status`, `delivery_address_text`, `notes`, `created_at`, `accept_deadline`, `estimated_prep_minutes` | Picked by `restaurant_id` = this restaurant |
| `users` | `full_name`, `phone_number` of the customer | Linked through `orders.customer_id` |
| `order_items` | `food_name`, `variant_name`, `quantity`, `line_total`, `notes` | Linked through `order_id` |
| `order_item_addons` | `addon_name` | Linked through `order_item_id` |

Dish names and prices are **copied into the order when it is placed**. If the owner later renames or reprices a dish, past orders still show what the customer actually bought.

**Where the information lives (request 2, each button):**

| Button | What changes in `orders` | Recorded automatically by the database |
|---|---|---|
| **Accept order** (after choosing a prep time) | `status` → accepted; `estimated_prep_minutes` → the chosen minutes | `accepted_at` = now; a new row in `order_status_history` |
| **Start preparing** | `status` → preparing | A new row in `order_status_history` |
| **Mark ready for pickup** | `status` → ready for pickup | `ready_at` = now; a new row in `order_status_history`. The order now appears on riders' job lists. |
| **Reject** | `status` → cancelled | `cancelled_at` = now; `cancelled_by` = this owner; a new row in `order_status_history` |

**Rules that are checked:**
- **Screen:**
  - the preparation time must be between 1 and 180 minutes
  - only the buttons that fit the current stage are shown
- **Server:**
  - the order must belong to this owner's restaurant
  - restaurants may only accept, prepare, mark ready or reject; delivering belongs to riders
- **Database:**
  - **Orders must follow the steps in order.** For example, an order cannot jump from new to ready, and a delivered or cancelled order can never change again.
  - An accepted order **must** have a preparation time.
  - Every step is logged with the time and the person who made the change.

**The full story — accepting an order:**
1. A customer places an order. The order is saved as **placed**, and the database logs it as its first step.
2. Within 20 seconds the owner's list refreshes. The new card appears, a sound plays, and the countdown starts.
3. The owner taps **Accept order**, picks "20 minutes" and confirms.
4. The server checks that the order belongs to this restaurant and asks the database to move it to **accepted**.
5. The database confirms that "placed → accepted" is allowed and that a prep time is included. It then records the acceptance time and logs the step.
6. The card updates on screen, and the customer's app shows "Accepted" on its next refresh.
7. Later, **Start preparing** and **Mark ready for pickup** follow the same path. Once the order is ready, a rider can claim it.

---

## Screen 7a — Preparation-time picker

This is part of accepting an order (see Screen 7). It is a pop-up with quick choices of 15, 20, 25, 30, 40 or 45 minutes, or a custom number. Nothing is sent to the server until the owner confirms. If they close the pop-up, the order stays **new**. The chosen minutes are saved in `orders.estimated_prep_minutes`, and the database accepts only 1 to 180.

---

## Screen 8 — Menu

**What the owner sees and does:**
- A list of dishes, each with its picture, name, price and an **availability switch**.
- A **+** button to add a dish.

**What the app asks the server:**

| # | Type | Address | Purpose |
|---|---|---|---|
| 1 | GET | `/menu/restaurants/{id}/foods/` | "Show me my dishes." |
| 2 | PATCH | `/menu/restaurants/{id}/foods/{foodId}/availability/` | "Mark this dish available or unavailable." |

**What is sent and what comes back:**
- **Request 1:** nothing is sent. Back comes each dish's name, picture, price, type, availability, bestseller flag and rating.
- **Request 2:** sent is "available: yes" or "no". Back comes the updated dish.

**Where the information lives:**

| Table | Looked up | Changed |
|---|---|---|
| `foods` (picked by `restaurant_id`) | `id`, `name`, `image_url`, `base_price`, `food_type`, `is_available`, `is_bestseller`, `average_rating`, `total_reviews` | `is_available` (switch), with `updated_at` set to now |

**Rules that are checked:**
- **Server:** the dish must belong to this owner's restaurant.
- **Screen:** the switch changes straight away. If the server refuses, it flips back and a message appears.

**The full story:**
1. The owner opens Menu, and the server lists their restaurant's dishes.
2. The owner switches off "Paneer Tikka" because it is out of stock.
3. The server saves the dish as unavailable.
4. Customers can still see the dish, but they can no longer add it to their cart.

---

## Screen 9 — Add Dish

**What the owner sees and does:** enters a dish name and price, chooses a type (Vegetarian, Non-vegetarian, Contains egg or Vegan), then taps **Add dish**.

**What the app asks the server:**

| Type | Address | Purpose |
|---|---|---|
| POST | `/menu/restaurants/{id}/foods/` | "Add this dish to my menu." |

**What is sent and what comes back:**
- **Sent:** name, price and type.
- **Back:** the new dish. The app returns to the Menu with the dish added at the bottom.

**Where the information lives:**

| Table | Changed |
|---|---|
| `foods` | A new row is added. The owner sets `restaurant_id`, `name`, `base_price` and `food_type`. Some fields start with fixed values: `is_available` on, `is_in_stock` on, `discount_amount` 0, `gst_rate` 5%, rating 0. |

**Rules that are checked:**
- **Screen:** name and price are required, and the price must be a number.
- **Database:**
  - the name cannot be blank
  - **the price must be more than ₹0**
  - any discount must be less than the price
  - GST must be between 0% and 28%

**The full story:**
1. The owner enters "Masala Dosa", ₹120, Vegetarian, and taps **Add dish**.
2. The server adds the dish to this restaurant's menu.
3. The database checks the price.
4. The owner is taken back to the Menu, and customers see the new dish straight away.

---

## Screen 10 — Settings

**What the owner sees and does:**
- Their name and email.
- A restaurant card showing the name, address and an approval badge: **Approved** or **Pending admin approval**.
- An **Accepting orders** switch.
- A **Business hours** link.
- A **Log out** option.

**What the app asks the server:**

| # | Type | Address | Purpose |
|---|---|---|---|
| — | — | — | Uses the account and restaurant details already loaded on the Splash screen (Screen 1) |
| 1 | PATCH | `/restaurants/{id}/status/` | Accepting-orders switch. It is the same as on the Dashboard, and the two stay in step. |
| 2 | POST | `/auth/logout/` | "Log me out of this phone." |

**What is sent and what comes back:**
- **Log out:** sent is the stay-logged-in pass. Nothing comes back except confirmation.

**Where the information lives:**

| Table | Looked up | Changed |
|---|---|---|
| `users` | `full_name`, `email` | — |
| `restaurants` | `name`, `address_line`, `city`, `approval_status` | `is_accepting_orders` (switch) |
| `refresh_tokens` | — | `revoked_at` = now (log out), so that pass can never be used again |

**Rules that are checked:**
- The same approval rule as the Dashboard switch applies: the switch cannot be turned on until the restaurant is approved.
- Log out asks "Log out?" before doing anything.

**The full story — logging out:**
1. The owner taps **Log out**, then confirms.
2. The server cancels the stay-logged-in pass for this phone.
3. The app forgets the passes and returns to **Login**.

---

## Screen 11 — Business Hours

**What the owner sees and does:**
- Seven rows, Monday to Sunday.
- Each row has an **open/closed switch** and opening and closing times, picked from a clock.
- The owner makes their changes, then taps **Save hours**.
- Nothing is sent to the server until **Save hours** is tapped.

**What the app asks the server:**

| # | Type | Address | Purpose |
|---|---|---|---|
| 1 | GET | `/restaurants/{id}/business-hours/` | "Show me my current hours." |
| 2 | PUT | `/restaurants/{id}/business-hours/` | "Replace my whole week's hours with these." |

**This is the only PUT in the app.** It sends all seven days together and replaces the whole week. It never changes just one day.

**What is sent and what comes back:**
- **Request 1:** back comes a list of days. Each day has an opening time, a closing time and whether it is closed. If a day is missing, the app shows it as "Closed, 09:00–22:00".
- **Request 2:** sent is all seven days. Back comes the saved week, and the app shows "Business hours updated".

**Where the information lives:**

| Table | Looked up / changed | Connection |
|---|---|---|
| `business_hours` | `day_of_week` (0 = Monday … 6 = Sunday), `opening_time`, `closing_time`, `is_closed` | One row per restaurant per day (`restaurant_id` + `day_of_week`) |

**Rules that are checked:**
- **Database:**
  - each restaurant has at most one row per weekday
  - the day number must be between 0 and 6
  - on an open day, the opening and closing times **cannot be the same**
- **Late-night hours are allowed.** For example, 18:00 to 02:00 means the restaurant opens in the evening and closes after midnight.

**How this affects customers:** a restaurant shows as **open** in the customer app only when all of these are true:
- it is approved by an admin
- it is not suspended
- its Accepting orders switch is on
- the current time in India falls within today's hours, or within last night's late-night hours

**The full story:**
1. The owner opens Business Hours, and the server sends the saved week.
2. The owner marks Sunday as closed, changes Friday's closing time to 23:30, and taps **Save hours**.
3. The server replaces all seven days in one go.
4. The database checks that the times make sense.
5. A confirmation appears, and from now on customers see the restaurant as open or closed according to the new hours.

---

## All screens at a glance

| Screen | Owner action | Request | Records read | Records changed |
|---|---|---|---|---|
| Splash | — (automatic) | GET `/auth/me/`, GET `/restaurants/mine/` | users, restaurants | — |
| Login | Log in | POST `/auth/login/` | users | users (login time), refresh_tokens |
| Register | Create account | POST `/auth/register/` | — | users, refresh_tokens |
| Restaurant Setup | Register restaurant | POST `/restaurants/` | — | restaurants |
| Dashboard | Open / refresh | GET `/restaurants/{id}/dashboard/` | orders, restaurants | — |
| Dashboard, Settings | Accepting-orders switch | PATCH `/restaurants/{id}/status/` | — | restaurants |
| Orders | Open / every 20 seconds | GET `/orders/restaurant-orders/` | orders, users, order_items, order_item_addons | — |
| Orders | Accept, Start preparing, Mark ready, Reject | PATCH `/orders/{id}/status/` | orders | orders, order_status_history |
| Menu | Open | GET `/menu/restaurants/{id}/foods/` | foods | — |
| Menu | Availability switch | PATCH `/menu/.../foods/{foodId}/availability/` | — | foods |
| Add Dish | Add dish | POST `/menu/restaurants/{id}/foods/` | — | foods |
| Settings | Log out | POST `/auth/logout/` | — | refresh_tokens |
| Business Hours | Open | GET `/restaurants/{id}/business-hours/` | business_hours | — |
| Business Hours | Save hours | PUT `/restaurants/{id}/business-hours/` | — | business_hours |

---

## Gaps between the app and the database

These came up while matching the screens to the database. Each needs a decision before the new server is built.

| # | What the app does | What the database does | Business effect |
|---|---|---|---|
| 1 | Lets a **pending** restaurant flip "Accepting orders" on | Refuses it until an admin approves the restaurant | The owner flips the switch and gets an error. The app should hide or disable the switch while the restaurant is pending. |
| 2 | Accepts a dish price of ₹0 or less | Refuses any price that isn't above ₹0 | The owner sees an error after saving. The form should check the price first. |
| 3 | **Reject** asks no question and sends no reason | Has a place for a cancellation reason, but the app never fills it | Customers and admins never learn why an order was rejected. Add a confirmation and a reason. |
| 4 | Shows an "Accept within" countdown | Stores the deadline but never sets it or acts on it | Nothing happens when time runs out. The server must set the deadline when an order is placed, and decide what happens when it passes. |
| 5 | Shows "—" for sales when the user is a staff member | Has no staff accounts at all, only one owner per restaurant | Staff access doesn't exist yet. Either drop the idea or add staff accounts. |
| 6 | Expects a restaurant "display status" and a dish "primary picture" | Stores neither as a field; the server must work them out from other fields (for example, open or closed from the hours and switches) | No data is lost, but the server team must know to build these. |
| 7 | Can only add a dish's name, price and type | Can also store a description, category, picture, sizes, extras and more | The customer app shows these details, but owners have no way to enter them yet. |
