# Boxed In: 2.5D View Prototype

**Status:** adopted. The isometric 3D view is the game's only view; the 2D top-down view and the `--view` flag have been removed. Main plan: [plan.md](plan.md).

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

- [x] A `--view=iso` command-line flag, read in `scripts/main.gd` next to `--seed`. Removed once iso was adopted: it is now the only view.
- [x] `scenes/game/iso_projection.gd` (`IsoProjection`): the camera as plain math, so it works headless and needs no Camera3D. `cell_to_screen` and `screen_to_cell` take a height, `rect_to_screen` gives a bounding box, `rect_polygon` the four corners, and `camera_transform` places the real camera to match.
  - [x] `_to_screen`, `_cell_center`, `_cell_at`, `_rect_to_screen` and `_field_rect` in `field.gd` go through it. Wall rects are boxed up to the wall's height.
  - [x] Picking aims at the floor plane. A click on a block's top picks the cell behind it; a wall can't start on a filled cell anyway, so the refusal is harmless.
  - [x] The hover preview, the danger and shield outlines and the snap flash draw as polygons on the floor or the wall tops (`_draw_cells_rect`). Ball-kind marks point the way the ball moves on screen.
- [x] When iso is on, `field.gd` skips the background, cells, half fills and stripes, ball bodies and all glow. The danger and shield outlines and the ball-kind marks still draw, on top.
- [x] Outside uses of the flat math: `scenes/dev/film.gd` aims with `field.cell_to_screen`; `test_state()` publishes `field.floor` (the floor's affine map to the canvas: corner, step per cell in x and in y), and `tests/browser/lib.mjs` `cellCentre` uses it.
- [x] `tests/test_iso.gd`: the fitted field fills the window; the view is a diamond with mirrored axes; picking inverts drawing at any zoom, on the floor and raised; zoom keeps the point under the pointer and is capped; a drag moves the floor with it, the view stays over the field and the angle never changes; the camera transform matches the math.
- [x] `dev -Shots` also zooms in with pushed wheel events, pans with D, and checks that the pointer over a cell's drawn centre picks that cell (`09b_zoomed`).
- **Check:** done for the screenshot tour. 101 tests pass; the flat view's screenshots are unchanged. Still to do: play a stage by hand and confirm clicks land where they look.

### Step 2: The 3D board (1–1.5 days)

New file `scenes/game/iso_board.gd` (a `Node3D`), created and fed by `field.gd` in `show_board`.

- [x] Camera3D (orthographic), one DirectionalLight3D lighting the three visible faces three ways (tops brightest, +x sides half lit, +z sides in shade), a WorldEnvironment with the palette's background colour.
- [x] Every cell is one box in a single `MultiMeshInstance3D` (one draw call, 1,536 boxes): filled cells are blocks, open cells thin floor tiles, inset when the grid shows so the gaps draw the grid lines. Rebuilt from one packed buffer only when `field.gd`'s `_cells_signature()` changes.
- [x] Growing halves: one box per half from `WallHalf.rect()`, rising as it grows, with the moving stripes in a small shader.
- [x] Balls: a 3D animal per ball (pooled; `scenes/game/creature.gd`), built from lit primitive shapes into one vertex-coloured mesh per part, turning smoothly to face its heading and animated (waddle, galumph, roll, spin). `dev -Godot --path . res://scenes/dev/creatures.tscn` renders every kind at eight headings. Under each, a pool of its own light on the floor rather than a dark blob: on this dark floor a shadow barely showed.
- [x] Locked pens: their floor tiles take the pen colour and pulse; locked balls take the locked colour.
- [x] Grid lines alias where they're thin (zoomed out). The floor tiles are no longer inset: the shader draws the lines on each open tile's top, antialiased with `fwidth` (a line thinner than a pixel is drawn a pixel wide and fainter, so it doesn't crawl). Cheaper than MSAA.
- [x] Rims where open space meets snow (the flat view's `filled_rim`), green around a locked pen. Each cell's MultiMesh custom data says which sides get one; the shader draws them on the floor tile.
- **Check:** `dev -Shots` gives a screenshot of every screen. Still to do: `dev --seed=42` played through a whole stage by hand.

### Step 3: Feel in 3D (1 day)

Redo the effects that gain the most from height. Everything else keeps its 2D version, drawn at projected points.

- [x] Capture sweep: captured cells rise out of the floor in the sweep's existing stagger (full height at once under reduced motion).
- [x] Wall snap: the finished wall's cells overshoot their height by up to about a quarter and settle within the snap flash.
- [x] Break: chunks of snow and red ice fly up as small boxes (one MultiMesh), tumble and bounce on the floor. Reduced motion turns them off, as it did the 2D shards.
- [x] Screen shake: the field node still shakes, and the camera moves the opposite way by the same amount, so the 2D overlay and the 3D board shake together. Reduced motion still turns it off.
- Glow: dropped. It belonged to the flat view's neon look; the ice re-theme doesn't use it (the growing walls already glow a little through their emission), and a glow pass would cost web frame time and more shaders to compile.
- [x] Rings and the danger pulse: rings from the board (a wall starting, a refused click, a shield, a pen locking, a split, Fish Bucket and Foghorn) spread across the ice as ellipses (`_floor_ring`); the level-up ring on the HUD stays round. The danger pulse was already an outline on the wall's top.

### Step 4: Web cost and the decision (half a day)

- [x] Export with `dev -Web` and measure against the flat build's numbers in plan.md (M5 table): load to title, frame pacing during a building wall, size.
  - The risk is load time: Chrome spent 2.4 s linking unused 3D shaders before the renderer settings were trimmed (plan.md, M5). Real 3D materials will bring some of that back. Keep the material count small (one for blocks, one for balls, one for the floor), and keep `force_vertex_shading` on.
  - Budget: no more than 1 s added to load, and a 99th-percentile frame under 16.7 ms.
  - Measured with `tests/browser/perf.mjs` (`node perf.mjs` in `tests/browser`, after `dev -Web`): the release build served gzipped like the host, a fresh profile per load, real Chrome on the GPU, walls clicked across the board for 10 s. Same machine as the M5 table.

    | | First measure | After the fixes below | Budget |
    | --- | --- | --- | --- |
    | Load to title | 3.6–3.75 s | 2.5–2.8 s (flat: 2.2 s) | ≤ 3.2 s |
    | Frames while walls build | median 8.3 ms, p99 12.6 ms, worst 600 ms | median 8.3 ms, p99 12.5 ms, worst 17–21 ms | p99 < 16.7 ms |
    | Size | 39.5 MB wasm, 3.5 MB pck; 13.6 MB gzipped | same | |

  - Shader compiling was the cost. Godot's Compatibility renderer compiles five programs the first time a shader is drawn, and WebGL blocks while it does (about 0.2 s a shader here). Thirteen shaders (a StandardMaterial3D or ShaderMaterial per look, plus Sprite3D's own) cost 1.7 s before the title and stalls of up to 0.6 s in the first stage as walls, crews and flags first appeared. Every 3D material now comes from two shaders in `scenes/game/materials.gd` (LIT and FLAT, a `mode` per look), both drawn on the title: 0.86 s of compiling before the title, 13 ms in play. Crews are billboard quads in the FLAT shader rather than Sprite3D. Keep it at two: a new look is a new mode.
  - Decor meshes (up to 15 ms a variant natively) are built one a frame from the title on (`Decor.warm_next`), not on the frame a capture first shows them.
  - The cells' MultiMesh is rebuilt only when the board changes (0.8 ms natively, was 6 ms every frame of a sweep); sweeps, snaps and lock pulses patch only their own cells (`_animate_cells`, under 0.6 ms).
- [x] `opengame check --build` still passes: no findings; the same `alert()` notice from Godot's loader.
- **Decision:** adopted as the only view; the flat 2D view was removed rather than kept as a setting. Readability (which way a wall will grow, how big each pen is, which balls are locked) still needs checking with playtesters.

## Out of scope

- Rotating the camera (its angle is fixed; panning and zooming are in).
- Perspective projection.
- New rules or levels that use height.
- Menus and screens in 3D (`scenes/ui/screens.gd` stays as it is).

## Timing

About 3–4 days of work. It must not hold up the playtests by people (plan.md, M5).

## Risks

| Risk | What to do |
| --- | --- |
| Load time grows with 3D shaders | Measure in step 4 before polishing; few materials; unshaded where it looks fine |
| Wall direction is harder to read on a diamond | The turn icon points along the drawn axis; the preview shows the path; ask playtesters |
| A ball against a near border is half hidden | Low borders (0.8), a light pool under each ball; test a Big ball there; fade the near borders if needed |
| Two views drift apart | The views only read `Board`; the stepping loop stays in `field.gd` and serves both |
| 2D effects look flat on a 3D board | Step 3 converts the ones that matter; the rest are fine as overlay |
