# STORY_BIBLE.md — Daily Meow Curated Adventure Log (Regions 1–2)

> **20 ready-to-seed chapters** (`10` *Whispering Woods* + `10` *Crystal Highlands*) for the **Daily Adventure Log** — zero LLM API costs, warm cozy-epic continuity, category-weighted selection, and `+5 Gold/day` reward!  
> **Companion build spec:** [DAILY_MEOW_MVP_SPEC.md](./DAILY_MEOW_MVP_SPEC.md)  
> *Note: `{cat}` in UI templates interpolates `adventurers.cat_name` safely client-side (e.g., "Milo").*

---

## 1. Narrative Voice & Selection Rules

- **Voice:** Warm, storybook-whimsical, gentle, slightly witty — **never** preachy, guilt-tripping, or combat-violent.
- **Length:** Exactly **2 sentences** (`~160–240 chars`) — readable in 4 seconds on a phone card!
- **Selection Logic (inside `complete_quest` RPC):**
  1. Unlock on the **first completed quest of a local day** (`UNIQUE(user_id, scheduled_date)` in `user_story_log` → `+5 Gold`).
  2. Filter `story_entries` where `region_id = adventurers.current_region` AND `id` not yet in `user_story_log` for that user.
  3. Prefer matching `category_tag = completed_quest.category` (or `NULL` generic), ordered by `chapter_order ASC` for smooth continuity!
  4. If all region entries are seen, pick the oldest-seen `is_fallback = true` entry so a user **never** hits a blank card.

---

## 2. Region 1 — Whispering Woods (`whispering_woods`, 10 Chapters)

| ID | Order | Category | Fallback | Title | Body (2 Sentences) |
|---|---|---|---|---|---|
| `ww_01_mossy_compass` | 1 | *(any)* | `false` | A Mossy Beginning | Beside a quiet creek in Whispering Woods, {cat} brushes moss off an old brass compass that hums softly when held northward. No map came with it, yet the needle seems certain today is a good day to start. |
| `ww_02_dewdrop_spring` | 2 | `HEALTH` | `false` | The Dewdrop Spring | Sunlight filters through fern fronds onto a silver pool where forest sparrows splash in tidy morning turns. {cat} drinks deeply from a cupped leaf and feels every sleepy whisker wake right up. |
| `ww_03_hollow_library` | 3 | `KNOWLEDGE` | `false` | The Hollow-Oak Shelf | Inside a wide oak trunk, {cat} discovers three tiny books bound in bark and tucked beneath a dry cedar awning. A badger librarian taps a brass bell twice, pleased to see another quiet reader passing through. |
| `ww_04_neat_stepping_stones` | 4 | `DISCIPLINE` | `false` | Tidying the Brook Path | Fallen acorns had scattered across the woodland stepping stones, turning the crossing into a wobbly hop. {cat} nudges each one into tidy moss pockets and pauses proudly at the clear path ahead. |
| `ww_05_lantern_pond` | 5 | `PERSONAL` | `false` | Fireflies at Dusk | Paper-thin fireflies drift above the reed pond like spilled gold coins waiting to be counted gently. {cat} scratches a single quiet wish into the soft riverbank sand before the breeze smooths it safely away. |
| `ww_06_mushroom_ring` | 6 | `HEALTH` | `false` | Trail of Red Caps | A looping ring of spotted mushrooms marks an old forest stretch trail used by nimble field foxes. {cat} trots two brisk laps around the mossy curve and earns a cheerful chirrup from a watching robin. |
| `ww_07_windchime_gate` | 7 | `SPECIAL` | `false` | The Cedar Archway | At the edge of the clearing stands a curved archway strung with shell chimes that only ring when someone finishes what they started. Tonight the smallest shell rings bright and true for {cat}. |
| `ww_08_owl_post` | 8 | `KNOWLEDGE` | `false` | A Folded Leaf Note | A speckled owl glides low to drop a folded maple leaf stamped with a tiny golden pawprint seal. Inside is a half-drawn map pointing uphill toward pale blue cliffs shining beyond the treeline. |
| `ww_09_camp_hearth` | 9 | *(any)* | `true` | Warm Embers & Tea | Rain drums softly against pine needles while {cat} brews chamomile over a pocket hearth stone beneath a dry overhang. Every small step taken today lingers like warmth between both paws. |
| `ww_10_edge_of_mist` | 10 | *(any)* | `true` | Whispering Ridges | Mist curls lazily away from the upper woods, revealing a winding stone stair climbing into sparkling twilight air. {cat} tightens a leather strap, already excited for whatever waits above the canopy. |

---

## 3. Region 2 — Crystal Highlands (`crystal_highlands`, 10 Chapters)

