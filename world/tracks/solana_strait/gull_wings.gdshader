shader_type spatial;
render_mode unshaded, cull_disabled;

void vertex() {
	float spread = max(abs(VERTEX.x) - 0.11, 0.0);
	float angle = (INSTANCE_CUSTOM.r * 2.0 - 1.0) * (0.58 + spread * 0.68);
	VERTEX.y += sin(angle) * spread;
	VERTEX.x -= sign(VERTEX.x) * (1.0 - cos(angle)) * spread;
}

void fragment() {
	ALBEDO = COLOR.rgb * (FRONT_FACING ? 1.0 : 0.87);
}
