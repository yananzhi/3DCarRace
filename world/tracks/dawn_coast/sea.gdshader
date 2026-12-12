shader_type spatial;
render_mode unshaded, fog_disabled;

uniform sampler2D ripples : repeat_enable, filter_linear_mipmap;
uniform vec3 sun_direction;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world.xz;
	float t = TIME * 0.64;
	float reach = length(CAMERA_POSITION_WORLD - world);
	vec3 eye = normalize(CAMERA_POSITION_WORLD - world);
	vec2 warp = 1.8 * sin(p.yx * 0.033 + t * 0.35) + 2.4 * sin(p * 0.017);
	vec2 n1 = texture(ripples, (p + warp) * 0.026 + vec2(t * 0.017, t * 0.008)).rg - 0.5;
	vec2 n2 = texture(ripples, (p.yx - warp) * vec2(-0.082, 0.064) + vec2(t * 0.025, -t * 0.016)).rg - 0.5;
	float depth = max(UV.x, 0.0);
	float swell = sin(depth * 0.31 + p.x * 0.019 + 1.35 * sin(p.x * 0.028) + t * 2.15);
	vec2 slopes = n1 * 0.65 + n2 * 0.29 + vec2(0.035, 0.079) * swell;
	vec3 normal = normalize(vec3(slopes.x, 1.0, slopes.y));
	vec3 water = mix(vec3(0.34, 0.67, 0.64), vec3(0.075, 0.48, 0.54), smoothstep(1.0, 47.0, depth));
	water = mix(water, vec3(0.095, 0.385, 0.53), smoothstep(45.0, 185.0, depth));
	water *= 0.94 + 0.27 * slopes.y;
	float fresnel = pow(1.0 - max(dot(eye, normal), 0.0), 3.0);
	water = mix(water, vec3(0.44, 0.65, 0.74), fresnel * 0.53);
	float shine = max(dot(normal, normalize(eye + sun_direction)), 0.0);
	water += vec3(1.0, 0.88, 0.65) * (1.3 * pow(shine, 197.0) + 0.17 * pow(shine, 26.0));
	float curl = swell + n1.x * 0.85 + n2.x * 0.17;
	float seafoam = smoothstep(0.80, 1.08, curl) * (1.0 - smoothstep(3.0, 48.0, depth));
	float wash = 1.0 - smoothstep(0.0, 2.6, abs(UV.x - 2.1 - 1.15 * sin(p.x * 0.17 + t)));
	float broken = smoothstep(-0.34, 0.16, n1.y + n2.x + 0.18 * sin(p.x * 0.11));
	water = mix(water, vec3(0.88, 0.94, 0.89), max(wash * 0.83, seafoam) * (0.43 + 0.57 * broken));
	ALBEDO = mix(water, vec3(0.51, 0.66, 0.73), smoothstep(460.0, 1430.0, reach));
}
