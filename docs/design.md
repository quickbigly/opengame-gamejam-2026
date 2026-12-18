# Iced In: Design Doc

**Status:** draft v2 (2026-11-19, numbers from the M3 balance pass). Renamed from "Boxed In" with the penguin theme (2026-11-30); see "Theme" in section 10. The rules below still use the rule words (ball, wall, pen, life).

**Jam:** OpenGame Game Jam 2026. Entries close **Dec 18, 11:59 pm PT**; our target is Dec 17. Rules: [jam-rules.md](jam-rules.md). Build plan: [plan.md](plan.md).

---

## 1. Pitch

Balls bounce around a field. You split the field with walls that grow out from where you click. Close off empty space to capture it, and keep shrinking the space until **every ball is boxed into a pen no bigger than the level's limit**. There's no clock: the only pressure is the balls themselves, because a ball that touches a wall while it's still growing breaks it and costs a life.

The game is meant to be casual: three tiers of twelve stages played back to back, with no upgrade picks between them and no explanations the floe doesn't already show.

**Casual pass (2026-12-16).** Playtesting found the run too intense and the upgrade screens a source of analysis paralysis, so the run was cut back to its core:

- **Three tiers, twelve stages each** (`StageTable.TIERS`): Relaxed (tier 1, a gentle table), Normal (tier 2, the table below) and Expedition (tier 3, a harder table with the three bosses on stages 4, 8 and 12). Each is its own run; the title's difficulty row picks the tier.
- **One pick every second stage** (`Run.UPGRADE_EVERY`): after clearing stages 2, 4, 6... the player picks one of three cards, never more than one between two stages. Points are only score: there is no experience bar or level-up. No rerolls, banishes, bonus picks, events or route choice.
- **Only plain passives** (19 upgrades, section 7): the actives, Snow Cross (it needed Shift held), the trade-offs, the evolution, the Legendaries and the bookkeeping cards (Field Notes, Overflow, Second Look, Mitten Insurance, Hot Streak, Bounty, Close Shave, Survey, Domino, Crowd Warmth, Huddle Instinct, Fish Scent, Reinforced) are gone. Every tier gets the picks, Relaxed too.
- **No stage goals.** Fish piles pay points (`Run.FISH_POINTS`).
- **The stage intro** shows only the stage, a boss's name and who's on the ice: no rule, mutator, hazard or "New" lines.
- **The clear screen** is a band along the bottom of the screen with no veil, so the huddled floe stays in full view for as long as the player likes.

**No picks (2026-12-17).** Play was more fun when the action wasn't interrupted, so the upgrade cards are gone too: `Run.cards_between()` is false, a clear goes straight to "Next stage", and a run's only upgrades are its expedition leader's starting perk.

**Shared huddles and closed walls (2026-12-17).** A space no longer gets more room for each creature in it: its room is its heaviest creature's (a walrus 1.5 penguins, the Old Bull 3), however many share it (`Pen.weight`). And a space only huddles once no wall is still digging in it (a huddle already made stays made if a wall is dug into it), and the stage only clears once no wall is digging and no wall on thin ice is still to crumble, so a stage never ends with a wall left open.

