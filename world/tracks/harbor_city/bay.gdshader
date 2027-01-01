shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

uniform sampler2D cloud_bank : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 sun_direction;

varying vec3 outward;
varying vec3 position;
varying vec2 seed;

void vertex() {
	outward = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	seed = floor(MODEL_MATRIX[3].xz);
}

float room(vec2 p) {
	return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

// Same azimuth and cloud altitude as the background. Below the horizon
// the windows pick up a darker band representing the opposite promenade.
vec3 sky_reflection(vec3 ray) {
	float altitude = asin(clamp(ray.y, 0.0, 1.0));
	float azimuth = atan(ray.z, ray.x) - atan(sun_direction.z, sun_direction.x);
	float sun_alt = asin(sun_direction.y);
	float lift = (radians(49.5) - sun_alt) / sin(2.0 * sun_alt);
	float angle = altitude + lift * sin(2.0 * altitude);
	vec2 uv = vec2(azimuth / TAU + 0.599, clamp(1.0 - angle * (2.0 / PI), 0.001, 0.999));
	vec3 clouds = textureLod(cloud_bank, uv, 2.6).rgb;
	return mix(vec3(0.09, 0.19, 0.24), clouds, smoothstep(-0.04, 0.24, ray.y));
}

void fragment() {
	// GLTF vertex colours are linear. Compatibility shades in display space.
	vec3 finish = OUTPUT_IS_SRGB ? sqrt(COLOR.rgb) : COLOR.rgb;
	vec2 aa = clamp(fwidth(UV), vec2(0.001), vec2(0.22));
	float contact = mix(0.66, 1.0, smoothstep(0.0, 1.5, position.y));
	// Leave headroom on the sun-facing porcelain and silver roof edges.
	float pearl = smoothstep(0.62, 0.96, finish.g);
	float exposure = smoothstep(0.12, 0.85, dot(outward, sun_direction));
	ALBEDO = finish * (1.0 - (0.20 + 0.16 * exposure) * pearl) * contact;
	ROUGHNESS = 0.55;
	SPECULAR = 0.14;
	if (UV.x >= -0.25 && UV.y < -1.0) {
		vec2 door = UV + vec2(0.0, 3.0);
		float slat = smoothstep(0.0, 0.12 + aa.y * 6.0, fract(door.y * 6.0));
		float light = (1.0 - smoothstep(0.035, 0.05 + aa.y, abs(door.y - 0.59)))
				* (1.0 - smoothstep(0.33, 0.4, abs(fract(door.x * 4.0) - 0.5)));
		ALBEDO = mix(vec3(0.36, 0.48, 0.52) * (0.55 + 0.45 * slat), finish, light) * contact;
	} else if (UV.x >= -0.25) {
		vec3 eye = mat3(INV_VIEW_MATRIX) * VIEW;
		vec3 ray = reflect(-eye, normalize(outward));
		vec2 pane = fract(UV);
		vec2 edge = min(pane, 1.0 - pane);
		vec2 frame = smoothstep(vec2(0.013, 0.034) - aa, vec2(0.022, 0.05) + aa, edge);
		float detail = 1.0 - smoothstep(0.08, 0.22, max(aa.x, aa.y));
		float bar = (1.0 - smoothstep(0.006, 0.011 + aa.x, abs(pane.x - 0.5))) * detail;
		float panel = mix(0.89, frame.x * frame.y * (1.0 - 0.65 * bar), detail);
		float blind = room(floor(UV) + seed);
		float shade = smoothstep(0.6 + 0.3 * blind, 0.62 + 0.3 * blind + aa.y, pane.y);
		vec3 glass = finish * (0.55 + 0.19 * blind * detail);
		glass += vec3(0.19, 0.17, 0.13) * step(0.57, blind) * shade * detail;
		float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float reflection = 0.38 + 0.32 * pow(1.0 - facing, 3.0);
		ALBEDO = mix(vec3(0.10, 0.22, 0.26), glass, panel) * contact;
		EMISSION = sky_reflection(ray) * reflection * panel * contact;
		ROUGHNESS = 0.28;
		SPECULAR = 0.12;
	}
}
