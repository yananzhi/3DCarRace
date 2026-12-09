shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D grain : source_color, filter_linear_mipmap, repeat_enable;
varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float large = texture(grain, world_xz * 0.037).r;
	float fine = texture(grain, world_xz * 0.26).g;
	ALBEDO = COLOR.rgb * (0.42 + large * 0.74 + fine * 0.20);
	ROUGHNESS = 0.98;
}
