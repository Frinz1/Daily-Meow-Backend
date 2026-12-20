-- ============================================================================
-- Daily Meow: Habit Quest — Reference Seed Data (Idempotent)
-- Matches 0001_daily_meow_3nf_iso.sql + Frozen v2.0 Spec + STORY_BIBLE.md
-- ============================================================================

INSERT INTO public.xp_levels (level, rank_title, xp_to_next, cumulative_xp, level_up_gold_bonus)
VALUES
  ( 1, 'Whisker Novice',   50,     0,  0),
  ( 2, 'Little Explorer',  85,    50, 15),
  ( 3, 'Little Explorer', 130,   135, 15),
  ( 4, 'Little Explorer', 181,   265, 15),
  ( 5, 'Pathfinder',      235,   446, 15),
  ( 6, 'Pathfinder',      291,   681, 15),
  ( 7, 'Pathfinder',      351,   972, 15),
  ( 8, 'Pathfinder',      412,  1323, 15),
  ( 9, 'Pathfinder',      474,  1735, 15),
  (10, 'Trailblazer',     539,  2209, 15),
  (11, 'Trailblazer',     605,  2748, 15),
  (12, 'Trailblazer',     672,  3353, 15),
  (13, 'Trailblazer',     740,  4025, 15),
  (14, 'Trailblazer',     810,  4765, 15),
  (15, 'Starward Scout',  881,  5575, 15),
  (16, 'Starward Scout',  952,  6456, 15),
  (17, 'Starward Scout', 1025,  7408, 15),
  (18, 'Starward Scout', 1099,  8433, 15),
  (19, 'Starward Scout', 1173,  9532, 15),
  (20, 'Legend of Meow',    0, 10705, 15)
ON CONFLICT (level) DO NOTHING;

INSERT INTO public.reward_rules (rule_version, difficulty, xp, gold, is_active)
VALUES
  (1, 'EASY',   10,  2, true),
  (1, 'NORMAL', 20,  5, true),
  (1, 'HARD',   35, 10, true),
  (1, 'EPIC',   75, 20, true)
ON CONFLICT (rule_version, difficulty) DO NOTHING;

-- Insert in sequential FK order!
INSERT INTO public.journey_regions
  (id, name, sort_order, req_region_id, req_active_days, req_hard_epic, gold_reward, hero_art_key)
VALUES
  ('whispering_woods',  'Whispering Woods',  1, NULL,                0,  0,  0, 'regions/reg_whispering_woods.webp'),
  ('crystal_highlands', 'Crystal Highlands', 2, 'whispering_woods',  7,  0, 50, 'regions/reg_crystal_highlands.webp'),
  ('sunstone_desert',   'Sunstone Desert',   3, 'crystal_highlands', 7,  5, 50, NULL),
  ('emberfall',         'Emberfall',         4, 'sunstone_desert',  30,  5, 50, NULL),
  ('celestial_kingdom', 'Celestial Kingdom', 5, 'emberfall',        60, 15, 50, NULL)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.item_definitions
  (id, name, slot, layer_order, rarity, price_gold, icon_key, overlay_key, is_active)
