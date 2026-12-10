shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D grain : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec2 ground_uv = world_pos.xz;
	vec3 normal = normalize(world_normal);
	float steep = 1.0 - smoothstep(0.35, 0.80, normal.y);
	float broad = texture(grain, ground_uv * 0.022).r;
	float fine = texture(grain, ground_uv * 0.19).g;
	float chips = texture(grain, ground_uv * 0.92).r;
	vec2 strata_uv = vec2(world_pos.x * 0.42 + world_pos.z * 0.24, world_pos.y);
	float warp = texture(grain, strata_uv * vec2(0.12, 0.18)).g;
	float stone = texture(grain, strata_uv * vec2(0.24, 0.46)).r;
	float fractures = texture(grain, strata_uv * vec2(1.08, 0.59) + warp * 0.28).g;
	float strata = world_pos.y * 1.16 + 0.31 * strata_uv.x + warp * 1.76 + stone * 0.46;
	float seam = (1.0 - smoothstep(0.025, 0.17 + fwidth(strata), abs(fract(strata) - 0.34))) *
		smoothstep(0.25, 0.68, fractures);
	float moss = smoothstep(0.56, 0.71, stone * 0.72 + fine * 0.28);
	vec3 loam = COLOR.rgb * (0.50 + broad * 0.53 + fine * 0.42 + chips * 0.23);
	vec3 rock = COLOR.rgb * (0.47 + stone * 0.68 + fractures * 0.24 - seam * 0.45);
	rock = mix(rock, rock * vec3(0.63, 0.87, 0.55), moss * 0.63);
	ALBEDO = mix(loam, rock, steep);

	float relief = mix(fine * 0.026 + chips * 0.014, stone * 0.14 + fractures * 0.038 - seam * 0.047, steep);
	vec3 px = dFdx(VERTEX);
	vec3 py = dFdy(VERTEX);
	vec3 sx = cross(py, NORMAL);
	vec3 sy = cross(NORMAL, px);
	float det = dot(px, sx);
	vec3 gradient = sign(det) * (dFdx(relief) * sx + dFdy(relief) * sy);
	float close_up = 1.0 - smoothstep(35.0, 118.0, length(VERTEX));
	NORMAL = normalize(max(abs(det), 0.000001) * NORMAL - close_up * gradient);
	ROUGHNESS = 0.97;
}
