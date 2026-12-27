# AITU Booking — admin room demo (AIT-38)
Run `npm run dev` in admin-web and open http://localhost:5173/demo.html.
The isolated demo uses synthetic, in-memory room fixtures. Refresh resets edits.
Search and filter by building, floor and availability; edit number, building, floor, capacity, type and availability; validate input and simulate save failure.
Four additional Vitest tests cover room filtering, edits and errors. The production login entry is unchanged.
Remaining: real room endpoints, persistence and server-side RBAC. AIT-40 booking and occupancy view is added by the next dependent PR.
