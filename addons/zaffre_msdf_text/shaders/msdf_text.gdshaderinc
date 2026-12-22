// The body of the shader MsdfText draws with. msdf_materials.gd puts the shader together at run time, so that the soft mask is
// included only when that addon is in the project:
//
//   shader_type canvas_item;
//   #include ".../soft_mask.gdshaderinc"     only when the addon is there
//   #define MSDF_SOFT_MASK                   only when the addon is there
//   #include ".../msdf_text.gdshaderinc"
//
// Each letter is a textured rectangle, the same draw command Godot batches for its own labels, so the letters of many texts
// go in one draw call as long as the texts share a font and a material. What else a letter needs rides where Godot
// carries it from one node to the next without breaking the batch:
//   COLOR     the colour of the face, with the node's modulate. A shadow has its own colour, with the alpha negative: Godot
//             can be asked to draw a whole line of letters in one colour, and nothing else could tell its shadow apart
//   UV        where the letter is in the atlas, plus twice a code for what the quad is: x = u + 2 * (kind + 5 * bold)
//   VERTEX    bold letters that Godot draws a line at a time have no code either. They are drawn MSDF_BOLD_SHIFT px to the
//             right and down, under a transform that moves them back. The letters of a bitmap font, which are pictures, are
//             drawn as far to the right and up
//   msdf_shape, msdf_outline_color, msdf_shadow_blur
//             instance uniforms, one set per node: the outline and the shadow of each text, which differ between texts
//             without splitting their batch
// The size of the letter in local pixels is not passed at all: it is read from how the quad stretches the atlas.
#ifndef ZF_MSDF_TEXT_INCLUDED
#define ZF_MSDF_TEXT_INCLUDED

// What a quad is. The code never says shadow: that is a glyph whose colour has a negative alpha
#define MSDF_KIND_GLYPH 0.0
#define MSDF_KIND_SHADOW 1.0
#define MSDF_KIND_SPRITE 2.0
#define MSDF_KIND_SOLID 3.0
#define MSDF_KIND_BITMAP 4.0
#define MSDF_BOLD_SHIFT 16384.0
#define MSDF_BITMAP_SHIFT vec2(MSDF_BOLD_SHIFT, -MSDF_BOLD_SHIFT)

// Pictures in the text. One copy of the material per sheet, so the pictures go in the batch of the text
uniform sampler2D msdf_sprites : source_color, filter_linear_mipmap, repeat_disable, hint_default_white;
// Tells whether the viewport has HDR 2D, for which no shader is told: Godot hands over the colours of the text, and this, as
// linear light then, and half becomes 0.21. What it does not turn into linear light is done here (see msdf_light)
uniform vec4 msdf_half : source_color = vec4(0.5);
// 0 none, 1 aurora, 2 hologram
uniform int msdf_effect = 0;
// How far the light reaches outside the letters, in local pixels. 0 fills only the inside
uniform float msdf_glow_width = 0.0;
uniform float msdf_glow_strength = 0.8;
uniform float msdf_effect_time = 0.0;

// x the distance range in atlas texels, y how far bold grows a letter in texels, z how far the outline reaches in local
// pixels, w how far the shadow spreads in local pixels
instance uniform vec4 msdf_shape = vec4(16.0, 2.24, 0.0, 0.0);
instance uniform vec4 msdf_outline_color = vec4(0.0, 0.0, 0.0, 1.0);
// How soft the shadow is, in local pixels
instance uniform float msdf_shadow_blur = 2.0;

varying vec4 zf_shape;
varying vec4 zf_outline_color;
varying float zf_shadow_blur;
// What the quad is (MSDF_KIND_...), and 1 for a bold letter
varying vec2 zf_kind;
varying vec2 zf_local;
// Godot multiplies the texture into COLOR before fragment() runs, so the colour of the letter is carried over on its own
varying vec4 zf_face;
#ifdef MSDF_SOFT_MASK
varying vec4 zf_coords;
#endif