VALUES
  ('head_sprout',      'Leaf Sprout Pin', 'HEAD',      'FRONT', 'COMMON',    30, 'shop/ico_head_sprout.webp',      'overlays/ovr_head_sprout.webp',      true),
  ('neck_scout_scarf', 'Scout Scarf',     'NECK',      'FRONT', 'COMMON',    60, 'shop/ico_neck_scout_scarf.webp', 'overlays/ovr_neck_scout_scarf.webp', true),
  ('acc_satchel',      'Leather Satchel', 'ACCESSORY', 'FRONT', 'UNCOMMON', 100, 'shop/ico_acc_satchel.webp',      'overlays/ovr_acc_satchel.webp',      true),
  ('head_adv_hat',     'Adventurer Hat',  'HEAD',      'FRONT', 'RARE',     160, 'shop/ico_head_adv_hat.webp',     'overlays/ovr_head_adv_hat.webp',     true),
  ('acc_lantern',      'Lantern Charm',   'ACCESSORY', 'FRONT', 'RARE',     220, 'shop/ico_acc_lantern.webp',      'overlays/ovr_acc_lantern.webp',      true),
  ('neck_star_cape',   'Starlight Cape',  'NECK',      'BACK',  'EPIC',     320, 'shop/ico_neck_star_cape.webp',   'overlays/ovr_neck_star_cape.webp',   true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.achievements (id, title, description, gold_reward, badge_key)
VALUES
  ('first_step',        'First Step',        'Complete your very first quest.',          20, 'badges/ach_first_step.webp'),
  ('daily_trio',        'Daily Trio',        'Complete 3 quests in one local day.',      20, 'badges/ach_daily_trio.webp'),
  ('active_7',          'Steady Paws',       'Complete quests on 7 total active days.',  35, 'badges/ach_active_7.webp'),
  ('first_gear',        'Dressed for Tales', 'Buy and equip your first cosmetic item.',  35, 'badges/ach_first_gear.webp'),
  ('highlands_arrived', 'Highland Arrival',  'Unlock Crystal Highlands.',                75, 'badges/ach_highlands.webp')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.story_entries
  (id, region_id, category_tag, chapter_order, title, body, gold_bonus, is_fallback)
VALUES
  ('ww_01_mossy_compass',      'whispering_woods',  NULL,         1, 'A Mossy Beginning',        'Beside a quiet creek in Whispering Woods, {cat} brushes moss off an old brass compass that hums softly when held northward. No map came with it, yet the needle seems certain today is a good day to start.', 5, false),
  ('ww_02_dewdrop_spring',     'whispering_woods',  'HEALTH',     2, 'The Dewdrop Spring',       'Sunlight filters through fern fronds onto a silver pool where forest sparrows splash in tidy morning turns. {cat} drinks deeply from a cupped leaf and feels every sleepy whisker wake right up.', 5, false),
  ('ww_03_hollow_library',     'whispering_woods',  'KNOWLEDGE',  3, 'The Hollow-Oak Shelf',     'Inside a wide oak trunk, {cat} discovers three tiny books bound in bark and tucked beneath a dry cedar awning. A badger librarian taps a brass bell twice, pleased to see another quiet reader passing through.', 5, false),
  ('ww_04_neat_stepping_stones','whispering_woods', 'DISCIPLINE', 4, 'Tidying the Brook Path',   'Fallen acorns had scattered across the woodland stepping stones, turning the crossing into a wobbly hop. {cat} nudges each one into tidy moss pockets and pauses proudly at the clear path ahead.', 5, false),
  ('ww_05_lantern_pond',       'whispering_woods',  'PERSONAL',   5, 'Fireflies at Dusk',        'Paper-thin fireflies drift above the reed pond like spilled gold coins waiting to be counted gently. {cat} scratches a single quiet wish into the soft riverbank sand before the breeze smooths it safely away.', 5, false),
  ('ww_06_mushroom_ring',      'whispering_woods',  'HEALTH',     6, 'Trail of Red Caps',        'A looping ring of spotted mushrooms marks an old forest stretch trail used by nimble field foxes. {cat} trots two brisk laps around the mossy curve and earns a cheerful chirrup from a watching robin.', 5, false),
  ('ww_07_windchime_gate',     'whispering_woods',  'SPECIAL',    7, 'The Cedar Archway',        'At the edge of the clearing stands a curved archway strung with shell chimes that only ring when someone finishes what they started. Tonight the smallest shell rings bright and true for {cat}.', 5, false),
  ('ww_08_owl_post',           'whispering_woods',  'KNOWLEDGE',  8, 'A Folded Leaf Note',       'A speckled owl glides low to drop a folded maple leaf stamped with a tiny golden pawprint seal. Inside is a half-drawn map pointing uphill toward pale blue cliffs shining beyond the treeline.', 5, false),
  ('ww_09_camp_hearth',        'whispering_woods',  NULL,         9, 'Warm Embers & Tea',        'Rain drums softly against pine needles while {cat} brews chamomile over a pocket hearth stone beneath a dry overhang. Every small step taken today lingers like warmth between both paws.', 5, true),
  ('ww_10_edge_of_mist',       'whispering_woods',  NULL,        10, 'Whispering Ridges',        'Mist curls lazily away from the upper woods, revealing a winding stone stair climbing into sparkling twilight air. {cat} tightens a leather strap, already excited for whatever waits above the canopy.', 5, true),
  ('ch_01_glass_overlook',     'crystal_highlands', NULL,         1, 'First Light on Quartz',    'Above the treetops, the winding trail opens onto ridges glittering with lavender and sky-blue crystal veins. {cat} looks back at the tiny green valley below and realizes how far seven steady days can carry you.', 5, false),
  ('ch_02_wind_bridge',        'crystal_highlands', 'HEALTH',     2, 'The Breeze-Swept Span',    'Crisp highland air rushes along a wide stone bridge hung with prayer ribbons that dance in steady rhythm. {cat} jogs cleanly across, feeling lungs full of mountain pine and bright morning energy.', 5, false),
  ('ch_03_star_lens',          'crystal_highlands', 'KNOWLEDGE',  3, 'Observatory of Echoes',    'Tucked into a cliff alcove sits a polished quartz lens left behind by wandering mapmakers long ago. Peering through, {cat} traces faint golden constellations that mirror the exact shape of the ridge path.', 5, false),
  ('ch_04_cairn_builders',     'crystal_highlands', 'DISCIPLINE', 4, 'One Stone Higher',         'Travelers stack smooth river stones beside the narrow switchbacks so future explorers never lose the trail in fog. {cat} adds a steady flat pebble right on top, smiling at the quiet promise of consistency.', 5, false),
  ('ch_05_echo_hollow',        'crystal_highlands', 'PERSONAL',   5, 'A Kind Echo',              'When {cat} hums a quiet tune inside the pale crystal cavern, the walls wait a beat before singing it back twice as warmly. Even doubts sound softer up here once you let them out into open air.', 5, false),
  ('ch_06_goat_messenger',     'crystal_highlands', 'HEALTH',     6, 'The Ridge Runner',         'A fluffy mountain kid wearing a tiny brass bell challenges {cat} to scramble up the sunlit terrace switchbacks. Neither keeps score, yet both reach the lookout panting, laughing, and richer for the climb.', 5, false),
  ('ch_07_prism_lantern',      'crystal_highlands', 'SPECIAL',    7, 'Seven Hues in One Beam',   'Sunlight catches a suspended shard above the camp gate, spilling soft arcs of amber and violet across the snow-dusted path. {cat} pauses underneath, soaking in a rare milestone earned one honest day at a time.', 5, false),
  ('ch_08_dune_glimpse',       'crystal_highlands', 'KNOWLEDGE',  8, 'Letters from the South',   'Beyond the far western pass, a warm golden haze marks the rolling ridges of Sunstone Desert. A weather-worn signpost whispers that harder quests open the brightest roads ahead.', 5, false),
  ('ch_09_quartz_tea',         'crystal_highlands', NULL,         9, 'Camp Above the Clouds',    'Beneath a blanket of violet stars, {cat} watches silver clouds drift quietly past the tent flap like slow ocean waves. Resting on the high pass feels twice as sweet after showing up today.', 5, true),
  ('ch_10_singing_pass',       'crystal_highlands', NULL,        10, 'Chimes of the Summit',     'Whenever evening wind brushes the highland crystal spires, the whole valley hums a gentle wooden lullaby. {cat} tucks the brass compass safely beside a warm satchel and dreams of sunlit dunes tomorrow.', 5, true)
ON CONFLICT (id) DO NOTHING;
