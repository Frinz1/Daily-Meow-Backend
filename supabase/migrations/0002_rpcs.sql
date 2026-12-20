-- ============================================================================
-- Daily Meow: Habit Quest — 0002_rpcs.sql
-- All authoritative mutations live here (zero direct client writes to economy!)
-- Every SECURITY DEFINER function enforces:
--   1. SET search_path = ''
--   2. Fully-qualified public.* / pg_catalog.* references
--   3. Explicit auth.uid() check (except service_role-only erase_user_data)
--   4. REVOKE EXECUTE FROM PUBLIC, anon; GRANT EXECUTE TO authenticated;
-- ============================================================================

-- ----------------------------------------------------------------------------
-- Helper: Compute user's local scheduled date using real IANA tz + reset hour
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.user_local_date(p_tz TEXT, p_reset_hour SMALLINT)
RETURNS DATE
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT ((now() AT TIME ZONE p_tz) - pg_catalog.make_interval(hours => p_reset_hour))::DATE;
$$;
REVOKE EXECUTE ON FUNCTION public.user_local_date(TEXT, SMALLINT) FROM PUBLIC, anon, authenticated;

-- Helper: Append ledger row + atomic balance update (negative deltas require >= 0!)
CREATE OR REPLACE FUNCTION public.apply_resource_delta(
  p_user_id         UUID,
  p_resource        public.resource_type,
  p_delta           BIGINT,
  p_source_type     public.ledger_source,
  p_source_id       UUID,
  p_idempotency_key TEXT,
  p_reversal_of_id  UUID DEFAULT NULL,
  p_rule_version    INT  DEFAULT NULL
)
RETURNS BIGINT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_new_balance BIGINT;
BEGIN
  IF p_delta = 0 THEN
    RAISE EXCEPTION 'ZERO_DELTA_FORBIDDEN';
  END IF;

  INSERT INTO public.resource_ledger (
    user_id, resource, delta, source_type, source_id,
    reversal_of_id, rule_version, idempotency_key
  )
  VALUES (
    p_user_id, p_resource, p_delta, p_source_type, p_source_id,
    p_reversal_of_id, p_rule_version, p_idempotency_key
  );

  IF p_delta < 0 THEN
    UPDATE public.resource_balances
       SET amount = amount + p_delta,
           updated_at = now()
     WHERE user_id = p_user_id
       AND resource = p_resource
       AND amount + p_delta >= 0
     RETURNING amount INTO v_new_balance;

    IF v_new_balance IS NULL THEN
      RAISE EXCEPTION 'INSUFFICIENT_FUNDS' USING ERRCODE = 'P0001';
    END IF;
  ELSE
    INSERT INTO public.resource_balances (user_id, resource, amount, updated_at)
    VALUES (p_user_id, p_resource, p_delta, now())
    ON CONFLICT (user_id, resource)
    DO UPDATE SET amount = public.resource_balances.amount + EXCLUDED.amount,
                  updated_at = now()
    RETURNING amount INTO v_new_balance;
  END IF;

  RETURN v_new_balance;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.apply_resource_delta(UUID, public.resource_type, BIGINT, public.ledger_source, UUID, TEXT, UUID, INT)
  FROM PUBLIC, anon, authenticated;

-- Helper: Recompute user_progress_cache cleanly from authoritative tables
CREATE OR REPLACE FUNCTION public.recompute_progress_cache(p_user_id UUID)
RETURNS TABLE (new_total_xp BIGINT, new_level INT, new_active_days INT, new_hard_epic INT)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_xp        BIGINT;
  v_level     INT;
  v_days      INT;
  v_hard_epic INT;
BEGIN
  SELECT COALESCE(amount, 0) INTO v_xp
    FROM public.resource_balances
   WHERE user_id = p_user_id AND resource = 'XP';
  v_xp := COALESCE(v_xp, 0);

  SELECT MAX(l.level) INTO v_level
    FROM public.xp_levels l
   WHERE l.cumulative_xp <= v_xp;
  v_level := COALESCE(v_level, 1);

  SELECT COUNT(DISTINCT c.scheduled_date)::INT,
         COUNT(*) FILTER (WHERE c.reward_difficulty IN ('HARD', 'EPIC'))::INT
    INTO v_days, v_hard_epic
    FROM public.quest_completions c
   WHERE c.user_id = p_user_id AND c.reversed_at IS NULL;

  INSERT INTO public.user_progress_cache (user_id, total_xp, level, active_days, hard_epic_count, recomputed_at)
  VALUES (p_user_id, v_xp, v_level, COALESCE(v_days, 0), COALESCE(v_hard_epic, 0), now())
  ON CONFLICT (user_id)
  DO UPDATE SET total_xp = EXCLUDED.total_xp,
                level = EXCLUDED.level,
                active_days = EXCLUDED.active_days,
                hard_epic_count = EXCLUDED.hard_epic_count,
                recomputed_at = now();

  RETURN QUERY SELECT v_xp, v_level, COALESCE(v_days, 0), COALESCE(v_hard_epic, 0);
