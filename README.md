# Daily Meow — Backend (`Supabase + PostgreSQL`)

Independent backend repository for **Daily Meow: Habit Quest** (`https://github.com/Frinz1/Daily-Meow-Backend`).

## Contents
- `supabase/migrations/0001_daily_meow_3nf_iso.sql` — 21-table **3NF/BCNF** schema, RLS + least-privilege grants on every table, immutable audit triggers, and `verify_user_integrity()` reconciliation check
- `supabase/seed.sql` — Reference seed (`xp_levels` 1–20, `reward_rules`, 5 sequential regions, 6 cosmetics, 5 achievements, 20 curated story chapters)
- `.env.example` — Server / Edge Function / CI secret template (**never commit real `.env`!**)
- `DAILY_MEOW_MVP_SPEC.md` — Frozen v2.0 architecture, economy & RPC contract
- `DATABASE_3NF_ISO_AND_SECURITY.md` — 1NF–BCNF audit, ISO matrix, token rotation, caching & OWASP checklist
- `STORY_BIBLE.md` — 20 curated Daily Adventure Log chapters

## Related Repo
- Frontend (Flutter): `https://github.com/Frinz1/Daily-Meow-Frontend`

## Push Migrations to Supabase Cloud (`daily-meow-dev`)
```powershell
npx supabase login
npx supabase link --project-ref <YOUR_DEV_PROJECT_REF>
npx supabase db push
```
*(Run `0001_daily_meow_3nf_iso.sql` + `seed.sql` only against `dev` first — never test on `prod`!)*
