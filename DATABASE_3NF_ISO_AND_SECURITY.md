# Database 3NF/BCNF, ISO Alignment, Auth Caching & Security Setup

> Production-grade checklist & setup guide for **Daily Meow: Habit Quest** (`Flutter + Supabase + Cloudflare R2 + GitHub`).  
> **Migration:** [0001_daily_meow_3nf_iso.sql](./supabase/migrations/0001_daily_meow_3nf_iso.sql) · **Seed:** [seed.sql](./supabase/seed.sql) · **CI:** [ci.yml](./.github/workflows/ci.yml)

---

## 1. Database Normalization Audit (1NF → 2NF → 3NF → BCNF)

> **"3 layered normalization"** = **Third Normal Form (3NF)** (and **BCNF** where practical). Checking our earlier v2.0 draft caught **6 real bugs** — all fixed in `0001_daily_meow_3nf_iso.sql` (`21` tables total: `6` catalog + `11` core 3NF/BCNF + `2` controlled read-caches + `2` privacy/audit).

| Form / Rule | Bug Found in Draft v2.0 | Fix in `0001_daily_meow_3nf_iso.sql` |
|---|---|---|
| **1NF** *(atomic values, no repeating lists)* | `quests.recurrence_rule = 'DAYS:1,3,5'` packed multiple weekdays into one `TEXT` string! | Added **`quest_schedule_days (quest_id, iso_dow)`** using **ISO 8601** weekday (`1=Mon … 7=Sun`). |
| **2NF / 3NF** *(composite FK integrity)* | Editing a quest's difficulty later could corrupt historical reward audits! | Added `reward_rule_ver` + `reward_difficulty` snapshot on `quest_completions` with **composite FK** to `reward_rules(rule_version, difficulty)`. |
| **3NF** *(referential integrity)* | Missing FKs on `adventurers.current_region` and `story_entries.region_id`. | Both now strictly reference `public.journey_regions(id)`. |
| **3NF** *(no transitive / mixed concerns)* | `level` depended on `total_xp`; preferences mixed with identity inside `adventurers`. | Split **`user_preferences`** from **`adventurers`**, added **`xp_levels`** lookup table (`1..20`), and isolated derived counters into **`user_progress_cache`**. |
| **BCNF** *(superkey constraint)* | Nothing stopped a cat from equipping **two hats** simultaneously in DB! | `item_definitions` exposes `UNIQUE(id, slot)`; `inventory_items` carries composite FK `(item_id, slot)` + partial unique index **`uq_one_equipped_per_slot WHERE equipped = true`**. |
| **Intentional Read-Caches** *(allowed exception!)* | Storing `resource_balances` & `user_progress_cache` alongside ledger/completions looks denormalized. | **Standard fintech/game pattern:** Read-caches for `O(1)` Home screen loads, reconciled against append-only `resource_ledger` & `quest_completions` via **`verify_user_integrity(user_id)`**! |

*(Also documented: `resource_ledger.source_id` is a standard polymorphic UUID reference across completion/story/claim/shop events, and `user_story_log.gold_awarded` intentionally snapshots the bonus paid at unlock time so future balance tweaks never rewrite history.)*

---

## 2. ISO Alignment Matrix ("Pasok sa ISO")

> *Honest note:* Formal ISO **certification** requires a paid organizational audit (not needed for an MVP). Aligning your schema and architecture to these standards from Day 1 makes the app enterprise-clean and easy to scale later.

| Standard | What It Covers | How Daily Meow Aligns |
|---|---|---|
| **ISO 8601** | Dates, UTC timestamps, weekdays | All timestamps use `TIMESTAMPTZ` (UTC); `quest_schedule_days.iso_dow` uses `1=Mon .. 7=Sun`; `scheduled_date` uses `YYYY-MM-DD`. |
| **ISO/IEC 9075** | Standard SQL integrity | Strong types, enums, `CHECK` constraints, FKs, parameterized RPCs, zero string-concatenated SQL. |
| **ISO/IEC 27001 / 27002** | Information security controls | Least-privilege RLS (`REVOKE ALL` default), `SECURITY DEFINER` w/ `SET search_path = ''`, tamper-evident `tr_resource_ledger_immutable` trigger, secret scanning (`gitleaks`), separated `dev` vs `prod` projects, backups + restore testing. |
| **ISO/IEC 27701 / GDPR / PH RA 10173** | Privacy by design & data rights | Minimal PII collected, **`user_consents`** (versioned Privacy/ToS acceptance), **`security_audit_logs`** anonymized (`ON DELETE SET NULL`), JSON export + **`delete-account`** erasure (`SET LOCAL app.allow_erasure = 'true'`), external web deletion URL. |
| **ISO/IEC 25010** | Software quality | Idempotent offline queue, atomic transactions, PostHog/Sentry observability, `verify_user_integrity()` reconciliation check. |

