// The shader a SoftMask puts on the canvas items under it. It draws exactly what Godot's built-in canvas item shader draws,
// and then cuts the result to the shape of the mask.
shader_type canvas_item;

#include "res://addons/zaffre_soft_mask/shaders/soft_mask.gdshaderinc"

varying vec4 zf_coords;

void vertex() {
	zf_coords = zf_mask_vertex(VERTEX, MODEL_MATRIX);
}

void fragment() {
	// Godot has already multiplied the texture into COLOR by the time fragment() runs, so there is nothing to sample here
	COLOR.a *= zf_mask_alpha(zf_coords);
}
