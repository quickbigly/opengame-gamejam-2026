# Iced In

A penguin-wrangling arcade puzzler with roguelite upgrades, made in Godot for the OpenGame Game Jam 2026. Dig snow walls to split the ice floe, huddle every penguin into a small enough space, and level up into a new build each run. (Formerly "Boxed In": the code and docs still say ball, wall and pen for the rules; players see penguin, snow wall and huddle.)

- Design: [docs/design.md](docs/design.md)
- Build plan: [docs/plan.md](docs/plan.md)
- Feature plan (after the core build): [docs/plan-features.md](docs/plan-features.md)
- Jam rules: [docs/jam-rules.md](docs/jam-rules.md)
- Playtest guide: [docs/playtest.md](docs/playtest.md)
- Persona playtests (agents playing as different players): [docs/persona-playtest.md](docs/persona-playtest.md)

## Develop (Windows, command line only)

`dev.cmd` drives a portable Godot 4.7.2. On first use it downloads Godot (about 85 MB) and the web export templates (a 1.3 GB archive, of which only the two single-threaded web templates, about 20 MB, are kept) into `.tools\`, which is git-ignored. Nothing is installed system-wide.

```bat
dev -Setup        :: fetch Godot and the web templates, import the project
dev               :: play in a window
dev --stage=8 --route=1 :: start at a stage (--seed=N --shape=<id> --pools=N; --route=1 takes the hard floe)
dev -Test         :: headless tests (exit code 1 on any failure)
dev -Balance      :: balance report: seeded bot runs at four skill tiers (--runs=N --out=docs/balance.md --real)
dev -Balance --strength :: how much each upgrade helps, on paired seeds (--only=id,id --out=docs/upgrade-strength.md)
dev -Balance --difficulty=relaxed :: the same at another difficulty (docs/balance-relaxed.md); =expedition_3 for a ladder rung
dev -Balance --leader=digger :: every run led by an expedition leader (docs/balance-progress.md)
dev -Balance --locked :: a new player's pool: only what the unlock tree starts with
dev -Balance --tune=limit:1.4,lives:5 :: try difficulty numbers (limit, speed, lives, cap, room) before setting them
dev -Balance --stage=8:limit:0.05,balls:7 :: try one stage's numbers before setting them in StageTable
dev -Balance --no-terrain :: stages without igloos, breathing holes or hazards (=igloos or =holes for one)
dev -Balance --mode=weekly :: another mode: weekly (a different ISO week a run), coop (two bots) or versus (who wins)
dev -Puzzles      :: plays each puzzle floe with the bots and prints its fewest walls and that clear's moves (--seeds=N --only=0,5)
dev -Sounds       :: regenerate the synthesised sound effects and music in audio\
dev -Shots --out=C:\temp\shots :: screenshot tour of every screen, on a scratch save (--phase=4: just the camp and a saved run; --phase=5: the weekly, puzzle, editor, versus and co-op screens; --phase=6: the live title, the day arc, weather, crews, the mitten, sea life and the victory colony; --phase=7: high-contrast creatures, captions and edge cues, the share card, a replay and a ghost, and touch screens at phone size)
dev -Template     :: build the small web engine from Godot's source (Emscripten and SCons go in .tools; about 10 minutes; -Web does it first if it's missing)
dev -Web          :: export the web build to build\web (index.pck and music.pck), with receipt.json (file hashes)
dev -WebTest      :: export the test build (state, stepped clock, plants) to build\web-test
dev -Editor       :: open the Godot editor
dev -Godot ...    :: run Godot's console binary with any arguments
```

`dev -Godot --headless --path . --script res://scripts/dev/bench_capture.gd` times the slowest board step (a wall setting on a busy field).

The icon and loading splash are drawn by `dev -Godot --headless --path . --script res://scripts/dev/make_art.gd`.

Persona playtests in Chrome (after `npm install` in `testsrowser`):

```bat
cd testsrowser
node run.mjs                  :: every scripted persona; report in out\<time>
esults.md
node run.mjs --only=P2,P4     :: some of them
node run.mjs --prove          :: show that every check catches its planted defect
node agent.mjs --persona=P2   :: a stepped session for an agent to play over HTTP
```

From PowerShell, use `.\dev.cmd` or `.\dev.ps1`. `opengame check --build` runs the web export itself (see `opengame.json`).
