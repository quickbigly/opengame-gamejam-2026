# Iced In: Design Doc

**Status:** draft v2 (2026-11-19, numbers from the M3 balance pass). Renamed from "Boxed In" with the penguin theme (2026-11-30); see "Theme" in section 10. The rules below still use the rule words (ball, wall, pen, life).

**Jam:** OpenGame Game Jam 2026. Entries close **Dec 18, 11:59 pm PT**; our target is Dec 17. Rules: [jam-rules.md](jam-rules.md). Build plan: [plan.md](plan.md).

---

## 1. Pitch

Balls bounce around a field. You split the field with walls that grow out from where you click. Close off empty space to capture it, and keep shrinking the space until **every ball is boxed into a pen no bigger than the level's limit**. There's no clock: the only pressure is the balls themselves, because a ball that touches a wall while it's still growing breaks it and costs a life.

Every point you score is also experience. Level up and you pick one of three upgrades, so each run builds a different toolkit, roguelite style.

## 2. Pillars

1. **Calm hands, tense moments.** No timer, ever. You can wait as long as you like for the right gap. All the tension comes from committing to a wall.
2. **The squeeze is the goal.** Capturing space is the means. Boxing every ball into a small enough pen is the win. Tighter pens score more.
3. **Every run is different.** Upgrades change how walls, balls and scoring behave, not just numbers, and they stack into builds.
4. **Readable at a glance.** You can always see what is safe, how big each pen is, and how far it is from the limit.

## 3. Originality

The genre and its core verb (grow walls to trap bouncing balls) are classic arcade mechanics. Our name, art, sound, levels and UI are our own, and we don't copy the look of any earlier game. What's new: the per-ball pen limit as the win condition, no timer, and a roguelite upgrade layer driven by score-as-XP.

## 4. Core Rules

### Field

- The field is a grid of **48 × 32 cells**. Each cell is either **open** or **filled**. The border is filled.
- Balls move diagonally at constant speed and bounce off filled cells and the border. Balls pass through each other.
- All movement runs on a fixed 120 Hz step with swept collision, so fast balls never tunnel through a one-cell wall.

### Building walls

