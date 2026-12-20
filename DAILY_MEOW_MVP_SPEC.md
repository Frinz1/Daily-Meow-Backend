# Daily Meow: Habit Quest — Frozen MVP Build Specification (v2.0)

> **Status:** **FROZEN v2.0** — Build-ready engineering source of truth (replaces v1.0 & ChatGPT drafts)  
> **Companion docs:** [PRODUCT.md](https://github.com/Frinz1/Daily-Meow-Frontend/blob/main/PRODUCT.md) · [DESIGN.md](https://github.com/Frinz1/Daily-Meow-Frontend/blob/main/DESIGN.md) · [ASSET_ART_BIBLE.md](https://github.com/Frinz1/Daily-Meow-Frontend/blob/main/ASSET_ART_BIBLE.md) · [STORY_BIBLE.md](./STORY_BIBLE.md) · [README.md](./README.md)  
> **Stack:** **Flutter + Dart 3** · **Supabase** (Auth, PostgreSQL 15+, RLS, `SECURITY DEFINER` RPCs, Edge Functions) · **Cloudflare R2** (art CDN) · **Cloudflare Pages** (legal + web deletion URL)  
> **Date:** December 21, 2026

---

## 1. Frozen Core Decisions (v2.0)

| Area | Locked MVP Decision |
|---|---|
| **Brand** | **Daily Meow: Habit Quest** *(run formal USPTO/EUIPO Class 9 & 41 check before logo spend)* |
| **Hero Model** | **The orange cat IS the playable adventurer** (1 character, user-named — zero human avatar) |
| **Resources** | **`XP` (progression) + `Gold` (cosmetic shop)** ONLY. *`Crystals`, `Materials`, and `Crafting` deferred to v2 / P2.* |
| **Core Loop** | Complete real-world quest → earn `XP` + `Gold` → trigger **Daily Adventure Log** (2-sentence curated region story + `+5 Gold/day`) → buy & equip cosmetics → unlock milestone regions |
| **Psychology** | **Honor-system**, zero HP/item loss, zero sick/sad mascot, **Pause Mode**, **5s Undo**, **`4:00 AM` IANA timezone reset** |
| **Backend & Motion** | **Supabase RPCs** (no NestJS in MVP) · **Static WebP + native Flutter springs + 3 Lottie bursts** (no Rive watermark/Cadet fee in MVP) |
| **Assets** | **`30` visual/motion assets + `4` tiny SFX** (see [ASSET_ART_BIBLE.md](https://github.com/Frinz1/Daily-Meow-Frontend/blob/main/ASSET_ART_BIBLE.md)) |
| **Theme** | **Dark-only MVP** (no light mode in v1.0) |

---

## 2. Locked Tech Stack

| Layer | Package / Service | Rule |
|---|---|---|
| Mobile UI | **Flutter stable + Dart 3** | Single iOS + Android codebase |
| State & Routing | `flutter_riverpod` + `go_router` | Typed routes + guest/onboarding redirect guards |
| Backend | `supabase_flutter` | Auth + PostgREST reads (RLS) + RPC mutations |
| Models & Offline | `freezed` + `json_serializable` + `drift` | Local cache + persistent offline queue (`Idempotency-Key` UUIDv4) |
| Assets & Motion | `cached_network_image` + `lottie` | Lazy-load region/map art from **Cloudflare R2** (**\$0 egress**, 10 GB free) |
| Fonts (Offline) | **`Lora`** + **`Nunito Sans`** (`assets/fonts/`) | Bundle `.ttf` locally — **never** runtime Google Fonts fetch |
| Icons (Chrome) | `lucide_icons_flutter` (or `phosphor_flutter`) | Zero emoji icons in nav/buttons/chrome |
| Audio & Haptics | `audioplayers` + `HapticFeedback` | 4 SFX (`<30 KB` each), mutable in Settings |
| Observability | `posthog_flutter` + `sentry_flutter` | Wired in Sprint 2 (D1/D7/D30 + crash-free rate) |
| Static Web | **Cloudflare Pages** | Privacy Policy, Terms, Support, **Google Play external account-deletion URL** |

---

## 3. Navigation (5 Bottom Slots) & MVP Screens

**Bottom Nav Bar:** `Home` | `Quests` | **`+` Quick-Add** *(modal trigger, not a route tab)* | `Shop` *(Inventory + Shop sub-tabs)* | `Hero`  
**Header Bar (Home):** Notifications bell (`/notifications`) + Settings gear (`/settings`).

| Route | Screen | Priority | Purpose & UX Rule |
|---|---|---|---|
| `/onboarding` | First-Run Setup | **P0** | Guest-first (no login wall!), name your cat, pick 3 starter quests, **earn 1st reward + Story Card BEFORE push-permission prompt** |
| `/auth` | Sign In / Link Guest | **P0** | Email/password + Reset + **Google + Sign in with Apple** (equal prominence, Apple Guideline 4.8) |
| `/home` | Today's Hall | **P0** | Greeting, cat (`idle` + equipped overlays), Lv/XP bar, Gold pill, Active Days pill, **Daily Adventure Log card**, **today's due quests only** (1-tap complete → inline toast + **5s Undo**) |
| `/quests` | Quest Board | **P0** | Full list, category filter chips, templates, archive/soft-delete, history sheet |
| *(modal)* | Quick-Add / Edit Quest | **P0** | **5 core fields only:** Title (`1–80`), Category (`HEALTH/KNOWLEDGE/DISCIPLINE/PERSONAL/SPECIAL`), Frequency (`NONE/DAILY/WEEKDAYS/DAYS:...`), Difficulty (`EASY/NORMAL/HARD/EPIC`), Reminder (optional) |
| *(modal)* | Milestone Celebration | **P0** | **ONLY** for `EPIC` quests, Daily All-Clear, Level-Up, Region Unlock, Achievement Unlock *(NO full-screen modal on Easy/Normal!)* |
| `/story/:logId` | Adventure Log Reader | **P0** | Expanded chapter card + past story journal list (`user_story_log`) |
| `/shop` | Treasury (Shop + Bag) | **P0/P1** | Sub-tabs: **Shop** (buy 6 Gold cosmetics + live cat try-on) & **Inventory** (owned cosmetics + equip/unequip) |
| `/hero` | Character Profile | **P1** | Cat (`idle` + overlays), cat name, rank title, Lv/XP, equipped slots (`HEAD/NECK/ACCESSORY`), **Journey Map entry card** (pushes `/journey`), 5 Achievements, stats |
| `/journey` | Journey Map | **P1** | Continuous storybook map + fog-of-war + 5 sequential milestone pins + claimable `+50 Gold` region rewards |
| `/notifications` | Alerts & Reminders | **P1** | Milestones feed + quiet-hours reminder toggle |
| `/settings` | Preferences & Legal | **P0** | IANA timezone, `day_start_hour` (`0–12`, default `4`), **Pause Mode**, SFX/Haptics, Reduced Motion, Link Guest, Export JSON, Privacy/Terms, **Delete Account** |

*(Detailed colors, typography, spacing, WCAG ratios, and component specs live in [DESIGN.md](https://github.com/Frinz1/Daily-Meow-Frontend/blob/main/DESIGN.md).)*

---

## 4. Frozen Economy (`XP` + `Gold` Only, `rule_version = 1`)

### 4.1 Quest Rewards (`reward_rules`)

| Difficulty | XP | Gold | Example Habits |
|---|---|---|---|
| `EASY` | `10` | `2` | Drink water, vitamins, 5-min stretch |
| `NORMAL` | `20` | `5` | Read 20 min, journal, walk, morning stretch |
| `HARD` | `35` | `10` | Full workout, 60-min deep study |
| `EPIC` | `75` | `20` | Major weekly milestone *(max `1` rewarded/local day)* |

- **Soft daily anti-farm cap:** First `10` completed quests per local day grant rewards; `11+` still record completion with `0 XP / 0 Gold` (zero shame).
- **Daily Adventure Log Bonus:** Completing `≥1` quest on a local day unlocks that day's curated chapter + **`+5 Gold`** (`UNIQUE(user_id, scheduled_date)`).
- **Milestone Gold Bonuses (no Crystals!):**
  - Daily All-Clear (`≥3` quests in one local day, once/day): **`+5 Gold`**
  - Level-Up (every level gained): **`+15 Gold`**
  - Region Unlock claim (Regions 2–5): **`+50 Gold`** each
  - Active-Days Milestone (`7 / 14 / 30` total active days): **`+25 / +50 / +100 Gold`**
  - Achievements (5 badges): **`+20 / +20 / +35 / +35 / +75 Gold`**
- **Day-1 Starter Guarantee:**
  - *Morning Stretch* (`NORMAL`: `20 XP, 5G`) + *Drink Water* (`EASY`: `10 XP, 2G`) + *Read for 20 Minutes* (`NORMAL`: `20 XP, 5G`) + Daily Story (`+5G`) + All-Clear (`+5G`) + Level 2 (`+15G`) = **`50 XP, 37 Gold`** → **Guaranteed Level 2 AND first cosmetic (*Leaf Sprout Pin*, `30G`) unlockable on Day 1!**

### 4.2 XP Level Curve: `xpToNext(L) = round(50 + 35 × (L - 1)^1.2)`

| Level | `xpToNext` | Cum. XP | Casual (`50 XP/d`) | Engaged (`85 XP/d`) | Rank Title |
|---|---|---|---|---|---|
| 1 | `50` | `0` | `0.0 d` | `0.0 d` | *Whisker Novice* |
| 2 | `85` | `50` | **`1.0 d`** ✅ | `0.6 d` | *Little Explorer* |
| 5 | `235` | `446` | `8.9 d` | `5.2 d` | *Pathfinder* |
| 10 | `539` | `2,209` | `44.2 d` | `26.0 d` | *Trailblazer* |
| 15 | `881` | `5,575` | `111.5 d` | `65.6 d` | *Starward Scout* |
| 20 | `1,248` | `10,705` | `214.1 d` | `125.9 d` | *Legend of Meow* |

### 4.3 Sequential Milestone-Based Regions (Never Raw XP Alone!)

| # | Region ID | Name | Concrete Unlock Condition *(Sequential!)* | Hero Art in MVP? | Claim Reward |
|---|---|---|---|---|---|
| 1 | `whispering_woods` | Whispering Woods | Finish onboarding | Yes (`reg_whispering_woods`) | — (Start) |
| 2 | `crystal_highlands` | Crystal Highlands | `active_days >= 7` | Yes (`reg_crystal_highlands`) | `+50 Gold` |
| 3 | `sunstone_desert` | Sunstone Desert | *Highlands* unlocked + `hard_epic_count >= 5` | Fog pin (art v1.1) | `+50 Gold` |
| 4 | `emberfall` | Emberfall | *Sunstone* unlocked + `active_days >= 30` | Fog pin (art v1.1) | `+50 Gold` |
| 5 | `celestial_kingdom` | Celestial Kingdom | *Emberfall* unlocked + `active_days >= 60` + `hard_epic_count >= 15` | Fog pin (art v1.1) | `+50 Gold` |

**Definition of `active_day`:** Distinct `scheduled_date` with `≥1` non-reversed row in `quest_completions`. **Never** maintain a blind `+1` counter — recompute `COUNT(DISTINCT scheduled_date)` inside RPCs so **Undo** always stays exact!

### 4.4 Starter Gold Shop (6 Cosmetics — Every Item Renders on `cat_idle`!)

| Item ID | Name | Slot | Rarity | Price (Gold) | Base Pace (`17G/d` casual · `27G/d` engaged)* |
|---|---|---|---|---|---|
| `head_sprout` | Leaf Sprout Pin | `HEAD` | `COMMON` | `30 G` | `1.8 d` / `1.1 d` *(Day 1 w/ bonus!)* |
| `neck_scout_scarf` | Scout Scarf | `NECK` | `COMMON` | `60 G` | `3.5 d` / `2.2 d` |
| `acc_satchel` | Leather Satchel | `ACCESSORY` | `UNCOMMON` | `100 G` | `5.9 d` / `3.7 d` |
| `head_adv_hat` | Adventurer Hat | `HEAD` | `RARE` | `160 G` | `9.4 d` / `5.9 d` |
| `acc_lantern` | Lantern Charm | `ACCESSORY` | `RARE` | `220 G` | `12.9 d` / `8.1 d` |
| `neck_star_cape` | Starlight Cape | `NECK` | `EPIC` | `320 G` | `18.8 d` / `11.9 d` |

*\*Excludes milestone bonuses (+5G All-Clear, +15G Level-Up, +50G Region, Achievements), which reward active players faster.*

### 4.5 MVP Achievements (5 Badges)

1. `first_step` — Complete 1st quest (`+20 Gold`)
2. `daily_trio` — Complete 3 quests in one local day (`+20 Gold`)
3. `active_7` — Reach 7 active days (`+35 Gold`)
4. `first_gear` — Buy & equip 1st cosmetic (`+35 Gold`)
5. `highlands_arrived` — Unlock *Crystal Highlands* (`+75 Gold`)

---

## 5. Frozen Supabase PostgreSQL Schema (v2.0)

```sql
-- Enums (v2.0: XP + GOLD only!)
CREATE TYPE public.resource_type   AS ENUM ('XP', 'GOLD');
CREATE TYPE public.difficulty_tier AS ENUM ('EASY', 'NORMAL', 'HARD', 'EPIC');
CREATE TYPE public.quest_category  AS ENUM ('HEALTH', 'KNOWLEDGE', 'DISCIPLINE', 'PERSONAL', 'SPECIAL');
CREATE TYPE public.item_slot       AS ENUM ('HEAD', 'NECK', 'ACCESSORY');
CREATE TYPE public.item_rarity     AS ENUM ('COMMON', 'UNCOMMON', 'RARE', 'EPIC');
CREATE TYPE public.ledger_source   AS ENUM (
  'QUEST_COMPLETE', 'QUEST_UNDO_REVERSAL', 'DAILY_STORY_BONUS',
  'DAILY_ALL_CLEAR', 'LEVEL_UP_BONUS', 'ACTIVE_DAYS_BONUS',
  'REGION_MILESTONE', 'ACHIEVEMENT_CLAIM', 'SHOP_PURCHASE'
);

-- Profile & settings
CREATE TABLE public.adventurers (
  user_id          UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  cat_name         TEXT NOT NULL CHECK (char_length(cat_name) BETWEEN 1 AND 24),
  timezone         TEXT NOT NULL DEFAULT 'UTC',       -- Validated IANA tz (never fixed offset!)
  day_start_hour   SMALLINT NOT NULL DEFAULT 4 CHECK (day_start_hour BETWEEN 0 AND 12),
  tz_updated_at    TIMESTAMPTZ,                       -- Optional 24h cooldown against tz-flip farming
  pause_mode       BOOLEAN NOT NULL DEFAULT false,
  sfx_enabled      BOOLEAN NOT NULL DEFAULT true,
  haptics_enabled  BOOLEAN NOT NULL DEFAULT true,
  reduced_motion   BOOLEAN NOT NULL DEFAULT false,
  onboarding_done  BOOLEAN NOT NULL DEFAULT false,
  current_region   TEXT NOT NULL DEFAULT 'whispering_woods',
  total_xp         BIGINT NOT NULL DEFAULT 0 CHECK (total_xp >= 0),
  level            INT NOT NULL DEFAULT 1 CHECK (level >= 1),
  active_days      INT NOT NULL DEFAULT 0 CHECK (active_days >= 0),
  hard_epic_count  INT NOT NULL DEFAULT 0 CHECK (hard_epic_count >= 0),
  created_at       TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.reward_rules (
  rule_version  INT NOT NULL,
  difficulty    public.difficulty_tier NOT NULL,
  xp            INT NOT NULL,
  gold          INT NOT NULL,
  is_active     BOOLEAN NOT NULL DEFAULT true,
  PRIMARY KEY (rule_version, difficulty)
);

-- Quests (soft delete keeps history intact)
CREATE TABLE public.quests (
  id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id             UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  title               TEXT NOT NULL CHECK (char_length(title) BETWEEN 1 AND 80),
  category            public.quest_category NOT NULL DEFAULT 'PERSONAL',
  difficulty          public.difficulty_tier NOT NULL DEFAULT 'NORMAL',
  recurrence_rule     TEXT NOT NULL DEFAULT 'DAILY',  -- NONE | DAILY | WEEKDAYS | DAYS:1,3,5
  reminder_local_time TIME,
  archived_at         TIMESTAMPTZ,
  deleted_at          TIMESTAMPTZ,
  created_at          TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_quests_user_active
  ON public.quests (user_id) WHERE deleted_at IS NULL AND archived_at IS NULL;

-- Completions (partial unique index allows re-completing after Undo!)
CREATE TABLE public.quest_completions (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id         UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  quest_id        UUID NOT NULL REFERENCES public.quests(id),
  scheduled_date  DATE NOT NULL,                      -- Never rewritten on future tz change!
  idempotency_key TEXT NOT NULL,
  reward_rule_ver INT NOT NULL,
  reward_granted  BOOLEAN NOT NULL DEFAULT true,
  reversed_at     TIMESTAMPTZ,
  completed_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, idempotency_key)
);
CREATE UNIQUE INDEX uq_active_quest_completion
  ON public.quest_completions (quest_id, scheduled_date) WHERE reversed_at IS NULL;
CREATE INDEX idx_completions_user_date
  ON public.quest_completions (user_id, scheduled_date DESC);

-- Balances & append-only ledger (direct writes REVOKED from authenticated!)
CREATE TABLE public.resource_balances (
  user_id   UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  resource  public.resource_type NOT NULL,
  amount    BIGINT NOT NULL DEFAULT 0 CHECK (amount >= 0),
  PRIMARY KEY (user_id, resource)
);

CREATE TABLE public.resource_ledger (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id         UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  resource        public.resource_type NOT NULL,
  delta           BIGINT NOT NULL CHECK (delta <> 0),
  source_type     public.ledger_source NOT NULL,
  source_id       UUID NOT NULL,
  reversal_of_id  UUID REFERENCES public.resource_ledger(id),
  rule_version    INT,
  idempotency_key TEXT NOT NULL,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, idempotency_key, resource)
);
CREATE INDEX idx_ledger_user_created
  ON public.resource_ledger (user_id, created_at DESC);

-- Daily Adventure Log (curated, no LLM!)
CREATE TABLE public.story_entries (
  id              TEXT PRIMARY KEY,                   -- e.g. 'ww_01_mossy_compass'
  region_id       TEXT NOT NULL,
  category_tag    public.quest_category,              -- NULL = any category
  chapter_order   INT NOT NULL,                       -- For continuity ordering
  title           TEXT NOT NULL,
  body            TEXT NOT NULL,                      -- 2-sentence storybook entry
  gold_bonus      INT NOT NULL DEFAULT 5,
  is_fallback     BOOLEAN NOT NULL DEFAULT false
);

CREATE TABLE public.user_story_log (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id         UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  story_entry_id  TEXT NOT NULL REFERENCES public.story_entries(id),
  scheduled_date  DATE NOT NULL,
  chapter_number  INT NOT NULL,                       -- Sequential per user (Chapter 01, 02...)
  gold_awarded    INT NOT NULL DEFAULT 5,
  unlocked_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, scheduled_date)
);

-- Cosmetics catalog vs ownership
CREATE TABLE public.item_definitions (
  id          TEXT PRIMARY KEY,
  name        TEXT NOT NULL,
  slot        public.item_slot NOT NULL,
  rarity      public.item_rarity NOT NULL,
  price_gold  INT NOT NULL CHECK (price_gold > 0),
  icon_key    TEXT NOT NULL,
  overlay_key TEXT NOT NULL,
  is_active   BOOLEAN NOT NULL DEFAULT true
);

CREATE TABLE public.inventory_items (
  user_id     UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  item_id     TEXT NOT NULL REFERENCES public.item_definitions(id),
  equipped    BOOLEAN NOT NULL DEFAULT false,
  acquired_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, item_id)
);

-- Regions, Achievements & Push Tokens
CREATE TABLE public.journey_regions (
  id                TEXT PRIMARY KEY,
  name              TEXT NOT NULL,
  sort_order        SMALLINT NOT NULL UNIQUE,
  req_region_id     TEXT REFERENCES public.journey_regions(id),
  req_active_days   INT NOT NULL DEFAULT 0,
  req_hard_epic     INT NOT NULL DEFAULT 0,
  gold_reward       INT NOT NULL DEFAULT 50,
  hero_art_key      TEXT
);

CREATE TABLE public.user_region_claims (
  user_id    UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  region_id  TEXT NOT NULL REFERENCES public.journey_regions(id),
  claimed_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, region_id)
);

CREATE TABLE public.achievements (
  id          TEXT PRIMARY KEY,
  title       TEXT NOT NULL,
  description TEXT NOT NULL,
  gold_reward INT NOT NULL,
  badge_key   TEXT NOT NULL
);

CREATE TABLE public.user_achievements (
  user_id        UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  achievement_id TEXT NOT NULL REFERENCES public.achievements(id),
  claimed_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, achievement_id)
);

CREATE TABLE public.device_tokens (
  id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id    UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  platform   TEXT NOT NULL CHECK (platform IN ('ios', 'android')),
  token      TEXT NOT NULL UNIQUE,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
```

---

## 6. Hardened `SECURITY DEFINER` RPC Security Template

Every authoritative mutation RPC **must** follow this exact hardening pattern:

```sql
CREATE OR REPLACE FUNCTION public.complete_quest(
  p_quest_id          UUID,
  p_idempotency_key   TEXT,
  p_client_local_date DATE DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''                  -- Empty search_path blocks object-shadowing attacks!
AS $$
DECLARE
  v_uid        UUID := auth.uid();
  v_tz         TEXT;
  v_reset_hr   SMALLINT;
  v_server_day DATE;
  v_target_day DATE;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  -- Load user's real IANA timezone + 4:00 AM reset hour (DST-safe!)
  SELECT timezone, day_start_hour INTO v_tz, v_reset_hr
  FROM public.adventurers
  WHERE user_id = v_uid
  FOR UPDATE;

  v_server_day := ((now() AT TIME ZONE v_tz) - pg_catalog.make_interval(hours => v_reset_hr))::DATE;
  v_target_day := COALESCE(p_client_local_date, v_server_day);

  -- Offline replay guard: reject future dates and anything older than 7 days
  IF v_target_day > v_server_day OR v_target_day < (v_server_day - 7) THEN
    RAISE EXCEPTION 'INVALID_SCHEDULED_DATE' USING ERRCODE = '22007';
  END IF;

  -- (1) Verify quest ownership & not soft-deleted
  -- (2) INSERT quest_completions (on unique_violation -> return existing receipt idempotently!)
  -- (3) Enforce 10/day & 1 EPIC/day soft cap; insert resource_ledger + atomic upsert resource_balances
  -- (4) Recompute active_days = COUNT(DISTINCT scheduled_date) & hard_epic_count (never naive +1!)
  -- (5) First completion on v_target_day -> select unseen story_entry for current_region + category
  --     (fallback to is_fallback=true pool if exhausted) -> INSERT user_story_log (+5 Gold ledger row!)
  -- (6) Recompute level & auto-grant Daily All-Clear (+5G), Level-Up (+15G), Active-Days bonus
  RETURN pg_catalog.jsonb_build_object('status', 'ok', 'scheduled_date', v_target_day);
END;
$$;

REVOKE EXECUTE ON FUNCTION public.complete_quest(UUID, TEXT, DATE) FROM PUBLIC, anon;
GRANT  EXECUTE ON FUNCTION public.complete_quest(UUID, TEXT, DATE) TO authenticated;
```

**Full RPC + Edge Function Inventory:**
- `complete_quest(p_quest_id, p_idempotency_key, p_client_local_date)`
- `undo_quest_completion(p_completion_id, p_idempotency_key)` *(inserts negative `QUEST_UNDO_REVERSAL` rows; rolls back `409 INSUFFICIENT_FUNDS` if Gold already spent; recomputes `total_xp`, `level`, `active_days`, `hard_epic_count`)*
- `purchase_shop_item(p_item_id, p_idempotency_key)` *(atomic `amount + delta >= 0` check)*
- `equip_item(p_item_id)` / `unequip_slot(p_slot)`
- `claim_region_reward(p_region_id, p_idempotency_key)` *(checks sequential `req_region_id` + `active_days` + `hard_epic_count`)*
- `claim_achievement(p_achievement_id, p_idempotency_key)`
- `update_settings(p_timezone, p_day_start_hour, p_pause_mode, ...)` *(validates `p_timezone IN (SELECT name FROM pg_timezone_names)` + optional 24h tz cooldown!)*
- Edge Function **`delete-account`** *(revokes Sign in with Apple token per Guideline 4.8/5.1.1(v), cascades rows, calls `auth.admin.deleteUser()`)*

---

## 7. Build Order (4 Sprints → Launch)

| Stage | Scope | Exit Check |
|---|---|---|
| **Prep (Wk 0–2)** | Commission **1 human-drawn cat turnaround** ([ASSET_ART_BIBLE.md](https://github.com/Frinz1/Daily-Meow-Frontend/blob/main/ASSET_ART_BIBLE.md)), open **Apple (\$99/yr)** + **Google Play (\$25)** accounts, stand up Cloudflare Pages (Privacy/Terms/Web Deletion URL), run Mom Test interviews ([PRODUCT.md](https://github.com/Frinz1/Daily-Meow-Frontend/blob/main/PRODUCT.md)). | Master cat approved; store accounts live. |
| **Sprint 1 — P0 Core** | `flutter create`, Supabase SQL migration + seed (`reward_rules`, 6 items, 5 regions, 5 achievements, **20 story entries** from [STORY_BIBLE.md](./STORY_BIBLE.md)), Guest Auth, Onboarding, Quest CRUD + archive, hardened RPCs + Drift offline queue. | **Integration tests:** 0 duplicates on double-tap/offline replay, Undo rolls back `active_days`, `03:55`/`04:05`/DST rollover exact, `409` on spent Gold Undo, `anon`/direct-table writes rejected! |
| **Sprint 2 — Feel & Story** | [DESIGN.md](https://github.com/Frinz1/Daily-Meow-Frontend/blob/main/DESIGN.md) WCAG tokens, offline `Lora`/`Nunito Sans`, tabular numerals, 5-tab shell, inline toast + 5s Undo, Milestone modal, **Daily Adventure Log card**, Pause Mode, 4 SFX + haptics + reduced motion, **PostHog + Sentry**. | Smooth `60fps` on mid-range Android; zero contrast violations. |
| **Sprint 3 — Sinks & Assets** | Upload **30 visual assets** to Cloudflare R2 (WebP), Shop + live `cat_idle` try-on (6 overlays), Hero + 5 achievements, sequential Journey Map (Regions 1–2 art + fog pins 3–5), Settings + **`delete-account`** Edge Function. | Day-1 fresh install hits Lv 2, reads Ch. 01 story, buys & equips *Leaf Sprout Pin* (`30G`), deletes account cleanly. |
| **Sprint 4 — Closed Beta (≥14d)** | TestFlight + **Google Play Closed Testing** (**recruit 15–20 real Android testers** for mandatory `12×14` continuous-day rule on new personal accounts!). | Crash-free `≥99.5%`, store policies verified, Product Gates measured in PostHog (see [PRODUCT.md](https://github.com/Frinz1/Daily-Meow-Frontend/blob/main/PRODUCT.md)). |

**Deferred to P2 / v1.1+:** Materials & Crafting, Crystals, Home-Screen Widget, Focus Timer, Multi-counter habits (`0/8` water), Regions 3–5 hero art, Rive rigged mascot, Social/Guilds, Real-money IAP/Supporter sub, Multi-language runtime (externalize strings Day 1, ship English first).