// A colour as the viewport adds colours up: as it is, or as linear light with HDR 2D
vec3 msdf_light(vec3 c) {
	return msdf_half.r > 0.4 ? c : mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void vertex() {
	// u lies in 0..1, so the code is what is left when it is taken away
	float code = floor((UV.x + 0.5) * 0.5);
	UV.x -= 2.0 * code;
	float bold = step(4.5, code);
	float shifted = step(MSDF_BOLD_SHIFT * 0.5, min(VERTEX.x, VERTEX.y));
	float pictured = step(MSDF_BOLD_SHIFT * 0.5, min(VERTEX.x, -VERTEX.y));
	zf_kind = vec2(COLOR.a < 0.0 ? MSDF_KIND_SHADOW : code - 5.0 * bold + MSDF_KIND_BITMAP * pictured, max(bold, shifted));
	zf_shape = msdf_shape;
	zf_outline_color = vec4(msdf_light(msdf_outline_color.rgb), msdf_outline_color.a);
	zf_shadow_blur = msdf_shadow_blur;
	zf_local = VERTEX - shifted * MSDF_BOLD_SHIFT - pictured * MSDF_BITMAP_SHIFT;
	zf_face = vec4(COLOR.rgb, abs(COLOR.a));
#ifdef MSDF_SOFT_MASK
	zf_coords = zf_mask_vertex(VERTEX, MODEL_MATRIX);
#endif
}

// Godot bakes an MTSDF: three channels whose median keeps corners square however far a letter is enlarged, and a fourth
// that holds the plain distance. The edge of the letter comes from the three alone. The plain distance is smooth, and a
// texture lookup rounds its corners off to about one texel, so it is only used further out (msdf_outer_distance).
float msdf_median(vec4 s) {
	return max(min(s.r, s.g), min(max(s.r, s.g), s.b));
}

// Away from the edge the three channels leave spikes at sharp corners. Outlines, shadows and glows take the smaller of the
// median and the plain distance, which is also what Godot's own outlines do.
float msdf_outer_distance(vec4 s) {
	return min(msdf_median(s), s.a);
}

// Lays one colour over another, both with ordinary (not premultiplied) alpha
vec4 msdf_over(vec4 top, vec4 under) {
	float a = top.a + under.a * (1.0 - top.a);
	if (a <= 1e-5) {
		return vec4(0.0);
	}
	return vec4((top.rgb * top.a + under.rgb * under.a * (1.0 - top.a)) / a, a);
}

// Green, blue and violet bands that drift slowly
vec3 msdf_aurora(vec2 p, float t) {
	float w = p.x * 0.012 + p.y * 0.004 + t * 0.35;
	float band = sin(w) * 0.5 + 0.5;
	float band2 = sin(w * 1.7 + 1.3) * 0.5 + 0.5;
	vec3 green = vec3(0.24, 1.0, 0.63);
	vec3 blue = vec3(0.25, 0.63, 1.0);
	vec3 violet = vec3(0.70, 0.40, 1.0);
	vec3 c = mix(green, blue, band);
	c = mix(c, violet, band2 * 0.55);
	// the light is of uneven height
	c *= 0.85 + 0.35 * (sin(p.x * 0.03 - t * 0.9) * 0.5 + 0.5);
	return c;
}

// A projection: scan lines, shifting colours, a slight flicker
vec3 msdf_hologram(vec2 p, float t) {
	float scan = sin(p.y * 1.1 - t * 6.0) * 0.5 + 0.5;
	float shift = sin(p.x * 0.02 + t * 1.1) * 0.5 + 0.5;
	vec3 c = mix(vec3(0.35, 0.95, 1.0), vec3(0.55, 0.65, 1.0), shift);
	c *= 0.72 + 0.4 * scan;
	float flicker = 0.93 + 0.07 * sin(t * 37.0) * sin(t * 11.0);
	return c * flicker;
}

vec3 msdf_effect_color(vec2 p, float t) {
	if (msdf_effect == 1) {
		return msdf_light(msdf_aurora(p, t));
	}
	if (msdf_effect == 2) {
		return msdf_light(msdf_hologram(p, t));
	}
	return vec3(1.0);
}

void fragment() {
	float kind = zf_kind.x;
	vec4 sampled = texture(TEXTURE, UV);
	// Local pixels per texel of the atlas. Across a quad both the place and the atlas coordinate are linear, so the ratio of
	// the areas they sweep over one screen pixel is exact; it follows <size=...>, slanted letters and fallback fonts alike.
	vec2 texel = UV * vec2(textureSize(TEXTURE, 0));
	vec2 tx = dFdx(texel);
	vec2 ty = dFdy(texel);
	vec2 lx = dFdx(zf_local);
	vec2 ly = dFdy(zf_local);
	float per_texel = sqrt(abs(lx.x * ly.y - lx.y * ly.x) / max(abs(tx.x * ty.y - tx.y * ty.x), 1e-12));
	// The whole distance range in local pixels; the effects can reach half of it outside the edge
	float range_local = zf_shape.x * per_texel;
	float reach = range_local * 0.5;
	float bold = zf_kind.y * zf_shape.y * per_texel;
	// Signed distance to the edge of the letter, in local pixels, positive inside
	float sd = (msdf_median(sampled) - 0.5) * range_local;
	// The same for outlines, shadows and glows, which reach further out
	float sd_out = (msdf_outer_distance(sampled) - 0.5) * range_local;
	// One pixel of the screen, in the same units, whatever the node is scaled or rotated to. The length of the gradient,
	// not fwidth: fwidth is |dFdx| + |dFdy|, which is one pixel across an upright edge but 1.41 across a diagonal one, so
	// curves and slopes would fade over half a pixel more than they should and the text would look soft. This is what the
	// soft mask shaders use as well.
	float aa = max(length(vec2(dFdx(sd), dFdy(sd))), 1e-4);
	float aa_out = max(length(vec2(dFdx(sd_out), dFdy(sd_out))), 1e-4);

	vec4 result;
	if (kind > 3.5) {
		// A letter from a font that is not a distance field (a fallback Godot had to rasterise)
		result = sampled * zf_face;
	} else if (kind > 2.5) {
		result = zf_face;
	} else if (kind > 1.5) {
		result = texture(msdf_sprites, UV) * zf_face;
	} else if (kind > 0.5) {
		// A shadow: the letter again, spread and blurred. Past the range the field is flat, so the spread stops short of it
		float spread = min(zf_shape.w, max(reach - 0.01, 0.0)) + bold;
		float a = clamp((sd_out + spread) / (aa_out + zf_shadow_blur) + 0.5, 0.0, 1.0);
		result = vec4(zf_face.rgb, zf_face.a * a);
	} else {
		// Bold grows the letter: the edge is moved outwards, out of the one baked font
		float outline = min(zf_shape.z, max(reach - bold - 0.01, 0.0));
		float face = clamp((sd + bold) / aa + 0.5, 0.0, 1.0);
		float outer = clamp((sd_out + bold + outline) / aa_out + 0.5, 0.0, 1.0);
		// The outline fades with the face, and with the node's modulate, which Godot has put in the face's alpha
		float outline_alpha = outline > 0.0 ? zf_outline_color.a * zf_face.a : 0.0;
		vec4 colour = zf_face;
		if (msdf_effect > 0) {
			colour.rgb *= msdf_effect_color(zf_local, msdf_effect_time);
		}
		result = msdf_over(vec4(colour.rgb, colour.a * face), vec4(zf_outline_color.rgb, outline_alpha * outer));
		if (msdf_effect > 0 && msdf_glow_width > 0.0) {
			// The light reaches outside the letters, under everything else
			float glow_reach = clamp((sd_out + bold + outline + msdf_glow_width) / (aa_out + msdf_glow_width), 0.0, 1.0);
			float glow = max(glow_reach - max(face, outer), 0.0) * msdf_glow_strength;
			vec3 light = msdf_effect_color(zf_local, msdf_effect_time);
			result = msdf_over(result, vec4(light, glow * zf_face.a));
		}
	}

#ifdef MSDF_SOFT_MASK
	result.a *= zf_mask_alpha(zf_coords);
#endif
	COLOR = result;
}

#endif
