Issues found in the project:


1. In auth controller we are allowing the user to register with role parameter. Role by default should be an 'attendee'. User can register themseleves with admin role which can allow them to unauthorized access to various features.
File: auth_controller
Fix: By default user should be created as an 'attendee'. And admin, or organizer role should only be given through internal portal or console (for now)

- **File / lines:** `app/controllers/api/v1/auth_controller.rb` — `register` (lines 6–14); `register_params` permits `:role` (lines 34–36).
- **Category:** Security
- **Severity:** Critical
- **Description:** Registration accepts `role` from the client, so anyone can set `admin` or `organizer` despite the database default of `attendee`. That is a privilege-escalation path: elevated JWTs and any role checks downstream trust a self-chosen role. The migration default does not help once the client sends an explicit `role`.
- **Recommended fix:** Stop permitting `role` in `register_params`; always assign `attendee` on signup (for example `user.role = "attendee"` before save, or merge a fixed role after permit). Promote roles only via admin-only flows, seeds, or the console, as in the fix note above.

2. In orders controller, we are allowing any authenticated user, to see list of all the orders, and by fetching id, they can cancel any order.
File: orders_controller
Fix: All the orders should only be visible to 'admin', other than that, only current users order should be visible, also, user can cancel only their order. We can add a before_action hook for this in which we will check user permission.

- **File / lines:** `app/controllers/api/v1/orders_controller.rb` — `index` uses `Order.all` (lines 5–8); `show` uses `Order.find(params[:id])` (lines 21–22); `cancel` uses `Order.find(params[:id])` (lines 80–81). No `user_id` or role checks.
- **Category:** Security
- **Severity:** Critical
- **Description:** Any authenticated user can enumerate every order and read or cancel arbitrary orders by ID. That leaks sensitive order metadata and allows destructive actions on other users’ purchases.
- **Recommended fix:** Scope collection actions: admins see all; others use `current_user.orders` and resolve `show`/`cancel` within that scope or allow admins only. Add a `before_action` or policy (Pundit/CanCanCan) aligned with the fix note above.

3. There is no check for events that are sold_out? before creating an order.
File: orders_controller
Fix: Check if there exists seats in event, before creating an order.

- **File / lines:** `app/controllers/api/v1/orders_controller.rb` — `create` (lines 49–63) does not call `event.sold_out?`; `app/models/event.rb` defines `sold_out?` (lines 24–26) but it is unused in the controller.
- **Category:** Data Integrity
- **Severity:** High
- **Description:** Orders can be submitted even when the event has no remaining capacity at the aggregate level, which conflicts with inventory expectations. Tier limits may still surface later in `reserve_tickets!`, but the API does not reject oversold events up front.
- **Recommended fix:** Before building items, return 422 if `event.sold_out?` and validate requested quantities against tier availability. Enforce the same rules in a model or service so behavior cannot be bypassed.

4. In events controller, there is no check for scope. Scopes are missing from overall logic. We need to check what the current user should be allowed to do. A user with attendee role should not be allowed to create an event.

- **File / lines:** `app/controllers/api/v1/events_controller.rb` — `create` (lines 78–87); `update` and `destroy` (lines 89–103) have no role or ownership checks; only `index`/`show` skip authentication (line 4).
- **Category:** Security
- **Severity:** High
- **Description:** Any authenticated user, including attendees, can create events, and `update`/`destroy` do not verify the organizer. That breaks the intended separation between organizers or admins and attendees.
- **Recommended fix:** Restrict `create` to `organizer` and/or `admin`; for `update`/`destroy`, require `event.user == current_user` or admin. Centralize checks in a `before_action` or policy object.

5. in ticket tier, we are allowing to update the solds_count directly from the api, this should be updated via code business logic, we need to increment/ decrement the ticket tier based on order creation and cancellation

- **File / lines:** `app/controllers/api/v1/ticket_tiers_controller.rb` — `tier_params` permits `:sold_count` (lines 52–54); `update` applies it (lines 34–41).
- **Category:** Data Integrity
- **Severity:** High
- **Description:** Clients can set `sold_count` arbitrarily, corrupting inventory and availability. Sold counts should change only through order lifecycle (create, cancel, refund), not through public API parameters.
- **Recommended fix:** Remove `:sold_count` from `permit`; keep mutations in models or services (for example existing `reserve_tickets!` on order create and a matching release on cancel).

6. Sql Injection can be done where we are filtering the events
          events = events.where("title LIKE '%#{params[:search]}%' OR description LIKE '%#{params[:search]}%'")
we should use bounded parameters here instead

- **File / lines:** `app/controllers/api/v1/events_controller.rb` — lines 9–10 (search filter uses string interpolation in SQL).
- **Category:** Security
- **Severity:** High
- **Description:** Interpolating `params[:search]` into SQL allows SQL injection via the search string. Impact depends on database configuration but this pattern should always be treated as unsafe.
- **Recommended fix:** Use bound placeholders, for example `where("title LIKE ? OR description LIKE ?", "%#{ActiveRecord::Base.sanitize_sql_like(params[:search])}%", ...)` for each column, or an equivalent safe query builder.

7. Inventory updates to tickets sold or purchased are not concurrency safe. We should lock the records while updating, so that the same seat is not booked by two users.

- **File / lines:** `app/models/ticket_tier.rb` — `reserve_tickets!` (lines 17–24): checks `available_quantity` then increments `sold_count` without a row lock; invoked from `Order` `after_create` (`app/models/order.rb` lines 39–43).
- **Category:** Data Integrity
- **Severity:** High
- **Description:** Concurrent requests can both pass the availability check before either save completes, so `sold_count` can exceed `quantity` (overselling). This is a time-of-check/time-of-use race without locking or conditional updates.
- **Recommended fix:** Run reservations inside a transaction with `with_lock` on the tier (or event) row, or use an atomic `UPDATE ... WHERE sold_count + ? <= quantity` pattern. Add tests that simulate concurrent orders.