- **Left-click** an open cell to start a wall there. **Right-click** or **Space** switches between horizontal and vertical.
- The direction shows in three places: the hover preview, a mark beside the cursor over filled space, and the HUD's "turn now" line.
- The preview shows the wall's whole path only when a click would build it.
- While every crew is busy, the preview is a grey outline marked "wall building". On a ball or a growing wall, it's just the cell in red.
- A refused click says why ("Wall still building", "A ball is in the way", "Too slushy: start on solid ice").
- **Meltwater pools** (from stage 4) are open ice no wall can start on: the preview shows the cell in red. Balls cross them and walls dig straight across them, so the player plans from the solid ice around them.
- A growing half gets a pulsing outline while a free ball is within 2 cells of it (steady under reduced motion). The HUD shows the Hardened Tip and Close Call charges left this stage.
- A wall grows from the click point in **both directions at once**, as two halves.
- Each half grows until it reaches a filled cell, then turns solid.
- **If a ball touches a half while it's still growing, that half breaks and you lose a life.** The other half keeps growing.
- One ball costs a wall at most one life (or one shield) per pass. Every half covers the wall's start cell, so a ball that runs through it, or breaks one half and carries on into the other within 0.5 s, breaks them all for a single life. (Found in the M5 bug bash: it used to cost a life per half.)
- One wall can be building at a time (upgrades can change this).
- **Near miss.** A free ball whose edge comes within 0.5 cells of a growing half and gets away without touching it is a near miss, once per ball per wall (a shielded bump isn't one). The field shows "Close!", plays a short sting and stops for 60 ms (no stop under reduced motion).

### Capturing

- When a half turns solid, the open cells are split into regions by flood fill.
- **Any region with no ball in it is captured**: its cells fill and score points.

### The squeeze (the twist)

- Each level has a **pen limit**, shown as a number of cells and as a percent of the field.
- A region that holds *k* balls is a **pen** when its area is **≤ k × the pen limit**. A shared pen is allowed, but it gets no extra room per ball.
- A pen **locks**: it glows, its balls dim, and nothing more needs to happen there.
- **The level clears when every ball is in a locked pen.** Captured percentage doesn't matter on its own.
- Each region holding balls shows a meter of its area against its limit, so you always know how much more to cut. It sits at the open spot nearest the region's centre that is clear of every growing wall's path.

### Lives

- The run starts with **3 lives**. Clearing a level gives **+1 life, up to 5**. (Without the cap, lives piled up and stages 6–12 cost nothing. Each Spare raises the cap by 1.)
- Losing your last life ends the run.
- There's no timer, so a level can't be failed except by running out of lives.

### Difficulty and modes

The title picks a **difficulty** (`Run.DIFFICULTIES`); everything above is Normal.

| Difficulty | Pen limit | Ball speed | Starting lives | Life cap |
| --- | --- | --- | --- | --- |
| Relaxed | ×1.4 | ×0.85 | 5 | 7 |
| Normal | ×1 | ×1 | 3 | 5 |
| Expedition | ×0.9 | ×1.08 | 2 | 5 |

Relaxed was tuned on the balance bot's newcomer profile to win at least 25% of runs and lose at most 10% on stage 1 (120 runs on seeds 1000–1119: 30% and 0%; Normal gives that profile 2% and 11%). The best score is kept per difficulty (`save.cfg` section `best` for Normal, `best_relaxed` and `best_expedition`).

**Modes** (`Run.mode`):
- **Standard**: the run as described.
- **Daily floe**: the seed is a hash of today's UTC date, so everyone gets the same floes and offers that day. Always Normal. Today's best is kept and shown on the title.
- **Zen**: a break still shows and sounds, but no life goes. Zen runs set no best score.
- **Seeded**: a seed typed on the More modes page. The pause and end screens show every run's seed with a Copy button.

A **Game speed** setting (60–100%) slows the whole board for players who need more time; the run log records it.

## 5. Scoring and XP

| Source | Points |
| --- | --- |
| Captured cell | 10 per cell |
| Combo | One wall that captures 2+ regions multiplies that wall's capture points by the number of regions |
| Squeeze bonus (at clear) | For each pen: 25 × (its limit − its area), so tighter pens score more |
| Clean clear | +25% of the level's score if no life was lost this level |

- A **stage multiplier** of (1 + 0.15 × stage) applies to all points, so later stages are worth more.
- **XP equals points.** Level *n* needs 5000 × 1.35^(n−1) XP: about 5 upgrades in a novice's run, 8 in an average one and 10 in an expert's. (The first guess, 800 × 1.3^(n−1), gave about five level-ups on stage 1 alone.)
- Level-ups during play are queued and shown with a small pip on the HUD. They're resolved on the level-clear screen, so play is never interrupted mid-wall.
- Each level-up offers **3 upgrades; pick 1**. Several level-ups mean several picks in a row. Each pick comes with 1 reroll (more with the Reroll upgrade).
- **Banish:** twice a run, a card can be banished (its button, or B on the focused card): that upgrade leaves the pool for the rest of the run and a new card takes its place.
- Each card for an upgrade that stacks says what one more does ("Dig speed ×1.20 → ×1.44"), from `Upgrades.change_text`.

**Stage goals.** From stage 2 each stage names one optional goal (`StageGoals`), rolled from the run's seed and the stage number: clear in balls + 2 walls or fewer (at least 3), lose no lives, capture two regions with one wall, or finish with a pen at half its limit or less. The intro and the HUD show it, the HUD marks it met or missed in words as well as colour, and meeting it pays a quarter of the current level's XP at the clear. (A whole bonus pick lifted the average bot's Normal wins from 33% to 43%, half a level to 41%; a quarter keeps it at 34%.)

**Combos** show as a callout: "Double!", "Triple!" and "Avalanche!" for 4 or more, with a sound that rises with the count. On the clear, the camera eases in ×1.1 on the last pen (not under reduced motion).

## 6. Run Structure

- A run is **12 stages**. Stage 12 is the finale. Clearing it wins the run, and then you can keep going in **Endless**: each stage past 12 tightens the limit by 6% (to a floor of 2.5%), speeds the balls up by 0.02× (to 1.6×), adds a ball every other stage (to 10) and another special ball every other stage. Score is all that matters there.
- Each new stage adds balls, speeds them up a little, tightens the pen limit and, from stage 4 on, mixes in special balls.

| Stage | Balls | Special balls among them | Speed | Pen limit (per ball, % of field) | Floe |
| --- | --- | --- | --- | --- | --- |
| 1 | 1 | — | 0.85× | 20% | Open floe |
| 2 | 2 | — | 0.9× | 16% | Open floe |
| 3 | 2 | — | 1.0× | 12% | Cut corners |
| 4 | 3 | Swift (new) | 1.05× | 11% | Ice isle |
| 5 | 3 | Swift | 1.1× | 10% | The bay |
| 6 | 4 | Big (new) | 1.15× | 9% | Broken floe |
| 7 | 4 | Swift, Big | 1.2× | 8% | The narrows |
| 8 | 5 | Splitter (new) | 1.25× | 7% | Twin floes |
| 9 | 6 | Swift, Splitter | 1.3× | 6.5% | Seracs |
| 10 | 6 | Drifter (new) | 1.35× | 6% | Diamond |
| 11 | 7 | Big, Drifter | 1.4× | 5.5% | Crescent |
| 12 | 8 | One of each | 1.45× | 5% | Iceberg |

**Floe shapes.** Stages 1–2 are the plain rectangle; from stage 3 the floe takes other shapes (`scripts/core/floe_shape.gd`). There are two sorts:

- **Ridge shapes** keep the rectangle's outline and raise snow ridges inside it, drawn like the border (taller and darker than captured snow): **Cut corners** (an octagon), **Round floe** (an ellipse a little wider than the field), **The bay** (an L, the top-right quarter gone), **Iceberg** (a berg frozen into the middle, so the floe is a ring and a wall from the edge to the berg captures nothing on its own), **The narrows** (wedges from the top and bottom pinch the floe into two lobes; one short wall across the gap splits them), **Crossroads** (a plus) and **Seracs** (five 2 × 2 pillars that stop walls part-way).
- **Outline shapes** give the floe another silhouette, with open water around it: **Ice isle** (a lumpy oval), **Broken floe** (the rectangle with its edges broken off up to 4 cells deep), **Twin floes** (two round floes frozen together through a neck), **Diamond** (a rhombus with blunted points) and **Crescent** (an oval with a round bite out of one side). The snow rim follows the outline, the floe's icy flank stands only under the floe, and the water's foam and paleness are measured from the outline (a distance field, made once per shape).

To the rules, ridges, the rim and water are all just border: filled from the start, walls stop against them and they never count as captured. Every shape leaves one connected open area (a pocket cut off from it, such as a thin tip, starts as snow) of at least 70% of the rectangle for a ridge shape and 50% for an outline. The pen limit is a share of that area, so a smaller floe has smaller pens, not tighter ones. The stage intro names the shape. Endless cycles through every shape but the open floe. `dev --shape=<id>` plays every stage on one shape.

**Meltwater.** Some stages have meltwater pools: lumpy ovals of open ice, darker blue with ripple marks (so they never read by colour alone), where no wall can start. To every other rule they are open ice: balls cross them, they count in regions and pens, walls grow across them, and a captured pool packs into snow like the ice around it. Each pool keeps 2 cells of solid ice between it and anything filled or another pool, so there is always somewhere to start from. They are placed by the run's seed and the stage number (`Grid`), take no playable area away, and cover about 5–12% of the floe. Stages 4, 6, 8, 10, 11 and 12 have 2, 3, 3, 4, 3 and 4 pools; Endless has 3 to 5 on every other stage. The stage intro names them, with a "New" line the first time. `dev --pools=<n>` gives every stage n pools.

**Igloos.** Stages 3, 7 and 9 have 2, 3 and 2 igloos: solid 2 × 2 blocks of snow with an igloo on them, placed by the seed with 3 cells of open ice around each. To the rules they are border: walls stop against them, balls bounce off them and they never count as captured. They take their cells out of the play area. Endless has 2 to 4 on the stages without meltwater. (Stage 12 had 2 as well; with 8 balls and 4 pools it cut the average bot's clears there from 87% to 56%, so the finale has none.)

**Breathing holes.** Stages 5, 9 and 11 have 2, 2 and 1 pairs of breathing holes: single cells of dark open water with a snow lip, each 2 cells inside open ice and at least 12 cells from its twin. A ball whose centre comes onto a hole comes up out of its twin, heading the same way, if the twin is open ice in the same region and the ball fits there; it can't dive back in until it has left that hole, and a puffin in mid-hop passes over. A hole in another region leads nowhere, so a ball never leaves its pen. Walls grow across holes and fill them. `Ball` makes the jump, so the bot's prediction (`Ball.copy()`) follows it. Endless has 2 pairs every fourth stage. The intro flags both the first time they appear. `dev -Balance --no-terrain` (or `=igloos`, `=holes`) leaves them out.

Tuned on the balance bot (plan, M3; report in [balance.md](balance.md)). Stages 1–2 are slower so a first-time player isn't knocked out on the one-ball stage. The extra balls on stages 9, 11 and 12 are what make the late game cost lives. These are provisional until real runs agree.

### Ball types

| Ball | Behaviour | Habit (2026-12-03) |
| --- | --- | --- |
| Basic (Penguin) | Standard speed and size | Belly-slides: each bounce drops it to 0.9× speed, and it gains 0.2× a second back up to 1.1× on a straight run. Time a wall just after it bounces. It leans further forward the faster it goes. |
| Swift (Puffin) | 1.5× speed | Hops every 2.4 s: a 0.3 s crouch, then 0.45 s in the air, when it passes over a growing half without breaking it. A half under it waits to set until it lands (landing on a growing half breaks it), so it never ends up inside snow. No snow trail while it's up. |
| Big (Walrus) | 2× radius, so it touches walls sooner and needs a bigger pen (counts as 1.5 balls toward a pen's limit) | Rests every 6.5 s: slows to a stop over 0.4 s, lies still for 0.7 s, gets going again over 0.4 s (about 0.85× speed on average). It slumps nose down to rest, so the window shows. |
| Splitter (Snowball) | Splits into two Basics heading apart the first time its region shrinks below half the field | Gathers snow: grows 2% of its size a second, up to 1.4×, wherever the bigger ball fits. Its chicks come out at its starting size. Cut it early or it gets big. |
| Drifter (Tuber) | Its heading turns 0.5 rad/s (a turning circle wider than the field, so it always meets a wall), so straight-line reads lie | Each bounce spins it the other way at 0.7 rad/s, settling back to 0.5 over about 1.5 s, so its path is an S that straightens out. The tube's spin shows the turn. |

Habits live in `Ball` (`_habit`, `_bounced`), are deterministic (cycle phases come from the spawn position, not the RNG) and are copied by `Ball.copy()`, so the bot's prediction follows them. Balance bot, 40 runs a tier on seeds 1000-1039, before → after: novice reached stage 6+ in 35% → 50% of runs, average won 38% → 33%, expert 100% → 98%, no stalls. The first version cost the average tier 13 points of win rate and found the puffin-in-snow stall; then the penguin's range went from 0.85-1.15 to 0.9-1.1 and the tube's kick from 1.6× to 1.4×. Stage 10, where the Tuber arrives, is the one that got harder (average clears 92% → 79%).

Each special ball has its own mark as well as its look (Swift: an arrowhead pointing where it's going, and a trail; Big: a halo; Splitter: a line across; Drifter: a hollow centre), so kinds never read by colour alone. The stage intro names each kind in the stage and flags new ones.

## 7. Upgrades

Upgrades come in three rarities: common, rare and epic. Most of them stack. Each offer shows three distinct upgrades, weighted by rarity. Values below are from the M3 balance pass: each upgrade was measured by holding it from stage 1 against the same seeds without it ([upgrade-strength.md](upgrade-strength.md)), and the outliers were changed.

**Walls**
- **Quick Build** (C, stacks): walls grow 20% faster.
- **Hardened Tip** (R): your walls shrug off the first 2 ball hits each stage; the ball bounces off and the half keeps growing. (Once per half, then once per wall, both won nearly every run.)
- **Twin Crews** (E): two walls can build at once, and walls grow 50% faster. (Two walls alone did nothing: there's no clock to beat.)
- **Crossbeam** (E): hold Shift to build a + wall (four halves), whose halves grow 30% faster.
- **Last Stretch** (R): a half within 5 cells of finishing completes instantly.
- **Long Handles** (C, stacks to 2): each half starts 2 cells dug per stack, as far as no ball is in the way.

**Balls**
- **Thick Air** (C, stacks): balls move 8% slower.
- **Shrink** (C, stacks): balls are 10% smaller.
- **Stun** (R): balls freeze for 1 s whenever a wall finishes, unless another wall is still building. (Freezing when a half set left balls frozen in the other half's path and cost lives.)

**Squeeze**
- **Loose Fit** (C, stacks): pen limit +8%.
- **Snug Reward** (R, stacks): squeeze bonus ×2.
- **Auto-Lock** (E): a pen up to 35% over its limit locks anyway.

**Score and XP**
- **Greed** (C, stacks): +15% points.
- **Study** (C, stacks): +20% XP.
- **Chain** (R): combo multiplier +1.
- **Reroll** (C, stacks): +1 reroll per upgrade screen.
- **Overflow** (C): the squeeze bonus counts as XP twice.
- **Hot Streak** (R): each wall in a row that nothing knocks down scores +20% more capture points, up to double. A hit (even a shielded one) resets it; the HUD shows the streak.

**Survival**
- **Spare** (C, stacks): +1 life now, and stage clears top you up to 1 more (the 5-life cap rises by 1).
- **Second Wind** (R): +1 more life per level clear.
- **Close Call** (R): the first life you'd lose each level is spared.
- **Mitten Insurance** (C): the first life you lose each stage pays a bonus pick at the clear, and every life lost adds a reroll to the next pick. (2,000 XP a life measured +0.3 stages; the pick about +1.9.)

**Actives** (one active slot. Picking a second swaps it. Press **Q** to use. Charges refill as walls complete.)
- **Freeze** (R): stop all balls for 3 s. 6 walls to recharge.
- **Repel** (R): every ball turns to head away from the cursor. 3 walls to recharge.
- **Whistle** (R): every ball stops for 1.5 s to listen, then heads toward the cursor. 3 walls to recharge. The bot aims it at the far side of the floe from where it wants to build.
- **Blizzard** (R): every crew digs three times as fast for 3 s. 4 walls to recharge.

The six added with the feature plan were measured like the rest, but by then the strength report no longer separated anything: on seeds 1000–1089 (90 runs a variant) the reference upgrades Fish Bucket, Foghorn and Fish Tax, at +2.6, +1.9 and +1.2 in [upgrade-strength.md](upgrade-strength.md), came out at −0.1, −0.2 and −0.3, because goals and the new picks raised the no-upgrade baseline from 8.7 to 10.2 stages. The new six landed in the same band (Long Handles +0.5, Insurance and Hot Streak about 0, Overflow −0.2, Whistle −0.6, Blizzard −0.8). Insurance (a pick in place of 2,000 XP), Whistle (the pause) and Blizzard (3 s, 4 walls, from 2 s and 5) were strengthened. Overflow ×3 and Hot Streak at +25% to ×2.5 were tried too, but with them the average bot's Normal wins rose from 34% to 42% (seeds 1000–1119), so they went back. Real runs should decide the rest.
- Each stage starts with the active ready. The HUD shows its charge under the field.

## 8. Screens and Flow

Title → Run start → Stage intro (balls, pen limit, floe shape) → Play → Stage clear (score breakdown, then queued upgrade picks) → next stage. Then either Game over (run summary, best score) or Victory after stage 12 (summary, then the Endless offer).

- **Pause** with Esc or P: resume, restart run, settings, quit to title.
- **Pause** also happens by itself when the window or the game's frame loses focus. Restart run and Quit to title ask for a second press.
- **Title:** Start run, a difficulty row (with that difficulty's best), Daily floe (today's best), More modes (Zen, a seed box, Run history) and Settings. **Run history** lists the last 20 runs a player played (`user://runs.jsonl`, leaving out staged and test runs): date, mode, difficulty, how far it got, score and upgrades.
- **Pause** also lists the upgrades held, two columns with stacks and a line each, and the run's seed.
- **Settings:** volume (master, music, sound effects), music track (rotate all, or one of the five), game speed, reduced motion, colour-blind-safe palette, show grid, tutorial tips, arrow keys aim, text size (100%, 125%, 150%). Two columns; one, scrolling, when larger text leaves no room. One schema in `scripts/settings.gd` drives the screen, the defaults and the sanitiser; each change is saved at once. Reduced motion starts on if the browser asks for it.
- **Tutorial:** tips over the bottom of the field on stages 1 and 2, one at a time, each until the player has done what it teaches (build, turn) or for a few seconds (danger, two balls). Tab hides them for good; they turn themselves off after stage 2, and the stage-clear screen says so. Settings can turn them back on. No separate tutorial mode.
- **Saving:** best score, best stage and settings are saved locally. Runs aren't saved mid-run (stretch goal).

## 9. Controls

| Action | Input |
| --- | --- |
| Build wall | Left-click |
| Switch direction | Right-click or Space |
| Use active | Q |
| Pause | Esc or P (or click outside the game) |
| Hide tips | Tab |
| Banish the focused card | B |
| Menus | Mouse, or arrows/Enter |

With **Arrow keys aim** on, the arrows move a cell cursor instead of panning (each arrow moves the way it points on screen, and the view follows the cursor); Enter builds there, Shift+Enter builds a + wall, Space turns and Q aims the active at the cursor. WASD still pans. **Text size** scales the HUD and every menu; menus scroll when they no longer fit.

## 10. Look and Sound

### Theme: Iced In

The field is an ice floe at night; balls are creatures sliding on it, which makes constant-speed diagonal bounces look natural. Mockup: https://claude.ai/artifact/2A2GLABUyZctSBBPR54MMt

| Rule word | On screen |
| --- | --- |
| Ball (Basic, Swift, Big, Splitter, Drifter) | Penguin, Puffin, Walrus, Snowball (two chicks; bursts into two penguins), Tuber (a penguin in an inner tube) |
| Wall half | Snow wall dug by a crew member; blue parka for the half growing left or up, orange for right or down |
| Captured space | Packed snow; igloos and flags appear on big snowfields |
| Pen, pen limit, locked | Huddle, huddle limit, huddled |
| Lives | Mittens |
| Upgrades | Quick Build: Sharper Shovels. Last Stretch: Final Push. Twin Crews: Night Shift. Hardened Tip: Packed Snow. Crossbeam: Snow Cross. Thick Air: Slush. Shrink: Molting Season. Stun: Cold Snap. Loose Fit: Roomy Huddles. Snug Reward: Warm Huddle. Auto-Lock: Close Enough. Greed: Fish Tax. Study: Field Notes. Chain: Avalanche. Reroll: Second Look. Spare: Spare Mittens. Second Wind: Hot Cocoa. Close Call: Thin Ice. Freeze: Fish Bucket. Repel: Foghorn. |

Internal names (ids, `Ball.KIND_NAMES`, the test hooks, `window.boxedIn`) keep the rule words. Players see `Ball.KIND_LABELS`. On the board each creature is a 3D model (`scenes/game/creature.gd`); its shape carries its kind's mark (the puffin also kicks up snow, the walrus sits in a dashed halo). The HUD shows SVG sprites of the same animals (`scenes/game/sprites.gd`), rasterised at startup. The board is 3D under a fixed isometric camera ([plan-iso.md](plan-iso.md)); the 2D top-down view it replaced is gone, so the look and feel notes below that describe flat shapes, glow and rims are history. The colour notes below predate the theme: the palette is now polar night, ice, snow and the crews' blue and orange (`scripts/core/palette.gd`).


- **Look:** clean, flat, high-contrast shapes on a dark field with a soft additive glow on balls, growing walls and locked pens. Each wall half has its own colour (cyan for the half growing left or up, orange for right or down) with a bright tip. Open space has a rim where it meets a wall; a locked pen's rim turns green. The title is the game's name built from cells, with a box around "IN". State never relies on colour alone: growing walls have stripes that move outward, locked pens get a green rim, a padlock and a full meter bar, boxed balls get a dark ring, and each ball kind has its own mark. A locking pen pulses brighter in its own colour, never toward the ball's colour. Menu focus is a thick outline in the text colour; a switch that's on is a tinted fill. **Interface** (`scripts/ui_style.gd`): cut ice, minimal. Chakra Petch (SIL Open Font License, in `art/fonts` with its licence, which ships in the build) for all text; slanted slabs with a darker underside, like the snow blocks the crews dig, for buttons, keys and chips; no panels and no rounded corners. The floe floats in a sea of pack ice (`scenes/game/sea.gd`): teal water, paler near the floe, with light shifting through it and foam lapping at every edge; small floes drift and bob, some with seals or a few small penguins resting on them (smaller than the board's creatures, so they never read as balls); fish schools pass under the surface; gulls cross overhead with their shadows; snow falls. It is scenery only, laid out from a fixed seed, and reduced motion holds it still (no gulls, no snow). Menus are text and slabs straight on a dark veil over it. A focused button turns to snow with dark lettering; the screen's main button is the beak's orange. The HUD is bare readings in the corners: mittens top left, the huddled count top centre, stage and score top right, experience as a hairline along the top edge, the controls bottom left (hidden by the Show controls setting or H, leaving only the next wall's direction) and the active ability bottom right; pen meters are small dark chips. Menus carry as little text as possible: no taglines, breakdowns or key-hint rows. Upgrade rarity strips get thicker as well as changing colour. The colour-blind palette (Okabe–Ito) swaps red and green for vermilion, blue and yellow.
- **HUD:** stage, score, lives as pips and the XP bar across the top; the limit and the boxed count under them. Left of the field: the controls, Crossbeam's key and the active ability (Q, its charge as segments). Right: the ball kinds in play. Each pen shows area / limit with a bar.
- **Feel:** a white flash and glow along a half when it sets (snap), a sweep that lights captured cells outward from where the wall started, then fades into wall colour; a 90 ms hit-stop, a 7 px shake, a red border pulse and flying shards when a wall breaks; a pulse and a ring when a pen locks; floating score and combo text; a burst on level-up and on clear. Reduced motion turns off shake, rings, particles, moving stripes and the sweep's stagger. The full-screen flash is capped at 14% red, a luminance step of about 0.04.
- **Sound:** synthesised by `dev -Sounds` (`scripts/dev/make_sounds.gd`, simple waves and filtered noise, seeded). 19 effects on a snow, ice and penguin theme (rebuilt from scratch on 2026-12-02): mitten pats and peeps for the interface, a shovel biting snow and a shovel swish for walls, a penguin "nope" honk when a click is refused, packed-snow thumps with an ice ring, pouring snow with kalimba sparkle for captures, cracking ice and a squawk for a break, a boing for Packed Snow, a kalimba fifth and coo for a lock, a pop and two chick peeps for a split, a tin bucket, splash and frost for the Fish Bucket, a real two-note foghorn, kalimba runs and colony cheers for level-up and clear, a music box winding down for game over and a brassy fanfare for victory. Each plays as loud as the effect it replaced (loudest 50 ms above 120 Hz). **Softening pass (2026-12-03):** every effect now goes through `_soften` before it's written: a -4.5 dB dip at 3.2 kHz (where ears are sharpest), a -6 dB shelf above 6 kHz, a roll-off at 8.5 kHz and a soft-knee 3:1 compressor that looks 3 ms ahead; no envelope starts faster than 4 ms; the brightest layers moved down (ice tinks and rings an octave lower, peeps a quarter lower, the break's crack at 4.5 kHz instead of 9 and half the saturation, darker snow pours and swishes). `dev -Sounds` prints a meter (`scripts/dev/sound_meter.gd`): 2-5 kHz energy fell by 2 to 9 dB on 17 of 19 effects and energy above 7 kHz by 6 to 25 dB; `meter_sounds.gd` meters the files as they stand. Levels were re-matched, raising none more than 1 dB. At run time the SFX bus has a gentle glue compressor (-10 dB, 2:1) and Master a limiter at -1 dB, so pile-ups never clip. Also the menu loop (32 s, pads and bells), and five gameplay tracks from `scripts/dev/make_music.gd` (Waddle Parade, bouncy marimba and tuba, 51 s; Aurora, ambient pads and glass, 96 s; Fishing Hole, lo-fi jazz shuffle, 46 s; Snowfall Waltz, music box in 3/4, 64 s; Last Mitten, tense D-minor chase, 42 s). Play rotates through the five, moving on after about 90 s of whole loops and starting each run on the next track; the Music track setting can pin one. Effects vary in pitch by ±2.5%; captures pitch down as they get bigger; each pen that locks in a stage chimes a step higher on a pentatonic scale. Buses: Music and SFX into Master. All are made by us. The sponsor tools (ElevenLabs, fal, Meshy) are out of scope unless we decide otherwise. **Wall Start and Capture remade (2026-12-03),** after a listen found them jarring and crunchy: no crackle grains any more. Wall Start is a breathy low puff, a soft thud and a faint wooden tock; Capture is a smooth rising hush, a soft flump and the same two kalimba notes. Their 2-5 kHz energy fell another 16 and 6 dB, and they play 1.5 dB under their old level (loudest 50 ms). The other 17 effects are byte-identical (`RNG_AFTER` keeps the noise after them as it was). **Apart from those two, the effects have only been checked by meter; levels were set by meter.**

## 11. Tech

- **Engine:** Godot 4.7.2 (portable copy in `.tools`, fetched by `dev.ps1`), GDScript, **Compatibility renderer** (WebGL 2).
- **Web export:** single-threaded (no SharedArrayBuffer, so no special server headers needed). Output goes to `build/web/`.
- **Structure:**
  - `scripts/core/`: pure logic with no nodes, so it's testable headless. Grid and flood fill, pens, scoring, XP curve, stage table, upgrade data and effects, seeded RNG.
  - `scenes/game/`: the field (drawn with `_draw`), balls, walls and HUD.
  - `scenes/ui/`: title, stage intro, stage clear, upgrade pick, pause, settings, game over and victory.
  - Autoloads: `Audio` and `Settings` (`scripts/`). The run's state is a plain `Run` object owned by `scripts/main.gd`.
  - `scripts/dev/`: the balance report, the sound generator and the icon and splash generator. `scenes/dev/shots.tscn` (`dev -Shots`) is a scripted screenshot tour. None of these are exported.
  - `tests/`: a headless test runner (`dev -Test`) for the core logic.
- **Determinism:** each run has a seed, so a run can be replayed for balancing and capture.
- **Balance bot:** a headless simulated player (`scripts/core/bot.gd`) at four tiers: random clicking, novice, average and expert. It predicts ball paths and builds the wall that cuts the most space without being hit, within what that tier can foresee: novices read straight lines only, average players one bounce ahead, experts two. Tiers also differ in reaction time, margin, misclicks and patience. `dev -Balance` plays seeded runs and writes the report (plan, M3). With Crossbeam it also weighs + walls. Between walls it pauses to decide, as a person would.
- **Run log:** each finished run is appended to `user://runs.jsonl` (stage times, walls, lives lost, upgrades), and `dev -Balance --real` puts your unstaged runs beside the bot tiers.

## 12. Jam Checklist

- [ ] Runs in a desktop browser with mouse and keyboard, nothing to install.
- [ ] Made during the jam, with a clean git history.
- [ ] Complete: title, tutorial, a 12-stage run with an ending, plus Endless.
- [ ] Genre: Puzzle & Casual (confirm with `opengame jams --json` before submitting).
- [ ] Passes `opengame check --build`.
- [ ] All assets are our own.
