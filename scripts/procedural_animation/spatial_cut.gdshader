shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;
uniform vec4 plane = vec4(0.0, 0.0, 1.0, 0.0);
uniform vec4 paint : source_color = vec4(0.4, 0.7, 0.8, 1.0);
varying vec3 mesh_position;
void vertex() {
	mesh_position = VERTEX;
}
void fragment() {
	if (dot(mesh_position, plane.xyz) > plane.w) { discard; }
	ALBEDO = paint.rgb;
	ALPHA = paint.a;
	ROUGHNESS = 0.55;
}