---

## 3. Access Token, Refresh Token Rotation & 3-Layer Caching

```mermaid
flowchart LR
    App["Flutter App"] --> Sec["Secure Storage\n(Keychain / EncryptedPrefs)\nONLY Access + Refresh Tokens"]
    App --> Mem["Layer 2: Riverpod Memory\n+ CachedNetworkImage Disk"]
    App --> Drift["Layer 3: Drift SQLite\nRead Cache + Offline Queue\n(NO tokens inside!)"]
    App -->|Bearer Short-Lived JWT| Supa["Supabase Auth + Postgres RPC"]
    App -->|Immutable Versioned Assets| R2["Layer 1: Cloudflare R2 CDN\nCache-Control: max-age=31536000, immutable"]
```

- **Access Token (JWT):** Short-lived (`1 hour` default in Supabase Auth). Sent in `Authorization: Bearer <jwt>` on every PostgREST / RPC call.
- **Refresh Token Rotation + Reuse Detection:** Enable **Refresh Token Rotation** in Supabase Auth Dashboard (`single-use`). If a stolen refresh token is ever replayed, Supabase automatically invalidates the entire session family!
- **WHERE to store tokens in Flutter:** **`flutter_secure_storage`** (iOS Keychain + Android Keystore/EncryptedSharedPreferences). **NEVER** store tokens in `SharedPreferences`, Drift/SQLite, logs, or Crashlytics/Sentry!
- **3-Layer Cache Rules:**
  1. **CDN (`Cloudflare R2`):** Put versioned folder `v1/` with `Cache-Control: public, max-age=31536000, immutable`. When replacing an icon, bump key to `v2/` (instant cache-bust, zero stale images!).
  2. **Memory & Image Disk:** Keep catalog tables (`xp_levels`, `item_definitions`, `journey_regions`, `achievements`) in Riverpod `keepAlive` providers; invalidate user balances/quests after every RPC response.
  3. **Offline Persistent (`Drift`):** Cache today's quests + story card + pending `Idempotency-Key` completions. **Wipe ALL Drift + Riverpod + Image caches on logout & account deletion** so the next user never sees old data!

---

## 4. "Mga Nakalimutan Mo" — Industry Security Checklist (OWASP MASVS / ASVS)

| # | Control | Why It Matters / Exact Implementation |
|---|---|---|
| 1 | **Publishable vs Secret Keys** | Flutter (`env/dev.json` via `--dart-define-from-file`) holds **ONLY** `SUPABASE_URL` & `SUPABASE_PUBLISHABLE_KEY` (anon). **NEVER** ship `service_role`, DB password, R2 secret key, or Apple `.p8` inside the APK/IPA! |
| 2 | **Dev vs Prod Isolation** | Use **two separate Supabase projects** (`daily-meow-dev` & `daily-meow-prod`) + separate R2 prefixes. Never run experimental migrations on prod! |
| 3 | **GitHub Hardening** | Enable **Private repo**, **Branch protection on `main`** (PR required + CI pass), **Secret Scanning + Push Protection**, and **Dependabot** ([dependabot.yml](./.github/dependabot.yml)). |
| 4 | **CAPTCHA / Auth Abuse** | Enable **Cloudflare Turnstile** on Supabase Auth signup/password reset + tune rate limits (prevents bot account spam). |
| 5 | **Supabase Security Advisor** | Run the built-in **Security Advisor** after every migration — verify zero un-RLS'd tables and zero permissive `USING (true)` write policies! |
| 6 | **Android Transport & Backup** | Set `android:usesCleartextTraffic="false"` (HTTPS only) and `android:allowBackup="false"` (or exclude `flutter_secure_storage` XML from cloud backups). |
| 7 | **Release Binary Hardening** | Build releases with `flutter build appbundle --obfuscate --split-debug-info=debug-info/` (upload symbols to Sentry privately — gitignored!). |
| 8 | **Safe Telemetry (No PII Leak)** | In Sentry: **`sendDefaultPii: false`** + scrub `Authorization` headers. In PostHog: use pseudonymous `user_id` UUID (never email or quest titles with sensitive journal notes!). |
| 9 | **Input & Prompt Safety** | Validate all strings length/charset via DB `CHECK`s + Flutter validators; validate `timezone` against `pg_timezone_names` inside RPCs; enforce `24h` tz-change cooldown. |
| 10 | **App Check / Integrity** *(v1.1)* | Optional later: Play Integrity / iOS DeviceCheck if API abuse appears. Not blocking MVP with RLS + daily caps. |
| 11 | **Encrypted Backups + Restore Test** | Enable automated daily backups (+ PITR once on Supabase Pro). **Test restoring a backup at least once before public launch!** |
| 12 | **Apple 4.8 / 5.1.1(v) Revocation** | When deleting an account, revoke Sign in with Apple refresh token server-side inside the `delete-account` Edge Function, and set `SET LOCAL app.allow_erasure = 'true'` before deleting `auth.users`. |
| 13 | **Local Token Storage Audit** | Pass custom `Supabase.initialize(..., localStorage: SecureLocalStorage())` adapter backed by `flutter_secure_storage` — check that `supabase_flutter` default `shared_preferences` isn't left holding the session JWT! |

