# Boxed In: Build Plan

**Target:** submitted by **Dec 17, 2026** (entries close Dec 18, 11:59 pm PT). Design: [design.md](design.md).

Each milestone ends with something playable. Anything not done by its date gets cut or moved to "Stretch", not squeezed in.

## M0: Pipeline (Nov 19–20)

- [x] Godot 4.7.2 project: Compatibility renderer, 1280×720, `canvas_items` stretch.
- [x] Fetch the 4.7.2 web export templates into `.tools` (`dev -Setup`). Add a single-threaded "Web" export preset that writes `build/web/index.html`.
- [x] Export a placeholder scene from the command line (`dev -Web`). Still to do: open it in a browser. `opengame dev` (CLI 0.13.5) refuses to run on Windows (`filesystem_unsupported`), so serve it with `python -m http.server 5180 --directory build/web` instead.
- [x] `opengame check --build --json` passes on the placeholder. Ask before any deploy.
- [x] Headless test runner (`dev -Test`).

## M1: Core Loop (Nov 21–25)

- [x] Grid model: open and filled cells, flood-fill regions, region areas (`scripts/core/grid.gd`).
- [x] Balls: diagonal movement on a fixed 120 Hz step, swept collision against cells.
- [x] Walls: click to build, switch direction, two halves, breaking on a ball hit, solidifying.
- [x] Capture: fill regions with no balls in them.
- [x] Squeeze: pen limit, pen meters, locking, stage clear.
- [x] Lives and game over.
- [x] Tests for flood fill, capture, pen locking and wall collision.
- **Exit:** one stage is playable from start to clear or to game over. Done: `scripts/core/` (Grid, Ball, WallHalf, Board) and `scenes/game/field.gd`; try other stages with `dev --balls=3 --limit=0.11 --seed=42`.

## M2: Run and Upgrades (Nov 26–30)

- [x] Stage table (12 stages), stage intro and stage clear screens.
- [x] Scoring: capture, combo, squeeze bonus, clean clear, stage multiplier.
- [x] XP curve, queued level-ups, upgrade pick screen with rerolls.
- [x] The first ~12 upgrades (walls, balls, squeeze, score, survival).
- [x] Victory after stage 12, game over summary, local best score.
- **Exit:** a full run is playable from title to victory. Done: `Run`, `StageTable` and `Upgrades` in `scripts/core/`, flow in `scripts/main.gd`, screens in `scenes/ui/screens.gd`. 16 upgrades. Start at any stage with `dev --stage=6 --seed=42`.

## M3: Variety and Balance (Dec 1–5)

- [x] Ball types: Swift, Big, Splitter, Drifter.
- [x] Remaining upgrades: Hardened Tip, Crossbeam (the last epic), and the actives Freeze and Repel (Q, one slot, recharged by walls). 20 upgrades in all.
- [x] Endless mode, offered on the victory screen.
- [x] Balance bot: a headless seeded player at three skill tiers, plus random clicking. It foresees 0, 1 or 2 bounces by tier, pauses to decide between walls, uses actives and Crossbeam. `dev -Balance` reports where runs end and each stage's clear rate, time, walls and lives lost: [balance.md](balance.md). `dev -Balance --strength` measures each upgrade on paired seeds: [upgrade-strength.md](upgrade-strength.md).
- [x] Tune the stage table and upgrade values from the bot reports.
- [ ] Check the tuning against real runs. Finished runs are logged to `user://runs.jsonl`; after a few unstaged runs (started from stage 1), `dev -Balance --real` shows them beside the bot tiers. If they disagree, recalibrate the bot tiers first, then retune. Until then every number here is provisional.
- **Exit:** a typical run reaches stage 6–9, and a good run wins. On the bot before the M5 hit-rule fix (60 runs per tier; see M5 for after): average median stage 9, 85% reach stage 6, 22% win; expert wins 97%; novice median stage 4; random clicking median stage 2 and never wins.

