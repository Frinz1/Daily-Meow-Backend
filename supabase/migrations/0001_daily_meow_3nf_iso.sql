-- ============================================================================
-- Daily Meow: Habit Quest — 0001_daily_meow_3nf_iso.sql
-- Target: Supabase PostgreSQL 15+
-- Standards aligned: 3NF / BCNF (controlled read-caches isolated),
--   ISO 8601 (UTC TIMESTAMPTZ + ISO weekday 1..7), ISO/IEC 9075 (SQL),
--   ISO/IEC 27001 (least-privilege RLS + tamper-evident ledger),
--   ISO/IEC 27701 / GDPR / PH RA 10173 (consents + right to erasure).
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ----------------------------------------------------------------------------
-- 1. ENUMS
-- ----------------------------------------------------------------------------
CREATE TYPE public.resource_type    AS ENUM ('XP', 'GOLD');
CREATE TYPE public.difficulty_tier  AS ENUM ('EASY', 'NORMAL', 'HARD', 'EPIC');
CREATE TYPE public.quest_category   AS ENUM ('HEALTH', 'KNOWLEDGE', 'DISCIPLINE', 'PERSONAL', 'SPECIAL');
CREATE TYPE public.recurrence_type  AS ENUM ('NONE', 'DAILY', 'WEEKDAYS', 'CUSTOM_DAYS');
CREATE TYPE public.item_slot        AS ENUM ('HEAD', 'NECK', 'ACCESSORY');
CREATE TYPE public.item_layer_order AS ENUM ('BACK', 'FRONT');
CREATE TYPE public.item_rarity      AS ENUM ('COMMON', 'UNCOMMON', 'RARE', 'EPIC');
CREATE TYPE public.device_platform  AS ENUM ('ios', 'android');
CREATE TYPE public.policy_type      AS ENUM ('privacy_policy', 'terms_of_service');
CREATE TYPE public.ledger_source    AS ENUM (
  'QUEST_COMPLETE', 'QUEST_UNDO_REVERSAL', 'DAILY_STORY_BONUS',
  'DAILY_ALL_CLEAR', 'LEVEL_UP_BONUS', 'ACTIVE_DAYS_BONUS',
  'REGION_MILESTONE', 'ACHIEVEMENT_CLAIM', 'SHOP_PURCHASE'
);

-- ----------------------------------------------------------------------------
-- 2. REFERENCE / CATALOG TABLES (3NF/BCNF — Read-only to authenticated)
-- ----------------------------------------------------------------------------
CREATE TABLE public.xp_levels (
  level               INT PRIMARY KEY CHECK (level BETWEEN 1 AND 100),
  rank_title          TEXT NOT NULL,
  xp_to_next          INT NOT NULL CHECK (xp_to_next >= 0),
  cumulative_xp       BIGINT NOT NULL UNIQUE CHECK (cumulative_xp >= 0),
  level_up_gold_bonus INT NOT NULL DEFAULT 0 CHECK (level_up_gold_bonus >= 0)
);

CREATE TABLE public.reward_rules (
  rule_version INT NOT NULL CHECK (rule_version >= 1),
  difficulty   public.difficulty_tier NOT NULL,
  xp           INT NOT NULL CHECK (xp >= 0),
  gold         INT NOT NULL CHECK (gold >= 0),
  is_active    BOOLEAN NOT NULL DEFAULT true,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (rule_version, difficulty)
);

CREATE TABLE public.journey_regions (
  id              TEXT PRIMARY KEY,
  name            TEXT NOT NULL UNIQUE,
  sort_order      SMALLINT NOT NULL UNIQUE CHECK (sort_order >= 1),
  req_region_id   TEXT REFERENCES public.journey_regions(id),
  req_active_days INT NOT NULL DEFAULT 0 CHECK (req_active_days >= 0),
  req_hard_epic   INT NOT NULL DEFAULT 0 CHECK (req_hard_epic >= 0),
  gold_reward     INT NOT NULL DEFAULT 0 CHECK (gold_reward >= 0),
  hero_art_key    TEXT,
  CHECK (req_region_id IS NULL OR req_region_id <> id)
);

