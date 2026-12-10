shader_type spatial;
render_mode unshaded, fog_disabled;

uniform sampler2D wind_map : repeat_enable, filter_linear_mipmap;
uniform sampler2D shoals : repeat_disable, filter_linear;
uniform vec3 sun_direction;
// Capsule ends in world XZ. The two covered landfalls contain dry road below sea level.
uniform vec4 entry_cut;
uniform vec4 exit_cut;
uniform vec4 deep : source_color = vec4(0.016, 0.32, 0.57, 1.0);
uniform vec4 lagoon : source_color = vec4(0.035, 0.73, 0.73, 1.0);
uniform vec4 reef : source_color = vec4(0.39, 0.87, 0.78, 1.0);
uniform vec4 horizon : source_color = vec4(0.20, 0.56, 0.72, 1.0);
varying vec3 place;

float distance_to_cut(vec2 p, vec4 line) {
	vec2 v = line.zw - line.xy;
	return length(p - line.xy - v * clamp(dot(p - line.xy, v) / dot(v, v), 0.0, 1.0));
}

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = place.xz;
	if (min(distance_to_cut(p, entry_cut), distance_to_cut(p, exit_cut)) < 14.6) {
		discard;
	}
	vec3 eye = normalize(CAMERA_POSITION_WORLD - place);
	float reach = length(CAMERA_POSITION_WORLD - place);
	float t = TIME * 0.55;
	vec2 current = 2.8 * sin(p.yx * 0.028 + sin(p * 0.014)) + 1.3 * sin(p * 0.058);
	vec2 chop = texture(wind_map, (p + current) * 0.021 + vec2(t * 0.018, -t * 0.009)).rg - 0.5;
	vec2 cross_sea = texture(wind_map, (p.yx - current) * vec2(-0.057, 0.070) + vec2(t * 0.023, t * 0.012)).rg - 0.5;
	float swell = 0.52 * sin(dot(p + current, vec2(0.18, 0.09)) + t * 1.9 + 1.6 * sin(p.y * 0.046 - t * 0.64))
		+ 0.30 * sin(dot(p - current, vec2(0.081, -0.143)) - t * 1.25)
		+ 0.18 * cos(dot(p, vec2(-0.069, 0.062)) + t);
	vec2 slope = chop * 0.62 + cross_sea * 0.28 + vec2(0.054, 0.036) * swell;
	vec3 normal = normalize(vec3(slope.x, 1.0, slope.y));
	vec2 chart = texture(shoals, p / 1800.0 + 0.5).rg;
	float depth = clamp(chart.r + 0.10 * sin(p.x * 0.020 + sin(p.y * 0.047)) + 0.07 * sin(p.y * 0.031), 0.0, 1.0);
	vec3 water = mix(deep.rgb, lagoon.rgb, smoothstep(0.0, 0.82, depth));
	water = mix(water, reef.rgb, smoothstep(0.72, 1.0, depth));
	water *= 1.0 - chart.g * 0.35;
	float fresnel = pow(1.0 - clamp(dot(normal, eye), 0.0, 1.0), 3.0);
	water = mix(water, vec3(0.28, 0.64, 0.83), fresnel * 0.59);
	water *= 1.0 + slope.x * 0.48 + swell * 0.021;
	vec3 halfway = normalize(eye + sun_direction);
	float shine = max(dot(normal, halfway), 0.0);
	float glitter = (pow(shine, 205.0) * 1.53 + pow(shine, 29.0) * 0.13) * (1.0 - chart.g * 0.77);
	// Wind-torn whitecaps are sparse and fade before becoming single-pixel noise.
	float crest = smoothstep(0.20, 0.49, chop.x + cross_sea.y * 0.38) * smoothstep(0.46, 0.84, swell);
	water += vec3(0.75, 0.93, 0.93) * crest * (1.0 - smoothstep(110.0, 460.0, reach)) * 0.55;
	water += vec3(1.0, 0.95, 0.76) * glitter;
	vec3 distant = mix(vec3(0.47, 0.67, 0.77), horizon.rgb, smoothstep(0.0, 0.066, eye.y));
	ALBEDO = mix(water, distant, smoothstep(350.0, 1430.0, reach));
}
