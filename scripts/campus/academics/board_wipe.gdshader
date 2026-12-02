shader_type canvas_item;
// Mask already-cached ink within the eraser footprint. Nothing is rebuilt
// as the teacher sweeps; the host clock determines the same mask on peers.
uniform vec2 object_origin;
uniform vec4 wipe_bounds;
uniform vec3 wipe_edge;
uniform bool reverse_wipe;
varying vec2 ink_pixel;
void vertex() {
	ink_pixel = VERTEX + object_origin;
}
void fragment() {
	bool inside = ink_pixel.x >= wipe_bounds.x && ink_pixel.x <= wipe_bounds.z && ink_pixel.y >= wipe_bounds.y && ink_pixel.y <= wipe_bounds.w;
	bool swept = ink_pixel.y < wipe_edge.x || (ink_pixel.y <= wipe_edge.y && (reverse_wipe ? ink_pixel.x >= wipe_edge.z : ink_pixel.x <= wipe_edge.z));
	if (inside && swept) {
		discard;
	}
}