Changes made from the bot reports, one at a time:

| Change | Why | Effect |
| --- | --- | --- |
| Pen value counts locking a pen (bot fix) | The bot stalled on a pen 1.5 cells over its limit | No stalls |
| Bot foresees 0/1/2 bounces by tier, slower reactions, pauses between walls | It read every bounce perfectly: stages cleared in 4 s, 100% expert wins | Calibration |
| Clear bonus capped at 5 lives | Lives piled up; stages 6–12 cost nothing | Average wins 53% → 37% |
| Stages 1–2 at 0.85× and 0.9× speed | 17% of novice runs ended on the one-ball stage 1 | Novice stage 1 losses 17% → 8–12% |
| Ball speed ramps to 1.45× by stage 12 | Escalation (little effect alone: the bot waits for gaps) | ~same |
| One more ball on stages 9, 11 and 12 | Late stages cost the average bot about 0.5 lives | Average wins 40% → 30% |
| Stun fires when a whole wall finishes and nothing else is building | Freezing when a half set left balls frozen in the other half's path | Stun −0.3 lives a stage → +1.3 stages |
| Hardened Tip: 2 shrugged-off hits per stage (was 1 per half) | Held from stage 1 it won every run | +4.4 stages, 100% wins → +3.0, 83% |
| Twin Crews also +50% wall speed; Crossbeam + walls 30% faster; Repel turns every ball and recharges in 3; Auto-Lock 35%; Last Stretch 5 cells; Snug Reward ×2; Spare raises the life cap | Each added under one stage, or nothing (Twin Crews −0.3, Repel 0.0, Auto-Lock +0.2) | All now +0.7 to +3.2 stages |
| XP growth 1.25 → 1.3 → 1.35 | Upgrades carry runs (none: median stage 5, no wins); the buffs above made them carry more | 8 upgrades a run; average median stage 12 → 9 |

The strength report was measured at XP growth 1.3, just before the last change; the upgrades' standings relative to each other hold.

Left for real runs and M5:

- The bot clears stages in 4–25 s; people will take much longer. Time doesn't change difficulty (there's no timer), but the bot's reads are faster than a person's. The real-run check above is what makes these numbers trustworthy.
- Freeze (+0.7) and Crossbeam (+0.8) are the weakest. The bot's use of both is simple (Freeze before long walls; crosses on a third as many cells as straight walls); people may get more out of them.

## M4: Feel, Look and Sound (Dec 6–11)

- [x] Art pass: palette, glow, wall stripes, pen lock animation, background.
- [x] Juice: snap, capture sweep, break shake and hit-stop, level-up burst. Respect reduced motion.
- [x] Synthesized sound effects and music loops, plus volume settings.
- [x] Title, pause, settings (colour-blind palette, reduced motion, grid toggle), keyboard menu navigation.
- [x] Stage 1–2 tutorial overlays.
- **Exit:** it looks and sounds finished. Done, except that nobody has listened to the sound yet (see M5). Details in the design doc (§8, §10).
  - Look: `scripts/core/palette.gd` (default and colour-blind palettes), `scenes/game/field.gd` (additive glow layer, rims, moving stripes, padlocks and meter bars on pens, HUD columns), `scenes/ui/screens.gd` (cell wordmark, themed menus). Icon and loading splash from `scripts/dev/make_art.gd`.
  - Juice and sound hooks are in `field.gd`'s `_on_event`. Reduced motion turns off shake, rings, particles, moving stripes and the sweep's stagger.
  - Sound: `dev -Sounds` writes 19 effects, the menu loop and five gameplay tracks (`audio/`, QOA-compressed in the build); `scripts/audio.gd` plays them on Music and SFX buses. Levels were set by meter only.
  - Menus: one schema for settings (`scripts/settings.gd`), saved on each change; pause (Esc, P, or focus loss) with Restart and Quit asking twice; focus follows the pointer, arrows and Enter everywhere, Esc goes back.
  - Tips: `scripts/core/tutorial.gd`. Tab hides them; they switch off after stage 2.
  - `dev -Shots --out=<folder>` saves a screenshot of every screen.

