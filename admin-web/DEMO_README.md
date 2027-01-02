# AITU Booking — admin web demo (AIT-38 / AIT-40)

Run `npm run dev` in admin-web and open http://localhost:5173/demo.html.

This isolated React development demo uses synthetic fixtures and in-memory state. Refresh resets edits. It does not grant access to the real administrator panel or call privileged backend endpoints. Existing authentication is unchanged. The demo entry is served by the Vite development server, not included by default in the production build.

- Rooms: search, filter by building/floor/status, edit number, building, floor, capacity, type and availability; validation and explicit simulated failure.
- Bookings: date/room filters, detail drawer and hourly occupancy from the same local booking fixture. Cancelled bookings do not occupy a slot.
- Tests: six additional Vitest unit tests, run `npm test`. Verify local compilation with `npm run build`.

Remaining: live backend room and booking endpoints, server-side RBAC and cross-client consistency tests. Demo data are not synchronized with mobile.
