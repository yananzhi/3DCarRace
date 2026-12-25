shader_type spatial;
render_mode cull_disabled, diffuse_lambert;

void fragment() {
	// Folded W-beam with lapped panel seams. UV.x spans the height of the beam.
	float folded = sin(UV.x * 12.566 - 1.75);
	float panel = abs(fract(UV.y * 0.20) - 0.5);
	float joint = smoothstep(0.485, 0.499, panel);
	float side = step(0.01, UV2.x);
	float light = mix(0.90, 0.74 + 0.24 * folded - 0.21 * joint, side);
	ALBEDO = COLOR.rgb * light;
	METALLIC = 0.32;
	SPECULAR = 0.28;
	ROUGHNESS = 0.59;
}
