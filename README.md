# Daily Moods Clothing — Admin Management System

**Stack:** React 19 + TypeScript + Vite + Tailwind 4 (your Figma export, unchanged UI) · **Supabase** (Postgres, Auth, Storage, Realtime) · deploy on Vercel/Netlify/Cloudflare Pages.
Why: no custom server needed — Row Level Security protects data, Realtime keeps dashboards live, Storage hosts product images.

## Setup
1. Create a Supabase project. In **SQL Editor** run `supabase/schema.sql`, then `supabase/seed.sql`.
2. **Auth → Providers → Email**: disable "Allow new users to sign up". **Auth → Users → Add user** (e.g. admin@dailymoods.ph + password).
3. `cp .env.example .env` and fill in Project URL + anon key (Settings → API).
4. `pnpm install && pnpm dev`, then log in with the user from step 2.

## What's live
Login/logout (Supabase Auth, email login) · products CRUD + image upload to Storage · inventory stock updates · orders + status changes · customers with order history · dashboard/report KPIs, sales chart, category donut, best sellers, low stock — all computed from DB · profile, password and notification prefs · Realtime refresh on any table change · CSV exports.

## Notes
- Seed includes the 6 Figma orders plus ~320 historical orders (last 12 months) so charts have real shape.
- Dashboard KPI deltas are now computed (today vs yesterday); the hardcoded deltas on Total Products / Low Stock were dropped since no real source exists.
- Login accepts email only (Supabase Auth); the Figma label says "username or email".
- Cancelling an order does not auto-restock; add a Postgres trigger if you want that.
