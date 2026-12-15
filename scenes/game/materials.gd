class_name Materials
extends RefCounted
## Every material on the 3D board, from two shared shaders: LIT (snow, ice, creatures, decor,
## growing walls, the floe's flank, flags, an igloo's glow) and FLAT (unshaded and blended: the
## sea, foam, fish, shadows, falling snow, the crews). Each material picks its look with `mode`.
##
## Why two: on the web, Godot's Compatibility renderer compiles five programs the first time a
## shader is drawn, and WebGL blocks while it does (about 0.2 s a shader on a fast laptop). With
## a shader per material there were thirteen: 1.7 s before the title, then hitches of up to
## 0.6 s in the first stage as walls, crews and decor first appeared. Both shaders here are
## drawn on the title, so play never waits for one. Keep it that way: a new look is a new mode,
## not a new shader or StandardMaterial3D (tests/browser/perf.mjs shows what compiles when).

const LIT_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// 0 plain: vertex colour times albedo, as a StandardMaterial3D with vertex colours.
// 1 flank: the floe's side; top colour on faces that point up.
// 2 stripe: a growing wall, striped along `dir` and scrolling.
// 3 cloth: a flag waving in the wind.
// 4 glow: lit from inside (an igloo's window), the same from every side.
// 5 outline: a creature's outline (High-contrast creatures), drawn as a second pass over its mesh
//   (material_overlay): the mesh grown outline_width along its normals and pushed outline_push
//   away from the camera, so it shows only round the creature's edge (and between its parts),
//   in albedo, unlit. Both in world units, whatever the model's scale.
uniform int mode = 0;
uniform float outline_width = 0.07;
uniform float outline_push = 0.3;
uniform vec4 albedo : source_color = vec4(1.0);
uniform float roughness = 1.0;
uniform float specular = 0.5;
uniform vec4 top : source_color = vec4(1.0);
uniform vec4 stripe : source_color = vec4(0.0);
uniform vec2 dir = vec2(1.0, 0.0);
uniform float scroll = 0.0;
uniform float period = 0.4;
uniform float time = 0.0;
uniform float cloth_length = 0.78;
// The board's cells (a MultiMesh): INSTANCE_CUSTOM marks each floor tile's grid lines and rims.
uniform bool cells = false;
uniform vec4 rim : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 rim_locked : source_color = vec4(0.0, 0.0, 0.0, 1.0);
// Terrain on open floor tiles (INSTANCE_CUSTOM.a, Grid.TERRAIN_*): each its colour and pattern.
uniform vec4 slick : source_color = vec4(1.0);
uniform vec4 drift : source_color = vec4(1.0);
uniform vec4 thin : source_color = vec4(0.5);
uniform vec4 thin_line : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 fish : source_color = vec4(1.0);
uniform vec4 ripple : source_color = vec4(1.0);
// The cells' own data (IsoBoard._build_cells): the grid's layers stacked (filled, fixed, water,
// terrain, igloo, berg; one byte a cell), each cell's region (32 bits, all ones for none) and each
// region's lock (0 open, 1 locked, up to 255 at the height of a lock pulse). Each box finds its
// cell from where its instance stands. The colours are raw, as the instance colours were.
uniform sampler2D cell_layers : filter_nearest;
uniform sampler2D cell_labels : filter_nearest;
uniform sampler2D cell_regions : filter_nearest;
uniform ivec2 cell_size = ivec2(1, 1);
uniform float cell_grid = 0.0;
uniform vec4 c_open;
uniform vec4 c_pool;
uniform vec4 c_hole;
uniform vec4 c_filled;
uniform vec4 c_border;
uniform vec4 c_pen_locked;
uniform vec4 c_berg;
varying vec3 world;
varying vec3 cell_color;
varying float up;
// r: which sides get a rim (1 -x, 2 +x, 4 -z, 8 +z); g: 1 in a locked pen; b: 1 to draw grid lines;
// a: the tile's terrain (2 slick, 3 drift, 4 thin, 5 fish, 7 meltwater with a ripple; 0 and 1
// draw nothing more).
varying flat vec4 marks;

