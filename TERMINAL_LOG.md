# Implementation log

This document summarizes work done against the issues captured in [REVIEW.md](REVIEW.md), the authorization plan that was executed, and what is still open.

---

## Authorization and scoping (completed)

### Goal

Authenticated users could act on any resource. We introduced **role-based authorization** with shared helpers and request specs.

### Plan (executed)

1. **Shared helpers on `ApplicationController`** ([app/controllers/application_controller.rb](app/controllers/application_controller.rb))
   - `render_forbidden` — consistent JSON `403` responses.
   - `require_organizer_or_admin!` — gate for event/tier mutations.
   - `authorize_event_management!(event = nil)` — admin bypass; organizers only for events they own (`event.user_id == current_user.id`). When used as a `before_action` with no argument, uses `@event`.
   - `authorize_order_access!(order)` — admin bypass; otherwise order must belong to `current_user`.
   - `orders_scope` — `Order.all` for admins, `current_user.orders` for everyone else.

2. **Orders** ([app/controllers/api/v1/orders_controller.rb](app/controllers/api/v1/orders_controller.rb))
   - `index` uses `orders_scope`.
   - `show` and `cancel` load the order then enforce `authorize_order_access!` via `before_action`.

3. **Events** ([app/controllers/api/v1/events_controller.rb](app/controllers/api/v1/events_controller.rb))
   - `create` / `update` / `destroy`: `require_organizer_or_admin!`.
   - `update` / `destroy`: load `@event`, then `authorize_event_management!`.

4. **Ticket tiers** ([app/controllers/api/v1/ticket_tiers_controller.rb](app/controllers/api/v1/ticket_tiers_controller.rb))
   - `index` stays public (no auth).
   - `create` / `update` / `destroy`: load event from `params[:event_id]`, `require_organizer_or_admin!`, `authorize_event_management!`.
   - `update` / `destroy`: resolve tier with `@event.ticket_tiers.find(params[:id])` so IDs cannot target another event’s tiers.

### Policy (as implemented)

| Area | Admin | Organizer | Attendee |
|------|--------|-----------|----------|
| Orders `index` / `show` / `cancel` | All orders | Own orders only | Own orders only |
| Orders `create` | Books as self | Same | Same |
| Events `create` / `update` / `destroy` | Any event | Own events only | Forbidden |
| Ticket tiers `create` / `update` / `destroy` | Any event’s tiers | Own event’s tiers only | Forbidden |
| Events `index` / `show`, ticket tiers `index` | Public | Public | Public |

---

## REVIEW.md issues — status

| # | Topic | Status | Notes |
|---|--------|--------|--------|
| 1 | Registration accepts `role` (privilege escalation) | **Not fixed** | [auth_controller.rb](app/controllers/api/v1/auth_controller.rb) still permits `:role` in `register_params`. |
| 2 | Any user could list/cancel any order | **Fixed** | Scoping + `authorize_order_access!` + `orders_scope`. |
| 3 | No `sold_out?` check before order create | **Not fixed** | Still to add in `OrdersController#create` / domain layer. |
| 4 | No authorization on events (attendee could CRUD) | **Fixed** | `require_organizer_or_admin!` + `authorize_event_management!` on mutations. |
| 5 | `sold_count` writable via API; should be business-logic only | **Not fixed** | `tier_params` still permits `:sold_count`; cancel path should release inventory in code. |
| 6 | SQL injection in events search | **Not fixed** | Interpolated `params[:search]` still present in [events_controller.rb](app/controllers/api/v1/events_controller.rb). |
| 7 | Ticket inventory updates not concurrency-safe | **Not fixed** | `TicketTier#reserve_tickets!` still needs locking / atomic updates + tests. |

---

## Tests added

Request specs (run in Docker, e.g. `docker compose build test` then `docker compose run --rm test bash -c "bundle exec rails db:test:prepare && bundle exec rspec …"`):

| File | Focus |
|------|--------|
| [spec/controllers/orders_controller_spec.rb](spec/controllers/orders_controller_spec.rb) | Index scope (attendee vs admin), show/cancel forbidden vs allowed |
| [spec/controllers/events_controller_spec.rb](spec/controllers/events_controller_spec.rb) | Create forbidden for attendee; organizer/admin create; update/destroy ownership + admin |
| [spec/controllers/ticket_tiers_controller_spec.rb](spec/controllers/ticket_tiers_controller_spec.rb) | Public index; create/update/destroy permissions; nested tier ID scoping (`404` when tier not under event) |

---

## Suggested next steps (from REVIEW.md)

1. Remove `role` from registration strong params; force `attendee` on signup.
2. Reject order creation when `event.sold_out?` (and align tier quantity checks).
3. Drop `:sold_count` from tier params; adjust `sold_count` only from order/cancel flows.
4. Replace raw search SQL with bound parameters and `sanitize_sql_like` (or equivalent).
5. Wrap `reserve_tickets!` (and any release on cancel) in transactions with row locks or conditional SQL updates; add concurrency-focused tests.

---

## Related commits (git history)

Look for commits whose subjects include:

- `test: add request specs for orders role-based authorization`
- `test: add request specs for events role-based authorization`
- `test: add request specs for ticket tiers role-based authorization`

Authorization code may live in the same branch as those commits or in earlier controller commits, depending on how you grouped changes.
