// Adds soft masks (SoftMask) to a canvas_item shader. zaffre_soft_mask/shaders/soft_mask_default.gdshader uses it, and any other
// canvas item shader that includes it is masked too.
//
// The shape is a formula (a distance field), not a picture. So the edge stays one screen pixel wide however it is scaled or
// rotated, and no viewport texture is needed. A texture mask is multiplied on top (with a blur, GDScript hands over a small
// picture that is already blurred).
//
// Values come from two places.
//  - The material: slot numbers (zf_mask_slots) and mask pictures (zf_mask_tex0/1). Items under one mask share one material,
//    so they still batch.
//  - zf_mask_table, a small texture with one column per slot: position, size, radii and blur. When a mask moves, only that
//    texture changes and no material is touched.
//
// How to use it in another canvas_item shader:
//   #include "res://addons/zaffre_soft_mask/shaders/soft_mask.gdshaderinc"
//   varying vec4 zf_coords;
//   in vertex():     zf_coords = zf_mask_vertex(VERTEX, MODEL_MATRIX);
//   in fragment():   COLOR.a *= zf_mask_alpha(zf_coords);
#ifndef ZF_SOFT_MASK_INCLUDED
#define ZF_SOFT_MASK_INCLUDED

// One column per slot, one row per field. Slot 0 is always empty and means "no mask" (every value 0, so alpha 1), so an item
// outside any mask that uses this shader (zf_mask_slots defaults to 0) is not cut.
//  row 0  basis of canvas space to mask space (xx, xy, yx, yy)
//  row 1  origin of that transform (x, y)
//  row 2  center xy and half size zw of the rectangle, after the inset
//  row 3  corner radii in the order this shader reads them: bottom right, top right, bottom left, top left (Godot's y points down)
//  row 4  x width of the edge blur (inwards), y shape (0 none, 1 rectangle, 2 ellipse), z invert, w uses a picture
//  row 5  mask space to the uv of the picture: uv = p * xy + zw
//  row 6  the uv range of the picture (min xy, max zw). Outside it the mask is 0, and neighbours in an atlas are never read
//  row 7  channel of the picture to read
uniform sampler2D zf_mask_table : filter_nearest, repeat_disable, hint_default_black;
// x slot of the inner mask, y slot of the outer mask
uniform vec2 zf_mask_slots = vec2(0.0, 0.0);
uniform sampler2D zf_mask_tex0 : filter_linear, repeat_disable, hint_default_white;
uniform sampler2D zf_mask_tex1 : filter_linear, repeat_disable, hint_default_white;

vec4 zf_mask_field(int slot, int row) {
	return texelFetch(zf_mask_table, ivec2(slot, row), 0);
}

// Distance to a rounded rectangle (negative inside). r is packed as described for row 3 (Inigo Quilez, sdRoundBox)
float zf_mask_round_box(vec2 p, vec2 b, vec4 r) {
	r.xy = (p.x > 0.0) ? r.xy : r.zw;
	r.x = (p.y > 0.0) ? r.x : r.y;
	vec2 q = abs(p) - b + r.x;
	return min(max(q.x, q.y), 0.0) + length(max(q, vec2(0.0))) - r.x;
}

// Distance to an ellipse (approximate, exact near the edge)
float zf_mask_ellipse(vec2 p, vec2 ab) {
	ab = max(ab, vec2(1e-3));
	float k1 = length(p / ab);
	float k2 = length(p / (ab * ab));
	return k2 > 1e-6 ? k1 * (k1 - 1.0) / k2 : -min(ab.x, ab.y);
}

vec2 zf_mask_to_space(int slot, vec2 canvas_point) {
	vec4 basis = zf_mask_field(slot, 0);
	vec2 origin = zf_mask_field(slot, 1).xy;
	return vec2(basis.x * canvas_point.x + basis.z * canvas_point.y + origin.x,
			basis.y * canvas_point.x + basis.w * canvas_point.y + origin.y);
}

// In the vertex shader: the vertex in the space of both masks (xy inner, zw outer). Takes VERTEX and MODEL_MATRIX as they are.
vec4 zf_mask_vertex(vec2 vertex, mat4 model_matrix) {
	vec2 canvas_point = (model_matrix * vec4(vertex, 0.0, 1.0)).xy;
	return vec4(zf_mask_to_space(int(zf_mask_slots.x), canvas_point),
			zf_mask_to_space(int(zf_mask_slots.y), canvas_point));
}

float zf_mask_layer(vec2 p, int slot, sampler2D tex) {
	vec4 rect = zf_mask_field(slot, 2);
	vec4 prm = zf_mask_field(slot, 4);

	vec2 q = p - rect.xy;
	float d = prm.y > 1.5 ? zf_mask_ellipse(q, rect.zw) : zf_mask_round_box(q, rect.zw, zf_mask_field(slot, 3));
	// One screen pixel in mask space. The edge is always this wide
	float aa = max(length(vec2(dFdx(d), dFdy(d))), 1e-4);
	// The blur goes inwards: 0 at the border (d = 0), 1 once inside by the blur width
	float a = clamp((0.5 * aa - d) / (prm.x + aa), 0.0, 1.0);
	a = a * a * (3.0 - 2.0 * a);
	a = prm.y > 0.5 ? a : 1.0;

	vec4 st = zf_mask_field(slot, 5);
	vec4 box = zf_mask_field(slot, 6);
	vec2 uv = p * st.xy + st.zw;
	vec2 edge = min(uv - box.xy, box.zw - uv) / max(fwidth(uv), vec2(1e-6)) + 0.5;
	float cover = clamp(edge.x, 0.0, 1.0) * clamp(edge.y, 0.0, 1.0);
	vec2 texel = 1.0 / vec2(textureSize(tex, 0));
	vec2 inside = clamp(uv, box.xy + 0.5 * texel, box.zw - 0.5 * texel);
	float t = dot(texture(tex, inside), zf_mask_field(slot, 7)) * cover;
	a *= mix(1.0, t, prm.w);

	return mix(a, 1.0 - a, prm.z);
}

// In the fragment shader: how much of this pixel is left (0 to 1)
float zf_mask_alpha(vec4 coords) {
	float a = 1.0;
	// zf_mask_slots is the same for the whole draw call, so items outside any mask skip all of it
	if (zf_mask_slots.x > 0.5) {
		a = zf_mask_layer(coords.xy, int(zf_mask_slots.x), zf_mask_tex0);
		if (zf_mask_slots.y > 0.5) {
			a *= zf_mask_layer(coords.zw, int(zf_mask_slots.y), zf_mask_tex1);
		}
	}
	return a;
}

#endif