## M5: Playtest and Harden (Dec 12–15)

- [x] Persona playtests by agents first: [persona-playtest.md](persona-playtest.md). Round 1 results: [persona-results.md](persona-results.md). It fixed five bugs, including the stage-clearing wall never scoring, and left eight design questions open.
- [ ] Playtests by other people. Fix what they trip on. **Needs people:** the guide is [playtest.md](playtest.md). It includes the first listen to the sound and the M3 real-run check.
- [x] Web build checks: load time, frame pacing, audio starting on the first click, focus and keys inside the OpenGame frame.
- [x] Bug bash: wall edge cases (a click on a wall, a ball inside a wall's start cell, a wall that closes two pens at once).

Web build checks (Nov 19, Chrome 157, desktop RTX 3070 laptop, build served locally inside a cross-origin iframe standing in for the OpenGame frame; the test script is not in the repo):

| Check | Result |
| --- | --- |
| `opengame check --build` | Passes, no findings. One notice: Godot's loader contains a browser `alert()`, which the game frame blocks; the game itself never calls it. |
| Size | 39.5 MB `index.wasm` (10.1 MB gzipped), 0.9 MB `index.pck`, 0.3 MB `index.js`: about 11 MB over the wire if the host compresses. |
| Load | 3.7–4.2 s from navigation to the title, served locally. 2.4 s of that was Chrome linking unused 3D shaders; after the Nov 23 settings fix it's 2.2 s. On a 25 Mbit/s line, add about 3.5 s of download. The engine template can't be made smaller without a custom engine build. |
| Frame pacing | 6 s of play with a wall building: median 8.3 ms (120 Hz display), 99th percentile 12.6 ms, worst 25 ms, no frame over 25 ms. |
| Audio | The engine calls `AudioContext.resume()` on the first click and on the first key press inside the frame (traced). Whether sound is then heard can only be checked by ear: the automated browser grants activation by itself, so it can't reproduce a strict autoplay policy. |
| Keys in the frame | After a click in the frame, Enter, Space, arrows, P and Esc all reach the game; Space and arrows don't scroll the host page. |
| Pause | P and Esc pause and resume. Clicking the host page outside the frame pauses the game; clicking Resume in the frame resumes it. (Focus loss didn't pause at first: the web build sends a window focus event, not an application one. Fixed.) |
| Errors | None from the game. One 404 for the host page's own favicon. |

Bug bash: `tests/test_edge_cases.gd` (9 tests). Clicks on a growing wall, its origin, a finished wall, the border or off the field are refused; a wall that leaves two pens under their limits locks both at once (and clears the stage when they're the last); a wall in a one-cell gap fills once. One real bug: every half covers the wall's start cell, so a ball that ran through it broke both halves for **two** lives (four with Crossbeam), and also used up two Hardened Tip shields. Now one ball costs a wall at most one life or shield per pass (0.5 s). Balance after the fix ([balance.md](balance.md), same 60 seeds per tier): the game got easier, because the bots had been losing extra lives to this. Average: median stage 9 → 11, wins 22% → 37%, 85% → 92% reach stage 6. Novice: median stage 4 → 7, wins 5% → 7%. Expert is unchanged at 97% wins; random clicking still never wins (median stage 2 → 3). The average tier is now past the M3 target of a typical run ending on stage 6–9. **Not retuned yet:** whether to retune now or wait for real runs is an open decision.

## M6: Submit (Dec 16–17)

- [ ] Follow the deploy steps (in memory). Ask before every deploy or publish.
- [ ] Play the private preview, then enter the jam.

## Stretch

- Saving mid-run.
- Meta unlocks between runs (new upgrades or starting perks).
- Daily seed with an OpenGame leaderboard.
- More ball types and active upgrades.
