shader_type spatial;
render_mode diffuse_burley, cull_disabled;
#include "res://world/tracks/twilight_ridge/twilight_contact.gdshaderinc"

uniform sampler2D relief : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D scree : filter_linear_mipmap, repeat_enable;
varying vec2 world_position;
varying vec3 earth_color;
varying float lowland;

float grain(vec2 p) {
	p = fract(p * vec2(0.1031, 0.11369));
	p += dot(p, p.yx + 19.19);
	return fract((p.x + p.y) * p.x);
}

void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_position = p.xz;
	lowland = 1.0 - smoothstep(0.0, 2.7, p.y);
	earth_color = COLOR.rgb;
}

void fragment() {
	vec2 p = world_position;
	float footprint = max(length(dFdx(p)), length(dFdy(p)));
	// Use the same swales as the terrain and the grass clusters. Darker runoff
	// channels leave a pale mineral crust along their margins.
	float wash = sin(p.y * 0.042 + p.x * 0.021 + 1.6 * sin(p.x / 68.0));
	float drift = sin(dot(p, vec2(0.27, -0.37)) + sin(p.y * 0.47));
	float channel = abs(wash + 0.06 * drift + 0.025 * sin(p.x * 1.3));
	float bed = (1.0 - smoothstep(0.02, 0.22, channel)) * lowland;
	float silt = (1.0 - smoothstep(0.03, 0.22, abs(channel - 0.30))) * lowland;
	vec3 earth = earth_color * (vec3(0.93, 0.91, 0.91) - vec3(0.14, 0.11, 0.06) * bed
		+ vec3(0.09, 0.10, 0.08) * silt);

	// The baked slope continues across triangle edges. Keep the road apron
	// and loose stones on their own normals rather than flattening them.
	float upland = 1.0 - lowland;
	vec2 uv = ((p + vec2(465.0, 542.0)) / 0.75 + 0.5) / vec2(1225.0, 913.0);
	vec3 relief_data = texture(relief, uv).rgb;
	vec2 slope = (relief_data.rg - 0.502) * 2.12;
	vec3 face = normalize(vec3(slope.x, 1.24, slope.y));
	NORMAL = normalize(mix(NORMAL, mat3(VIEW_MATRIX) * face, upland));
	float debris = texture(scree, p * 0.031 + 0.012 * drift).r;
	float outcrop = smoothstep(0.14, 0.68, length(slope) + (debris - 0.50) * 0.9);
	vec3 bank = mix(vec3(0.90, 0.91, 0.87), vec3(0.61, 0.62, 0.68), outcrop);
	// The normal already catches the low sun. Keep the baked light mainly in
	// the gullies so that the lit side of a ridge doesn't saturate twice.
	earth *= mix(vec3(1.0), bank * (0.68 + 0.49 * debris) * (0.49 + 0.50 * relief_data.b), upland);

	// Irregular pebbles with dark sockets. Suppress the small scales once
	// the pixel spans several grains, particularly at a grazing angle.
	vec2 cell = p * 5.2 + vec2(drift, 0.38 * sin(p.x * 2.6));
	float seed = grain(floor(cell));
	vec2 delta = fract(cell) - 0.34 - vec2(seed, fract(seed * 8.3)) * 0.32;
	float r2 = dot(delta, delta);
	float fade = 1.0 - smoothstep(0.035, 0.15, footprint);
	float scatter = smoothstep(0.72 - bed * 0.29, 0.97, seed) * fade;
	float chip = (1.0 - smoothstep(0.012, 0.056, r2)) * scatter;
	float socket = (1.0 - smoothstep(0.025, 0.11, r2)) * scatter;
	float grit = (grain(floor(p * 41.0)) - 0.5) * (1.0 - smoothstep(0.009, 0.046, footprint));
	float ripples = sin(dot(p, vec2(8.2, 5.7)) + 3.0 * drift)
		* (1.0 - smoothstep(0.12, 0.43, footprint)) * (1.0 - bed);
	ALBEDO = earth * (0.98 + 0.038 * drift + 0.029 * ripples + 0.36 * grit
		+ 0.52 * chip - 0.31 * socket);
	NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * vec3(delta.x, 0.0, delta.y) * (chip * 2.3));
	ROUGHNESS = 0.97 - 0.16 * chip;
	SPECULAR = 0.12;
	shade_ground(p, VERTEX, ALBEDO, EMISSION);
}