---

## 5. Step-by-Step Account & Key Setup Guide

**Detected on this PC already:** `git 2.50.1`, `flutter` (`C:\dev\flutter\bin`), `dart 3.8.1`, `node v22.17.1`, `npm 10.9.2`, **`docker 29.1.5`**!  
*(Not installed yet: `gh`, `supabase` global CLI — we can use `npx supabase` without global install! — `gitleaks`, `wrangler`.)*

### Step A — GitHub Repository (Never commit `.env` or `env/dev.json`!)
```powershell
cd "c:\Users\LichtBlade\Downloads\daily meow"
git init -b main
git add .
git status   # DOUBLE-CHECK: no .env, no env/dev.json, no *.p8!
git commit -m "chore: initial docs, CI, env templates, and 3NF/ISO SQL migration"
# Create a PRIVATE repo on github.com named "daily-meow", then:
git remote add origin https://github.com/<YOUR_USER>/daily-meow.git
git push -u origin main
```
Then on GitHub → **Settings**:
1. **Code security** → Enable **Secret scanning** & **Push protection**.
2. **Branches** → Add rule on `main` → Require PR + require `Secret Scan (gitleaks)` & `Supabase SQL Migration Check`.

### Step B — Supabase (Local Dev via Docker + Cloud `dev` / `prod`)
1. Create **two projects** in [supabase.com](https://supabase.com): `daily-meow-dev` and `daily-meow-prod` (choose closest region, e.g. Singapore `ap-southeast-1` for PH/SEA!). Save DB passwords in a password manager (Bitwarden/1Password) — **never in chat!**
2. Auth settings (both projects):
   - Enable **Anonymous Sign-Ins** (guest-first onboarding!)
   - Enable **Refresh Token Rotation** + reuse interval `10s`
   - Configure **Email + Google + Sign in with Apple** redirect URLs
   - Enable **Cloudflare Turnstile** CAPTCHA before public launch
3. Run our migration locally first using Docker + `npx supabase`:
```powershell
npx supabase init      # only if supabase/config.toml doesn't exist yet
npx supabase start     # spins up local Postgres in Docker!
npx supabase db reset  # applies 0001_daily_meow_3nf_iso.sql + seed.sql cleanly!
```
4. Once local tests pass, link & push to cloud `dev`:
```powershell
npx supabase login
npx supabase link --project-ref <YOUR_DEV_PROJECT_REF>
npx supabase db push
```
5. Copy **only** `SUPABASE_URL` + **Publishable (`anon`) key** into your local gitignored `env/dev.json` (copied from `env/dev.example.json`)!

### Step C — Flutter Local Run With Safe Env Injection
```powershell
copy env\dev.example.json env\dev.json
# Fill dev values locally (gitignored!) — NEVER paste service_role here!
flutter run --dart-define-from-file=env/dev.json
```

### Step D — Cloudflare R2 + Pages, PostHog & Sentry
- **Cloudflare R2:** Create bucket `daily-meow-assets`, attach custom domain `cdn.<your-domain>` with `Cache-Control: public, max-age=31536000, immutable` on `v1/`. Keep R2 API keys strictly in CI / local uploader script (never in Flutter!).
- **Cloudflare Pages:** Tiny static site for `/privacy`, `/terms`, `/support`, and **`/delete-account`** (Google Play requirement!).
- **PostHog + Sentry:** Create separate `dev` & `prod` projects; copy only the **client-safe** public ingestion key (`phc_...`) & `SENTRY_DSN` into `env/dev.json` / `env/prod.json`.
