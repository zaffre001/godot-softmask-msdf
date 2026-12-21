// The striped panel the demo puts behind things: a colour ramp with lighter stripes running across it. It is worked out from
// a formula rather than read from a picture, so it stays sharp however large the demo is drawn, and it includes the soft mask
// so that a SoftMask above it cuts it like anything else.
shader_type canvas_item;

#include "res://addons/zaffre_soft_mask/shaders/soft_mask.gdshaderinc"

uniform vec4 from_color : source_color = vec4(0.22, 0.78, 0.97, 1.0);
uniform vec4 to_color : source_color = vec4(0.38, 0.32, 0.95, 1.0);
// Which way the ramp runs, in the rectangle's own 0 to 1 space: (0.5, 0.5) goes from top left to bottom right
uniform vec2 ramp = vec2(0.5, 0.5);
// Pixels from one stripe to the next, how much of that the stripe takes, and how much lighter it is
uniform float period = 46.0;
uniform float stripe = 0.34;
uniform float light = 0.10;

varying vec4 zf_coords;
varying vec2 local;

void vertex() {
	zf_coords = zf_mask_vertex(VERTEX, MODEL_MATRIX);
	local = VERTEX;
}

void fragment() {
	float t = clamp(0.5 + dot(UV - 0.5, ramp), 0.0, 1.0);
	vec4 base = mix(from_color, to_color, t);
	// Stripes rise to the right. The distance to the middle of the nearest one is measured in periods, and its edge fades over
	// one screen pixel, so it stays clean at any scale.
	float s = (local.x + local.y) / period;
	float d = abs(fract(s) - 0.5);
	float aa = max(length(vec2(dFdx(s), dFdy(s))), 1e-4);
	float on = clamp((stripe * 0.5 - d) / aa + 0.5, 0.0, 1.0);
	base.rgb = mix(base.rgb, vec3(1.0), on * light);
	COLOR = vec4(base.rgb * COLOR.rgb, base.a * COLOR.a);
	COLOR.a *= zf_mask_alpha(zf_coords);
}
