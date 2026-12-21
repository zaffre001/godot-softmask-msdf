// The body of the shader MsdfText draws with. msdf_materials.gd puts the shader together at run time, so that the soft mask is
// included only when that addon is in the project:
//
//   shader_type canvas_item;
//   #include ".../soft_mask.gdshaderinc"     only when the addon is there
//   #define MSDF_SOFT_MASK                   only when the addon is there
//   #include ".../msdf_text.gdshaderinc"
//
// Everything a letter needs beside its colour rides in the mesh, so letters in one font with different outlines, sizes and
// shadows all draw in one call.
//   COLOR     the colour of the face (of the shadow for a shadow quad)
//   UV        where the letter is in the atlas
//   CUSTOM0   x distance range in local pixels, y how far the outline reaches (the spread for a shadow), z what the quad is,
//             w how much bold grows the letter (the blur for a shadow)
//   CUSTOM1   the colour of the outline
#ifndef ZF_MSDF_TEXT_INCLUDED
#define ZF_MSDF_TEXT_INCLUDED

// What a quad is
#define MSDF_KIND_GLYPH 0.0
#define MSDF_KIND_SHADOW 1.0
#define MSDF_KIND_SPRITE 2.0
#define MSDF_KIND_SOLID 3.0

// Pictures in the text. One copy of the material per sheet, so the pictures go in the batch of the text
uniform sampler2D msdf_sprites : filter_linear_mipmap, repeat_disable, hint_default_white;
// 0 none, 1 aurora, 2 hologram
uniform int msdf_effect = 0;
// How far the light reaches outside the letters, in local pixels. 0 fills only the inside
uniform float msdf_glow_width = 0.0;
uniform float msdf_glow_strength = 0.8;
uniform float msdf_effect_time = 0.0;

varying vec4 zf_style;
varying vec4 zf_outline_color;
varying vec2 zf_local;
// Godot multiplies the texture into COLOR before fragment() runs, so the colour of the letter is carried over on its own
varying vec4 zf_face;
#ifdef MSDF_SOFT_MASK
varying vec4 zf_coords;
#endif

void vertex() {
	zf_style = CUSTOM0;
	zf_outline_color = CUSTOM1;
	zf_local = VERTEX;
	zf_face = COLOR;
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
		return msdf_aurora(p, t);
	}
	if (msdf_effect == 2) {
		return msdf_hologram(p, t);
	}
	return vec3(1.0);
}

void fragment() {
	float kind = zf_style.z;
	vec4 sampled = texture(TEXTURE, UV);
	// Signed distance to the edge of the letter, in local pixels, positive inside
	float sd = (msdf_median(sampled) - 0.5) * zf_style.x;
	// The same for outlines, shadows and glows, which reach further out
	float sd_out = (msdf_outer_distance(sampled) - 0.5) * zf_style.x;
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
		// A shadow: the letter again, spread and blurred
		float a = clamp((sd_out + zf_style.y) / (aa_out + zf_style.w) + 0.5, 0.0, 1.0);
		result = vec4(zf_face.rgb, zf_face.a * a);
	} else {
		// Bold grows the letter: the edge is moved outwards, out of the one baked font
		float face = clamp((sd + zf_style.w) / aa + 0.5, 0.0, 1.0);
		float outer = clamp((sd_out + zf_style.y) / aa_out + 0.5, 0.0, 1.0);
		vec4 colour = zf_face;
		if (msdf_effect > 0) {
			colour.rgb *= msdf_effect_color(zf_local, msdf_effect_time);
		}
		result = msdf_over(vec4(colour.rgb, colour.a * face), vec4(zf_outline_color.rgb, zf_outline_color.a * outer));
		if (msdf_effect > 0 && msdf_glow_width > 0.0) {
			// The light reaches outside the letters, under everything else
			float reach = clamp((sd_out + zf_style.y + msdf_glow_width) / (aa_out + msdf_glow_width), 0.0, 1.0);
			float glow = max(reach - max(face, outer), 0.0) * msdf_glow_strength;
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