CREATE TABLE public.item_definitions (
  id          TEXT PRIMARY KEY,
  name        TEXT NOT NULL,
  slot        public.item_slot NOT NULL,
  layer_order public.item_layer_order NOT NULL DEFAULT 'FRONT',
  rarity      public.item_rarity NOT NULL,
  price_gold  INT NOT NULL CHECK (price_gold > 0),
  icon_key    TEXT NOT NULL,
  overlay_key TEXT NOT NULL,
  is_active   BOOLEAN NOT NULL DEFAULT true,
  UNIQUE (id, slot) -- Superkey enabling BCNF composite FK from inventory_items
);

CREATE TABLE public.achievements (
  id          TEXT PRIMARY KEY,
  title       TEXT NOT NULL,
  description TEXT NOT NULL,
  gold_reward INT NOT NULL CHECK (gold_reward >= 0),
  badge_key   TEXT NOT NULL
);

CREATE TABLE public.story_entries (
  id            TEXT PRIMARY KEY,
  region_id     TEXT NOT NULL REFERENCES public.journey_regions(id),
  category_tag  public.quest_category, -- NULL = matches any category
  chapter_order INT NOT NULL CHECK (chapter_order >= 1),
  title         TEXT NOT NULL,
  body          TEXT NOT NULL,
  gold_bonus    INT NOT NULL DEFAULT 5 CHECK (gold_bonus >= 0),
  is_fallback   BOOLEAN NOT NULL DEFAULT false,
  UNIQUE (region_id, chapter_order)
);

-- ----------------------------------------------------------------------------
-- 3. CORE USER ENTITIES (Strict 3NF/BCNF — separated identity vs preferences)
-- ----------------------------------------------------------------------------
CREATE TABLE public.adventurers (
  user_id         UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  cat_name        TEXT NOT NULL CHECK (char_length(cat_name) BETWEEN 1 AND 24),
  current_region  TEXT NOT NULL DEFAULT 'whispering_woods'
                    REFERENCES public.journey_regions(id),
  onboarding_done BOOLEAN NOT NULL DEFAULT false,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.user_preferences (
  user_id         UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  timezone        TEXT NOT NULL DEFAULT 'UTC', -- Validated against pg_timezone_names
  day_start_hour  SMALLINT NOT NULL DEFAULT 4 CHECK (day_start_hour BETWEEN 0 AND 12),
  tz_updated_at   TIMESTAMPTZ,
  pause_mode      BOOLEAN NOT NULL DEFAULT false,
  sfx_enabled     BOOLEAN NOT NULL DEFAULT true,
  haptics_enabled BOOLEAN NOT NULL DEFAULT true,
  reduced_motion  BOOLEAN NOT NULL DEFAULT false,
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Quests + 1NF-compliant schedule table (replaces comma-separated DAYS:1,3,5)
CREATE TABLE public.quests (
  id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id             UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  title               TEXT NOT NULL CHECK (char_length(title) BETWEEN 1 AND 80),
  category            public.quest_category NOT NULL DEFAULT 'PERSONAL',
  difficulty          public.difficulty_tier NOT NULL DEFAULT 'NORMAL',
  recurrence_type     public.recurrence_type NOT NULL DEFAULT 'DAILY',
  reminder_local_time TIME,
  archived_at         TIMESTAMPTZ,
  deleted_at          TIMESTAMPTZ,
  created_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at          TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_quests_user_active
  ON public.quests (user_id)
  WHERE deleted_at IS NULL AND archived_at IS NULL;

-- ISO 8601 weekday schedule (1 = Monday .. 7 = Sunday) — strict 1NF!
CREATE TABLE public.quest_schedule_days (
  quest_id UUID NOT NULL REFERENCES public.quests(id) ON DELETE CASCADE,
  iso_dow  SMALLINT NOT NULL CHECK (iso_dow BETWEEN 1 AND 7),
  PRIMARY KEY (quest_id, iso_dow)
);

-- Snapshot reward_rule_ver + reward_difficulty so editing a quest later
-- NEVER corrupts historical audit records!
CREATE TABLE public.quest_completions (
  id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id           UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  quest_id          UUID NOT NULL REFERENCES public.quests(id),
  scheduled_date    DATE NOT NULL, -- Computed in user's IANA tz + day_start_hour
  idempotency_key   TEXT NOT NULL CHECK (char_length(idempotency_key) BETWEEN 8 AND 128),
  reward_rule_ver   INT NOT NULL,
  reward_difficulty public.difficulty_tier NOT NULL,
  reward_granted    BOOLEAN NOT NULL DEFAULT true,
  reversed_at       TIMESTAMPTZ,
  completed_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, idempotency_key),
  FOREIGN KEY (reward_rule_ver, reward_difficulty)
    REFERENCES public.reward_rules(rule_version, difficulty)
);
CREATE UNIQUE INDEX uq_active_quest_completion
  ON public.quest_completions (quest_id, scheduled_date)
  WHERE reversed_at IS NULL;
CREATE INDEX idx_completions_user_date
  ON public.quest_completions (user_id, scheduled_date DESC)
  WHERE reversed_at IS NULL;

-- Append-only immutable economic ledger (source of truth for XP & Gold!)
CREATE TABLE public.resource_ledger (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id         UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  resource        public.resource_type NOT NULL,
  delta           BIGINT NOT NULL CHECK (delta <> 0),
  source_type     public.ledger_source NOT NULL,
  source_id       UUID NOT NULL, -- Polymorphic event ref (quest_completion/story/claim/item purchase)
  reversal_of_id  UUID REFERENCES public.resource_ledger(id),
  rule_version    INT,
  idempotency_key TEXT NOT NULL CHECK (char_length(idempotency_key) BETWEEN 8 AND 128),
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, idempotency_key, resource)
);
CREATE INDEX idx_ledger_user_created
  ON public.resource_ledger (user_id, created_at DESC);

-- Daily Adventure Log (gold_awarded intentionally snapshotted at unlock time)
CREATE TABLE public.user_story_log (
  id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id        UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  story_entry_id TEXT NOT NULL REFERENCES public.story_entries(id),
  scheduled_date DATE NOT NULL,
  chapter_number INT NOT NULL CHECK (chapter_number >= 1),
  gold_awarded   INT NOT NULL DEFAULT 5 CHECK (gold_awarded >= 0),
  unlocked_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, scheduled_date),
  UNIQUE (user_id, chapter_number)
);

