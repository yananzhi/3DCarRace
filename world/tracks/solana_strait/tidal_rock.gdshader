shader_type spatial;
// Cliff Side stone texture: https://polyhaven.com/a/cliff_side (CC0).
render_mode specular_schlick_ggx, diffuse_lambert;

uniform sampler2D rock_face : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec3 place;
varying vec3 slope;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	slope = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 weights = pow(abs(slope), vec3(4.0));
	weights /= max(dot(weights, vec3(1.0)), 0.001);
	vec3 uv = place * 0.088;
	vec3 stone = texture(rock_face, uv.zy).rgb * weights.x
		+ texture(rock_face, uv.xz).rgb * weights.y + texture(rock_face, uv.xy).rgb * weights.z;
	vec3 pattern = texture(grain, place.xz * 0.021 + place.y * vec2(0.013, 0.029)).rgb;
	float seams = pattern.b;
	float ledge = smoothstep(0.26, 0.85, normalize(slope).y) * smoothstep(0.22, 0.70, seams + 0.22 * pattern.r);
	float dry = smoothstep(0.8, 4.3, place.y + seams * 1.7);
	// Preserve the photographed fissures, with a grey-green weathering palette.
	float relief = dot(stone, vec3(0.30, 0.59, 0.11));
	vec3 granite = mix(vec3(0.255,0.327,0.322), vec3(0.453,0.457,0.395), seams);
	granite *= (0.63 + relief * 1.15) * (0.75 + 0.25 * COLOR.g);
	vec3 moss = mix(vec3(0.19,0.30,0.205), vec3(0.37,0.43,0.25), pattern.g);
	granite = mix(granite, moss * (0.82 + 0.36 * relief), ledge * dry * 0.82);
	ALBEDO = granite * mix(vec3(0.43, 0.56, 0.58), vec3(1.0), dry);
	ROUGHNESS = mix(0.34, 0.95, dry);
}
