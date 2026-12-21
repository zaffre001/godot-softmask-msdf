// A liquid glass panel: bends what is behind it at its edges, and can blur it and split its colors where it bends.
//
// Unlike the Unity version this reads the screen, so it bends whatever is behind it, not one picture you point it at.
// LiquidGlass puts a BackBufferCopy in front of this, so the copy is taken before the panel is drawn.
shader_type canvas_item;

#include "res://addons/zaffre_soft_mask/shaders/soft_mask.gdshaderinc"

// Size of the panel in pixels
uniform vec2 rect_size = vec2(100.0, 100.0);
// Corner radii, packed as bottom right, top right, bottom left, top left
uniform vec4 corner_radii = vec4(24.0, 24.0, 24.0, 24.0);
// Width of the curved edge in pixels
uniform float bevel : hint_range(0.0, 256.0) = 24.0;
// How far the picture behind is shifted at the border, in the panel's own pixels
uniform float refraction : hint_range(-256.0, 256.0) = 40.0;
// Blur of what shows through, in mip levels of the screen copy as the panel would see it at its own size: each one doubles it
uniform float blur : hint_range(0.0, 8.0) = 0.0;
// How much the colors split in the bends
uniform float dispersion : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 0.0);
// A white edge along the rim, as a part of the bevel
uniform float rim : hint_range(0.0, 2.0) = 0.35;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
// The part of the screen that was copied into the back buffer, in screen UV: xy the top left, zw the bottom right.
// Everything outside it is whatever happened to be in the buffer, so samples are kept inside.
uniform vec4 screen_bounds = vec4(0.0, 0.0, 1.0, 1.0);

// How far the red and the blue sample are pulled apart, as a part of the shift. LiquidGlass uses the same number to work
// out how much of the screen it has to copy, so the two have to agree.
const float DISPERSION_SPREAD = 0.35;

varying vec4 zf_coords;

// Keeps a sample inside the part of the screen that was copied, so the glass never reads an uncopied texel.
vec2 zf_glass_sample(vec2 uv) {
	return clamp(uv, screen_bounds.xy, screen_bounds.zw);
}

void vertex() {
	zf_coords = zf_mask_vertex(VERTEX, MODEL_MATRIX);
}

void fragment() {
	vec2 half_size = rect_size * 0.5;
	vec2 p = UV * rect_size - half_size;
	float limit = min(half_size.x, half_size.y);
	vec4 r = min(corner_radii, vec4(limit));
	float d = zf_mask_round_box(p, half_size, r);

	// Height of the glass: 0 at the border, 1 once inside by the bevel. A quarter circle, so it is steep at the rim and flat inside
	float t = clamp(-d / max(bevel, 1e-3), 0.0, 1.0);
	float slope = sqrt(max(1.0 - t * t, 0.0));
	vec2 n = vec2(dFdx(d), dFdy(d));
	float aa = max(length(n), 1e-4);
	n = length(n) > 1e-6 ? normalize(n) : vec2(0.0);
	// How many of the panel's own pixels one screen pixel spans. Everything below is set in the panel's pixels and goes
	// through this to reach the screen, so a scaled panel (or a window stretched over a larger screen) bends as far and blurs
	// as wide, for its size, as one drawn at 1:1. It comes from p, not d: d has a crease where two edges meet, and its
	// gradient collapses there, which would draw a seam along the diagonals.
	vec2 px = dFdx(p);
	vec2 py = dFdy(p);
	float own_per_screen = max(sqrt(abs(px.x * py.y - px.y * py.x)), 1e-4);
	float lod = blur > 0.0 ? max(blur - log2(own_per_screen), 0.0) : 0.0;

	vec2 shift = n * slope * (refraction / own_per_screen) * SCREEN_PIXEL_SIZE;
	vec4 behind;
	if (dispersion > 0.001) {
		float k = dispersion * DISPERSION_SPREAD;
		behind.r = textureLod(screen_tex, zf_glass_sample(SCREEN_UV + shift * (1.0 - k)), lod).r;
		behind.g = textureLod(screen_tex, zf_glass_sample(SCREEN_UV + shift), lod).g;
		behind.b = textureLod(screen_tex, zf_glass_sample(SCREEN_UV + shift * (1.0 + k)), lod).b;
		behind.a = 1.0;
	} else {
		behind = textureLod(screen_tex, zf_glass_sample(SCREEN_UV + shift), lod);
		behind.a = 1.0;
	}

	vec3 col = mix(behind.rgb, tint.rgb, tint.a);
	// The rim catches the light where the glass turns most
	col += vec3(rim * slope * slope * 0.5);

	float inside = clamp(0.5 - d / aa, 0.0, 1.0);
	float a = inside * COLOR.a * zf_mask_alpha(zf_coords);
	COLOR = vec4(col * COLOR.rgb, a);
}