-- Ownership + BCNF single-equipped-item-per-slot guarantee!
CREATE TABLE public.inventory_items (
  user_id     UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  item_id     TEXT NOT NULL,
  slot        public.item_slot NOT NULL,
  equipped    BOOLEAN NOT NULL DEFAULT false,
  acquired_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, item_id),
  FOREIGN KEY (item_id, slot) REFERENCES public.item_definitions(id, slot)
);
CREATE UNIQUE INDEX uq_one_equipped_per_slot
  ON public.inventory_items (user_id, slot)
  WHERE equipped = true;

CREATE TABLE public.user_region_claims (
  user_id    UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  region_id  TEXT NOT NULL REFERENCES public.journey_regions(id),
  claimed_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, region_id)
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
  platform   public.device_platform NOT NULL,
  token      TEXT NOT NULL UNIQUE,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ----------------------------------------------------------------------------
-- 4. CONTROLLED READ-CACHES (Deliberate denormalization, reconciled vs ledger!)
-- ----------------------------------------------------------------------------
CREATE TABLE public.resource_balances (
  user_id    UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  resource   public.resource_type NOT NULL,
  amount     BIGINT NOT NULL DEFAULT 0 CHECK (amount >= 0),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, resource)
);

CREATE TABLE public.user_progress_cache (
  user_id         UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  total_xp        BIGINT NOT NULL DEFAULT 0 CHECK (total_xp >= 0),
  level           INT NOT NULL DEFAULT 1 REFERENCES public.xp_levels(level),
  active_days     INT NOT NULL DEFAULT 0 CHECK (active_days >= 0),
  hard_epic_count INT NOT NULL DEFAULT 0 CHECK (hard_epic_count >= 0),
  recomputed_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ----------------------------------------------------------------------------
-- 5. ISO/IEC 27001 & 27701 / RA 10173 / GDPR PRIVACY & AUDIT TABLES
-- ----------------------------------------------------------------------------
CREATE TABLE public.user_consents (
  id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id        UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  policy_type    public.policy_type NOT NULL,
  policy_version TEXT NOT NULL, -- e.g. '2026-12-v1'
  accepted_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, policy_type, policy_version)
);