END;
$$;
REVOKE EXECUTE ON FUNCTION public.recompute_progress_cache(UUID) FROM PUBLIC, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 1. bootstrap_adventurer (Onboarding + starter quests + consents)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.bootstrap_adventurer(
  p_cat_name       TEXT,
  p_timezone       TEXT DEFAULT 'UTC',
  p_policy_version TEXT DEFAULT '2026-12-v1',
  p_seed_starters  BOOLEAN DEFAULT true
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid     UUID := auth.uid();
  v_name    TEXT := pg_catalog.btrim(p_cat_name);
  v_exists  BOOLEAN;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;
  IF pg_catalog.char_length(v_name) NOT BETWEEN 1 AND 24 THEN
    RAISE EXCEPTION 'INVALID_CAT_NAME' USING ERRCODE = '22023';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_timezone_names WHERE name = p_timezone) THEN
    RAISE EXCEPTION 'INVALID_TIMEZONE' USING ERRCODE = '22023';
  END IF;

  SELECT EXISTS(SELECT 1 FROM public.adventurers WHERE user_id = v_uid) INTO v_exists;

  INSERT INTO public.adventurers (user_id, cat_name, current_region, onboarding_done)
  VALUES (v_uid, v_name, 'whispering_woods', true)
  ON CONFLICT (user_id)
  DO UPDATE SET cat_name = EXCLUDED.cat_name, onboarding_done = true;

  INSERT INTO public.user_preferences (user_id, timezone, day_start_hour)
  VALUES (v_uid, p_timezone, 4)
  ON CONFLICT (user_id) DO NOTHING;

  INSERT INTO public.resource_balances (user_id, resource, amount)
  VALUES (v_uid, 'XP', 0), (v_uid, 'GOLD', 0)
  ON CONFLICT (user_id, resource) DO NOTHING;

  INSERT INTO public.user_progress_cache (user_id, total_xp, level, active_days, hard_epic_count)
  VALUES (v_uid, 0, 1, 0, 0)
  ON CONFLICT (user_id) DO NOTHING;

  INSERT INTO public.user_consents (user_id, policy_type, policy_version)
  VALUES (v_uid, 'privacy_policy', p_policy_version),
         (v_uid, 'terms_of_service', p_policy_version)
  ON CONFLICT (user_id, policy_type, policy_version) DO NOTHING;

  IF NOT v_exists THEN
    INSERT INTO public.security_audit_logs (user_id, event_type, metadata)
    VALUES (v_uid, 'ACCOUNT_CREATED', pg_catalog.jsonb_build_object('policy_version', p_policy_version));

    IF p_seed_starters THEN
      -- Day-1 guarantee: 20 + 10 + 20 = 50 XP (hits Level 2 on Day 1!)
      INSERT INTO public.quests (user_id, title, category, difficulty, recurrence_type)
      VALUES
        (v_uid, 'Morning Stretch',     'HEALTH',    'NORMAL', 'DAILY'),
        (v_uid, 'Drink Water',         'HEALTH',    'EASY',   'DAILY'),
        (v_uid, 'Read for 20 Minutes', 'KNOWLEDGE', 'NORMAL', 'DAILY');
    END IF;
  END IF;

  RETURN pg_catalog.jsonb_build_object('status', 'ok', 'cat_name', v_name, 'timezone', p_timezone);
END;
$$;
REVOKE EXECUTE ON FUNCTION public.bootstrap_adventurer(TEXT, TEXT, TEXT, BOOLEAN) FROM PUBLIC, anon;
GRANT  EXECUTE ON FUNCTION public.bootstrap_adventurer(TEXT, TEXT, TEXT, BOOLEAN) TO authenticated;

