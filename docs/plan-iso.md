# Boxed In: 2.5D View Prototype

**Status:** in progress. A side prototype: the shipping 2D view stays the default until this one wins a side-by-side comparison. Main plan: [plan.md](plan.md).

**Goal:** the same game, seen at an angle. Filled cells are low blocks, walls rise as they grow, captured space pops up, balls are spheres with shadows. The rules, `Board`, `Run`, the bot, the tests and the menus don't change.

## Approach

**A real 3D layer under the existing 2D field, seen through an isometric orthographic camera.** Not full 3D: the camera's angle never changes, there's no perspective, and the game stays a 48 × 32 grid. The player can pan and zoom.

- The model is already separate from the view: `Board` is pure data, and `scenes/game/field.gd` only reads it and draws. A second view can read the same board.
- In Godot, 2D canvas items draw on top of the 3D world in the same viewport. So the new 3D node draws only the board (floor, cells, walls, balls), and `field.gd` keeps drawing everything else: HUD columns, XP bar, pen meters, tips, floaters, rings, particles, the preview. No SubViewport needed.
- `field.gd` routes every board-to-screen position through `_to_screen`, `_cell_center` and `_rect_to_screen` (29 call sites) and every screen-to-cell lookup through `_cell_at`. Make those four go through a projection object when the 2.5D view is on, and all the existing effects and HUD land in the right places.
- Why not fake it in 2D (draw each cell as a prism with `_draw`)? Back-to-front sorting of up to 1,536 blocks plus balls and growing walls is the hard part of that approach, and the depth buffer does it for free in 3D.

### Camera: isometric, from the corner

The camera looks at the field from its bottom-right corner (cell 48, 32 nearest), turned **45°** and pitched down **35.26°** (true isometric), and that angle never changes. The field is a diamond: cell (0, 0) at the top, rows running down-right, columns down-left.

- **Pan and zoom, during play only:** the mouse wheel (or a trackpad pinch) zooms at the pointer, from 0.75× to 3× the fitted view; WASD, the arrow keys, a middle-button drag or a two-finger swipe pan; **C** (or Home) resets; + and − zoom at the window's centre. The view's centre can't leave the field.
- **The window:** the board shows through the flat field's place on screen (a little larger); the HUD sits on a frame around it, so a zoomed or panned board never runs under the HUD. Clicks on the frame don't reach the board.
- **Wall direction:** "horizontal" and "vertical" walls now run diagonally on screen. The turn icon in the left column and beside the pointer points along the grid axis the next wall will follow, as drawn, and the preview shows the whole path. Whether players still read the direction at a glance is the main thing to check in playtests.
- An earlier cut used a three-quarter view (pitch 50°, no turn) to keep walls square to the screen; the owner chose the corner view.

### Heights and occlusion

Keep everything low, so nothing hides a ball.

| Thing | Height (cells) |
| --- | --- |
| Floor (open cells) | 0 |
| Filled cells | 0.6 |
| Border | 0.8 |
| Growing wall half | Rises from 0.2 to 0.6 while it grows; striped, danger pulse as now |
| Ball (radius 0.35; Big is 0.7) | Sphere sitting on the floor, centre at its radius |

At 35°, a block hides more of the floor behind it (0.86 cell for a 0.6-cell block), but a ball's top (0.7) still clears any 0.6 block, so balls behind walls stay visible. The near borders (the bottom-left and bottom-right edges of the diamond) are the risk: a ball pressed against them can be half hidden. Check it with a Big ball against the bottom-right border, and lower or fade the near borders if it hides.

## Work

### Step 1: The switch and the projection (half a day)

- [x] A `--view=iso` command-line flag, read in `scripts/main.gd` next to `--seed`. Default stays `flat`.
- [ ] A hidden setting (or a URL parameter) so it can be tried in a web build, where there are no command-line arguments.
- [x] `scenes/game/iso_projection.gd` (`IsoProjection`): the camera as plain math, so it works headless and needs no Camera3D. `cell_to_screen` and `screen_to_cell` take a height, `rect_to_screen` gives a bounding box, `rect_polygon` the four corners, and `camera_transform` places the real camera to match.
  - [x] `_to_screen`, `_cell_center`, `_cell_at`, `_rect_to_screen` and `_field_rect` in `field.gd` go through it. Wall rects are boxed up to the wall's height.
  - [x] Picking aims at the floor plane. A click on a block's top picks the cell behind it; a wall can't start on a filled cell anyway, so the refusal is harmless.
  - [x] The hover preview, the danger and shield outlines and the snap flash draw as polygons on the floor or the wall tops (`_draw_cells_rect`). Ball-kind marks point the way the ball moves on screen.