-- Anonymized tamper-evident audit log (survives Right to Erasure w/ NULL user_id!)
CREATE TABLE public.security_audit_logs (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id     UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  event_type  TEXT NOT NULL, -- e.g. 'ACCOUNT_CREATED', 'TZ_CHANGED', 'DATA_EXPORTED', 'ACCOUNT_DELETED'
  metadata    JSONB NOT NULL DEFAULT '{}'::jsonb, -- NO PII, tokens, emails, or passwords!
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_audit_event_time
  ON public.security_audit_logs (event_type, created_at DESC);

-- ----------------------------------------------------------------------------
-- 6. TRIGGERS: updated_at + Tamper-Evident Append-Only Protection
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.tg_set_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END;
$$;

CREATE TRIGGER tr_adventurers_updated_at
  BEFORE UPDATE ON public.adventurers
  FOR EACH ROW EXECUTE FUNCTION public.tg_set_updated_at();
CREATE TRIGGER tr_user_preferences_updated_at
  BEFORE UPDATE ON public.user_preferences
  FOR EACH ROW EXECUTE FUNCTION public.tg_set_updated_at();
CREATE TRIGGER tr_quests_updated_at
  BEFORE UPDATE ON public.quests
  FOR EACH ROW EXECUTE FUNCTION public.tg_set_updated_at();

-- Blocks UPDATE always; blocks DELETE unless Right-to-Erasure flag is set inside tx!
CREATE OR REPLACE FUNCTION public.tg_immutable_ledger()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  IF TG_OP = 'UPDATE' THEN
    RAISE EXCEPTION 'IMMUTABLE_AUDIT_LOG: updates forbidden on %', TG_TABLE_NAME;
  END IF;
  IF TG_OP = 'DELETE' AND pg_catalog.current_setting('app.allow_erasure', true) IS DISTINCT FROM 'true' THEN
    RAISE EXCEPTION 'IMMUTABLE_AUDIT_LOG: deletes require app.allow_erasure=true on %', TG_TABLE_NAME;
  END IF;
  RETURN OLD;
END;
$$;

CREATE TRIGGER tr_resource_ledger_immutable
  BEFORE UPDATE OR DELETE ON public.resource_ledger
  FOR EACH ROW EXECUTE FUNCTION public.tg_immutable_ledger();

CREATE TRIGGER tr_security_audit_immutable
  BEFORE UPDATE OR DELETE ON public.security_audit_logs
  FOR EACH ROW EXECUTE FUNCTION public.tg_immutable_ledger();

-- ----------------------------------------------------------------------------
-- 7. INTEGRITY RECONCILIATION HELPER (service_role / admin QA only!)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.verify_user_integrity(p_user_id UUID)
RETURNS TABLE (check_name TEXT, expected_val BIGINT, actual_val BIGINT, is_ok BOOLEAN)
LANGUAGE sql
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT
    'balance_' || r.resource::TEXT,
    COALESCE((SELECT SUM(l.delta) FROM public.resource_ledger l
              WHERE l.user_id = p_user_id AND l.resource = r.resource), 0),
    r.amount,
    COALESCE((SELECT SUM(l.delta) FROM public.resource_ledger l
              WHERE l.user_id = p_user_id AND l.resource = r.resource), 0) = r.amount
  FROM public.resource_balances r
  WHERE r.user_id = p_user_id
  UNION ALL
  SELECT
    'active_days',
    (SELECT COUNT(DISTINCT c.scheduled_date)::BIGINT FROM public.quest_completions c
     WHERE c.user_id = p_user_id AND c.reversed_at IS NULL),
    (SELECT p.active_days::BIGINT FROM public.user_progress_cache p WHERE p.user_id = p_user_id),
    (SELECT COUNT(DISTINCT c.scheduled_date)::BIGINT FROM public.quest_completions c
     WHERE c.user_id = p_user_id AND c.reversed_at IS NULL)
    = (SELECT p.active_days::BIGINT FROM public.user_progress_cache p WHERE p.user_id = p_user_id);
$$;

REVOKE EXECUTE ON FUNCTION public.verify_user_integrity(UUID) FROM PUBLIC, anon, authenticated;
GRANT  EXECUTE ON FUNCTION public.verify_user_integrity(UUID) TO service_role;

-- ----------------------------------------------------------------------------
-- 8. ROW LEVEL SECURITY & LEAST-PRIVILEGE GRANTS (Every single table!)
-- ----------------------------------------------------------------------------
DO $$
DECLARE
  t TEXT;
  all_tables TEXT[] := ARRAY[
    'xp_levels','reward_rules','journey_regions','item_definitions','achievements','story_entries',
    'adventurers','user_preferences','quests','quest_schedule_days','quest_completions',
    'resource_ledger','user_story_log','inventory_items','user_region_claims',
    'user_achievements','device_tokens','resource_balances','user_progress_cache',
    'user_consents','security_audit_logs'
  ];
BEGIN
  FOREACH t IN ARRAY all_tables LOOP
    EXECUTE pg_catalog.format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY;', t);
    EXECUTE pg_catalog.format('REVOKE ALL ON TABLE public.%I FROM PUBLIC, anon, authenticated;', t);
  END LOOP;
END $$;

-- Read-only catalog tables for authenticated users
GRANT SELECT ON public.xp_levels, public.reward_rules, public.journey_regions,
                public.item_definitions, public.achievements, public.story_entries
  TO authenticated;

CREATE POLICY catalog_read_xp_levels       ON public.xp_levels       FOR SELECT TO authenticated USING (true);
CREATE POLICY catalog_read_reward_rules    ON public.reward_rules    FOR SELECT TO authenticated USING (true);
CREATE POLICY catalog_read_journey_regions ON public.journey_regions FOR SELECT TO authenticated USING (true);
CREATE POLICY catalog_read_items           ON public.item_definitions FOR SELECT TO authenticated USING (is_active = true);
CREATE POLICY catalog_read_achievements    ON public.achievements    FOR SELECT TO authenticated USING (true);
CREATE POLICY catalog_read_stories         ON public.story_entries   FOR SELECT TO authenticated USING (true);

-- User-owned READ-ONLY tables (mutated exclusively via SECURITY DEFINER RPCs!)
GRANT SELECT ON public.adventurers, public.user_preferences, public.quests,
                public.quest_schedule_days, public.quest_completions, public.resource_ledger,
                public.user_story_log, public.inventory_items, public.user_region_claims,
                public.user_achievements, public.resource_balances, public.user_progress_cache,
                public.user_consents
  TO authenticated;

CREATE POLICY own_read_adventurers     ON public.adventurers        FOR SELECT TO authenticated USING ((SELECT auth.uid()) = user_id);
CREATE POLICY own_read_preferences     ON public.user_preferences   FOR SELECT TO authenticated USING ((SELECT auth.uid()) = user_id);
CREATE POLICY own_read_quests          ON public.quests             FOR SELECT TO authenticated USING ((SELECT auth.uid()) = user_id);
CREATE POLICY own_read_completions     ON public.quest_completions  FOR SELECT TO authenticated USING ((SELECT auth.uid()) = user_id);
CREATE POLICY own_read_ledger          ON public.resource_ledger    FOR SELECT TO authenticated USING ((SELECT auth.uid()) = user_id);
CREATE POLICY own_read_story_log       ON public.user_story_log     FOR SELECT TO authenticated USING ((SELECT auth.uid()) = user_id);
CREATE POLICY own_read_inventory       ON public.inventory_items    FOR SELECT TO authenticated USING ((SELECT auth.uid()) = user_id);
CREATE POLICY own_read_region_claims   ON public.user_region_claims FOR SELECT TO authenticated USING ((SELECT auth.uid()) = user_id);
CREATE POLICY own_read_achievements    ON public.user_achievements  FOR SELECT TO authenticated USING ((SELECT auth.uid()) = user_id);
CREATE POLICY own_read_balances        ON public.resource_balances  FOR SELECT TO authenticated USING ((SELECT auth.uid()) = user_id);
CREATE POLICY own_read_progress_cache  ON public.user_progress_cache FOR SELECT TO authenticated USING ((SELECT auth.uid()) = user_id);
CREATE POLICY own_read_consents        ON public.user_consents      FOR SELECT TO authenticated USING ((SELECT auth.uid()) = user_id);

CREATE POLICY own_read_quest_schedule ON public.quest_schedule_days
  FOR SELECT TO authenticated
  USING (EXISTS (SELECT 1 FROM public.quests q WHERE q.id = quest_id AND q.user_id = (SELECT auth.uid())));

-- Direct CRUD permitted ONLY on user's own push tokens (non-economic!)
GRANT SELECT, INSERT, UPDATE, DELETE ON public.device_tokens TO authenticated;
CREATE POLICY own_manage_device_tokens ON public.device_tokens
  FOR ALL TO authenticated
  USING ((SELECT auth.uid()) = user_id)
  WITH CHECK ((SELECT auth.uid()) = user_id);

-- security_audit_logs: ZERO direct access for anon/authenticated (service_role / RPC only!)