| ID | Order | Category | Fallback | Title | Body (2 Sentences) |
|---|---|---|---|---|---|
| `ch_01_glass_overlook` | 1 | *(any)* | `false` | First Light on Quartz | Above the treetops, the winding trail opens onto ridges glittering with lavender and sky-blue crystal veins. {cat} looks back at the tiny green valley below and realizes how far seven steady days can carry you. |
| `ch_02_wind_bridge` | 2 | `HEALTH` | `false` | The Breeze-Swept Span | Crisp highland air rushes along a wide stone bridge hung with prayer ribbons that dance in steady rhythm. {cat} jogs cleanly across, feeling lungs full of mountain pine and bright morning energy. |
| `ch_03_star_lens` | 3 | `KNOWLEDGE` | `false` | Observatory of Echoes | Tucked into a cliff alcove sits a polished quartz lens left behind by wandering mapmakers long ago. Peering through, {cat} traces faint golden constellations that mirror the exact shape of the ridge path. |
| `ch_04_cairn_builders` | 4 | `DISCIPLINE` | `false` | One Stone Higher | Travelers stack smooth river stones beside the narrow switchbacks so future explorers never lose the trail in fog. {cat} adds a steady flat pebble right on top, smiling at the quiet promise of consistency. |
| `ch_05_echo_hollow` | 5 | `PERSONAL` | `false` | A Kind Echo | When {cat} hums a quiet tune inside the pale crystal cavern, the walls wait a beat before singing it back twice as warmly. Even doubts sound softer up here once you let them out into open air. |
| `ch_06_goat_messenger` | 6 | `HEALTH` | `false` | The Ridge Runner | A fluffy mountain kid wearing a tiny brass bell challenges {cat} to scramble up the sunlit terrace switchbacks. Neither keeps score, yet both reach the lookout panting, laughing, and richer for the climb. |
| `ch_07_prism_lantern` | 7 | `SPECIAL` | `false` | Seven Hues in One Beam | Sunlight catches a suspended shard above the camp gate, spilling soft arcs of amber and violet across the snow-dusted path. {cat} pauses underneath, soaking in a rare milestone earned one honest day at a time. |
| `ch_08_dune_glimpse` | 8 | `KNOWLEDGE` | `false` | Letters from the South | Beyond the far western pass, a warm golden haze marks the rolling ridges of Sunstone Desert. A weather-worn signpost whispers that harder quests open the brightest roads ahead. |
| `ch_09_quartz_tea` | 9 | *(any)* | `true` | Camp Above the Clouds | Beneath a blanket of violet stars, {cat} watches silver clouds drift quietly past the tent flap like slow ocean waves. Resting on the high pass feels twice as sweet after showing up today. |
| `ch_10_singing_pass` | 10 | *(any)* | `true` | Chimes of the Summit | Whenever evening wind brushes the highland crystal spires, the whole valley hums a gentle wooden lullaby. {cat} tucks the brass compass safely beside a warm satchel and dreams of sunlit dunes tomorrow. |

---

## 4. Ready-to-Seed SQL (`public.story_entries`)