-- ----------------------------------------------------------------------------
-- 2. Quest CRUD RPCs (1NF iso_dow schedule table!)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.create_quest(
  p_title               TEXT,
  p_category            public.quest_category DEFAULT 'PERSONAL',
  p_difficulty          public.difficulty_tier DEFAULT 'NORMAL',
  p_recurrence_type     public.recurrence_type DEFAULT 'DAILY',
  p_iso_days            SMALLINT[] DEFAULT NULL,
  p_reminder_local_time TIME DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid      UUID := auth.uid();
  v_title    TEXT := pg_catalog.btrim(p_title);
  v_quest_id UUID;
  v_d        SMALLINT;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;
  IF pg_catalog.char_length(v_title) NOT BETWEEN 1 AND 80 THEN
    RAISE EXCEPTION 'INVALID_TITLE' USING ERRCODE = '22023';
  END IF;
  IF p_recurrence_type = 'CUSTOM_DAYS' AND (p_iso_days IS NULL OR pg_catalog.array_length(p_iso_days, 1) IS NULL) THEN
    RAISE EXCEPTION 'CUSTOM_DAYS_REQUIRED' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.quests (user_id, title, category, difficulty, recurrence_type, reminder_local_time)
  VALUES (v_uid, v_title, p_category, p_difficulty, p_recurrence_type, p_reminder_local_time)
  RETURNING id INTO v_quest_id;

  IF p_recurrence_type = 'CUSTOM_DAYS' THEN
    FOREACH v_d IN ARRAY p_iso_days LOOP
      IF v_d NOT BETWEEN 1 AND 7 THEN
        RAISE EXCEPTION 'INVALID_ISO_DOW' USING ERRCODE = '22023';
      END IF;
      INSERT INTO public.quest_schedule_days (quest_id, iso_dow)
      VALUES (v_quest_id, v_d)
      ON CONFLICT DO NOTHING;
    END LOOP;
  ELSIF p_recurrence_type = 'WEEKDAYS' THEN
    INSERT INTO public.quest_schedule_days (quest_id, iso_dow)
    SELECT v_quest_id, d FROM pg_catalog.generate_series(1, 5) AS d;
  END IF;

  RETURN pg_catalog.jsonb_build_object('id', v_quest_id, 'title', v_title);
END;
$$;
REVOKE EXECUTE ON FUNCTION public.create_quest(TEXT, public.quest_category, public.difficulty_tier, public.recurrence_type, SMALLINT[], TIME) FROM PUBLIC, anon;
GRANT  EXECUTE ON FUNCTION public.create_quest(TEXT, public.quest_category, public.difficulty_tier, public.recurrence_type, SMALLINT[], TIME) TO authenticated;

CREATE OR REPLACE FUNCTION public.update_quest(
  p_quest_id            UUID,
  p_title               TEXT,
  p_category            public.quest_category,
  p_difficulty          public.difficulty_tier,
  p_recurrence_type     public.recurrence_type,
  p_iso_days            SMALLINT[] DEFAULT NULL,
  p_reminder_local_time TIME DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid   UUID := auth.uid();
  v_title TEXT := pg_catalog.btrim(p_title);
  v_d     SMALLINT;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;
  IF pg_catalog.char_length(v_title) NOT BETWEEN 1 AND 80 THEN
    RAISE EXCEPTION 'INVALID_TITLE' USING ERRCODE = '22023';
  END IF;

  UPDATE public.quests
     SET title = v_title,
         category = p_category,
         difficulty = p_difficulty,
         recurrence_type = p_recurrence_type,
         reminder_local_time = p_reminder_local_time
   WHERE id = p_quest_id AND user_id = v_uid AND deleted_at IS NULL;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'QUEST_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  DELETE FROM public.quest_schedule_days WHERE quest_id = p_quest_id;
  IF p_recurrence_type = 'CUSTOM_DAYS' AND p_iso_days IS NOT NULL THEN
    FOREACH v_d IN ARRAY p_iso_days LOOP
      IF v_d NOT BETWEEN 1 AND 7 THEN
        RAISE EXCEPTION 'INVALID_ISO_DOW' USING ERRCODE = '22023';
      END IF;
      INSERT INTO public.quest_schedule_days (quest_id, iso_dow)
      VALUES (p_quest_id, v_d)
      ON CONFLICT DO NOTHING;
    END LOOP;
  ELSIF p_recurrence_type = 'WEEKDAYS' THEN
    INSERT INTO public.quest_schedule_days (quest_id, iso_dow)
    SELECT p_quest_id, d FROM pg_catalog.generate_series(1, 5) AS d;
  END IF;

  RETURN pg_catalog.jsonb_build_object('id', p_quest_id, 'status', 'updated');
END;
$$;
REVOKE EXECUTE ON FUNCTION public.update_quest(UUID, TEXT, public.quest_category, public.difficulty_tier, public.recurrence_type, SMALLINT[], TIME) FROM PUBLIC, anon;
GRANT  EXECUTE ON FUNCTION public.update_quest(UUID, TEXT, public.quest_category, public.difficulty_tier, public.recurrence_type, SMALLINT[], TIME) TO authenticated;

CREATE OR REPLACE FUNCTION public.archive_quest(p_quest_id UUID, p_archive BOOLEAN DEFAULT true)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE v_uid UUID := auth.uid();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;
  UPDATE public.quests
     SET archived_at = CASE WHEN p_archive THEN now() ELSE NULL END
   WHERE id = p_quest_id AND user_id = v_uid AND deleted_at IS NULL;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'QUEST_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;
  RETURN pg_catalog.jsonb_build_object('id', p_quest_id, 'archived', p_archive);
END;
$$;
REVOKE EXECUTE ON FUNCTION public.archive_quest(UUID, BOOLEAN) FROM PUBLIC, anon;
GRANT  EXECUTE ON FUNCTION public.archive_quest(UUID, BOOLEAN) TO authenticated;

CREATE OR REPLACE FUNCTION public.delete_quest(p_quest_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE v_uid UUID := auth.uid();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;
  UPDATE public.quests
     SET deleted_at = now()
   WHERE id = p_quest_id AND user_id = v_uid AND deleted_at IS NULL;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'QUEST_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;
  RETURN pg_catalog.jsonb_build_object('id', p_quest_id, 'deleted', true);
END;
$$;
REVOKE EXECUTE ON FUNCTION public.delete_quest(UUID) FROM PUBLIC, anon;
GRANT  EXECUTE ON FUNCTION public.delete_quest(UUID) TO authenticated;

-- ----------------------------------------------------------------------------
-- 3. complete_quest (Idempotent, DST-safe 4AM reset, caps, Story Log, bonuses!)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.complete_quest(
  p_quest_id          UUID,
  p_idempotency_key   TEXT,
  p_client_local_date DATE DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid              UUID := auth.uid();
  v_tz               TEXT;
  v_reset_hr         SMALLINT;
  v_region           TEXT;
  v_server_day       DATE;
  v_target_day       DATE;
  v_quest            public.quests%ROWTYPE;
  v_existing         public.quest_completions%ROWTYPE;
  v_completion_id    UUID;
  v_rule_ver         INT;
  v_xp               INT := 0;
  v_gold             INT := 0;
  v_day_count        INT;
  v_epic_today       INT;
  v_grant            BOOLEAN := true;
  v_old_level        INT;
  v_cache            RECORD;
  v_lvl_bonus        INT := 0;
  v_lvl_loop         INT;
  v_story_id         TEXT;
  v_story_log_id     UUID;
  v_story_title      TEXT;
  v_story_body       TEXT;
  v_story_gold       INT := 0;
  v_story_ch         INT;
  v_all_clear_gold   INT := 0;
  v_active_bonus     INT := 0;
  v_milestone_id     UUID;
  v_bonus_gold_total INT := 0;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;
  IF pg_catalog.char_length(p_idempotency_key) NOT BETWEEN 8 AND 128 THEN
    RAISE EXCEPTION 'INVALID_IDEMPOTENCY_KEY' USING ERRCODE = '22023';
  END IF;

  -- Serialize per-user mutations cleanly to eliminate race conditions!
  SELECT a.current_region INTO v_region
    FROM public.adventurers a
   WHERE a.user_id = v_uid
   FOR UPDATE;
  IF v_region IS NULL THEN
    RAISE EXCEPTION 'ADVENTURER_NOT_INITIALIZED' USING ERRCODE = 'P0002';
  END IF;

  SELECT p.timezone, p.day_start_hour INTO v_tz, v_reset_hr
    FROM public.user_preferences p
   WHERE p.user_id = v_uid;

  SELECT level INTO v_old_level FROM public.user_progress_cache WHERE user_id = v_uid;
  v_old_level := COALESCE(v_old_level, 1);

  -- Safe idempotency replay check by key first!
  SELECT * INTO v_existing
    FROM public.quest_completions
   WHERE user_id = v_uid AND idempotency_key = p_idempotency_key;
  IF FOUND THEN
    RETURN pg_catalog.jsonb_build_object(
      'status', 'idempotent_replay',
      'completion_id', v_existing.id,
      'scheduled_date', v_existing.scheduled_date,
      'reward_granted', v_existing.reward_granted
    );
  END IF;

  -- Real IANA timezone + 4:00 AM reset date (DST-safe!)
  v_server_day := public.user_local_date(v_tz, v_reset_hr);
  v_target_day := COALESCE(p_client_local_date, v_server_day);
  IF v_target_day > v_server_day OR v_target_day < (v_server_day - 7) THEN
    RAISE EXCEPTION 'INVALID_SCHEDULED_DATE' USING ERRCODE = '22007';
  END IF;

  SELECT * INTO v_quest
    FROM public.quests
   WHERE id = p_quest_id AND user_id = v_uid AND deleted_at IS NULL AND archived_at IS NULL;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'QUEST_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  -- Already completed today? Return gracefully without duplicate reward!
  SELECT * INTO v_existing
    FROM public.quest_completions
   WHERE quest_id = p_quest_id AND scheduled_date = v_target_day AND reversed_at IS NULL;
  IF FOUND THEN
    RETURN pg_catalog.jsonb_build_object(
      'status', 'already_completed',
      'completion_id', v_existing.id,
      'scheduled_date', v_existing.scheduled_date,
      'reward_granted', false
    );
  END IF;

  -- Pick latest active rule version
  SELECT r.rule_version, r.xp, r.gold
    INTO v_rule_ver, v_xp, v_gold
    FROM public.reward_rules r
   WHERE r.difficulty = v_quest.difficulty AND r.is_active = true
   ORDER BY r.rule_version DESC
   LIMIT 1;

  -- Soft anti-farm caps: max 10 rewarded quests/day & max 1 rewarded EPIC/day
  SELECT COUNT(*) FILTER (WHERE c.reward_granted),
         COUNT(*) FILTER (WHERE c.reward_granted AND c.reward_difficulty = 'EPIC')
    INTO v_day_count, v_epic_today
    FROM public.quest_completions c
   WHERE c.user_id = v_uid AND c.scheduled_date = v_target_day AND c.reversed_at IS NULL;

  IF v_day_count >= 10 OR (v_quest.difficulty = 'EPIC' AND v_epic_today >= 1) THEN
    v_grant := false;
    v_xp := 0;
    v_gold := 0;
  END IF;

  INSERT INTO public.quest_completions (
    user_id, quest_id, scheduled_date, idempotency_key,
    reward_rule_ver, reward_difficulty, reward_granted
  )
  VALUES (
    v_uid, p_quest_id, v_target_day, p_idempotency_key,
    v_rule_ver, v_quest.difficulty, v_grant
  )
  RETURNING id INTO v_completion_id;

  IF v_grant AND v_xp > 0 THEN
    PERFORM public.apply_resource_delta(
      v_uid, 'XP', v_xp, 'QUEST_COMPLETE', v_completion_id, p_idempotency_key, NULL, v_rule_ver
    );
  END IF;
  IF v_grant AND v_gold > 0 THEN
    PERFORM public.apply_resource_delta(
      v_uid, 'GOLD', v_gold, 'QUEST_COMPLETE', v_completion_id, p_idempotency_key, NULL, v_rule_ver
    );
  END IF;

  -- Recompute authoritative XP, level, active_days, hard_epic_count
  SELECT * INTO v_cache FROM public.recompute_progress_cache(v_uid);

  -- Level-Up bonus (+15 Gold per level gained, idempotent per user+level!)
  IF v_cache.new_level > v_old_level THEN
    FOR v_lvl_loop IN (v_old_level + 1)..v_cache.new_level LOOP
      SELECT level_up_gold_bonus INTO v_lvl_bonus FROM public.xp_levels WHERE level = v_lvl_loop;
      IF COALESCE(v_lvl_bonus, 0) > 0 AND NOT EXISTS (
        SELECT 1 FROM public.resource_ledger
         WHERE user_id = v_uid AND idempotency_key = 'level_up_' || v_lvl_loop::TEXT
      ) THEN
        PERFORM public.apply_resource_delta(
          v_uid, 'GOLD', v_lvl_bonus, 'LEVEL_UP_BONUS', v_completion_id,
          'level_up_' || v_lvl_loop::TEXT, NULL, v_rule_ver
        );
        v_bonus_gold_total := v_bonus_gold_total + v_lvl_bonus;
      END IF;
    END LOOP;
  END IF;

  -- Daily Adventure Log (1 curated chapter/local day + 5 Gold bonus!)
  IF NOT EXISTS (
    SELECT 1 FROM public.user_story_log WHERE user_id = v_uid AND scheduled_date = v_target_day
  ) THEN
    -- Prefer unseen entry matching region + quest category (or generic NULL)
    SELECT s.id, s.title, s.body, s.gold_bonus
      INTO v_story_id, v_story_title, v_story_body, v_story_gold
      FROM public.story_entries s
     WHERE s.region_id = v_region
       AND (s.category_tag = v_quest.category OR s.category_tag IS NULL)
       AND NOT EXISTS (
         SELECT 1 FROM public.user_story_log u
          WHERE u.user_id = v_uid AND u.story_entry_id = s.id
       )
     ORDER BY (CASE WHEN s.category_tag = v_quest.category THEN 0 ELSE 1 END) ASC, s.chapter_order ASC
     LIMIT 1;

    -- Fallback: recycle oldest-seen fallback entry in current region (never blank!)
    IF v_story_id IS NULL THEN
      SELECT s.id, s.title, s.body, s.gold_bonus
        INTO v_story_id, v_story_title, v_story_body, v_story_gold
        FROM public.story_entries s
        LEFT JOIN public.user_story_log u
          ON u.user_id = v_uid AND u.story_entry_id = s.id
       WHERE s.region_id = v_region AND s.is_fallback = true
       ORDER BY u.unlocked_at ASC NULLS FIRST, s.chapter_order ASC
       LIMIT 1;
    END IF;

    IF v_story_id IS NOT NULL THEN
      SELECT COALESCE(MAX(chapter_number), 0) + 1 INTO v_story_ch
        FROM public.user_story_log WHERE user_id = v_uid;

      INSERT INTO public.user_story_log (
        user_id, story_entry_id, scheduled_date, chapter_number, gold_awarded
      )
      VALUES (v_uid, v_story_id, v_target_day, v_story_ch, v_story_gold)
      RETURNING id INTO v_story_log_id;

      IF v_story_gold > 0 THEN
        PERFORM public.apply_resource_delta(
          v_uid, 'GOLD', v_story_gold, 'DAILY_STORY_BONUS', v_story_log_id,
          'story_' || v_target_day::TEXT, NULL, v_rule_ver
        );
        v_bonus_gold_total := v_bonus_gold_total + v_story_gold;
      END IF;
    END IF;
  END IF;

  -- Daily All-Clear bonus (+5 Gold once/day at >= 3 completed quests)
  IF (v_day_count + 1) >= 3 AND NOT EXISTS (
    SELECT 1 FROM public.resource_ledger
     WHERE user_id = v_uid AND idempotency_key = 'all_clear_' || v_target_day::TEXT
  ) THEN
    v_all_clear_gold := 5;
    PERFORM public.apply_resource_delta(
      v_uid, 'GOLD', v_all_clear_gold, 'DAILY_ALL_CLEAR', v_completion_id,
      'all_clear_' || v_target_day::TEXT, NULL, v_rule_ver
    );
    v_bonus_gold_total := v_bonus_gold_total + v_all_clear_gold;
  END IF;

  -- Active-Days milestone bonuses (7 -> +25G, 14 -> +50G, 30 -> +100G, once ever!)
  v_milestone_id := v_completion_id;
  IF v_cache.new_active_days >= 7 AND NOT EXISTS (
    SELECT 1 FROM public.resource_ledger WHERE user_id = v_uid AND idempotency_key = 'active_days_7'
  ) THEN
    v_active_bonus := 25;
    PERFORM public.apply_resource_delta(v_uid, 'GOLD', 25, 'ACTIVE_DAYS_BONUS', v_milestone_id, 'active_days_7', NULL, v_rule_ver);
  ELSIF v_cache.new_active_days >= 14 AND NOT EXISTS (
    SELECT 1 FROM public.resource_ledger WHERE user_id = v_uid AND idempotency_key = 'active_days_14'
  ) THEN
    v_active_bonus := 50;
    PERFORM public.apply_resource_delta(v_uid, 'GOLD', 50, 'ACTIVE_DAYS_BONUS', v_milestone_id, 'active_days_14', NULL, v_rule_ver);
  ELSIF v_cache.new_active_days >= 30 AND NOT EXISTS (
    SELECT 1 FROM public.resource_ledger WHERE user_id = v_uid AND idempotency_key = 'active_days_30'
  ) THEN
    v_active_bonus := 100;
    PERFORM public.apply_resource_delta(v_uid, 'GOLD', 100, 'ACTIVE_DAYS_BONUS', v_milestone_id, 'active_days_30', NULL, v_rule_ver);
  END IF;
  v_bonus_gold_total := v_bonus_gold_total + v_active_bonus;

  RETURN pg_catalog.jsonb_build_object(
    'status', 'completed',
    'completion_id', v_completion_id,
    'scheduled_date', v_target_day,
    'reward_granted', v_grant,
    'xp_earned', v_xp,
    'gold_earned', v_gold,
    'bonus_gold', v_bonus_gold_total,
    'leveled_up', v_cache.new_level > v_old_level,
    'level', v_cache.new_level,
    'total_xp', v_cache.new_total_xp,
    'active_days', v_cache.new_active_days,
    'story_unlocked', v_story_log_id IS NOT NULL,
    'story', CASE WHEN v_story_log_id IS NOT NULL THEN pg_catalog.jsonb_build_object(
      'log_id', v_story_log_id,
      'chapter_number', v_story_ch,
      'title', v_story_title,
      'body', v_story_body,
      'gold_bonus', v_story_gold
    ) ELSE NULL END
  );
END;
$$;
REVOKE EXECUTE ON FUNCTION public.complete_quest(UUID, TEXT, DATE) FROM PUBLIC, anon;
GRANT  EXECUTE ON FUNCTION public.complete_quest(UUID, TEXT, DATE) TO authenticated;

-- ----------------------------------------------------------------------------
-- 4. undo_quest_completion (Immutable reversal — blocks if Gold already spent!)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.undo_quest_completion(
  p_completion_id   UUID,
  p_idempotency_key TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid   UUID := auth.uid();
  v_comp  public.quest_completions%ROWTYPE;
  v_row   public.resource_ledger%ROWTYPE;
  v_cache RECORD;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  PERFORM 1 FROM public.adventurers WHERE user_id = v_uid FOR UPDATE;

  SELECT * INTO v_comp
    FROM public.quest_completions
   WHERE id = p_completion_id AND user_id = v_uid;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'COMPLETION_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;
  IF v_comp.reversed_at IS NOT NULL THEN
    RETURN pg_catalog.jsonb_build_object('status', 'already_reversed', 'completion_id', p_completion_id);
  END IF;

  -- Reverse ONLY the quest's own ledger rows (never delete history!)
  FOR v_row IN
    SELECT * FROM public.resource_ledger
     WHERE user_id = v_uid
       AND source_type = 'QUEST_COMPLETE'
       AND source_id = p_completion_id
  LOOP
    PERFORM public.apply_resource_delta(
      v_uid, v_row.resource, -v_row.delta, 'QUEST_UNDO_REVERSAL',
      p_completion_id, p_idempotency_key, v_row.id, v_row.rule_version
    );
  END LOOP;

  UPDATE public.quest_completions
     SET reversed_at = now()
   WHERE id = p_completion_id;

  SELECT * INTO v_cache FROM public.recompute_progress_cache(v_uid);

  RETURN pg_catalog.jsonb_build_object(
    'status', 'reversed',
    'completion_id', p_completion_id,
    'total_xp', v_cache.new_total_xp,
    'level', v_cache.new_level,
    'active_days', v_cache.new_active_days
  );
END;
$$;
REVOKE EXECUTE ON FUNCTION public.undo_quest_completion(UUID, TEXT) FROM PUBLIC, anon;
GRANT  EXECUTE ON FUNCTION public.undo_quest_completion(UUID, TEXT) TO authenticated;

-- ----------------------------------------------------------------------------
-- 5. Shop Purchase + BCNF Equip / Unequip
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.purchase_shop_item(
  p_item_id         TEXT,
  p_idempotency_key TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid     UUID := auth.uid();
  v_item    public.item_definitions%ROWTYPE;
  v_balance BIGINT;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;
  PERFORM 1 FROM public.adventurers WHERE user_id = v_uid FOR UPDATE;

  SELECT * INTO v_item FROM public.item_definitions WHERE id = p_item_id AND is_active = true;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'ITEM_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF EXISTS (SELECT 1 FROM public.inventory_items WHERE user_id = v_uid AND item_id = p_item_id) THEN
    RETURN pg_catalog.jsonb_build_object('status', 'already_owned', 'item_id', p_item_id);
  END IF;

  v_balance := public.apply_resource_delta(
    v_uid, 'GOLD', -v_item.price_gold, 'SHOP_PURCHASE',
    pg_catalog.gen_random_uuid(), p_idempotency_key, NULL, NULL
  );

  INSERT INTO public.inventory_items (user_id, item_id, slot, equipped)
  VALUES (v_uid, v_item.id, v_item.slot, false);

  RETURN pg_catalog.jsonb_build_object(
    'status', 'purchased', 'item_id', v_item.id, 'gold_balance', v_balance
  );
END;
$$;
REVOKE EXECUTE ON FUNCTION public.purchase_shop_item(TEXT, TEXT) FROM PUBLIC, anon;
GRANT  EXECUTE ON FUNCTION public.purchase_shop_item(TEXT, TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.equip_item(p_item_id TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid  UUID := auth.uid();
  v_slot public.item_slot;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  SELECT slot INTO v_slot FROM public.inventory_items WHERE user_id = v_uid AND item_id = p_item_id;
  IF v_slot IS NULL THEN
    RAISE EXCEPTION 'ITEM_NOT_OWNED' USING ERRCODE = 'P0002';
  END IF;

  UPDATE public.inventory_items SET equipped = false WHERE user_id = v_uid AND slot = v_slot AND equipped = true;
  UPDATE public.inventory_items SET equipped = true  WHERE user_id = v_uid AND item_id = p_item_id;

  RETURN pg_catalog.jsonb_build_object('status', 'equipped', 'item_id', p_item_id, 'slot', v_slot);
END;
$$;
REVOKE EXECUTE ON FUNCTION public.equip_item(TEXT) FROM PUBLIC, anon;
GRANT  EXECUTE ON FUNCTION public.equip_item(TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.unequip_slot(p_slot public.item_slot)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE v_uid UUID := auth.uid();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;
  UPDATE public.inventory_items SET equipped = false WHERE user_id = v_uid AND slot = p_slot AND equipped = true;
  RETURN pg_catalog.jsonb_build_object('status', 'unequipped', 'slot', p_slot);
END;
$$;
REVOKE EXECUTE ON FUNCTION public.unequip_slot(public.item_slot) FROM PUBLIC, anon;
GRANT  EXECUTE ON FUNCTION public.unequip_slot(public.item_slot) TO authenticated;

-- ----------------------------------------------------------------------------
-- 6. Sequential Region Claim + Achievement Claim + Settings Update
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.claim_region_reward(
  p_region_id       TEXT,
  p_idempotency_key TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid   UUID := auth.uid();
  v_reg   public.journey_regions%ROWTYPE;
  v_cache public.user_progress_cache%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;
  PERFORM 1 FROM public.adventurers WHERE user_id = v_uid FOR UPDATE;

  SELECT * INTO v_reg FROM public.journey_regions WHERE id = p_region_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'REGION_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF EXISTS (SELECT 1 FROM public.user_region_claims WHERE user_id = v_uid AND region_id = p_region_id) THEN
    RETURN pg_catalog.jsonb_build_object('status', 'already_claimed', 'region_id', p_region_id);
  END IF;

  -- Enforce sequential prerequisite!
  IF v_reg.req_region_id IS NOT NULL
     AND v_reg.req_region_id <> 'whispering_woods'
     AND NOT EXISTS (SELECT 1 FROM public.user_region_claims WHERE user_id = v_uid AND region_id = v_reg.req_region_id) THEN
    RAISE EXCEPTION 'PREREQUISITE_REGION_LOCKED' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_cache FROM public.user_progress_cache WHERE user_id = v_uid;
  IF COALESCE(v_cache.active_days, 0) < v_reg.req_active_days
     OR COALESCE(v_cache.hard_epic_count, 0) < v_reg.req_hard_epic THEN
    RAISE EXCEPTION 'REGION_REQUIREMENT_NOT_MET' USING ERRCODE = 'P0001';
  END IF;

  INSERT INTO public.user_region_claims (user_id, region_id) VALUES (v_uid, p_region_id);
  UPDATE public.adventurers SET current_region = p_region_id WHERE user_id = v_uid;

  IF v_reg.gold_reward > 0 THEN
    PERFORM public.apply_resource_delta(
      v_uid, 'GOLD', v_reg.gold_reward, 'REGION_MILESTONE',
      pg_catalog.gen_random_uuid(), p_idempotency_key, NULL, NULL
    );
  END IF;

  RETURN pg_catalog.jsonb_build_object(
    'status', 'claimed', 'region_id', p_region_id, 'gold_reward', v_reg.gold_reward
  );
END;
$$;
REVOKE EXECUTE ON FUNCTION public.claim_region_reward(TEXT, TEXT) FROM PUBLIC, anon;
GRANT  EXECUTE ON FUNCTION public.claim_region_reward(TEXT, TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.claim_achievement(
  p_achievement_id  TEXT,
  p_idempotency_key TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid   UUID := auth.uid();
  v_ach   public.achievements%ROWTYPE;
  v_cache public.user_progress_cache%ROWTYPE;
  v_ok    BOOLEAN := false;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;
  PERFORM 1 FROM public.adventurers WHERE user_id = v_uid FOR UPDATE;

  SELECT * INTO v_ach FROM public.achievements WHERE id = p_achievement_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'ACHIEVEMENT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;
  IF EXISTS (SELECT 1 FROM public.user_achievements WHERE user_id = v_uid AND achievement_id = p_achievement_id) THEN
    RETURN pg_catalog.jsonb_build_object('status', 'already_claimed', 'achievement_id', p_achievement_id);
  END IF;

  SELECT * INTO v_cache FROM public.user_progress_cache WHERE user_id = v_uid;
  CASE p_achievement_id
    WHEN 'first_step' THEN
      v_ok := EXISTS (SELECT 1 FROM public.quest_completions WHERE user_id = v_uid AND reversed_at IS NULL);
    WHEN 'daily_trio' THEN
      v_ok := EXISTS (
        SELECT 1 FROM public.quest_completions
         WHERE user_id = v_uid AND reversed_at IS NULL
         GROUP BY scheduled_date HAVING COUNT(*) >= 3
      );
    WHEN 'active_7' THEN
      v_ok := COALESCE(v_cache.active_days, 0) >= 7;
    WHEN 'first_gear' THEN
      v_ok := EXISTS (SELECT 1 FROM public.inventory_items WHERE user_id = v_uid AND equipped = true);
    WHEN 'highlands_arrived' THEN
      v_ok := EXISTS (SELECT 1 FROM public.user_region_claims WHERE user_id = v_uid AND region_id = 'crystal_highlands');
    ELSE
      v_ok := false;
  END CASE;

  IF NOT v_ok THEN
    RAISE EXCEPTION 'ACHIEVEMENT_NOT_UNLOCKED' USING ERRCODE = 'P0001';
  END IF;

  INSERT INTO public.user_achievements (user_id, achievement_id) VALUES (v_uid, p_achievement_id);
  IF v_ach.gold_reward > 0 THEN
    PERFORM public.apply_resource_delta(
      v_uid, 'GOLD', v_ach.gold_reward, 'ACHIEVEMENT_CLAIM',
      pg_catalog.gen_random_uuid(), p_idempotency_key, NULL, NULL
    );
  END IF;

  RETURN pg_catalog.jsonb_build_object('status', 'claimed', 'achievement_id', p_achievement_id, 'gold_reward', v_ach.gold_reward);
END;
$$;
REVOKE EXECUTE ON FUNCTION public.claim_achievement(TEXT, TEXT) FROM PUBLIC, anon;
GRANT  EXECUTE ON FUNCTION public.claim_achievement(TEXT, TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.update_preferences(
  p_timezone        TEXT DEFAULT NULL,
  p_day_start_hour  SMALLINT DEFAULT NULL,
  p_pause_mode      BOOLEAN DEFAULT NULL,
  p_sfx_enabled     BOOLEAN DEFAULT NULL,
  p_haptics_enabled BOOLEAN DEFAULT NULL,
  p_reduced_motion  BOOLEAN DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid        UUID := auth.uid();
  v_curr       public.user_preferences%ROWTYPE;
  v_tz_changed BOOLEAN := false;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_curr FROM public.user_preferences WHERE user_id = v_uid FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'PREFERENCES_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF p_timezone IS NOT NULL AND p_timezone <> v_curr.timezone THEN
    IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_timezone_names WHERE name = p_timezone) THEN
      RAISE EXCEPTION 'INVALID_TIMEZONE' USING ERRCODE = '22023';
    END IF;
    -- 24h cooldown prevents timezone-flip farming of extra local days!
    IF v_curr.tz_updated_at IS NOT NULL AND v_curr.tz_updated_at > (now() - INTERVAL '24 hours') THEN
      RAISE EXCEPTION 'TIMEZONE_COOLDOWN_ACTIVE' USING ERRCODE = 'P0001';
    END IF;
    v_tz_changed := true;
  END IF;

  IF p_day_start_hour IS NOT NULL AND p_day_start_hour NOT BETWEEN 0 AND 12 THEN
    RAISE EXCEPTION 'INVALID_RESET_HOUR' USING ERRCODE = '22023';
  END IF;

  UPDATE public.user_preferences
     SET timezone        = COALESCE(p_timezone, timezone),
         tz_updated_at   = CASE WHEN v_tz_changed THEN now() ELSE tz_updated_at END,
         day_start_hour  = COALESCE(p_day_start_hour, day_start_hour),
         pause_mode      = COALESCE(p_pause_mode, pause_mode),
         sfx_enabled     = COALESCE(p_sfx_enabled, sfx_enabled),
         haptics_enabled = COALESCE(p_haptics_enabled, haptics_enabled),
         reduced_motion  = COALESCE(p_reduced_motion, reduced_motion)
   WHERE user_id = v_uid;

  IF v_tz_changed THEN
    INSERT INTO public.security_audit_logs (user_id, event_type, metadata)
    VALUES (v_uid, 'TZ_CHANGED', pg_catalog.jsonb_build_object('to', p_timezone));
  END IF;

  RETURN pg_catalog.jsonb_build_object('status', 'updated', 'tz_changed', v_tz_changed);
END;
$$;
REVOKE EXECUTE ON FUNCTION public.update_preferences(TEXT, SMALLINT, BOOLEAN, BOOLEAN, BOOLEAN, BOOLEAN) FROM PUBLIC, anon;
GRANT  EXECUTE ON FUNCTION public.update_preferences(TEXT, SMALLINT, BOOLEAN, BOOLEAN, BOOLEAN, BOOLEAN) TO authenticated;

-- ----------------------------------------------------------------------------
-- 7. Service-role erasure helper (GDPR / RA 10173 / Apple Guideline 5.1.1(v))
-- Sets transaction-local app.allow_erasure='true' so immutable ledger can purge!
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.erase_user_data(p_user_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  -- Write anonymized audit row BEFORE erasing user PII (user_id becomes NULL on cascade/set null!)
  INSERT INTO public.security_audit_logs (user_id, event_type, metadata)
  VALUES (NULL, 'ACCOUNT_DELETED', pg_catalog.jsonb_build_object('erased_at', now()));

  PERFORM pg_catalog.set_config('app.allow_erasure', 'true', true);
  DELETE FROM public.resource_ledger WHERE user_id = p_user_id;
  DELETE FROM public.quest_completions WHERE user_id = p_user_id;
  DELETE FROM public.adventurers WHERE user_id = p_user_id;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.erase_user_data(UUID) FROM PUBLIC, anon, authenticated;
GRANT  EXECUTE ON FUNCTION public.erase_user_data(UUID) TO service_role;