// Half a grid line's width, and a rim's width, in cells.
const float GRID_HALF = 0.04;
const float RIM_WIDTH = 0.09;

float wave(float u, float t) {
	float p = t * 6.0 - u * 7.0;
	return u * (0.065 * sin(p) + 0.018 * sin(p * 2.3 + 1.0));
}

int layer(ivec2 c, int k) {
	return int(texelFetch(cell_layers, ivec2(c.x, c.y + k * cell_size.y), 0).r * 255.0 + 0.5);
}

// Snow a rim faces: filled and not water (the grid's edge is border).
bool snow_at(ivec2 c) {
	return layer(c, 0) == 1 && layer(c, 2) == 0;
}

// What IsoBoard's cells look like at rest, from the grid: the box's height and width, its colour,
// and its marks (rims, locked, grid lines, terrain).
void cell_box(ivec2 c, out float height, out float side, out vec3 color, out vec4 m) {
	const float TILE = 0.01;
	const float BLOCK = 0.6;
	const float BORDER = 0.8;
	height = TILE;
	side = 1.0;
	color = c_open.rgb;
	m = vec4(0.0);
	int terrain = layer(c, 3);
	if (layer(c, 2) == 1) {
		side = 0.0;
		height = 0.0;
	} else if (layer(c, 0) == 1) {
		bool border = layer(c, 1) == 1 && layer(c, 4) == 0;
		height = border ? BORDER : BLOCK;
		color = border ? c_border.rgb : c_filled.rgb;
		if (layer(c, 5) == 1) {
			// A drifting berg: taller than snow, glassy blue-white.
			height = BORDER * 1.25;
			color = c_berg.rgb;
		}
	} else {
		m.a = (terrain > 1 && terrain < 6) ? float(terrain) : 0.0;
		bool pool = terrain == 1;
		if (pool) {
			color = c_pool.rgb;
			// A third of the meltwater cells, chosen by the cell, carry a ripple.
			if (fract(sin(dot(vec2(c), vec2(12.9898, 78.233))) * 43758.5453) < 0.3333) {
				m.a = 7.0;
			}
		} else if (terrain == 6) {
			color = c_hole.rgb;
		}
		vec4 label = texelFetch(cell_labels, c, 0);
		if (label.a < 0.5) {
			int region = int(label.r * 255.0 + 0.5) + int(label.g * 255.0 + 0.5) * 256 + int(label.b * 255.0 + 0.5) * 65536;
			float lock = texelFetch(cell_regions, ivec2(region, 0), 0).r * 255.0;
			if (lock > 0.5) {
				m.g = 1.0;
				vec3 pen = mix(c_pen_locked.rgb, vec3(1.0), 0.45 * clamp((lock - 1.0) / 254.0, 0.0, 1.0));
				color = pool ? mix(pen, c_pool.rgb, 0.45) : pen;
			}
		}
		int sides = 0;
		if (c.x > 0 && snow_at(c + ivec2(-1, 0))) { sides += 1; }
		if (c.x < cell_size.x - 1 && snow_at(c + ivec2(1, 0))) { sides += 2; }
		if (c.y > 0 && snow_at(c + ivec2(0, -1))) { sides += 4; }
		if (c.y < cell_size.y - 1 && snow_at(c + ivec2(0, 1))) { sides += 8; }
		m.r = float(sides);
		m.b = cell_grid;
	}
}

