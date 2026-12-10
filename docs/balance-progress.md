# Balance: between runs (Phase 4)

What the balance bot measured for the Phase 4 systems: the unlock tree's pace, the leaders and the difficulty ladder. Every number is from `dev -Balance` on seeds from 1000, the table's route, Normal unless named. The tiers are the bot's (`scripts/core/bot.gd`): random, novice, average and expert pick upgrades at random and never reroll or banish. The minmaxer has the expert's reads, stacks what it holds and rerolls an offer with nothing it holds and nothing among the 8 strongest upgrades, so it is the tier that measures the reroll rules.

## Field notes and the unlock tree

The tree costs 46 field notes in all (`Unlocks.total_cost()`). A run pays one note per stage cleared and one per stage goal met, plus 3 for a win (`Progress.notes_for`). Zen pays nothing.

First runs play from the starting pool (`dev -Balance --locked`): 20 upgrades, 4 special creatures in Endless and 4 floe shapes off the table. 60 runs a tier:

| Tier | Wins, locked | Wins, everything open | Field notes per run, locked | Runs to unlock all |
| --- | --- | --- | --- | --- |
| random | 0% | 0% | 2.3 | 20 |
| novice | 0% | 5% | 4.9 | 10 |
| average | 25% | 32% | 10.6 | 5 |
| expert | 100% | 93% | 21.1 | 3 |

The average player buys the whole tree in about 5 runs, which is the plan's target. The starting pool is a little harder for random pickers (25% against 32%) because Crowd Warmth, Igloo, Reinforced and Long Handles are among the strongest in clear lift and all start locked. An average first run pays about 10 notes, and that is enough for the first three upgrade nodes (Old tricks, New actives and Field craft cost 9), so this gap closes after one run. The expert does better locked, because the starting 20 are the upgrades its strength list ranks.

## Leaders

Each leader should be a sidegrade, within a few points of the Crew. 60 runs a tier, seeds 1000–1059:

| Leader | Perk | Quirk | Novice | Average | Expert |
| --- | --- | --- | --- | --- | --- |
| The Crew | none | none | 5% | 32% | 93% |
| Digger Mo | 2 Sharper Shovels | Huddle limit −8% | 2% | 30% | 98% |
| Old Salt | Fish Bucket, fish count twice at the trading post | One fewer reroll | 2% | 30% | 97% |
| Scout Wren | Survey and Long Handles, 2 more banishes | Picks from 2 cards, not 3 | 2% | 33%* | 100% |
| Quartermaster Bo | Spare Mittens | Points −15% | 2% | 32% | 97% |

\* On 120 seeds (1000–1119), against the Crew's 31% on the same seeds.

Old Salt's reroll quirk, measured with the minmaxer: 98% against the Crew's 100%.

Scout Wren first had "creatures slide 6% faster" as the quirk. That took the average bot from 32% to 13% (and 18% at 3%). The bot can't use any of Scout's perk: Survey is information, and the bot never banishes. Survey also rules out Twin Crews. So the quirk became a choice quirk, two cards on each pick. That left the average bot at 22% against the Crew's 31% on 120 seeds, because Survey and the lost Twin Crews still cost it. Long Handles in the perk brings Scout level with the Crew.

## The difficulty ladder

Each rung adds its rule to every rung below it (`Run.LADDER`). Expedition itself is a huddle limit ×0.9, speed ×1.08, 2 mittens to start and 5 at most. 120 runs a tier, seeds 1000–1119:

| Difficulty | Rule added | Average | Expert |
| --- | --- | --- | --- |
| Expedition | | 11% | 91% |
| +1 | Huddle limit −15% | 6% | 84% |
| +2 | Two fewer mittens at most | 3% | 69% |
| +3 | Two more meltwater pools on every floe | 3% | 64% |
| +4 | Creatures slide 12% faster | 2% | 56% |
| +5 | One fewer reroll on every pick | 2% | 56%* |

\* The expert never rerolls, so +5 can't change its runs. The minmaxer measures it instead: 90% at +4 and 73% at +5 (60 runs).

The first rules were weaker: −8% limit, one fewer mitten to start and at most, one more pool and 5% faster. Measured on 40 runs, the expert won 98%, 95%, 68%, 75%, 75% and 75%. Two rungs did nothing, and starting with one mitten lost a fifth of the expert's runs on stage 1, the single-penguin floe. Rung 2 now leaves the starting mittens alone and takes two off the most a run can hold (one off was 84% to 83%). Rungs 1, 3 and 4 got stronger. Each rung now costs the expert 5–15 points. The average player can barely win plain Expedition, and the ladder is built for players who already win there.

## Re-running

```
.\dev.ps1 -Balance --runs=60 --locked
.\dev.ps1 -Balance --runs=60 --tiers=novice,average,expert --leader=scout
.\dev.ps1 -Balance --runs=120 --tiers=average,expert --difficulty=expedition_3
.\dev.ps1 -Balance --runs=60 --tiers=minmaxer --difficulty=expedition_5
```

These numbers are provisional until real runs agree.
