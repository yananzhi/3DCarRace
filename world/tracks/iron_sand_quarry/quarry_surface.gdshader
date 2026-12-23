shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform bool runoff = false;
uniform bool fine_grain = true;
uniform vec4 fines : source_color = vec4(0.12, 0.095, 0.092, 1.0);
uniform vec4 magnetite : source_color = vec4(0.055, 0.065, 0.080, 1.0);
uniform vec4 hematite : source_color = vec4(0.255, 0.103, 0.076, 1.0);
uniform vec4 berm : source_color = vec4(0.32, 0.162, 0.105, 1.0);
varying vec3 world_point;
varying float face_up;

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.11369));
	p += dot(p, p.yx + 19.19);
	return fract((p.x + p.y) * p.x);
}

float noise2(vec2 p) {
	vec2 cell = floor(p);
	vec2 at = fract(p);
	at = at * at * (3.0 - 2.0 * at);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), at.x),
		mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), at.x), at.y);
}

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face_up = abs(normalize(MODEL_NORMAL_MATRIX * NORMAL).y);
}

void fragment() {
	vec2 p = world_point.xz;
	float wash = noise2(p * 0.015 + vec2(16.4, 0.0));
	float patches = noise2(p * 0.14);
	float lod = length(fwidth(p));
	float scree = noise2(p * 1.14 + vec2(world_point.y * 1.17, 0.0)) - 0.5;
	scree *= 1.0 - smoothstep(0.22, 1.45, lod);
	float dust = 0.0;
	if (fine_grain) {
		dust = (hash(floor(p * 10.0)) - 0.5) * (1.0 - smoothstep(0.06, 0.25, lod));
	}
	float cut = smoothstep(0.07, 0.49, 1.0 - face_up);
	float seam_y = world_point.y + p.x * 0.027 - p.y * 0.018 + wash * 5.0;
	float vein = fract(seam_y * 0.23 + 0.14 * patches);
	float oxide = smoothstep(0.05, 0.24, vein) * (1.0 - smoothstep(0.50, 0.68, vein));
	vec3 face = mix(magnetite.rgb, hematite.rgb, oxide * (0.58 + 0.42 * patches));
	vec3 terrace = mix(fines.rgb, hematite.rgb, smoothstep(0.31, 0.74, wash) * 0.55);
	vec3 color = mix(terrace, face, cut);
	if (runoff) {
		color = mix(berm.rgb, fines.rgb, smoothstep(0.20, 0.84, patches) * 0.40);
	}
	ALBEDO = color * (0.87 + 0.22 * patches + 0.24 * scree + 0.23 * dust);
	ROUGHNESS = 0.94;
	SPECULAR = 0.16;
}