void vertex() {
	marks = vec4(0.0);
	cell_color = vec3(1.0);
	if (cells) {
		ivec2 c = ivec2(floor(MODEL_MATRIX[3].xz));
		float height;
		float side;
		vec3 color;
		cell_box(c, height, side, color, marks);
		// An animation's override (IsoBoard._animate_cells): 1 height and colour, 2 height only.
		if (INSTANCE_CUSTOM.x > 0.5) {
			height = INSTANCE_CUSTOM.y;
			if (INSTANCE_CUSTOM.x < 1.5) {
				color = COLOR.rgb;
				marks = vec4(0.0, 0.0, INSTANCE_CUSTOM.z, 0.0);
			}
		}
		cell_color = color;
		VERTEX = VERTEX * vec3(side, height, side) + vec3(0.0, height * 0.5, 0.0);
	}
	if (mode == 5) {
		mat3 to_model = inverse(mat3(MODEL_MATRIX));
		float model_scale = length(MODEL_MATRIX[0].xyz);
		VERTEX += normalize(NORMAL) * outline_width / model_scale - to_model * INV_VIEW_MATRIX[2].xyz * outline_push;
	}
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = NORMAL.y;
	if (mode == 3) {
		COLOR.rgb = mix(pow((COLOR.rgb + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), COLOR.rgb * (1.0 / 12.92), lessThan(COLOR.rgb, vec3(0.04045)));
		// Each flag waves in its own time, from where it stands.
		float t = time + MODEL_MATRIX[3].x * 0.37 + MODEL_MATRIX[3].z * 0.61;
		float u = clamp((VERTEX.x - 0.03) / cloth_length, 0.0, 1.0);
		float z = wave(u, t);
		float slope = (wave(u + 0.01, t) - wave(u - 0.01, t)) / (0.02 * cloth_length);
		VERTEX.z += z;
		// A rippling cloth reaches a little less far, and sags at the tip.
		VERTEX.x -= abs(z) * 0.4;
		VERTEX.y -= u * u * 0.025;
		NORMAL = normalize(NORMAL + vec3(-slope * NORMAL.z, 0.0, 0.0));
	}
}

// How much of a line `half_width` wide, `d` cells away, covers this pixel (`fw`: cells a pixel).
// A line thinner than a pixel is drawn a pixel wide and fainter, so it never shimmers.
float line(float d, float half_width, float fw) {
	float w = max(half_width, fw * 0.5);
	return clamp((w - d) / fw + 0.5, 0.0, 1.0) * (half_width / w);
}

// A floor tile's grid lines and rims, drawn here rather than as gaps between inset tiles: the
// gaps were thinner than a pixel at the fitted zoom and crawled as the camera moved.
vec3 floor_marks(vec3 c) {
	vec2 f = fract(world.xz);
	vec2 fw = max(fwidth(world.xz), vec2(0.0001));
	int terrain = int(marks.a + 0.5);
	if (terrain == 2) {
		// Slick ice: glassy, with long diagonal glints.
		c = mix(c, slick.rgb, 0.6);
		float s = abs(fract((world.x - world.z) * 0.9) - 0.5);
		c = mix(c, vec3(1.0), line(s, 0.05, fw.x * 0.9 * 1.4) * 0.85);
	} else if (terrain == 3) {
		// A snowdrift: soft white with a dimpled surface.
		c = mix(c, drift.rgb, 0.75);
		vec2 g = fract(world.xz * 2.0 + vec2(0.25 * step(0.5, fract(world.z)), 0.0)) - 0.5;
		c = mix(c, top.rgb, line(length(g), 0.1, fw.x * 2.0) * 0.7);
	} else if (terrain == 4) {
		// Thin ice: darker, with wandering cracks.
		c = mix(c, thin.rgb, 0.55);
		float k = abs(fract(world.x * 0.8 + sin(world.z * 2.3) * 0.4) - 0.5);
		float k2 = abs(fract(world.z * 0.7 + sin(world.x * 1.9) * 0.4) - 0.5);
		c = mix(c, thin_line.rgb, max(line(k, 0.03, fw.x * 0.8), line(k2, 0.025, fw.y * 0.7)) * 0.9);
	} else if (terrain == 5) {
		c = mix(c, fish.rgb, 0.18);
	} else if (terrain == 7) {
		// A small wave across the cell, bobbing sideways (`time` is held at 0 under reduced
		// motion). It was drawn on the 2D overlay, which cost the web build a millisecond a frame.
		vec2 cell = floor(world.xz);
		float shift = 0.08 * sin(time * 1.6 + cell.x * 1.3 + cell.y * 0.7);
		float t = (f.x - 0.15 - shift) / 0.7;
		if (t >= 0.0 && t <= 1.0) {
			float y = 0.5 + 0.1 * sin(t * 6.2831853);
			c = mix(c, ripple.rgb, line(abs(f.y - y), 0.035, fw.y) * ripple.a);
		}
	}
	if (marks.b > 0.5) {
		vec2 e = min(f, 1.0 - f);
		c = mix(c, top.rgb, max(line(e.x, GRID_HALF, fw.x), line(e.y, GRID_HALF, fw.y)));
	}
	int sides = int(marks.r + 0.5);
	float r = 0.0;
	if ((sides & 1) != 0) { r = max(r, line(f.x, RIM_WIDTH, fw.x)); }
	if ((sides & 2) != 0) { r = max(r, line(1.0 - f.x, RIM_WIDTH, fw.x)); }
	if ((sides & 4) != 0) { r = max(r, line(f.y, RIM_WIDTH, fw.y)); }
	if ((sides & 8) != 0) { r = max(r, line(1.0 - f.y, RIM_WIDTH, fw.y)); }
	return mix(c, marks.g > 0.5 ? rim_locked.rgb : rim.rgb, r);
}

void fragment() {
	ROUGHNESS = roughness;
	SPECULAR = specular;
	if (mode == 0) {
		ALBEDO = albedo.rgb * (cells ? cell_color : COLOR.rgb);
		if (cells && up > 0.5) {
			ALBEDO = floor_marks(ALBEDO);
		}
	} else if (mode == 1) {
		ALBEDO = up > 0.5 ? top.rgb : albedo.rgb;
	} else if (mode == 2) {
		float s = fract((dot(world.xz, dir) - scroll) / period);
		vec3 c = albedo.rgb;
		if (s < 0.5) {
			c = mix(c, stripe.rgb, stripe.a);
		}
		ALBEDO = c;
		EMISSION = albedo.rgb * 0.35;
	} else if (mode == 3) {
		ALBEDO = COLOR.rgb;
		// The camera mostly sees the cloth's shaded side: a little light through the cloth
		// keeps its colour reading.
		EMISSION = COLOR.rgb * 0.3;
	} else if (mode == 5) {
		ALBEDO = vec3(0.0);
		SPECULAR = 0.0;
		EMISSION = albedo.rgb;
	} else {
		ALBEDO = vec3(0.0);
		EMISSION = COLOR.rgb;
	}
}
"""

const FLAT_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

// 0 picture: a texture times albedo (shadows, snowflakes, crews).
// 1 water: the sea around the floe, with foam at its shore. Drawn first (render priority).
// 2 skirt: a small floe's foam; UV.x runs from the ice (0) out to the skirt's edge (1), UV.y is
//   the floe's own phase, so laps don't move in step.
// 3 fish: a dark shape seen through the water, head toward +x (UV.x 1), a forked tail at UV.x 0.
uniform int mode = 0;
// Turns the quad to face the camera, keeping its scale (falling snow, crews).
uniform bool billboard = false;
// Falling snow (with billboard): each MultiMesh instance is a flake whose INSTANCE_CUSTOM holds
// where it starts (x, z as a share of the box), its phase and its speed. It falls along
// fall_dir from fall_height, over a box fall_size across around fall_centre, wrapping, and
// starts again every fall_life seconds of `time`: no CPU work a frame.
uniform bool falling = false;
uniform vec3 fall_dir = vec3(0.24, -0.96, 0.1);
uniform vec2 fall_centre;
uniform float fall_size = 110.0;
uniform float fall_height = 12.0;
uniform float fall_life = 9.0;
uniform bool flip = false;
uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D picture : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 near : source_color;
uniform vec4 far : source_color;
uniform vec4 foam : source_color;
uniform vec2 floe = vec2(48.0, 32.0);
uniform float time = 0.0;
// Distance from the floe's outline in cells, one texel a cell, over shore_rect (x, z, w, h).
uniform sampler2D shore : filter_linear, repeat_disable;
uniform vec4 shore_rect;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec4 origin = MODEL_MATRIX[3];
	if (falling) {
		float age = fract(time / fall_life + INSTANCE_CUSTOM.y) * fall_life;
		vec3 p = vec3(INSTANCE_CUSTOM.x * fall_size, fall_height, INSTANCE_CUSTOM.z * fall_size) + fall_dir * INSTANCE_CUSTOM.w * age;
		vec2 low = fall_centre - fall_size * 0.5;
		origin = vec4(low.x + mod(p.x - low.x, fall_size), p.y, low.y + mod(p.z - low.y, fall_size), 1.0);
	}
	if (billboard) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]),
			normalize(INV_VIEW_MATRIX[2]), origin);
		MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0));
	}
}

// Distance from the floe's edge, out into the water.
float edge(vec2 p) {
	vec2 uv = (p - shore_rect.xy) / shore_rect.zw;
	if (uv.x > 0.0 && uv.y > 0.0 && uv.x < 1.0 && uv.y < 1.0) {
		return texture(shore, uv).r;
	}
	// Past the field: the footprint's rectangle is near enough (it's all far water there).
	vec2 h = floe * 0.5;
	vec2 d = abs(p - h) - h;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

float ring(float d, float phase) {
	float k = fract(time / 5.0 + phase);
	return (1.0 - smoothstep(0.0, 0.2, abs(d - 0.15 - k * 1.8))) * (1.0 - k);
}

vec3 water(vec2 p) {
	float d = max(edge(p), 0.0);
	vec3 c = mix(near.rgb, far.rgb, smoothstep(2.0, 46.0, d));
	// The floe's ice under the water shows as a pale band around it.
	c = mix(c, foam.rgb, 0.2 * exp(-d / 1.3));
	// Light shifting through the water.
	float k = sin(p.x * 0.55 + time * 0.35 + sin(p.y * 0.4 + time * 0.2) * 1.8)
		* sin(p.y * 0.6 - time * 0.28 + sin(p.x * 0.3 - time * 0.1) * 1.5);
	c += vec3(0.55, 0.85, 0.9) * 0.03 * smoothstep(0.45, 1.0, k);
	// Foam where the water meets the floe, and laps spreading out from it.
	float line = 1.0 - smoothstep(0.0, 0.35, d);
	float laps = ring(d, 0.0) + ring(d, 0.5);
	return mix(c, foam.rgb, clamp(line * 0.75 + laps * 0.4, 0.0, 1.0));
}

void fragment() {
	if (mode == 0) {
		vec4 c = texture(picture, flip ? vec2(1.0 - UV.x, UV.y) : UV) * albedo;
		ALBEDO = c.rgb;
		ALPHA = c.a;
	} else if (mode == 1) {
		ALBEDO = water(world.xz);
		ALPHA = 1.0;
	} else if (mode == 2) {
		float d = UV.x;
		float k = fract(time / 4.5 + UV.y);
		float lap = (1.0 - smoothstep(0.0, 0.14, abs(d - 0.08 - k * 0.8))) * (1.0 - k);
		float a = (1.0 - smoothstep(0.0, 0.22, d)) * 0.7 + lap * 0.4 + (1.0 - d) * 0.14;
		ALBEDO = foam.rgb;
		ALPHA = foam.a * clamp(a, 0.0, 1.0);
	} else {
		vec2 p = UV * 2.0 - 1.0;
		float body = 1.0 - smoothstep(0.82, 1.0, length(vec2((p.x - 0.15) / 0.62, p.y / 0.44)));
		float tail = step(p.x, -0.42) * step(abs(p.y), (-0.42 - p.x) * 1.3 + 0.05);
		ALBEDO = albedo.rgb;
		ALPHA = albedo.a * max(body, tail);
	}
}
"""

enum Lit { PLAIN, FLANK, STRIPE, CLOTH, GLOW, OUTLINE }
enum Flat { PICTURE, WATER, SKIRT, FISH }

static var _lit_shader: Shader
static var _flat_shader: Shader


static func _make(lit: bool, mode: int) -> ShaderMaterial:
	if _lit_shader == null:
		_lit_shader = Shader.new()
		_lit_shader.code = LIT_SHADER
		_flat_shader = Shader.new()
		_flat_shader.code = FLAT_SHADER
	var material := ShaderMaterial.new()
	material.shader = _lit_shader if lit else _flat_shader
	material.set_shader_parameter("mode", mode)
	return material


## Lit by vertex colour times `tint`: snow blocks, ice, creatures, decor.
static func lit(tint := Color.WHITE, roughness := 1.0, specular := 0.5) -> ShaderMaterial:
	var material := _make(true, Lit.PLAIN)
	material.set_shader_parameter("albedo", tint)
	material.set_shader_parameter("roughness", roughness)
	material.set_shader_parameter("specular", specular)
	return material


## The floe's flank: `side` below, `top` on faces that point up.
static func flank(top: Color, side: Color) -> ShaderMaterial:
	var material := _make(true, Lit.FLANK)
	material.set_shader_parameter("top", top)
	material.set_shader_parameter("albedo", side)
	material.set_shader_parameter("roughness", 0.9)
	return material


## The board's cells, a MultiMesh whose custom data marks grid lines and rims (see LIT_SHADER);
## set top (the grid lines), rim and rim_locked.
static func cells() -> ShaderMaterial:
	var material := lit()
	material.set_shader_parameter("cells", true)
	return material


## A growing wall; set albedo, stripe, dir and scroll each frame.
static func stripe() -> ShaderMaterial:
	return _make(true, Lit.STRIPE)


static func cloth(length: float) -> ShaderMaterial:
	var material := _make(true, Lit.CLOTH)
	material.set_shader_parameter("cloth_length", length)
	material.set_shader_parameter("roughness", 0.85)
	return material


## A creature's outline (see mode 5 in LIT_SHADER), set as its meshes' material_overlay.
static func outline(color: Color, width := 0.11, push := 0.45) -> ShaderMaterial:
	var material := _make(true, Lit.OUTLINE)
	material.set_shader_parameter("albedo", color)
	material.set_shader_parameter("outline_width", width)
	material.set_shader_parameter("outline_push", push)
	return material


static func glow() -> ShaderMaterial:
	var material := _make(true, Lit.GLOW)
	material.set_shader_parameter("specular", 0.0)
	return material


## A texture times `tint`, blended. `billboard` turns it to face the camera.
static func picture(texture: Texture2D, tint := Color.WHITE, billboard := false) -> ShaderMaterial:
	var material := _make(false, Flat.PICTURE)
	material.set_shader_parameter("picture", texture)
	material.set_shader_parameter("albedo", tint)
	material.set_shader_parameter("billboard", billboard)
	return material


## Falling snow: `texture` times `tint` on a MultiMesh of flakes (see `falling` in FLAT_SHADER).
static func snowfall(texture: Texture2D, tint: Color) -> ShaderMaterial:
	var material := picture(texture, tint, true)
	material.set_shader_parameter("falling", true)
	return material


static func water() -> ShaderMaterial:
	var material := _make(false, Flat.WATER)
	# Blended like everything flat, so it must draw before the shadows, foam and fish on it.
	material.render_priority = -1
	return material


static func skirt() -> ShaderMaterial:
	return _make(false, Flat.SKIRT)


static func fish(color: Color) -> ShaderMaterial:
	var material := _make(false, Flat.FISH)
	material.set_shader_parameter("albedo", color)
	return material