```sql
INSERT INTO public.story_entries (id, region_id, category_tag, chapter_order, title, body, gold_bonus, is_fallback)
VALUES
  ('ww_01_mossy_compass', 'whispering_woods', NULL, 1, 'A Mossy Beginning', 'Beside a quiet creek in Whispering Woods, {cat} brushes moss off an old brass compass that hums softly when held northward. No map came with it, yet the needle seems certain today is a good day to start.', 5, false),
  ('ww_02_dewdrop_spring', 'whispering_woods', 'HEALTH', 2, 'The Dewdrop Spring', 'Sunlight filters through fern fronds onto a silver pool where forest sparrows splash in tidy morning turns. {cat} drinks deeply from a cupped leaf and feels every sleepy whisker wake right up.', 5, false),
  ('ww_03_hollow_library', 'whispering_woods', 'KNOWLEDGE', 3, 'The Hollow-Oak Shelf', 'Inside a wide oak trunk, {cat} discovers three tiny books bound in bark and tucked beneath a dry cedar awning. A badger librarian taps a brass bell twice, pleased to see another quiet reader passing through.', 5, false),
  ('ww_04_neat_stepping_stones', 'whispering_woods', 'DISCIPLINE', 4, 'Tidying the Brook Path', 'Fallen acorns had scattered across the woodland stepping stones, turning the crossing into a wobbly hop. {cat} nudges each one into tidy moss pockets and pauses proudly at the clear path ahead.', 5, false),
  ('ww_05_lantern_pond', 'whispering_woods', 'PERSONAL', 5, 'Fireflies at Dusk', 'Paper-thin fireflies drift above the reed pond like spilled gold coins waiting to be counted gently. {cat} scratches a single quiet wish into the soft riverbank sand before the breeze smooths it safely away.', 5, false),
  ('ww_06_mushroom_ring', 'whispering_woods', 'HEALTH', 6, 'Trail of Red Caps', 'A looping ring of spotted mushrooms marks an old forest stretch trail used by nimble field foxes. {cat} trots two brisk laps around the mossy curve and earns a cheerful chirrup from a watching robin.', 5, false),
  ('ww_07_windchime_gate', 'whispering_woods', 'SPECIAL', 7, 'The Cedar Archway', 'At the edge of the clearing stands a curved archway strung with shell chimes that only ring when someone finishes what they started. Tonight the smallest shell rings bright and true for {cat}.', 5, false),
  ('ww_08_owl_post', 'whispering_woods', 'KNOWLEDGE', 8, 'A Folded Leaf Note', 'A speckled owl glides low to drop a folded maple leaf stamped with a tiny golden pawprint seal. Inside is a half-drawn map pointing uphill toward pale blue cliffs shining beyond the treeline.', 5, false),
  ('ww_09_camp_hearth', 'whispering_woods', NULL, 9, 'Warm Embers & Tea', 'Rain drums softly against pine needles while {cat} brews chamomile over a pocket hearth stone beneath a dry overhang. Every small step taken today lingers like warmth between both paws.', 5, true),
  ('ww_10_edge_of_mist', 'whispering_woods', NULL, 10, 'Whispering Ridges', 'Mist curls lazily away from the upper woods, revealing a winding stone stair climbing into sparkling twilight air. {cat} tightens a leather strap, already excited for whatever waits above the canopy.', 5, true),
  ('ch_01_glass_overlook', 'crystal_highlands', NULL, 1, 'First Light on Quartz', 'Above the treetops, the winding trail opens onto ridges glittering with lavender and sky-blue crystal veins. {cat} looks back at the tiny green valley below and realizes how far seven steady days can carry you.', 5, false),
  ('ch_02_wind_bridge', 'crystal_highlands', 'HEALTH', 2, 'The Breeze-Swept Span', 'Crisp highland air rushes along a wide stone bridge hung with prayer ribbons that dance in steady rhythm. {cat} jogs cleanly across, feeling lungs full of mountain pine and bright morning energy.', 5, false),
  ('ch_03_star_lens', 'crystal_highlands', 'KNOWLEDGE', 3, 'Observatory of Echoes', 'Tucked into a cliff alcove sits a polished quartz lens left behind by wandering mapmakers long ago. Peering through, {cat} traces faint golden constellations that mirror the exact shape of the ridge path.', 5, false),
  ('ch_04_cairn_builders', 'crystal_highlands', 'DISCIPLINE', 4, 'One Stone Higher', 'Travelers stack smooth river stones beside the narrow switchbacks so future explorers never lose the trail in fog. {cat} adds a steady flat pebble right on top, smiling at the quiet promise of consistency.', 5, false),
  ('ch_05_echo_hollow', 'crystal_highlands', 'PERSONAL', 5, 'A Kind Echo', 'When {cat} hums a quiet tune inside the pale crystal cavern, the walls wait a beat before singing it back twice as warmly. Even doubts sound softer up here once you let them out into open air.', 5, false),
  ('ch_06_goat_messenger', 'crystal_highlands', 'HEALTH', 6, 'The Ridge Runner', 'A fluffy mountain kid wearing a tiny brass bell challenges {cat} to scramble up the sunlit terrace switchbacks. Neither keeps score, yet both reach the lookout panting, laughing, and richer for the climb.', 5, false),
  ('ch_07_prism_lantern', 'crystal_highlands', 'SPECIAL', 7, 'Seven Hues in One Beam', 'Sunlight catches a suspended shard above the camp gate, spilling soft arcs of amber and violet across the snow-dusted path. {cat} pauses underneath, soaking in a rare milestone earned one honest day at a time.', 5, false),
  ('ch_08_dune_glimpse', 'crystal_highlands', 'KNOWLEDGE', 8, 'Letters from the South', 'Beyond the far western pass, a warm golden haze marks the rolling ridges of Sunstone Desert. A weather-worn signpost whispers that harder quests open the brightest roads ahead.', 5, false),
  ('ch_09_quartz_tea', 'crystal_highlands', NULL, 9, 'Camp Above the Clouds', 'Beneath a blanket of violet stars, {cat} watches silver clouds drift quietly past the tent flap like slow ocean waves. Resting on the high pass feels twice as sweet after showing up today.', 5, true),
  ('ch_10_singing_pass', 'crystal_highlands', NULL, 10, 'Chimes of the Summit', 'Whenever evening wind brushes the highland crystal spires, the whole valley hums a gentle wooden lullaby. {cat} tucks the brass compass safely beside a warm satchel and dreams of sunlit dunes tomorrow.', 5, true)
ON CONFLICT (id) DO NOTHING;
```
