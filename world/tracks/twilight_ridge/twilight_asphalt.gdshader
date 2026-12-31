shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://world/tracks/twilight_ridge/twilight_contact.gdshaderinc"

varying vec2 world_position;

float hash21(vec2 p) {
	p = fract(p * vec2(0.1031, 0.11369));
	p += dot(p, p.yx + 19.19);
	return fract((p.x + p.y) * p.x);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
			   mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float footprint = max(length(dFdx(world_position)), length(dFdy(world_position)));
	float near_detail = 1.0 - smoothstep(0.025, 0.14, footprint);
	vec2 aggregate_cell = floor(world_position * 44.0);
	float chips = hash21(aggregate_cell) - 0.5;
	float grain = (noise2(world_position * 10.0) - 0.5) * near_detail
		+ chips * (1.0 - smoothstep(0.008, 0.04, footprint));
	float patches = noise2(world_position * 0.29) - 0.5;
	float weather = noise2(world_position * 0.063 + 21.6);
	// UV.y is station in metres. Lane pitch follows the merge painted on the road.
	float station = UV.y;
	float taper = smoothstep(399.0, 481.0, station) * (1.0 - smoothstep(638.0, 714.0, station));
	float pitch = mix(0.2, 0.25, taper);
	float lateral = min(UV.x, 1.0 - UV.x) * mix(19.0, 15.4, taper);
	float lane = UV.x / pitch;
	float wander = 0.024 * sin(station * 0.12) + 0.009 * patches;
	float tracks = abs(fract(lane + wander) - 0.5) - 0.216;
	float rubber = exp(-tracks * tracks * 133.0) * (0.56 + 0.44 * weather);
	float braking = smoothstep(415.0, 515.0, station) * (1.0 - smoothstep(549.0, 590.0, station));
	float repair = abs(fract(lane + 0.028 * patches + 0.013 * grain) - 0.5);
	float tar = (1.0 - smoothstep(0.002, 0.014 + footprint * 0.1, repair))
		* smoothstep(0.52, 0.73, weather) * (1.0 - smoothstep(0.07, 0.23, footprint));
	float dust = 1.0 - smoothstep(0.02, 0.63 + 0.70 * weather, lateral + 0.47 * patches + grain * 0.16);
	float value = 1.0 + grain * 0.37 + patches * 0.17 + (weather - 0.5) * 0.13
		- rubber * (0.11 + braking * 0.17) - tar * 0.32;
	ALBEDO = mix(vec3(0.135, 0.145, 0.164), vec3(0.27, 0.196, 0.145), dust * 0.62) * value;
	// The track is level; orient small aggregate facets in world space without tangents.
	vec2 slope = vec2(chips, hash21(aggregate_cell + 73.2) - 0.5) * (0.14 * near_detail);
	NORMAL = normalize(mat3(VIEW_MATRIX) * vec3(slope.x, 1.0, slope.y));
	ROUGHNESS = clamp(0.87 + grain * 0.10 - rubber * 0.14 - tar * 0.21 + dust * 0.09, 0.48, 1.0);
	SPECULAR = 0.23;
	shade_ground(world_position, VERTEX, ALBEDO, EMISSION);
}
