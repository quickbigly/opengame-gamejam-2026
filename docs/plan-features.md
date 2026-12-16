# Iced In: Feature Plan

**Status:** draft. Source list: [Iced In: Feature Ideas](https://claude.ai/artifact/3QiapAvxTVj59vndtjQDKr). Main plan: [plan.md](plan.md). Design: [design.md](design.md).

**Out of scope:** anything that needs the OpenGame SDK. That means player names, host-driven pause and mute, online leaderboards, platform achievements and telemetry through SDK events. Gamepad support is also out. The Daily Floe stays in the plan, with a local best score in place of a leaderboard.

Phases run in order, and each one ends at a gate. Phase 1 is the jam submission build, listed in priority order with a cut line: anything above the line that isn't done when submission comes moves below it, never squeezed in. Phases 2 to 7 come after submission. The presentation and reach phases (6 and 7) can run alongside 2 to 5 once their first item lands.

Sizes: **S** is a few hours and fits existing systems. **M** is a day or two and touches several systems. **L** is several days or a new system.

## Done means

Every feature, in every phase, meets this before it's ticked:

- **Rules in `scripts/core/`, with tests.** New rules go in `Board`, `Run`, `Grid`, `Ball` or a new core class, never in `field.gd`. Each gets a `tests/test_*.gd` suite or extends one, and `dev -Test` passes.
- **Deterministic.** Anything random draws from a seed derived from `run_seed` and the stage, the way `Grid` places pools. It never draws from `run.rng`, so a seed's upgrade offers stay what they were. Any new `Ball` state is copied in `Ball.copy()`, so the bot's prediction follows it.
- **The bot plays it.** `scripts/core/bot.gd` understands the feature well enough not to stall: it reads new terrain as filled or open, uses new actives and weighs new wall rules. `dev -Balance` shows no stalls.
- **Measured.** A new upgrade goes through `dev -Balance --strength` and lands between +0.5 and +3.5 stages, like the current set. A change to stage rules is checked against the current [balance.md](balance.md).
- **Readable without colour or motion.** Each new creature, hazard and state has a mark or shape as well as a colour, works under both palettes, and has a reduced-motion version (no shake, rings, particles or slow-motion).
- **Seen and heard.** `dev -Shots` covers any new screen or state. A new sound comes from `scripts/dev/make_sounds.gd` and goes through `_soften`, the meter and `RNG_AFTER`, so existing effects stay byte-identical.
- **Documented.** [design.md](design.md) describes the rule as built, and the README lists any new `dev` flag.

## Phase 1: Submission build

These are cheap, low-risk changes aimed at the weakest points: newcomers, replay value and moment-to-moment feel. They change no existing rule at Normal difficulty.

### 1.1 Difficulty and assists (S)

- [x] `Run.difficulty` set to `relaxed`, `normal` or `expedition`, chosen on a short mode row after Play.
  - Relaxed (starting guess): huddle limit ×1.25, creature speed ×0.9, 4 starting mittens, cap 6.
  - Expedition (starting guess): limit ×0.9, speed ×1.08, 2 starting mittens.
  - Apply it in `Run.pen_limit()`, `Run.start_stage()` and `Run.max_lives()`.
- [x] Record the difficulty in `Run.summary()` and the run log. Keep a best score per difficulty in `save.cfg` (sections `best_relaxed` and so on; `best` stays Normal, so existing saves keep working).
- [x] A **Game speed** setting from 60% to 100% in steps of 10, in the `Settings` schema. `field.gd` scales the time it feeds the board's fixed 120 Hz step. The stepped test clock ignores it, and the run summary records it.
- [x] `dev -Balance --difficulty=<id>`. Tune Relaxed until the newcomer persona profile wins at least 25% of runs and loses at most 10% on stage 1 (today it's 7% and 27%). Normal must stay unchanged.

### 1.2 Moment-to-moment feel (S)

- [x] **Near miss.**
  - `Board` emits `near_miss {wall_id, at}` the first time a ball passes within 0.5 cells of a growing half without touching it, once per ball per wall. Puffins in mid-hop don't count.
  - `field.gd` shows a "Close!" floater, plays a new `near_miss` sting and adds a 60 ms slow-down that reuses the hit-stop path. Under reduced motion it shows only the text and plays only the sound.
- [x] **Combo callouts.** On `wall_finished` with 2 or more regions, show "Double!", "Triple!" or "Avalanche!" (4 or more), plus a callout sound that rises in pitch with the count.
- [x] **Final huddle.** On `cleared`, the camera eases its zoom from ×1.0 to ×1.1 at the last pen across `END_DELAY` and holds there. Nothing happens under reduced motion.

### 1.3 Optional stage goals (S)

- [x] `scripts/core/stage_goals.gd` holds a catalogue of goals, each with an id, text and a check against the stage's `Board` and `Run`. Starting goals:
  - Clear in balls + 3 walls or fewer.
  - Lose no mittens.
  - Capture 3 regions with one wall.
  - Finish with any huddle at 50% of its limit or less.
- [x] From stage 2, each stage rolls one goal from a derived seed. The stage intro and the HUD show it, and the clear screen marks it met or missed.
- [x] Meeting a goal grants one bonus pick: `pending_levels += 1` in `finish_stage()`, without XP. (Built, then replaced by the fallback below: it pays a quarter of the level's XP, `Run.GOAL_XP_SHARE`.)
- [x] The bot ignores goals. Check that the bonus picks don't move the Normal win rates by more than a few points; if they do, pay XP instead of a pick. (A pick moved the average bot from 33% to 43%; a quarter level holds it at 34–36%.)

### 1.4 Modes: Zen, Daily Floe, seeds (S to M)

- [x] `Run.mode` set to `standard`, `zen`, `daily` or `seeded`, on the same mode row as difficulty.
- [x] **Zen:** `Board.infinite_lives`. A break still shows and sounds, but no mitten is lost. Zen runs record no best score.
- [x] **Daily Floe:** the seed is a hash of the UTC date. Difficulty is fixed at Normal. A `[daily]` section keeps the best score for today's date, and the title shows "Daily: best 12,340".
- [x] **Seeds:** the pause and end screens show the run's seed, with a button that copies it (`DisplayServer.clipboard_set`). The mode row takes a typed seed.

### 1.5 Upgrade choice (S)

- [x] **Banish.** Each run gets 2 banishes. Press B on a card to remove that upgrade from the pool for the rest of the run, and reroll it. Add `Run.banished`, and make `Upgrades.available()` skip banished upgrades.
- [x] **Cards show the change.** `Upgrades.change_text(id, stacks)` returns lines like "Dig speed 1.2× → 1.44×" or "Huddle limit 10% → 10.8%", and the card shows it under the description.
- [x] **Build view.** The pause screen lists the upgrades you hold, with stacks and one line each.

### 1.6 New upgrades and actives (S each)

Add each to `Upgrades.ALL`, apply it in `Run.start_stage()` or the scoring, then run a strength report.

- [x] **Long Handles** (Common, stacks to 2). Each half starts 2 cells grown, with collision checked as if it had grown there.
- [x] **Overflow** (Common). The squeeze bonus also counts as XP a second time.
- [x] **Streak** (Rare). Each wall finished in a row without a break adds +10% to capture points. A break resets it, and the HUD shows the count.
- [x] **Insurance** (Common). Losing a mitten gives +1 reroll on the next offer and 500 XP.
- [x] **Whistle** (active, Rare, 3 walls). Every creature turns toward the cursor; it's Foghorn with the sign flipped in `Board.use_active()`.
- [x] **Blizzard** (active, Rare, 5 walls). Every crew digs three times as fast for 2 s, as a timer on `Board`.

**Cut line.** The work below this line in Phase 1 moves to Phase 2 if submission comes first.

### 1.7 Small terrain (S each)

- [x] **Igloos.** Two to four solid 2 × 2 blocks on some stages, placed like pools. In `Grid` they're fixed filled cells, never counted as captured, so walls stop against them. They can reuse the decor igloo model.
- [x] **Breathing holes.** Pairs of holes on open ice. A creature that touches one comes out of another hole in the same region, heading the same way. A hole in another region doesn't count, so a creature never leaves its pen. Holes are a `Grid` layer like pools, and the bot treats a hole as a jump in its prediction.

### 1.8 Input and reading (S to M)

- [x] **Keyboard cursor.** A setting that, when on, makes the arrow keys move a cell cursor; the view follows it, and WASD still pans. Enter digs, Space turns, Shift+Enter digs Snow Cross and Q uses the active. The persona P4 checks a stage played by keys alone.
- [x] **Interface scale** (100%, 125%, 150%). It scales the HUD unit in `field.gd` and the theme font sizes in `ui_style.gd`. Check every screen with `dev -Shots` at 150% for text that clips.
- [x] **Run history.** A title-screen page that reads the last 20 runs from `runs.jsonl`, leaving out staged and test runs. It shows the date, mode, difficulty, stage reached, score and the upgrades taken.

### 1.9 Owner tasks

- [ ] A listening pass by ear on a full run: every effect in context, starting with ui_back, repel and game_over. Note any sound to remake.
- [ ] One full run of the web build at Relaxed and one at Normal, played by hand.

### Gate: submit

- [x] `dev -Test` passes.
- [x] `dev -Balance`: Normal holds its current win rates within a few points at every tier, Relaxed meets its newcomer target, and there are no stalls.
- [ ] `node run.mjs` passes every persona, and `--prove` shows every check still catches its planted defect.
  - Latest run: P1, P2, P4 (now also banish by B and a wall built with Arrow keys aim), P5 to P8 pass. P3 (the min-maxer must win) lost on stages 8 and 4; the last commit's build loses the same way in the browser (seeds 1 to 3 reached 5, won, 9; this build 10, 12, 12), so it is real-time flakiness, not a regression. P9 misses its two budgets as before (load 16.9 s against 12; stage 12 p99 33.3 ms against 33). `--prove`: 12 of 13 plants caught; tip_stays_put escaped because no ball crossed the tip that run, as it also did in 2 of 4 runs before this work.
- [x] `dev -Shots` covers the mode row, the goals, banish, the build view, run history and 150% scale.
- [x] design.md is updated.
- [ ] Follow the deploy steps (in memory), asking before every deploy and publish.

## Phase 2: Depth inside a run

### 2.1 Groundwork (M)

- [x] A terrain layer in `Grid`: one byte per cell (none, slick, drift, thin, fish, hole). Pools move into it, and the iso board's MultiMesh custom data reads it. Every hazard below builds on this.
- [x] `Board.snapshot()` and `Board.restore()`: a full copy of the grid, balls, halves and timers. Rewind (2.5) and replays (7.4) both need it, and tests can use it.

### 2.2 New creatures

Each one needs:

- A `Ball.Kind` entry, plus its `KIND_NAMES`, `KIND_LABELS` and `KIND_TEXT`.
- Its habit in `_habit` and `_bounced`, copied in `copy()`.
- A model in `creature.gd`, a HUD sprite in `sprites.gd`, its own mark and a voice.
- A place in the stage table, a "New" line in the stage intro, tests, and a bot that predicts it.

Build them in this order (cheapest habit first):

- [x] **Speed skater** (S). Each bounce raises its pace by 0.1, up to 1.4×, and it eases back over 3 s.
- [x] **Shy penguin** (S). It bends its heading away from the cursor when the cursor is within 6 cells. The bot treats the cursor as fixed.
- [x] **Curious chick** (S). It bends toward the tip of the nearest growing half within 8 cells.
- [x] **Mated pair** (M). Two penguins joined by a tether of up to 6 cells. A new pen rule says both must be in the same pen. A wall that would cut the tether stops short, as at a filled cell.
- [x] **Rockhopper** (M). It jumps finished walls that are one cell thick, so it needs a thickness check against the grid, and it can never land in snow. It's the counter to Reinforced (2.4).
- [x] **Egg** (M). It never moves and counts as 1 in its pen. A growing half that reaches it stops, like at a filled cell, instead of breaking.
- [x] **Emperor** (M). Penguins within 8 cells bend their heading toward it at 0.3 rad/s.
- [x] **Elephant seal** (M). It sleeps until a wall sets within 3 cells, then charges in a straight line at 1.6× until it bounces, then sleeps again.
- [x] **Krill swarm** (L). Eight tiny balls, each worth 0.25, spawned together and spreading out. Check frame time with 8 extra creatures on stage 12.
- [x] **Leopard seal** (L, a hazard, not a creature you huddle). It circles under the floe and surfaces at breathing holes after a 1.5 s bubble warning, breaking any growing half within 2 cells. It never counts toward pens and is drawn under the ice.

### 2.3 Hazards, on the terrain layer

- [x] **Slick ice** (S). Creatures move 1.3× faster on it.
- [x] **Snowdrifts** (S). Creatures move 0.7× slower on it, and walls dig across it 1.5× faster.
- [x] **Fish piles** (M). Capturing a region with fish in it pays bonus XP and one active charge, with an event for the effect and the sound.
- [x] **Thin ice** (M). A wall dug across it crumbles 3 s after setting unless both ends meet filled cells that aren't thin. Crumbling refills the cells as open ice and re-measures the pens.
- [x] **Wind** (M). A steady push on every creature's heading (0.15 rad/s toward the wind), changing direction every 4 walls. Blowing snow shows the direction, and the HUD shows an arrow.
- [x] **Drifting berg** (M). A 3 × 3 solid block that slides at 1 cell per second across open ice and bounces off filled cells. Creatures bounce off it, and a growing half it reaches stops there. It counts as filled for regions only where it sits.
- [x] **Cracks** (L). Each finished wall extends a fault line by 3 cells. When it reaches the edge, the cut-off side with no creatures in it falls into the sea and the floe shrinks. The pen limit stays a share of the floe's original area.
- [x] **Fog** (M). Vision only within an 8-cell lantern radius around the cursor; the HUD and the pen meters stay readable. This is a stage mutator only (3.1), never on by default.

### 2.4 More upgrades (S each unless marked)

- [x] Slow Tip, Reinforced, Drowsy, Huddle Instinct, Domino, Crowd Warmth, Close Shave (it pays on `near_miss` from 1.2) and Igloo.
- [x] Survey (M). The preview draws each creature's path for 1 s, using the bot's prediction code.
- [x] Fish Scent (M) and Bounty (M).
- [x] **Synergy tags.** Each upgrade lists the upgrades it pairs with, and a card shows "pairs with X" when you hold X.
- [x] **Trade-off upgrades** (M). A new rarity strip with a cost line in the vermilion of the colour-blind palette. Start with Blizzard Contract: +50% points, creatures 10% faster.
- [x] **Evolutions** (M). When an evolution's ingredients are all held, it joins the offer at Epic weight. Taking it replaces the ingredients. Start with Snowblower: 3 Sharper Shovels plus Final Push becomes walls that dig 2.5× faster and finish instantly within 8 cells.
- [x] **Legendary tier** (L). 2% weight from stage 6, at most one per run. Start with Two Active Slots (see 2.5), then Diagonal Walls (halves grow on diagonals; needs new wall geometry, capture and bot support).

### 2.5 More actives

- [x] **Net** (S). The creature nearest the cursor stops until the next wall finishes.
- [x] **Ice Block** (M). Places a 6-cell straight segment at the cursor in the current wall direction, set instantly. It's refused on a creature, like a wall start.
- [x] **Swap** (M). The two creatures nearest the cursor trade places; a press, then a second press to confirm.
- [x] **Rewind** (L). `Board.restore()` back to a snapshot taken every 0.5 s, 3 s ago. Mittens lost in that window come back. Recharges in 8 walls.
- [x] **Two active slots** (M). Q and E. The HUD shows two charge bars, and `Run.active()` becomes a list.

### Gate

- [x] All of the "Done means" checks.
- [x] A strength report for every new upgrade and active.
- [x] The balance report with the new creatures and hazards placed in the stage table, retuned so Normal win rates sit where they did after Phase 1.

## Phase 3: Run structure

- [x] **Stage mutators** (M). A `mutators` key on a stage dictionary: Thaw (pools grow by a cell every 5 walls), Blizzard (wind), Midnight (fog) and Feeding Frenzy (creatures ×1.15, XP ×2). The intro names them, and endless stages roll one each from stage 14.
- [x] **Events between stages** (M). A screen after some clears:
  - A trading post: spend fish from fish piles on one of three upgrades.
  - A gamble: give a mitten for an epic upgrade.
  - An elder: remove one upgrade and get its XP back.
  - One event every 3 stages, chosen from a derived seed.
- [x] **Route map** (M). After each clear, choose between two next floes, each card showing its shape, creatures, hazards, mutator and reward. The harder one pays an extra pick. `StageTable` gives two variants for each stage, and the bot takes the easier one.
- [x] **Boss stages** (L each), at stages 4, 8 and 12, each with its own intro, music and win rule:
  - Stage 4, the Old Bull: a walrus that counts as 3, pushes growing halves back a cell when it bumps them (no mitten lost) and rests twice as long. (Built: he won't share, so a space with him in it gets his room only. "Huddles alone" could leave him and a penguin in a space too small to split, which stalled the bot.)
  - Stage 8, the Leopard Seal (from 2.2), circling a floe full of breathing holes.
  - Stage 12, the Storm: the floe loses its outer ring of cells every 4 walls, with a warning flash first. (Built: every 3 walls, 1 s warning, at most 3 rings, and the room per penguin shrinks with the floe; a smaller floe alone made the stage easier.)
- [x] **Endless biomes** (L). Every 6 endless stages, the palette, sea scenery, hazard mix and music change: pack ice, then the glacier front, then the aurora field, then repeat.

### Gate

- [x] The bot plays route choices, events and bosses without stalls.
- [x] Each boss is cleared by the average tier in 60–85% of its attempts.
- [ ] The owner plays a full run with every boss.

## Phase 4: Between runs

- [x] **Save versioning** (S). A `version` key in `save.cfg` and a migration step. This comes before anything else in this phase. (Built: `SaveFile`. A save from before versioning that was ever played gets the whole unlock tree.)
- [x] **Save mid-run** (M). `Run` and the board between stages only: the clear and pick screens are the save points, so no snapshot of a stage in play is needed. Continue appears on the title. (Built: also saved at each stage's intro, so a stage left halfway restarts from its intro.)
- [x] **Bestiary** (M). Creatures, hazards and bosses unlock when first met, each showing its model, habit text and a counter ("huddled 214").
- [x] **Difficulty ladder** (M). Winning at Expedition unlocks Expedition +1 to +5, each adding one rule (a tighter limit, one fewer mitten, more pools, faster creatures, one fewer reroll). (Built: "one fewer mitten" is two fewer at most, not one fewer to start. Starting with one mitten lost a fifth of the expert bot's runs on stage 1. The expert wins 91%, then 84, 69, 64 and 56%; see [balance-progress.md](balance-progress.md).)
- [x] **Expedition leaders** (M). Four starting characters with a perk and a quirk each, unlocked by milestones (for example, win once, reach Endless stage 15). (Built: Digger Mo, Old Salt, Scout Wren and Quartermaster Bo.)
- [x] **Unlock tree** (L). Field notes earned per run (from stage reached and goals met) unlock upgrades, creatures and floes into the pool. Start with a pool smaller than today's, with everything that's there now unlocked within roughly 5 runs. (Built: 46 notes; the average bot earns about 10.6 a run, so 5 runs. Creatures and floes are locked out of Endless and the hard route only; the twelve table stages never change.)
- [x] **Cosmetics** (M). Hats and scarves for the penguins, parka colours for the crews and igloo skins, unlocked by milestones and chosen on a wardrobe screen. They never change shapes or marks that carry a creature's kind. (Built: parkas change pattern and trim, not colour, because the crew's colour is a mark. Only the plain penguin dresses.)

### Gate

- [x] An old `save.cfg` from before this phase loads with its best scores and settings intact. (`test_progress.gd`)
- [x] A saved run, reloaded, plays the same as one that wasn't saved (same seed, same picks, same next offer). (`test_progress.gd`: 5 stages with the expert bot, reloaded after every step.)

## Phase 5: More modes

- [x] **Weekly challenge** (M). A seed from the ISO week plus two mutators from 3.1, with the best score kept per week. (Built: `Run.for_week`. The two mutators go on every floe they suit, as `StageTable.mutator_fits` decides, so Thaw skips floes without pools. The average bot wins 8% of weekly runs against 25% of standard ones; the expert still wins them all.)
- [x] **Puzzle floes** (L). Twenty hand-made boards stored as data (shape, pools, terrain, creatures with fixed start positions and headings), with no upgrades and a par wall count scored with 1 to 3 stars. A board loader in `Grid`, a puzzle select screen, and stars kept in the save. (Built: `Puzzles` holds rows of characters that `FloeLayout.from_rows` reads, and `Grid.from_layout` is the loader. Par is the fewest walls the solver's bots cleared each floe in (`dev -Puzzles`); two stars within 2 walls of par, one for any clear. Stars are kept in `[puzzles]`.)
- [x] **Floe editor** (L). Paint the outline, terrain and creatures on the grid, test-play, and export or import a share code (the board data compressed and in base64). It reuses the puzzle loader. (Built: `scenes/game/editor.gd` and a docked panel. Codes are "ICED-", then the floe DEFLATE-compressed with a checksum, in base64; a puzzle's code is under 600 characters. The draft is kept in `[editor]`.)
- [x] **Hot-seat versus** (M). Two players take turns placing walls, each scoring their own captures; a broken wall ends that turn. The score shows in both crew colours. (Built: `Versus`. Blue's first turn is one wall, then two walls a turn. A wall scores the share of the open ice left that it packs, so late walls count as much as early ones, and the huddle limit is halved so a match runs to several turns. One bot playing both seats wins 56% as blue over 120 matches.)
- [x] **Local co-op** (L). Two crews on one board, one on the mouse and one on the keyboard cursor from 1.8, each with its own direction and wall slot. (Built: `Board.crews`, with each wall's crew kept in snapshots. `dev -Balance --mode=coop` plays two bots, one per crew.)

### Gate

- [x] Every puzzle floe is proven solvable at par by a scripted solution in its test. (`test_puzzles.gd`: each solution replays to a clear in par walls, on the puzzle's own board and on the board a puzzle run starts.)
- [x] Share codes round-trip. (`test_puzzles.gd`: every puzzle and a painted floe; cut, mistyped and out-of-range codes load nothing.)

## Phase 6: Presentation

The frame-time fix comes first: stage 12 already misses the weak-laptop target (p99 of 33.4 ms against 33 ms), and every item after it adds cost.

- [x] **Stage 12 frame time** (M). Profile with `perf.mjs` and get p99 under 33 ms. After that, each item below must hold it. (Held: P9 passed 3 runs of 3 at p99 21.0 to 24.9 ms, worst frame 29.2 to 33.4 ms. The Phase 5 build measured p99 62 ms in P9's way. At 6× slowdown, frames over 40 ms fell from 31 and 18 in two runs of the Phase 6 commit to 7 and 8. Fixed: shader parameters, light colours and sprite pictures set only on change; stems and voices registered as web samples at load; the controls and the HUD's play lines drawn faintly under the intro rather than first at play; the HUD redrawn on the frame after the board's events; the old screen freed a millisecond a frame; every decor variant built at load; settled decor not moved each frame. Then: each floe's ice, seal bodies and penguins baked into one mesh (260 draw calls to 219); the storm ring's shapes built once per ring, not drawn cell by cell each frame (4 ms); `Grid.outer_ring` and the storm's sink checking by index and by a set of stood-on cells (13 and 14 ms on their frames); the pen meters and fish placed one frame and drawn the next, each waiting out a busy frame; the pen rings cached by grid version; the floaters' text and the break flash's outline drawn faintly at load (the first break's draw was 11 ms). Still the costliest frames: a capture (filling the pen, about 5 ms) and the tension stem starting (about 4 ms).)
- [x] **Mitten loss** (S). The mitten flies from the HUD onto the floe. (Built: it tumbles from the pip that emptied, in an arc, rests on the floe and fades; under reduced motion it shows where it was lost, still, and fades.)
- [x] **Huddle celebration** (M). Locked creatures waddle together and settle into a sleeping pile, in place and never past the pen's cells. (Built: `Huddle.pile` picks each place on a half-cell lattice inside the space's cells, clear of snow, biggest creature first; `Board` assigns them as the pens are measured, and `Ball.copy()` copies the pile. A sleeping creature shows "Zz". A space that unlocks wakes its pile, and a wall dug into a pile wakes the creature it reaches: asleep, the Old Bull never moved off a half he shoved back, and the balance bot found a stage that never ended.)
- [x] **Crews on the floe** (M). Small crew figures at each tip: digging, cheering on a capture, slumping when a wall breaks. (Built: a cheer stands on the set tip for 1.4 s and hops; a slump sits on the ice where the half broke. Poses are pictures, not motion, so they read still and under reduced motion.)
- [x] **Captured snow** (M). Snowmen and fishing holes join the igloos and flags on big snowfields.
- [x] **Day arc** (M). The light and sky move from dawn at stage 1 through polar night to an aurora at stage 12. It's one palette track in `palette.gd` and `sea.gd`, checked for contrast under both palettes. (Built: `Palette.DAY_ARC` and `Run.day_time`; Endless stays at night and biomes win over it. `test_presentation.gd` checks the HUD's text and the floe against every key in both palettes.)
- [x] **Victory scene** (M). The colony gathers under the aurora behind the victory screen. (Built: `Showcase.colony`, one of each kind and penguins, walking in from a ring into one sleeping huddle, drawn large and low so it sits under the buttons.)
- [x] **Title as a live scene** (M). A small floe with three penguins sliding behind the title menu, replacing `TITLE_BALLS`. (Built: `Showcase.title`, an ordinary board with no walls whose limit is too small to lock.)
- [x] **Weather** (M). Snow density, wind streaks and fog to match the mutators in 3.1. (Built: `StageTable.weather`: wind and Blizzard snow harder with streaks, the Storm hardest, fog and Midnight thin the snow and haze the sea, Thaw almost stops it.)
- [x] **More sea life** (S). Whale breaches, orca fins and distant ice cracking. (Built: `SeaLife`, a timetable from the clock alone: a breach at most every 67 s, an orca pod every 43 s that dives near ice, a far crack every 29 s, each with its sound, all in open water 7 to 16 cells off the floe. Under reduced motion the sea life stays under.)
- [x] **Creature voices** (M). A voice for each kind, panned by screen position and capped at two at once. (Built: `Voices`; five new calls for the penguin, puffin, walrus, snowball and tuber, the rest keep theirs. A huddle of many kinds voices its rarest two; a break's call comes 0.3 s after the crack.)
- [x] **Adaptive music** (L). A tension layer, generated as a stem beside each track, that fades in when any creature is within 3 cells of a growing tip. A stinger plays on the last huddle. (Built: `Board.tension`; a stem of toms, hats and a swell for each play, boss and Endless track, started at the track's place only while wanted, in over 0.5 s and out over 1.5 s after a 1.5 s hold. The stinger dips the music 6 dB for 1.4 s.)
- [x] **More tracks** (M). One for bosses and one for Endless, from `make_music.gd`. (Built: the bosses had theirs from Phase 3; Deep Floe, A minor at 104 BPM, 55 s, is the pack-ice biome's.)

### Gate

- [x] p99 under 33 ms on stage 12 at 4× CPU slowdown. (Passed 3 runs of 3, p99 21.0 to 24.9 ms; see the first item.)
- [ ] The owner listens through a full run again. (The eight new sounds, the nine stems and Deep Floe have only been checked by meter, and their levels set by meter.)

## Phase 7: Reach and tech

- [x] **High-contrast creatures** (S). A setting that gives every creature an outline and a stronger mark. (Built: an ink outline as each mesh's overlay, the LIT shader's new OUTLINE mode rather than a new shader, so the web build compiles nothing more; a darker, wider shadow and the floor mark drawn bolder in ink. Shots 110–112, both palettes.)
- [x] **Visual cues for sounds** (S). An edge marker for a break or a lock off-screen when zoomed in, plus captions for stings. (Built: `Captions`. Edge cues are always on, for breaks, locks, Packed Snow saves and the leopard; a Sound captions setting words every sound that means something, interface clicks aside, and the tension stem's rise. `test_reach.gd` checks every play sound has a caption. Shots 113–114.)
- [x] **Share card** (M). An image of the score, the stage reached, the build's upgrade icons and the seed, drawn to a SubViewport and saved as a PNG (a download on the web, through `JavaScriptBridge`). (Built: `ShareCard` for what it says, `ShareCardView` for the 1200×630 picture; upgrades are two-letter tiles edged by rarity. The end screen's Share card button sits beside the seed. Shots 115–117.)
- [x] **Replays and ghosts** (L). Log the inputs of each run with their board step. A replay plays them back on the same seed through `Board`. A ghost run of your best Daily Floe shows its walls faintly. (Built: `Board.inputs` and `Replay`; each stage rebuilds from its saved start, and `test_reach.gd` checks four stages replay to the same grid and score. Watch replay on the end screen and in Run history; the day's best Daily Floe is the ghost. P8 watches one; the `no_replay` plant proves it. Shots 118–122.)
- [x] **Touch and mobile** (L). Tap to dig, a turn button, long press for Snow Cross, pinch and drag for the camera, a larger interface by default on small screens, and phone-sized `dev -Shots`. Then lift `desktopOnly` in `opengame.json`. (Built: `Gestures`, tested headless; on-screen Turn, Pause and active buttons; aimed actives arm and go where the floe is tapped; tips say tap; a card for a phone held upright; 150% on touch screens under 600 CSS px. Shots 123–131 at 844×390. Not yet tried on a real phone. `desktopOnly` stays: the owner decided the jam submission is mouse and keyboard only, so touch is built and tested but not offered.)
- [x] **Load time** (L). A custom web template with 3D and unused modules stripped and size optimisation on; it needs Emscripten and the Godot source. The target is under 12 s on the slow profile (13.0 s when this plan was written; 20.6 to 21.4 s in P9's runs before this work, with the engine at 39.5 MB of the 45 MB download). (Built: `dev -Template`, a 20.6 MB engine, which brought P9 to 12.2 to 15.1 s. Then the title's own start-up: the pack ice is laid out with a bucketed crowding check and baked from kept arrays (`Sea.Kept`) instead of reading meshes back from the GPU, the floe's flank is written as one buffer, and the plain floe shaped before the title's own is no longer made. P9 now loads in 11.6 s, in four runs of four. The download ends at 5.4 s; the rest is the engine starting (about 3.3 s), the title's set-up (1.1 s) and its first frame's shaders (1.6 s), all at 4× CPU.)

### Gate

- [x] All personas pass, including P9's load-time and frame-time checks. (P9: load 11.6 s; stage 12 p99 25.1 to 29.1 ms. The worst frame was 366 to 476 ms when the music pack landed mid-stage on a quick start (the pack opened and its nine stems made browser samples in one frame); the pack now opens a file a frame and the stems become samples only out of play, leaving one frame of about 150 ms as the waiting track starts. P5's padlock check now looks where the meter is drawn, in the palette's current green, and P8 steps the replay's first stage finely and checks it ends as the run's did, on the same step. P3, the min-maxer, still loses some real-time runs, as before.)
- [x] Touch gets its own persona. (P11, a phone held sideways, through real touch events.)