**Retune for both (30 bot runs a tier, seeds 1000–1029).** Without picks and with the new room rule, wins (random, novice, average, expert) fell to Relaxed 0%, 7%, 100%, 100%; Normal 0%, 0%, 0%, 77%; Expedition 0%, 0%, 0%, 37%. The limit alone barely moved the average bot on Normal (0% at ×2.4): what ends its runs is mittens, lost on the 6-to-8-creature stages from 8 on. So every tier digs faster, creatures are slower and there are more mittens, and those late stages have more room (`Run.DIFFICULTIES`; Normal's stages 8–12 limits 7.5%, 8.5%, 8%, 7.7%, 5%; Expedition's 6%, 8%, 7.2%, 6.8%, 4.5%). Now: Relaxed (×3 limit, ×0.65 speed, ×1.8 dig, 7 mittens, cap 9) 7%, 83%, 100%, 100%; Normal (×2, ×0.8, ×1.6, 6, cap 9) 0%, 0%, 40%, 100%; Expedition (×2.2, ×0.85, ×1.7, 6, cap 8) 0%, 0%, 0%, 100% (the average bot's median run ends on stage 9). No stalls: the bot had stalled when a space huddled with the grid unchanged (its cached runs were all in the huddled space), so its layout key now includes each space's huddle.

Sections below that describe routes, events, goals, experience, picks or the removed upgrades describe earlier builds and are kept for the balance history.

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
- A region that holds balls is a **pen** when its area is **≤ the pen limit** (× its heaviest creature's weight), however many balls share it, and no wall is still digging in it. A shared pen is allowed, but it gets no extra room for sharing.
- A pen **locks**: it glows, its balls dim, and nothing more needs to happen there.
- **The level clears when every ball is in a locked pen.** Captured percentage doesn't matter on its own.
- Under the huddle count, the HUD names the open pen nearest to locking: its ice left and the size it locks at ("Ice left 1,380 · locks at 276", and "+N more pens" when several are open), with a bar that fills as it shrinks, so you always know how much more to cut. Nothing is drawn on the ice for it: a locked pen shows by its green rim and its creatures settling down to sleep. The huddled count top centre is a penguin and huddled / total, with no padlock anywhere.

### Lives

- The run starts with **3 lives**. Clearing a level gives **+1 life, up to 5**. (Without the cap, lives piled up and stages 6–12 cost nothing. Each Spare raises the cap by 1.)
- Losing your last life ends the run.
- There's no timer, so a level can't be failed except by running out of lives.

### Difficulty and modes

The title picks a **tier** (`Run.DIFFICULTIES`): each tier plays its own twelve stages (`StageTable.TIERS`: `RELAXED_STAGES`, `STAGES` and `EXPEDITION_STAGES`), scaled by the numbers below; everything above is Normal.

| Difficulty | Pen limit | Ball speed | Dig speed | Starting lives | Life cap | Room cap |
| --- | --- | --- | --- | --- | --- | --- |
| Relaxed (tier 1) | ×2 | ×0.75 | ×1.3 | 6 | 8 | 90% |
| Normal (tier 2) | ×1.5 | ×0.9 | ×1 | 3 | 6 | – |
| Expedition (tier 3) | ×1.35 | ×1 | ×1 | 3 | 5 | – |

Tuned on the balance bot after the casual pass (60 runs a tier, seeds 1000–1059; [balance-relaxed.md](balance-relaxed.md), [balance.md](balance.md), [balance-expedition.md](balance-expedition.md)), wins for the random, novice, average and expert bots: tier 1 25%, 95%, 100%, 100%; tier 2 0%, 3%, 40%, 100%; tier 3 0%, 0%, 8%, 95%; no stalls. With five plain picks a run and no actives, Normal at ×1 gave the average bot 5% (it had 32% with about nine picks and the actives), so Normal's limit went to ×1.5, and its two first bosses eased (the Old Bull's stage from 6 creatures at 8% and 1.2× to 5 at 9% and 1.1×; the Leopard's from 7 at 4.5% and 1.35× to 6 at 5.5% and 1.3×). Tier 3's first stages were eased too, after the novice bot lost three runs in four on stage 1. `test_no_stage_of_any_tier_starts_won` checks that a generous tier never hands a stage over before a wall.

The room cap (`Board.room_cap`) holds a space with every creature in it to that share of the floe. On top of it, in every tier, no space ever huddles at more than half the floe after every bonus (`Board.MOST_HUDDLE`: Relaxed with Close Enough and Roomy Huddles once cleared a stage before it was played, and the game hung), and before the first wall nothing huddles if everything would (`Board.never_starts_won`). The cap took Relaxed's novice bot from 90% to 50%; slower creatures (×0.85 to ×0.75), a mitten more (5 to 6, cap 7 to 8) and faster digging (×1.3) bring it back: 27%, 88%, 100%, 100% (60 runs, [balance-relaxed.md](balance-relaxed.md)). The cap took Normal's average bot from 40% to 27%; slower creatures (×1 to ×0.9) and a mitten cap of 6 (from 5) bring it back: 0%, 5%, 40%, 100% ([balance.md](balance.md)); faster digging didn't help there. Puzzles and editor floes keep their own creature speed whatever the tier. Expedition, untuned, is 0%, 0%, 5%, 98% with the cap ([balance-expedition.md](balance-expedition.md)).

Winning at Expedition opens the **difficulty ladder**, Expedition +1 to +5 (see Between runs).

**Relaxed is tier 1, and the default.** (Before the casual pass it had no cards between stages; now every tier gets one pick every second stage.) Relaxed is tuned without cards for the balance bot's novice tier to win at least 25% of runs (`dev -Balance --difficulty=relaxed`, which skips the picks as the game does; 120 runs: 29% on seeds 1000–1119, 33% on 2000–2119, none lost on stage 1; average wins 98%). Its old numbers (×1.4, ×0.85, no cap) were tuned with upgrades in play and gave the novice 0% without them, losing on the Old Bull and the Leopard Seal. The best score is kept per difficulty (`save.cfg` section `best` for Normal, `best_relaxed` and `best_expedition`).

**Modes** (`Run.mode`):
- **Standard**: the run as described.
- **Daily floe**: the seed is a hash of today's UTC date, so everyone gets the same floes and offers that day. Always Normal. Today's best is kept and shown on the title.
- **Zen**: a break still shows and sounds, but no life goes. Zen runs set no best score.
- **Seeded**: a seed typed on the More modes page. The pause and end screens show every run's seed with a Copy button.
- **Weekly challenge**, **Co-op**, **Puzzle floes**, a floe from the **editor** and **Hot-seat versus**: see More modes (Phase 5).

A **Game speed** setting (60–100%) slows the whole board for players who need more time; the run log records it.

## 5. Scoring and XP

| Source | Points |
| --- | --- |
| Captured cell | 10 per cell |
| Combo | One wall that captures 2+ regions multiplies that wall's capture points by the number of regions |
| Squeeze bonus (at clear) | For each pen: 25 × (its limit − its area), so tighter pens score more |
| Clean clear | +25% of the level's score if no life was lost this level |

- A **stage multiplier** of (1 + 0.15 × stage) applies to all points, so later stages are worth more.
- **Upgrades come with stages, not points.** Clearing every second stage (`Run.UPGRADE_EVERY`) offers **3 upgrades; pick 1** (Scout Wren's 2), on its own screen after the clear: five picks in a won twelve-stage run. A pick never stacks up: there is at most one between two stages. (Before the casual pass, points were experience, picks queued with every level, and rerolls and banishes let a player reshape the offer.)
- A fish pile a capture takes pays 300 points (before the stage and Fish Tax multipliers).
- Each card for an upgrade that stacks says what one more does ("Dig speed ×1.20 → ×1.44"), from `Upgrades.change_text`.

**Stage goals** (removed in the casual pass). From stage 2 each stage named one optional goal (`StageGoals`), rolled from the run's seed and the stage number: clear in balls + 2 walls or fewer (at least 3), lose no lives, capture two regions with one wall, or finish with a pen at half its limit or less. The intro and the HUD show it, the HUD marks it met or missed in words as well as colour, and meeting it pays a quarter of the current level's XP at the clear. (A whole bonus pick lifted the average bot's Normal wins from 33% to 43%, half a level to 41%; a quarter keeps it at 34%.)

**Combos** show as a callout: "Double!", "Triple!" and "Avalanche!" for 4 or more, with a sound that rises with the count. On the clear, the camera eases in ×1.1 on the last pen (not under reduced motion).

## 6. Run Structure

- A run is **12 stages**. Stage 12 is the finale. Clearing it wins the run, and then you can keep going in **Endless**: each stage past 12 tightens the limit by 6% (to a floor of 2.5%), speeds the balls up by 0.02× (to 1.6×), adds a ball every other stage (to 10) and another special ball every other stage, cycling Swift, Speed skater, Big, Shy penguin, Splitter, Curious chick, Drifter, Rockhopper, Emperor and Elephant seal. Endless counts on from its own base (4.3% and 1.45×), not from the Storm's boss tuning. Every 6 stages it moves to the next **biome** (pack ice, then the glacier front, then the aurora field, and round again), each with its own four-stage hazard cycle, and from stage 14 each stage rolls a **mutator** (see Run structure, Phase 3). Score is all that matters there.
- Each new stage adds balls, speeds them up a little, tightens the pen limit and, from stage 4 on, mixes in special balls. The table below is tier 2's (Normal); tier 1's and tier 3's are `StageTable.RELAXED_STAGES` and `EXPEDITION_STAGES`.

| Stage | Balls | Special balls among them | Speed | Pen limit (per ball, % of field) | Floe | Hazards (Phase 2) |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | 1 | — | 0.85× | 20% | Open floe | — |
| 2 | 2 | Egg (new) | 0.9× | 16% | Open floe | 2 snowdrifts (new) |
| 3 | 2 | Curious chick (new) | 1.0× | 12% | Cut corners | 2 fish piles (new) |
| 4 | 5 | **Boss: the Old Bull** (new), a Swift (new), Curious chick | 1.1× | 9% | Ice isle | 2 slick patches (new) |
| 5 | 3 | Swift, Shy penguin (new) | 1.1× | 10% | The bay | A fish pile |
| 6 | 4 | Big (new), Speed skater (new) | 1.15× | 9% | Broken floe | Wind (new) |
| 7 | 4 | Swift, Big, two Mated pairs (new) | 1.2× | 8% | The narrows | 3 thin-ice patches (new) |
| 8 | 6 | **Boss: the Leopard Seal**; Splitter (new), Rockhopper (new), Swift | 1.3× | 5.5% | Round floe | Leopard seal (new), 4 pairs of breathing holes |
| 9 | 6 | Swift, Splitter, Emperor (new) | 1.3× | 6.5% | Seracs | A drifting berg (new), a fish pile |
| 10 | 6 | Drifter (new), Elephant seal (new) | 1.35× | 6% | Diamond | Fault line (new) |
| 11 | 7 | Big, Drifter, Krill swarm (new) | 1.4× | 5.7% | Crescent | 2 slick patches |
| 12 | 8 | **Boss: the Storm**; Swift, Big, Splitter, Drifter, Rockhopper, Speed skater | 1.5× | 3.5% | Iceberg | Wind, 2 fish piles, 2 snowdrifts |

**Floe shapes.** Stages 1–2 are the plain rectangle; from stage 3 the floe takes other shapes (`scripts/core/floe_shape.gd`). There are two sorts:

- **Ridge shapes** keep the rectangle's outline and raise snow ridges inside it, drawn like the border (taller and darker than captured snow): **Cut corners** (an octagon), **Round floe** (an ellipse a little wider than the field), **The bay** (an L, the top-right quarter gone), **Iceberg** (a berg frozen into the middle, so the floe is a ring and a wall from the edge to the berg captures nothing on its own), **The narrows** (wedges from the top and bottom pinch the floe into two lobes; one short wall across the gap splits them), **Crossroads** (a plus) and **Seracs** (five 2 × 2 pillars that stop walls part-way).
- **Outline shapes** give the floe another silhouette, with open water around it: **Ice isle** (a lumpy oval), **Broken floe** (the rectangle with its edges broken off up to 4 cells deep), **Twin floes** (two round floes frozen together through a neck), **Diamond** (a rhombus with blunted points) and **Crescent** (an oval with a round bite out of one side). The snow rim follows the outline, the floe's icy flank stands only under the floe, and the water's foam and paleness are measured from the outline (a distance field, made once per shape).

To the rules, ridges, the rim and water are all just border: filled from the start, walls stop against them and they never count as captured. Every shape leaves one connected open area (a pocket cut off from it, such as a thin tip, starts as snow) of at least 70% of the rectangle for a ridge shape and 50% for an outline. The pen limit is a share of that area, so a smaller floe has smaller pens, not tighter ones. The stage intro names the shape. Endless cycles through every shape but the open floe. `dev --shape=<id>` plays every stage on one shape.

**Meltwater.** Some stages have meltwater pools: lumpy ovals of open ice, darker blue with ripple marks (so they never read by colour alone), where no wall can start. To every other rule they are open ice: balls cross them, they count in regions and pens, walls grow across them, and a captured pool packs into snow like the ice around it. Each pool keeps 2 cells of solid ice between it and anything filled or another pool, so there is always somewhere to start from. They are placed by the run's seed and the stage number (`Grid`), take no playable area away, and cover about 5–12% of the floe. Stages 4, 6, 10, 11 and 12 have 2, 3, 4, 3 and 4 pools; Endless has 3 to 5 on every other stage. The stage intro names them, with a "New" line the first time. `dev --pools=<n>` gives every stage n pools.

**Igloos.** Stages 3, 7 and 9 have 2, 3 and 2 igloos: solid 2 × 2 blocks of snow with an igloo on them, placed by the seed with 3 cells of open ice around each. To the rules they are border: walls stop against them, balls bounce off them and they never count as captured. They take their cells out of the play area. Endless has 2 to 4 on the stages without meltwater. (Stage 12 had 2 as well; with 8 balls and 4 pools it cut the average bot's clears there from 87% to 56%, so the finale has none.)

**Breathing holes.** Stages 5, 8 and 11 have 2, 4 and 1 pairs of breathing holes: single cells of dark open water with a snow lip, each 2 cells inside open ice and at least 12 cells from its twin. A ball whose centre comes onto a hole comes up out of its twin, heading the same way, if the twin is open ice in the same region and the ball fits there; it can't dive back in until it has left that hole, and a puffin in mid-hop passes over. A hole in another region leads nowhere, so a ball never leaves its pen. Walls grow across holes and fill them. `Ball` makes the jump, so the bot's prediction (`Ball.copy()`) follows it. Endless has 2 pairs every fourth stage. The intro flags both the first time they appear. `dev -Balance --no-terrain` (or `=igloos`, `=holes`) leaves them out.

**Hazards (Phase 2).** `Grid` keeps a terrain byte per cell (none, slick, drift, thin, fish, pool, hole); meltwater and breathing holes moved into it, and the iso board's cell shader reads it as a fourth custom channel, so each terrain has its own surface pattern as well as its colour. Patches are lumpy blobs placed by the run's seed and the stage number, never on a pool or hole, with open ice left around them. A wall packs terrain into snow like any other cell.

- **Slick ice** (glinting streaks): creatures slide 1.3× as fast while on it.
- **Snowdrifts** (dimpled snow): creatures slow to 0.7× in them, and a crew digs through them 1.5× as fast.
- **Fish piles** (a heap of fish on a tinted patch): a capture that takes one pays a tenth of the current level's XP and one active charge (`fish_caught`, its own sound).
- **Thin ice** (cracked, with dark crack lines): a wall that crossed it crumbles 3 s after it sets unless both its ends meet snow that isn't thin. Each of its cells shows an X, with the seconds left over it; crumbling turns its cells back into open ice and re-measures the huddles (`wall_crumbled`).
- **Wind**: every creature's heading turns toward the wind at 0.15 rad/s; after every 4 walls it turns to another of the eight compass directions ("The wind turns" floats up). Blowing snow streaks show the way (standing still under reduced motion) and the HUD shows an arrow.
- **Drifting berg**: a 3 × 3 block of ice that slides one cell a second (each way) across open ice and bounces off anything filled. Creatures bounce off it, a growing half that reaches it stops there, and regions treat it as filled only where it sits. A berg cut off on its own freezes into snow (`berg_frozen`). It moves in one-cell snaps, which also suits reduced motion.
- **Leopard seal**: circles under the floe and, 8 s into the stage and every 6 s after, picks a breathing hole: bubbles and a "!" there for 1.5 s, then it surfaces and breaks any growing half within 2 cells. It never counts toward huddles. Only stages with breathing holes have one.
- **Fault line**: a planned path from rim to rim through the floe's middle, its course drawn faint and dotted, the cracked part dark and jagged; each finished wall cracks 3 more cells of it (`fault_grew`). When it crosses the floe, the side with no creatures on it sinks (`floe_sank`) and the floe shrinks; the huddle limit stays a share of the floe's original area.
- **Fog** (a flag in the stage plan, `fog`; the Midnight mutator sets it): only an 8-cell lantern around the pointer shows the floe; the HUD and huddle meters stay readable.

Each hazard has a line in the stage intro ("New" the first time, from `StageTable.new_hazards`), its own mark on the board and its own sound where it acts. The bot plays all of them; terrain and the berg are in `Ball.copy()` and `Board.snapshot()`, so its prediction follows them. `dev -Balance --no-terrain` leaves the hazards out too.

Tuned on the balance bot (plan, M3; report in [balance.md](balance.md)). Stages 1–2 are slower so a first-time player isn't knocked out on the one-ball stage. The extra balls on stages 9, 11 and 12 are what make the late game cost lives. These are provisional until real runs agree.

**Phase 2 retune** (60 runs a tier, seeds 1000–1059, [balance.md](balance.md)). With the new creatures and hazards in the table, Normal wins came out at random 0%, novice 0%, average 27% and expert 98%, with a stall. Fixes, in order: a lone chick or krill gets one penguin's room (the room floor; it was the average bot's stall), stage 11 lost its thin ice and its limit went from 5.5% to 5.7%, a shielded wall frees a netted creature (the expert's stall), stage 12 swapped its Emperor for a Speed skater (the Emperor herds penguins together, which made the finale easier: the average bot cleared 92–96% of its attempts, against 74% after Phase 1) and its limit went from 5% to 4.3%. Now: random 0%, novice 2%, average 35% and expert 100%, no stalls (after Phase 1: 0%, 2%, 33% and 97%). Frame cost: stage 11, with 14 creatures (8 of them krill), steps in 0.29 ms on average (worst 1.75 ms), stage 12 in 0.19 ms (worst 2.0 ms).

### Run structure (Phase 3)

**Routes** (removed in the casual pass: every stage is its table's floe). After each clear (and its event and picks) the player chooses the next floe from two cards. Each card shows the floe's shape, its creatures, its terrain and hazards, any mutator and its reward. The first is the table's floe. The second, **the hard way**, is another floe shape (never the open floe) with one more mutator, and clearing it pays an extra upgrade pick ("+1 pick" on the clear screen). A boss stage has one route only. `StageTable.variants(stage, seed)` builds both from the run's seed, so a seed always offers the same routes, and the balance bot takes the table's floe (route 0) so its numbers compare with earlier phases. `dev --stage=8 --route=1` starts on a hard floe.

**Mutators** (a `mutators` list in a stage plan, `StageTable.MUTATORS`). The intro gives each one a line, the route card names it and the HUD lists it under the goal.

- **Thaw**: every 5 finished walls, the meltwater pools spread by a cell onto bare open ice beside them (`pools_thawed`, with ripples). Only on stages that have pools.
- **Blizzard**: wind, as on stage 6. Never on a stage that has wind already.
- **Midnight**: fog: only the 8-cell lantern round the pointer lights the floe.
- **Feeding Frenzy**: creatures 15% faster, and experience ×2.

Endless stages roll one each from stage 14, from the run's seed and the stage number; a hard route adds one more.

**Events** (removed in the casual pass). After stages 3, 6 and 9 (and every third Endless stage), the clear screen's button reads "Something on the ice", and one event comes before the picks, chosen from a seed derived from the run's seed and the stage (never the run's own random numbers, so the upgrade offers don't change):

- **Trading post**: three upgrade cards priced in fish (1 for a Common, 2 Rare, 3 Epic or Legendary, 1 trade-off). Fish come from fish piles: each pile a capture takes is one fish, and the run keeps them. A card you can't afford is dimmed.
- **A gamble**: a walrus offers one Epic upgrade for a mitten. Only offered with two mittens or more.
- **The elder**: only with an upgrade to give. Give back one stack of an upgrade you hold and gain a level's worth of experience, so a pick.

Every event can be left with "Move on" (or Esc). Each run's events go in its history and summary.

**Bosses.** Stages 4, 8 and 12 each have a boss with its own intro (a Boss heading, its name, a Win line and a Boss line), its own music and its own rule. The HUD shows the boss's state under the goal.

- **The Old Bull** (stage 4): a huge old walrus (2.4× radius) who counts as 3 penguins and won't share: a space with him in it gets his room only (3 penguins'), however many are in there, so huddling him with others means a much tighter space. When he bumps a growing half he shoves it back a cell instead of breaking it (no mitten lost, `bull_pushed`, "Shoved back!"), and he rests twice as long as a walrus. He has his own model (greyer, scarred, long tusks), sprite and voice, and a double ring on the floor. (He first had to be huddled alone; the balance bot found that a space he shares with a penguin can end up too small to split, so the stage could never clear.)
- **The Leopard Seal** (stage 8): the leopard seal on a round floe with 4 pairs of breathing holes, surfacing every 3 s (not 6) and breaking any growing half within 4 cells (not 2). Sealing every hole drives it off (`leopard_left`) and wins the stage.
- **The Storm** (stage 12): every 3 finished walls the floe's outer ring is hatched and pulses in the danger colour for 1 s (`storm_warning`, steady under reduced motion), then sinks (`storm_sank`): those cells become sea, except under a creature, an igloo or a berg, and a half still digging there breaks and costs a mitten. The room per penguin is a share of the floe that's left, so each ring tightens every space still open (a huddle already made stays made). It blows over after 3 rings. The bot won't dig across a warned ring unless the wall would finish first.

**Endless biomes.** Every 6 Endless stages the biome changes: **pack ice** (the Phase 2 look and hazard cycle, the "waddle parade" track), the **glacier front** (tall ice cliffs behind the floe, a bluer sea, fault lines, thin ice and bergs, the "last mitten" track) and the **aurora field** (green and violet ribbons over a dark sea, leopard seals, slick ice and fish, the aurora track), then pack ice again. The intro tags the biome and says so on its first stage. A biome changes only scenic colours (background, sea, foam, grid lines; `Palette.BIOMES`), never a colour that carries meaning, and the colour-blind palette wins over it.

**Phase 3 retune** (60 runs a tier, seeds 1000–1059, [balance.md](balance.md); the bot takes the table's route, buys a random card it can afford at a trading post, gambles with 3 mittens or more and leaves the elder). The gate: each boss cleared by the average tier in 60–85% of its attempts, with no stalls. First pass: six stalls, all on the Old Bull (sharing a space too small to split, so the "huddles alone" rule became "won't share"), and the bosses far too easy for the average bot (Bull 93–96%, Leopard 83–93%, Storm 97–100%), with the extra upgrades from events lifting average wins to 47–52%. A sinking ring made the Storm easier, not harder (smaller spaces, same room), hence the room shrinking with the floe. The limit barely moved any boss; what fails one is running out of mittens, so busier, faster stages did: the Bull's stage went from 4 creatures at 11% and 1.05× to 6 at 8% and 1.2×, the Leopard's from 5 at 7% and 1.25× to 7 at 4.5% and 1.35× (plus the boss seal's 3 s and 4 cells), and the Storm's from 4.3% and 1.45× to 3.5% and 1.5× (every 3 walls, a 1 s warning, at most 3 rings). Endless keeps the old finale numbers as its base. The same run found Crowd Warmth clearing stage 11 with no wall (now capped). Now, average tier: the Bull 78%, the Leopard 80%, the Storm 83% (on 120 seeds, 73%, 80% and 77%); wins: random 0%, novice 5%, average 32%, expert 93% (after Phase 2: 0%, 2%, 35% and 100%); no stalls in any tier. Bosses are walls by design: the novice clears 49% and 39% of its attempts at the Bull and the Leopard. These are provisional until real runs agree.

### Between runs (Phase 4)

**The save.** `user://save.cfg` has a `version` key (`SaveFile.VERSION`, now 1). `SaveFile.open()` migrates an older file one step at a time and writes it back. It never writes a newer save down to an older version. A save from before versioning keeps its settings and best scores. If anything was ever played (a best, a Daily floe or a logged run), the migration opens the whole unlock tree and records the furthest stage, so nobody who played before loses the pool they had. Each best is keyed by its difficulty (`best`, `best_expedition_3`...).

**Saving a run.** A run is saved between stages only: at each stage's intro, and after each clear, pick, reroll, banish and route choice (`[run]`, the whole `Run.to_save()` packed with `Marshalls.variant_to_base64`, because ConfigFile reorders dictionary keys and rounds floats). The save holds the RNG state and the upgrades in the order they were taken (that order decides Q and E), so a reloaded run deals the same offers, floes and events as one never saved (a test plays 5 stages with the expert bot, saving and reloading after every step, against one that never saves). The title shows **Continue** with the saved stage, score, difficulty and leader. A stage left halfway restarts from its intro. A run's save is cleared when it ends; a save from another `Run.SAVE_VERSION` is dropped.

**Bestiary** (Camp). Every creature, hazard and boss gets an entry the first time it's on the ice (`Progress.meet_stage`, from `Bestiary.on_stage`). An entry shows its model turning slowly (still under reduced motion), its habit text and a counter: creatures huddled, stages met, bosses beaten. Unmet entries show as "?". Every run counts, Zen included.

**Field notes and the unlock tree** (Camp, Field notes). A finished run pays a note per stage cleared, plus 3 for a win; Endless pays for what it adds after the win; Zen pays nothing. Notes buy nodes in two branches, each bought in order (`Unlocks.NODES`, 18 notes in all). The Upgrades branch went with the picks (its last two nodes, Old tricks and Field craft, are `Unlocks.RETIRED`: a save that bought them gets the notes back):

| Branch | Nodes (cost) |
| --- | --- |
| Creatures | Penguin cousins (2), Little ones (3), Big company (4) |
| Floes | Broken floes (2), Round floes (3), Far floes (4) |

A new player starts with 20 upgrades, four special creatures (Swift, Big, Splitter, Drifter) and four floe shapes (open, cut corners, ice isle, the bay). Locked upgrades are never offered, dealt at a trading post or won in a gamble. Locked creatures and floes only leave Endless's cycles and the hard route's draw: the twelve table stages are always the same, so a seed plays the same for everyone. Only standard runs are locked; Daily, seeded and Zen runs have everything. The average bot buys the whole tree in about 5 runs ([balance-progress.md](balance-progress.md)).

**Difficulty ladder.** Winning at Expedition opens Expedition +1, and winning each rung opens the next, up to +5. Each rung adds one rule to those below it (`Run.LADDER`), shown on the intro under the difficulty:

1. Huddle limit −15%.
2. Two fewer mittens at most (the start is unchanged).
3. Two more meltwater pools on every floe.
4. Creatures slide 12% faster.
5. One fewer reroll on every pick.

The expert bot wins 91% of plain Expedition runs, then 84%, 69%, 64% and 56% from +1 to +4. +5 is measured with the minmaxer, which rerolls: 90% at +4 and 73% at +5. The first, weaker rules left two rungs doing nothing, and starting with one mitten lost a fifth of the expert's runs on stage 1.

**Expedition leaders** (Camp, Leaders; chosen beside the difficulty on the title). The Crew is everyone's first. Four more each bring a perk and a quirk, and each is unlocked by a milestone. A Daily floe is always led by the Crew.

| Leader | Perk | Quirk | Unlocked by |
| --- | --- | --- | --- |
| Digger Mo | 2 Sharper Shovels | Huddle limit −8% | Win a run |
| Old Salt | A Fish Bucket; fish piles count twice at the trading post | One fewer reroll | Catch 25 fish piles |
| Scout Wren | Slow Tip and Long Handles | Creatures slide 20% faster | Reach Endless 3 |
| Quartermaster Bo | Spare Mittens | Points −15% | Meet 15 stage goals |

Each is a sidegrade, within a few points of the Crew's win rate for every tier ([balance-progress.md](balance-progress.md)). Scout's first quirk, faster creatures, cost the average bot 19 points: the bot can't use Survey or banishes, and Survey rules out Twin Crews. So the quirk became two cards on each pick, and Long Handles joined the perk. With the picks gone that quirk did nothing, so it is faster creatures again, now that her perk is Slow Tip and Long Handles: at 20% the average bot wins 40% of Normal runs with her, as with the Crew (8% gave her 70%); Relaxed's novice 77% to the Crew's 83%, Expedition's expert 97% to 100% (30 runs a tier).

**Wardrobe** (Camp). Hats and scarves for the plain penguins (no other kind is dressed, so a creature's kind always reads from its shape), a parka pattern for the crew (the crew's colour stays; only trim and pattern change) and igloo skins (all pale, so an igloo still reads as snow). Each is unlocked by a milestone: a top hat for beating the Old Bull, a sou'wester for 3 Daily floes, earmuffs for huddling 300 creatures; striped and knitted scarves for a first run and beating the Storm; striped, fur and patchwork parkas for the Leopard Seal, an Expedition win and a full bestiary; blue, aurora and candy igloos for a win, Endless 3 and Expedition +5. The page lists what's still locked and how close each milestone is.

**Measured** in [balance-progress.md](balance-progress.md): `dev -Balance --locked`, `--leader=<id>` and `--difficulty=expedition_<n>`, with columns for field notes per run and runs to unlock the tree. `dev -Shots --phase=4` shoots the title with Continue, each Camp page at 100% and 150%, a continued run, the intro with a leader and rung, a dressed board and the end screen's rewards.

### More modes (Phase 5)

**Weekly challenge** (the title, beside Daily floe). The seed is a hash of the ISO week (`Run.iso_week`: weeks start on Monday, and week 1 holds the year's first Thursday), and the week picks two of the four stage mutators (`Run.weekly_mutators`), named on the title under the button. Both go on every floe of the run that they suit (`StageTable.mutator_fits`: Thaw needs pools to grow) and on every route card, on top of any mutator the floe already has. Always Normal, always led by the Crew. The best score is kept for the week (`[weekly]`) and shown on the button. A weekly run saves and continues like any run. Measured with `dev -Balance --mode=weekly` (12 runs a tier): the average bot wins 8% against 25% of standard runs, and the expert still wins every one, with no stalls.

**Puzzle floes** (More modes). Twenty hand-made floes (`Puzzles.ALL`), each written as rows of characters, one per 2 × 2 block of cells: sea, ice, snow, meltwater, slick ice, drifts, thin ice, fish, igloos, breathing holes and a letter for each creature, with a digit per creature for its starting heading (`FloeLayout.from_rows`). `Grid.from_layout` builds the board from it. Rooms with no creature in them are filled, so the huddle limit is a share of the ice that's in play, and each floe gets a shape key of its own, so the sea and the iso caches never mix two floes up. A puzzle has no upgrades, no goal, no XP and no tips: just the floe, its mittens and a **par**. Every wall started counts, broken ones too. At par or under is three stars, within 2 walls of par two, any other clear one. The puzzle list shows each puzzle's stars and best walls, and the stars are kept in `[puzzles]` by the puzzle's id. Par is the fewest walls a solver's bots cleared each floe in (`dev -Puzzles` plays 60 seeds a tier and prints each best clear as a list of moves, step by step), and that list is the puzzle's scripted solution: a test replays each one to a clear at par, on the puzzle's own board and on the board a puzzle run starts. The puzzles bring the creatures in one or two at a time:

| # | Puzzle | Limit | Par | # | Puzzle | Limit | Par |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | First huddle | 25% | 1 | 11 | Mated pair | 10% | 5 |
| 2 | Two rooms | 12% | 2 | 12 | Thin ice | 8% | 4 |
| 3 | The nest | 10% | 5 | 13 | Shy ones | 12% | 4 |
| 4 | Meltwater | 12% | 3 | 14 | Snowball | 9% | 4 |
| 5 | Igloo row | 8% | 5 | 15 | Speed skaters | 7% | 5 |
| 6 | Three lanes | 7% | 5 | 16 | Sleeping seal | 9% | 4 |
| 7 | Breathing holes | 12% | 4 | 17 | Curious chicks | 9% | 5 |
| 8 | Slick lanes | 12% | 4 | 18 | Emperor's court | 7% | 8 |
| 9 | Puffin run | 12% | 3 | 19 | Krill bloom | 10% | 6 |
| 10 | Walrus nap | 7% | 4 | 20 | The old bull | 6% | 6 |

Pars were solved again (`dev -Puzzles`, 40 seeds a tier) when a shared huddle stopped getting room per creature.

**Floe editor** (More modes). The board on the left, a panel on the right. Tools: ice, snow and sea (the outline), meltwater, slick ice, drifts, thin ice and fish (on ice), igloos, breathing holes (they pair in the order placed; one without a partner is ringed in red), creatures and an eraser. Click or drag paints, with a 1 × 1 or 3 × 3 brush; right-click takes a piece away; Space turns the next creature's heading (Shift+Space turns it back), and an arrow on each creature shows where it will go. Ctrl+Z or Undo goes back a stroke. The rules are steppers: huddle limit (3–35%), speed (0.6–1.6×), mittens (1–7) and par (none, or 1–30), and the floe takes a name. The panel always says what stops the floe being played (`FloeLayout.problems`: no creatures, no open ice, a creature stuck in snow, half a mated pair, a hole with no partner, everyone huddled before a wall). **Test play** plays it as a one-floe run, with its par and stars if it has a par; the result and pause lead back to the editor. The floe is kept as a draft in `[editor]`. **Share codes:** `ICED-` and the floe (every cell, the pieces, the creatures with their headings, the rules and the name) DEFLATE-compressed, with a 32-bit FNV-1a checksum after it, in base64. A puzzle's code is under 600 characters. Loading checks the checksum before unpacking, then every size, kind, place and rule, so a code that's cut short, mistyped or out of range loads nothing.

**Hot-seat versus** (More modes). Two players at one mouse, Blue crew and Orange crew, on a stage-table floe without a boss picked by the match's seed (`Versus.FLOES`). Blue's first turn is one wall, and every turn after it is up to two (`Versus.TURN_WALLS`). A wall that breaks ends a turn at once and costs no mitten. Each wall scores for whoever's turn it was when it started, even if it sets in the next turn: 1,000 points for packing all the open ice that was left, so a share of it for less, × the spaces packed at once. Scoring the share of what's left, not the cells, is what keeps a match close: late walls pack fewer cells but count as much as early ones. The huddle limit is half the floe's (`Versus.LIMIT_SCALE`), so a match runs to several turns. When everyone is huddled, the higher score wins. The HUD shows both scores in the crews' colours with the crew's name, "your turn" in words beside the crew to play, and how many walls are left in the turn; walls are drawn in the colour of the crew that dug them. The result shows the winner (or a draw), both scores, walls and breaks, then Rematch (a new floe), Same floe or Title. Measured with `dev -Balance --mode=versus`, one bot playing both seats: over 120 matches blue won 56%, and matches ran to about 6 turns and 10 walls. With the first turn at full length, and points by cells, blue won two in three.

**Co-op run** (More modes). A whole run for two crews on one board (`Board.crews = 2`). Each crew has its own wall slot (`Board.crew_busy`), direction and colour: Blue crew digs at the mouse (click digs, right-click turns), Orange crew at the keyboard cursor (arrows aim, Enter digs, Space turns). Mittens, upgrades, XP and score are shared. No tips: their keys mean other things here. The best co-op score is kept in `[coop]`. Measured with `dev -Balance --mode=coop`, two bots one per crew: the average pair wins 33% of runs and the expert pair 92%, against 25% and 100% for one bot alone, with no stalls.

**Measured and shot.** `dev -Shots --phase=5` shoots the title's Weekly row, the modes page, the puzzle list, a puzzle's intro, board, pause and result, the editor with and without a problem, a test play's intro and result, versus's intro, HUD and result, co-op's intro and HUD, and a weekly intro.

### Ball types

| Ball | Behaviour | Habit (2026-12-03) |
| --- | --- | --- |
| Basic (Penguin) | Standard speed and size | Belly-slides: each bounce drops it to 0.9× speed, and it gains 0.2× a second back up to 1.1× on a straight run. Time a wall just after it bounces. It leans further forward the faster it goes. |
| Swift (Puffin) | 1.5× speed | Hops every 2.4 s: a 0.3 s crouch, then 0.45 s in the air, when it passes over a growing half without breaking it. A half under it waits to set until it lands (landing on a growing half breaks it), so it never ends up inside snow. No snow trail while it's up. |
| Big (Walrus) | 2× radius, so it touches walls sooner and needs a bigger pen (counts as 1.5 balls toward a pen's limit) | Rests every 6.5 s: slows to a stop over 0.4 s, lies still for 0.7 s, gets going again over 0.4 s (about 0.85× speed on average). It slumps nose down to rest, so the window shows. |
| Splitter (Snowball) | Splits into two Basics heading apart the first time its region shrinks below half the field | Gathers snow: grows 2% of its size a second, up to 1.4×, wherever the bigger ball fits. Its chicks come out at its starting size. Cut it early or it gets big. |
| Drifter (Tuber) | Its heading turns 0.5 rad/s (a turning circle wider than the field, so it always meets a wall), so straight-line reads lie | Each bounce spins it the other way at 0.7 rad/s, settling back to 0.5 over about 1.5 s, so its path is an S that straightens out. The tube's spin shows the turn. |
| Speed skater (Phase 2) | Standard size | Each bounce raises its pace by 0.1, up to 1.4×, and it eases back to 1× over 3 s. Mark: a scarf and blades. |
| Shy penguin | Standard | Turns away from the pointer (2.2 rad/s) while the pointer is within 6 cells. The bot treats the pointer as fixed. Mark: a bobble hat pulled over its eyes. |
| Curious chick | 0.75× radius, counts as 1 | Bends toward the tip of the nearest growing half within 8 cells (1.2 rad/s). Its own small fluffy model, with a fast waddle. |
| Mated pair | Two penguins on a 6-cell tether | Both must huddle in the same space. A growing half that would cut the tether stops short there, as at snow (`half_stopped`, "tether"); a wall that splits them anyway snaps it (`tether_snapped`) and costs a mitten. The tether is drawn as a dashed line; mark: a bow. |
| Rockhopper | Standard | Every 3 s at most, jumps a finished wall one cell thick that it meets, if the far side is open ice in reach; it never lands in snow, and a huddled one stays put. The counter to Reinforced. Mark: a crest and red eyes. |
| Egg | 1.2× radius, counts as 1 | Never moves. A growing half that reaches it stops there instead of breaking. |
| Emperor | 1.35× radius | Every penguin kind within 8 cells bends its heading toward it at 0.3 rad/s. Mark: a crown and orange ear patches. |
| Elephant seal | 1.7× radius, counts as 1.5 | Asleep (Zz) until a wall sets within 3 cells; then charges in a straight line at 1.6× until it bounces, and sleeps again (`seal_woke`). |
| Krill swarm | Eight balls of 0.55× radius, each counts as 0.25 | Spawned together and spreading out; they wiggle. |
| The Old Bull (boss, Phase 3) | 2.4× radius, counts as 3; a space with him in it gets his room only | Rests like a walrus but lies still twice as long (1.4 s). Shoves a growing half back a cell instead of breaking it. Mark: a double floor ring. |

The leopard seal is a hazard, not a creature (see Hazards above). **Room floor:** a huddle's room is its heaviest creature's weight times the per-penguin limit (since 2026-12-17; it was the sum of every creature's weight), but never less than one penguin's, so a lone chick, egg or krill isn't squeezed into a sliver (`Board.room_weight`; it fixed a stall where the average bot could not fit a 16-cell space round one krill). Every new kind has a 3D model, a HUD sprite and a voice that plays when its huddle locks, and the bot predicts all of them (their state is in `Ball.copy()`).

Habits live in `Ball` (`_habit`, `_bounced`), are deterministic (cycle phases come from the spawn position, not the RNG) and are copied by `Ball.copy()`, so the bot's prediction follows them. Balance bot, 40 runs a tier on seeds 1000-1039, before → after: novice reached stage 6+ in 35% → 50% of runs, average won 38% → 33%, expert 100% → 98%, no stalls. The first version cost the average tier 13 points of win rate and found the puffin-in-snow stall; then the penguin's range went from 0.85-1.15 to 0.9-1.1 and the tube's kick from 1.6× to 1.4×. Stage 10, where the Tuber arrives, is the one that got harder (average clears 92% → 79%).

Each special ball has its own mark as well as its look (Swift: an arrowhead pointing where it's going, and a trail; Big: a halo, with High-contrast creatures on; Splitter: a line across; Drifter: a hollow centre), so kinds never read by colour alone. The stage intro names each kind in the stage and flags new ones.

## 7. Upgrades

**Since the casual pass the catalogue is 19 plain passives** (`Upgrades.ALL`): Sharper Shovels, Final Push, Night Shift, Packed Snow, Long Handles, Slow Tip, Igloo, Slush, Molting Season, Cold Snap, Drowsy, Roomy Huddles, Warm Huddle, Close Enough, Fish Tax, Avalanche, Spare Mittens, Hot Cocoa and Thin Ice. There are no picks now (see No picks above): the only upgrades a run holds are its leader's. Every other upgrade listed below is from earlier builds.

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

**Actives** (one active slot, two with Second Pocket. Picking one with the slots full replaces the oldest. Press **Q** to use, **E** for the second slot. Charges refill as walls complete.)
- **Freeze** (R): stop all balls for 3 s. 6 walls to recharge.
- **Repel** (R): every ball turns to head away from the cursor. 3 walls to recharge.
- **Whistle** (R): every ball stops for 1.5 s to listen, then heads toward the cursor. 3 walls to recharge. The bot aims it at the far side of the floe from where it wants to build.
- **Blizzard** (R): every crew digs three times as fast for 3 s. 4 walls to recharge.

The six added with the feature plan were measured like the rest, but by then the strength report no longer separated anything: on seeds 1000–1089 (90 runs a variant) the reference upgrades Fish Bucket, Foghorn and Fish Tax, at +2.6, +1.9 and +1.2 in [upgrade-strength.md](upgrade-strength.md), came out at −0.1, −0.2 and −0.3, because goals and the new picks raised the no-upgrade baseline from 8.7 to 10.2 stages. The new six landed in the same band (Long Handles +0.5, Insurance and Hot Streak about 0, Overflow −0.2, Whistle −0.6, Blizzard −0.8). Insurance (a pick in place of 2,000 XP), Whistle (the pause) and Blizzard (3 s, 4 walls, from 2 s and 5) were strengthened. Overflow ×3 and Hot Streak at +25% to ×2.5 were tried too, but with them the average bot's Normal wins rose from 34% to 42% (seeds 1000–1119), so they went back. Real runs should decide the rest.
- Each stage starts with the active ready. The HUD shows its charge under the field.

**Added in Phase 2.** Two new rarities: **Trade-off** (weight 12; a vermilion strip and a "Cost:" line in the colour-blind palette's vermilion, so the cost reads in both palettes) and **Legendary** (weight 2, offered from stage 6, at most one a run; a thick gold strip). Rarity strips are 3, 7, 11, 7 and 11 px for common, rare, epic, trade-off and legendary. **Synergy:** each upgrade lists the upgrades it pairs with (`Upgrades.PAIRS`), and a card shows "Pairs with X" when X is held. **Evolutions** join the offer at Epic weight once all their ingredients are held, and taking one replaces the ingredients.

- **Slow Tip** (R): creatures within 3 cells of a digging crew slide at 0.35× speed.
- **Reinforced** (R): crews dig 20% faster, and every straight wall sets two cells thick (the second row on the right or below, where no creature is), too thick for a rockhopper to jump.
- **Igloo** (R): the first wall each stage can't be broken; creatures bounce off it (it gets the shield outline).
- **Drowsy** (C): every creature takes a walrus's rest now and then.
- **Huddle Instinct** (R): creatures slide 30% slower in a space under twice its limit.
- **Fish Scent** (R): for 2 s after a capture, creatures within 14 cells turn toward the fresh snow (0.9 rad/s) and slow to 0.6× while they sniff.
- **Domino** (E): when a huddle locks, every other space up to 75% over its limit huddles too. (The plan named it without a rule; this is a chain version of Auto-Lock, and pairs with it.)
- **Crowd Warmth** (R): a shared huddle gets 15% more room for each creature after the first, up to 4 (+60%). Uncapped, a krill swarm made stage 11's whole floe room enough to clear before a wall was dug (found in the Phase 3 balance run).
- **Close Shave** (C): every near miss pays 600 points (before stage and Fish Tax multipliers).
- **Bounty** (R): each stage names a kind of wall (one that packs 3 spaces, one 24 cells long or more, one that huddles a creature, one that packs 120 cells or more); build one and its capture points are ×5 (counted as at least 40 cells; points also feed XP). The HUD shows the bounty and marks it paid.
- **Survey** (R): while aiming, each creature's path for the next second is drawn as fading dots, from the same prediction the bot uses (`Ball.copy()`, `Board.interact`); it's a still line, the same under reduced motion.
- **Blizzard Contract** (Trade-off): +75% points. Cost: creatures slide 10% faster.
- **Heavy Shovels** (Trade-off): huddle limit +30%. Cost: crews dig 15% slower.
- **Snowblower** (Evolution of 3 Sharper Shovels and Final Push, Epic): crews dig 2.5× as fast and finish at once within 8 cells.
- **Second Pocket** (Legendary): two active slots; Q fires one, E the other, and each refills one wall sooner (never under 1). The HUD shows both, each with its charge. `Run.actives()` is a list.
- **Diagonal Walls** (Legendary): turning also offers the two diagonals. A diagonal half fills a staircase of cells that meet only at their corners; regions are four-connected and no creature fits through a corner, so it seals and captures like any wall. Reinforced doesn't thicken diagonals. The bot plans with them.
- **Net** (R, active, 3 walls): the creature nearest the pointer stops until your next wall finishes. A net is drawn over it. A shielded wall (Igloo, Packed Snow) that bumps a netted creature frees it, so the half never waits on a creature that can't move.
- **Ice Block** (R, active, 2 walls): sets 8 cells of snow at the pointer at once, along the current wall direction; refused on a creature, like a wall start. The bot lays it along the middle of a long straight run.
- **Swap** (R, active, 2 walls): the first press picks the two creatures nearest the pointer and joins them with a dashed line; a second press within 3 s trades their places ("press again" on the HUD).
- **Rewind** (E, active, 8 walls): puts the floe back 3 s (`Board.snapshot()` every 0.5 s, `Board.restore()`); any mitten lost since comes back.

Strength (held from stage 1, against the same seeds without it) is in [upgrade-strength.md](upgrade-strength.md), Phase 2 section.

## 8. Screens and Flow

Title → Run start → Stage intro (the stage, a boss's name, the creatures) → Play → Stage clear (a band along the bottom: the stage's points, the score and the mittens; the floe stays unveiled above it) → every second stage, one upgrade pick of three → next stage. Then either Game over (run summary, best score) or Victory after stage 12 (summary, then the Endless offer).

- **Pause** with Esc or P: resume, restart run, settings, quit to title.
- **Pause** also happens by itself when the window or the game's frame loses focus. Restart run and Quit to title ask for a second press.
- **Title:** Continue (when a run is saved, with its stage, score, difficulty, mode and leader), Start run, a difficulty row (with that difficulty's best; the ladder's rungs once unlocked) and beside it the leader (once there's a choice, with the leader's perk and quirk under it), Daily floe (today's best) and Weekly (this week's best, with the week's two mutators under it), More modes (Puzzle floes with the stars won, Floe editor, Hot-seat versus, Co-op run, Zen run and Run history, two to a row with a line saying what the focused one is; and a seed box), Camp (with the field notes to spend, when something can be bought) and Settings. **Run history** lists the last 20 runs a player played (`user://runs.jsonl`, leaving out staged and test runs): date, mode, difficulty, how far it got, score and upgrades.
- **Pause** also lists the upgrades held, two columns with stacks and a line each, and the run's seed.
- **Settings:** volume (master, music, sound effects), music track (rotate all, or one of the five), game speed, reduced motion, colour-blind-safe palette, high-contrast creatures, sound captions, show grid, tutorial tips, arrow keys aim, text size (100%, 125%, 150%; a phone, a touch screen whose short side is under 600 CSS px, starts at 150%). Two columns; one, scrolling, when larger text leaves no room. One schema in `scripts/settings.gd` drives the screen, the defaults and the sanitiser; each change is saved at once. Reduced motion starts on if the browser asks for it.
- **Tutorial:** none in play (the tip pop-ups on stages 1 and 2 were cut as not needed): the stage intro and the on-screen controls teach the verbs.
- **Saving:** settings, the best score and stage per difficulty, the progress between runs and a run in progress are saved locally, in one versioned file (see Between runs).
- **Camp** (from the title): Field notes (the unlock tree), Bestiary, Leaders and Wardrobe (see Between runs).
- **End of run:** beside the seed, **Share card** saves the run's card (a download on the web; a PNG in `user://share` on desktop). **Watch replay** plays the run back stage by stage; Run history offers **Watch the last run** too. Only the last run's replay is kept, and the best Daily Floe of the day as its ghost (see Reach).

## 9. Controls

| Action | Input |
| --- | --- |
| Build wall | Left-click |
| Switch direction | Right-click or Space (with Diagonal Walls it also cycles the two diagonals) |
| Use active | Q (second slot, with Second Pocket: E) |
| Pause | Esc or P (or click outside the game) |
| Banish the focused card | B |
| Menus | Mouse, or arrows/Enter |

**Touch** (`Gestures`; built and tested, but the jam build is listed as desktop only, mouse and keyboard): a tap on open ice digs there (the wall's preview follows a resting finger); with Snow Cross, holding a finger still for 0.45 s digs a + wall (a ring closes round the finger as it builds); one finger dragged past 14 px pans and never digs; two fingers pinch to zoom and pan. On-screen buttons replace the key hints: **Turn** (showing the next wall's direction) and **Pause** bottom left, and each active becomes a button bottom right: one aimed at the floe (Foghorn, Whistle, Net, Ice Block, Swap's first press) arms with a tap and goes where the floe is tapped next; the rest fire at once. A tap on the tip hides tips. A replay gets **Stop** and **Speed** buttons. Any finger puts the HUD in touch mode and a real mouse moving puts it back. Every finger's end counts: a cancelled touch, or the window losing focus, lets go of them all. Held upright, a card asks for the phone sideways and the run pauses under it.

**Replays:** Esc or P stops, F or Space plays faster (×1, ×2, ×4), H hides the controls.

**Co-op:** Blue crew on the mouse (click builds, right-click turns), Orange crew on the keys (arrows aim, Enter builds, Space turns). **Floe editor:** click or drag paints, right-click removes a piece, Space turns the next creature (Shift+Space back), Ctrl+Z undoes.

With **Arrow keys aim** on, the arrows move a cell cursor instead of panning (each arrow moves the way it points on screen, and the view follows the cursor); Enter builds there, Shift+Enter builds a + wall, Space turns and Q aims the active at the cursor. WASD still pans. **Text size** scales the HUD and every menu; menus scroll when they no longer fit.

## 10. Look and Sound

### Theme: Iced In

The field is an ice floe at night; balls are creatures sliding on it, which makes constant-speed diagonal bounces look natural. Mockup: https://claude.ai/artifact/2A2GLABUyZctSBBPR54MMt

| Rule word | On screen |
| --- | --- |
| Ball (Basic, Swift, Big, Splitter, Drifter) | Penguin, Puffin, Walrus, Snowball (two chicks; bursts into two penguins), Tuber (a penguin in an inner tube) |
| Wall half | Snow wall dug by a crew member; blue parka for the half growing left or up, orange for right or down |
| Captured space | Packed snow; igloos, flags, pines, bears, boulders, snowmen and fishing holes appear on big snowfields |
| Pen, pen limit, locked | Huddle, huddle limit, huddled |
| Lives | Mittens |
| Upgrades | Quick Build: Sharper Shovels. Last Stretch: Final Push. Twin Crews: Night Shift. Hardened Tip: Packed Snow. Crossbeam: Snow Cross. Thick Air: Slush. Shrink: Molting Season. Stun: Cold Snap. Loose Fit: Roomy Huddles. Snug Reward: Warm Huddle. Auto-Lock: Close Enough. Greed: Fish Tax. Study: Field Notes. Chain: Avalanche. Reroll: Second Look. Spare: Spare Mittens. Second Wind: Hot Cocoa. Close Call: Thin Ice. Freeze: Fish Bucket. Repel: Foghorn. |

Internal names (ids, `Ball.KIND_NAMES`, the test hooks, `window.boxedIn`) keep the rule words. Players see `Ball.KIND_LABELS`. On the board each creature is a 3D model (`scenes/game/creature.gd`); its shape carries its kind's mark (the puffin also kicks up snow, the walrus sits in a dashed halo only with High-contrast creatures on). The HUD shows SVG sprites of the same animals (`scenes/game/sprites.gd`), rasterised at startup. The board is 3D under a fixed isometric camera ([plan-iso.md](plan-iso.md)); the 2D top-down view it replaced is gone, so the look and feel notes below that describe flat shapes, glow and rims are history. The colour notes below predate the theme: the palette is now polar night, ice, snow and the crews' blue and orange (`scripts/core/palette.gd`).


- **Look:** clean, flat, high-contrast shapes on a dark field with a soft additive glow on balls, growing walls and locked pens. Each wall half has its own colour (cyan for the half growing left or up, orange for right or down) with a bright tip. Open space has a rim where it meets a wall; a locked pen's rim turns green. The title is the game's name built from cells, with a box around "IN". State never relies on colour alone: growing walls have stripes that move outward, locked pens get a green rim and their creatures sleep, boxed balls get a dark ring, and each ball kind has its own mark. A locking pen pulses brighter in its own colour, never toward the ball's colour. Menu focus is a thick outline in the text colour; a switch that's on is a tinted fill. **Interface** (`scripts/ui_style.gd`): cut ice, minimal. Chakra Petch (SIL Open Font License, in `art/fonts` with its licence, which ships in the build) for all text; slanted slabs with a darker underside, like the snow blocks the crews dig, for buttons, keys and chips; no panels and no rounded corners. The floe floats in a sea of pack ice (`scenes/game/sea.gd`): teal water, paler near the floe, with light shifting through it and foam lapping at every edge; small floes drift and bob, some with seals or a few small penguins resting on them (smaller than the board's creatures, so they never read as balls); fish schools pass under the surface; gulls cross overhead with their shadows; snow falls. It is scenery only, laid out from a fixed seed, and reduced motion holds it still (no gulls, no snow). Menus are text and slabs straight on a dark veil over it. A focused button turns to snow with dark lettering; the screen's main button is the beak's orange. The HUD is bare readings in the corners: mittens top left, the huddled count top centre, stage and score top right, experience as a hairline along the top edge, the controls bottom left (hidden by the Show controls setting or H, leaving only the next wall's direction) and the active ability bottom right; the pen line sits under the huddled count. Menus carry as little text as possible: no taglines, breakdowns or key-hint rows. Upgrade rarity strips get thicker as well as changing colour. The colour-blind palette (Okabe–Ito) swaps red and green for vermilion, blue and yellow; its locked huddle is a dark gold, so it differs from the ice in grey too.
- **HUD:** stage, score, lives as pips and the XP bar across the top; the limit and the boxed count under them. Left of the field: the controls, Crossbeam's key and the active ability (Q, its charge as segments). Right: the ball kinds in play. Each pen shows area / limit with a bar.
- **Feel:** a white flash and glow along a half when it sets (snap), a sweep that lights captured cells outward from where the wall started, then fades into wall colour; a 90 ms hit-stop, a 7 px shake, a red border pulse and flying shards when a wall breaks; a pulse and a ring when a pen locks; floating score and combo text; a burst on level-up and on clear. Reduced motion turns off shake, rings, particles, moving stripes and the sweep's stagger. The full-screen flash is capped at 14% red, a luminance step of about 0.04.
- **Phase 2 marks:** every new thing reads without colour or motion: terrain by its surface pattern (glints, dimples, cracks, fish), the berg by its height, a crumbling wall by an X on each cell and the seconds left, the leopard's hole by bubbles and a "!", the fault by a jagged line, the tether and Swap pair by dashed lines, a netted creature by the net, a sleeping seal by "Zz", wind by streaks and the HUD arrow, a trade-off card by its strip and "Cost:" line. Under reduced motion the leopard's bubbles stand as still rings and the wind streaks hold still, the new creatures keep their rest pose as the old ones do (no krill wiggle or chick waddle) (the leopard's own movement is game state, like a creature's); each has a colour-blind palette entry where red and green would meet (tether, fish, legendary). `dev -Shots` covers each in both palettes (shots 18–29).
- **Phase 6 presentation:** the scenery tells the run's story and never carries a rule. **Day arc** (`Palette.DAY_ARC`, `Run.day_time`): dawn on stage 1, day, dusk, polar night and the aurora over stage 12; Endless stays at night, a biome wins over it, and only scenic colours move (`test_presentation.gd` checks the HUD's text and the floe against every key in both palettes). **Weather** (`StageTable.weather`): snow, wind streaks and sea haze follow the stage's hazards and mutators. **Title and victory** (`Showcase`): the title stands over a small live floe with three penguins sliding about; the victory over the whole colony, one of each kind and penguins, gathering under the aurora into one sleeping huddle. **Huddles** (`Huddle`): a locked space's creatures waddle into a pile inside its own cells and fall asleep ("Zz"); a wall dug into the pile wakes the creature it reaches, which slides on as huddled creatures did before; `Ball.copy()` keeps the pile. **Crews:** a crew figure cheers on each set tip of a capture and slumps where a half broke (poses, readable still). **Mittens:** a lost mitten flies from its HUD pip onto the floe and fades (under reduced motion it just shows there). **Sea life** (`SeaLife`): a whale breach, an orca pod and far-off ice cracking, all from the clock alone (never the run's random numbers) and in open water; under reduced motion they stay under. Every new thing is in `dev -Shots --phase=6` (shots 90–102).
- **Phase 7 reach:** **High-contrast creatures** (setting): every creature wears an ink outline (the LIT shader's OUTLINE mode as an overlay, so no new shader), its floor shadow is darker and wider and its floor mark is drawn bolder in ink. **Sound captions** (setting, `Captions`): each sound that means something is said in words at the bottom centre, what it is and what it means ("Crack: a wall breaks", "Chime: a huddle locks", "Puffin calls"), the same one twice in a row counted ("×2"), three at most, each for 2.4 s; the tension stem's rise is captioned too. Interface sounds aren't. **Edge cues**, always on: a break, a lock, a Packed Snow save or the leopard surfacing out of the zoomed-in view puts a marker on the window's edge pointing at it for 2 s (a penguin for a lock, "!" for a break or a warning, a ring for Packed Snow). **Share card** (`ShareCard`, `ShareCardView`): a 1200×630 image drawn in a SubViewport: the wordmark, "Victory" or "Out of mittens", the score, the stage reached, the build's upgrades as two-letter tiles edged by rarity (24 at most, then "+N"), the mode and difficulty, and the seed. **Ghost:** on a Daily Floe, the day's best run's walls show faintly (violet fill, dashed edge) as they went up in that run, step by step, on the same stage and route only. Shots 110–131 in `dev -Shots --phase=7`.
- **Sound:** synthesised by `dev -Sounds` (`scripts/dev/make_sounds.gd`, simple waves and filtered noise, seeded). 19 effects on a snow, ice and penguin theme (rebuilt from scratch on 2026-12-02): mitten pats and peeps for the interface, a shovel biting snow and a shovel swish for walls, a penguin "nope" honk when a click is refused, packed-snow thumps with an ice ring, pouring snow with kalimba sparkle for captures, cracking ice and a squawk for a break, a boing for Packed Snow, a kalimba fifth and coo for a lock, a pop and two chick peeps for a split, a tin bucket, splash and frost for the Fish Bucket, a real two-note foghorn, kalimba runs and colony cheers for level-up and clear, a music box winding down for game over and a brassy fanfare for victory. Each plays as loud as the effect it replaced (loudest 50 ms above 120 Hz). **Softening pass (2026-12-03):** every effect now goes through `_soften` before it's written: a -4.5 dB dip at 3.2 kHz (where ears are sharpest), a -6 dB shelf above 6 kHz, a roll-off at 8.5 kHz and a soft-knee 3:1 compressor that looks 3 ms ahead; no envelope starts faster than 4 ms; the brightest layers moved down (ice tinks and rings an octave lower, peeps a quarter lower, the break's crack at 4.5 kHz instead of 9 and half the saturation, darker snow pours and swishes). `dev -Sounds` prints a meter (`scripts/dev/sound_meter.gd`): 2-5 kHz energy fell by 2 to 9 dB on 17 of 19 effects and energy above 7 kHz by 6 to 25 dB; `meter_sounds.gd` meters the files as they stand. Levels were re-matched, raising none more than 1 dB. At run time the SFX bus has a gentle glue compressor (-10 dB, 2:1) and Master a limiter at -1 dB, so pile-ups never clip. Also the menu loop (32 s, pads and bells), and five gameplay tracks from `scripts/dev/make_music.gd` (Waddle Parade, bouncy marimba and tuba, 51 s; Aurora, ambient pads and glass, 96 s; Fishing Hole, lo-fi jazz shuffle, 46 s; Snowfall Waltz, music box in 3/4, 64 s; Last Mitten, tense D-minor chase, 42 s). Play rotates through the five, moving on after about 90 s of whole loops and starting each run on the next track; the Music track setting can pin one. Effects vary in pitch by ±2.5%; captures pitch down as they get bigger; each pen that locks in a stage chimes a step higher on a pentatonic scale. Buses: Music and SFX into Master. All are made by us. The sponsor tools (ElevenLabs, fal, Meshy) are out of scope unless we decide otherwise. **Wall Start and Capture remade (2026-12-03),** after a listen found them jarring and crunchy: no crackle grains any more. Wall Start is a breathy low puff, a soft thud and a faint wooden tock; Capture is a smooth rising hush, a soft flump and the same two kalimba notes. Their 2-5 kHz energy fell another 16 and 6 dB, and they play 1.5 dB under their old level (loudest 50 ms). The other 17 effects are byte-identical (`RNG_AFTER` keeps the noise after them as it was). **Apart from those two, the effects have only been checked by meter; levels were set by meter.**
- **Phase 6 sound:** **voices** (`Voices`): every kind has a call (new ones for the penguin, puffin, walrus, snowball and tuber), heard when its huddle locks and 0.3 s after it breaks a wall, panned toward where it is on screen; at most two sound at once, and a huddle of many kinds voices its rarest two. **Adaptive music:** each play, boss and Endless track has a tension stem (toms, hats and a rising swell) that comes in over 0.5 s while a moving creature is within 3 cells of a growing tip (`Board.tension`) and goes out over 1.5 s after a 1.5 s hold; it starts at the track's own place only when wanted. The last huddle of a stage plays a stinger (drum, string chord and bell) and dips the music 6 dB for 1.4 s. **Deep Floe** (A minor, 104 BPM, 55 s) is the pack-ice biome's track. The sea's whale, far ice and the rest come from `make_sounds.gd` with `_soften` and the meter, and every older sound is byte-identical. **The new sounds, stems and track have only been checked by meter; levels were set by meter.**

## 11. Tech

- **Engine:** Godot 4.7.2 (portable copy in `.tools`, fetched by `dev.ps1`), GDScript, **Compatibility renderer** (WebGL 2).
- **Web export:** single-threaded (no SharedArrayBuffer, so no special server headers needed). Output goes to `build/web/`. **Load time:** the release builds use a web engine built from Godot's source (`dev -Template`, into `.tools`): optimised for size, with no physics, navigation or XR, only the modules the game uses (GDScript, FreeType, SVG, WebP and the fallback text server, so Latin text only), and the classes in `tools/web.gdbuild` (particles on the GPU, skeletons, animation trees, tile maps, 2D lights and the like) left out. Every music loop but the menu's goes in `music.pck`, fetched a few frames after the title shows (`Audio._fetch_music_pack`; the file is kept in memory, never in the save's storage) and opened one file a frame. A track asked for before it's here starts when it comes, even mid-stage (starting a loop makes it a browser sample, one frame of about 150 ms at 4× CPU). The tension stems become samples one a frame and never in play (`Audio.in_play`); until then a stem stays silent. The pack ice is laid out with a bucketed crowding check and baked from the arrays `Creature.Builder` keeps (`Sea.Kept`), never by reading meshes back from the GPU, and the floe's flank is written as one buffer; these took about 0.7 s off the load at 4× CPU. Decor meshes are built a few milliseconds a frame from the title on (the rest behind a stage's intro), and the HUD's letters are rasterised a few frames after the title shows, so neither holds the title up.
- **Structure:**
  - `scripts/core/`: pure logic with no nodes, so it's testable headless. Grid and flood fill, pens, scoring, XP curve, stage table, upgrade data and effects, seeded RNG.
  - `scenes/game/`: the field (drawn with `_draw`), balls, walls and HUD.
  - `scenes/ui/`: title, stage intro, stage clear, upgrade pick, pause, settings, game over and victory.
  - Autoloads: `Audio` and `Settings` (`scripts/`). The run's state is a plain `Run` object owned by `scripts/main.gd`.
  - `scripts/dev/`: the balance report, the sound generator and the icon and splash generator. `scenes/dev/shots.tscn` (`dev -Shots`) is a scripted screenshot tour. None of these are exported.
  - `tests/`: a headless test runner (`dev -Test`) for the core logic.
- **Determinism:** each run has a seed, so a run can be replayed for balancing and capture.
- **Balance bot:** a headless simulated player (`scripts/core/bot.gd`) at four tiers: random clicking, novice, average and expert. It predicts ball paths and builds the wall that cuts the most space without being hit, within what that tier can foresee: novices read straight lines only, average players one bounce ahead, experts two. Tiers also differ in reaction time, margin, misclicks and patience. `dev -Balance` plays seeded runs and writes the report (plan, M3). With Crossbeam it also weighs + walls. Between walls it pauses to decide, as a person would.
- **Replays** (`Replay`): the board logs every input with its board step (`Board.inputs`: a wall started, an active used, and the pointer's cell only while a shy penguin can see it), and each stage's start is kept as `Run.to_save()`. A replay rebuilds each stage from that start and feeds the inputs back before each step; boards are deterministic, so it plays out exactly (`test_reach.gd` checks the final grid and score on four stages). The last run is kept in `user://replay_last.bin` and the day's best Daily Floe in `user://ghost_daily.bin` (dropped the next day). Puzzle and versus floes aren't recorded.
- **Touch** (`Gestures`, `scripts/core/gestures.gd`): pure gesture logic fed touches and drags with wall-clock times, so it's tested headless; `field.gd` feeds it and does what it says. The web build's mouse events copied from the first finger are ignored by the field (the menus still use them).
- **Run log:** each finished run is appended to `user://runs.jsonl` (stage times, walls, lives lost, upgrades), and `dev -Balance --real` puts your unstaged runs beside the bot tiers.

## 12. Jam Checklist

- [ ] Runs in a desktop browser with mouse and keyboard, nothing to install.
- [ ] Made during the jam, with a clean git history.
- [ ] Complete: title, tutorial, a 12-stage run with an ending, plus Endless.
- [ ] Genre: Puzzle & Casual (confirm with `opengame jams --json` before submitting).
- [ ] Passes `opengame check --build`.
- [ ] All assets are our own.