- [x] When iso is on, `field.gd` skips the background, cells, half fills and stripes, ball bodies and all glow. The danger and shield outlines and the ball-kind marks still draw, on top.
- [x] Outside uses of the flat math: `scenes/dev/film.gd` aims with `field.cell_to_screen`; `test_state()` publishes `field.view` and `field.floor` (the floor's affine map to the canvas: corner, step per cell in x and in y), and `tests/browser/lib.mjs` `cellCentre` uses it.
- [x] `tests/test_iso.gd`: the fitted field fills the window; the view is a diamond with mirrored axes; picking inverts drawing at any zoom, on the floor and raised; zoom keeps the point under the pointer and is capped; a drag moves the floor with it, the view stays over the field and the angle never changes; the camera transform matches the math.
- [x] `dev -Shots --view=iso` also zooms in with pushed wheel events, pans with D, and checks that the pointer over a cell's drawn centre picks that cell (`09b_iso_zoomed`).
- **Check:** done for the screenshot tour. 101 tests pass; the flat view's screenshots are unchanged. Still to do: play a stage by hand and confirm clicks land where they look.

### Step 2: The 3D board (1–1.5 days)

New file `scenes/game/iso_board.gd` (a `Node3D`), created and fed by `field.gd` in `show_board`.

- [x] Camera3D (orthographic), one DirectionalLight3D lighting the three visible faces three ways (tops brightest, +x sides half lit, +z sides in shade), a WorldEnvironment with the palette's background colour.
- [x] Every cell is one box in a single `MultiMeshInstance3D` (one draw call, 1,536 boxes): filled cells are blocks, open cells thin floor tiles, inset when the grid shows so the gaps draw the grid lines. Rebuilt from one packed buffer only when `field.gd`'s `_cells_signature()` changes.
- [x] Growing halves: one box per half from `WallHalf.rect()`, rising as it grows, with the moving stripes in a small shader.
- [x] Balls: a sphere per ball (pooled). Under each, a pool of its own light on the floor rather than a dark blob: on this dark floor a shadow barely showed.
- [x] Locked pens: their floor tiles take the pen colour and pulse; locked balls take the locked colour.
- [ ] Grid lines alias where they're thin (zoomed out). Try a floor shader for the lines, or MSAA if the web cost allows.
- [ ] The rims where open space meets a wall (the flat view's `filled_rim`) aren't drawn yet.
- **Check:** `dev -Shots --view=iso` gives a screenshot of every screen. Still to do: `dev --view=iso --seed=42` played through a whole stage by hand.

### Step 3: Feel in 3D (1 day)

Redo the effects that gain the most from height. Everything else keeps its 2D version, drawn at projected points.

- [x] Capture sweep: captured cells rise out of the floor in the sweep's existing stagger (full height at once under reduced motion).
- [ ] Wall snap: the finished wall gets a quick overshoot in height.
- [ ] Break: shards fly up as small boxes (or keep the 2D shards at projected points).
- [x] Screen shake: the field node still shakes, and the camera moves the opposite way by the same amount, so the 2D overlay and the 3D board shake together. Reduced motion still turns it off.
- [ ] Glow: emissive materials plus the existing radial gradient as additive billboards. Check whether the Compatibility renderer's glow is good enough first; it's the cheaper route if it is.
- [ ] Rings and the danger pulse: draw them as ellipses squashed by the camera pitch, so they look like they lie on the floor.

### Step 4: Web cost and the decision (half a day)

- [ ] Export with `dev -Web` and measure against the flat build's numbers in plan.md (M5 table): load to title, frame pacing during a building wall, size.
  - The risk is load time: Chrome spent 2.4 s linking unused 3D shaders before the renderer settings were trimmed (plan.md, M5). Real 3D materials will bring some of that back. Keep the material count small (one for blocks, one for balls, one for the floor), and keep `force_vertex_shading` on.
  - Budget: no more than 1 s added to load, and a 99th-percentile frame under 16.7 ms.
- [ ] `opengame check --build` still passes.
- [ ] Side-by-side: the same seed and stage in both views, screenshots and a short film from `dev -Film --view=iso`. Judge readability first (can you tell which way a wall will grow, how big each pen is, which balls are locked?), looks second.
- **Decision:** adopt iso as the default, keep it as a setting, or drop it. Record the result here.

## Out of scope

- Rotating the camera (its angle is fixed; panning and zooming are in).
- Perspective projection.
- New rules or levels that use height.
- Menus and screens in 3D (`scenes/ui/screens.gd` stays as it is).

## Timing

About 3–4 days of work. It must not hold up the playtests by people (plan.md, M5). If iso is adopted late, ship it as a setting with flat as the default, and leave the default to playtesters.

## Risks

| Risk | What to do |
| --- | --- |
| Load time grows with 3D shaders | Measure in step 4 before polishing; few materials; unshaded where it looks fine |
| Wall direction is harder to read on a diamond | The turn icon points along the drawn axis; the preview shows the path; ask playtesters |
| A ball against a near border is half hidden | Low borders (0.8), a light pool under each ball; test a Big ball there; fade the near borders if needed |
| Two views drift apart | The views only read `Board`; the stepping loop stays in `field.gd` and serves both |
| 2D effects look flat on a 3D board | Step 3 converts the ones that matter; the rest are fine as overlay |
