// Blurs a picture mask into a small texture, one axis per pass. SoftMask bakes it once, and again only when the picture or the
// size changes, because the blur spreads past the edge of the picture and cannot be done in the mask shader itself.
shader_type canvas_item;
// The value is written straight into the target: with blending on it would be multiplied by its own alpha
render_mode unshaded, blend_disabled;

// The part of the source picture that holds the mask (uv)
uniform vec4 src_rect = vec4(0.0, 0.0, 1.0, 1.0);
// The part of the target that the source is drawn into (uv). Around it the blur fades to 0
uniform vec4 bounds = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec4 channel = vec4(0.0, 0.0, 0.0, 1.0);
// Direction of this pass in target uv, times one texel
uniform vec2 dir = vec2(1.0, 0.0);
// Standard deviation in texels of the target
uniform float sigma = 1.0;
// 0 reads the channel of the source picture, 1 reads the red channel of the previous pass
uniform float second_pass = 0.0;
uniform sampler2D source : filter_linear, repeat_disable;

float tap(vec2 uv) {
	if (second_pass > 0.5) {
		return texture(source, clamp(uv, vec2(0.0), vec2(1.0))).r;
	}
	// Outside the part that the picture covers there is nothing to mask
	if (any(lessThan(uv, bounds.xy)) || any(greaterThan(uv, bounds.zw))) {
		return 0.0;
	}
	vec2 t = (uv - bounds.xy) / max(bounds.zw - bounds.xy, vec2(1e-6));
	return dot(texture(source, src_rect.xy + t * (src_rect.zw - src_rect.xy)), channel);
}

void fragment() {
	float s = max(sigma, 1e-3);
	int radius = int(min(ceil(s * 3.0), 24.0));
	float sum = tap(UV);
	float weight = 1.0;
	for (int i = 1; i <= 24; i++) {
		if (i > radius) {
			break;
		}
		float w = exp(-0.5 * float(i) * float(i) / (s * s));
		sum += w * (tap(UV + dir * float(i)) + tap(UV - dir * float(i)));
		weight += 2.0 * w;
	}
	float v = sum / weight;
	COLOR = vec4(v, v, v, v);
}
