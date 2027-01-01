shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://world/tracks/harbor_city/harbor_ground.gdshaderinc"

varying vec2 street;

void vertex() {
	street = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float footprint = max(length(dFdx(street)), length(dFdy(street)));
	float close = 1.0 - smoothstep(0.014, 0.090, footprint);
	vec2 chip = floor(street * 38.0);
	float grit = (hash_cell(chip) - 0.5) * close;
	float patches = mottling(street * 0.38) - 0.5;
	float weather = mottling(street * 0.079);
	float grain = (mottling(street * 9.0) - 0.5) * (1.0 - smoothstep(0.035, 0.17, footprint));

	// Four painted lanes; wheel tracks are 1.62 m apart, even in the narrower dock section.
	float s = UV.y;
	float port = smoothstep(450.0, 570.0, s) * (1.0 - smoothstep(990.0, 1140.0, s));
	float lane = (fract(UV.x * 4.0) - 0.5) * UV2.x * 0.25;
	float drift = (weather - 0.5) * 0.38 + patches * 0.09;
	float wheel = abs(lane + drift) - 0.81;
	float brake = min(min(abs(s - 195.0), abs(s - 454.0)), min(abs(s - 668.0), abs(s - 985.0)));
	float load = 1.0 - smoothstep(4.0, 39.0, brake);
	float wear = exp(-wheel * wheel * 9.5) * (0.54 + weather * 0.46);
	float edge = min(UV.x, 1.0 - UV.x) * UV2.x;
	float gutter = 1.0 - smoothstep(0.0, 0.56 + weather * 0.9, edge + patches * 0.25);
	float joint = abs(lane + 0.94 + patches * 0.16 + grain * 0.025);
	float tar = (1.0 - smoothstep(0.012, 0.038 + footprint, joint)) * smoothstep(0.53, 0.69, weather)
			* (1.0 - smoothstep(0.04, 0.18, footprint));
	vec3 binder = mix(vec3(0.165, 0.18, 0.203), vec3(0.186, 0.181, 0.18), port);
	float value = 1.0 + patches * 0.22 + (weather - 0.5) * 0.16 + grain * 0.33 + grit * 0.39;
	value -= wear * (0.13 + load * 0.17) + tar * 0.30 + gutter * 0.13;
	vec3 base = binder * value;
	EMISSION = shade_street(street, -VERTEX.z, base);
	ALBEDO = base;
	vec2 slope = vec2(grit, (hash_cell(chip + 32.0) - 0.5) * close);
	NORMAL = normalize(mat3(VIEW_MATRIX) * vec3(slope.x * 0.13, 1.0, slope.y * 0.13));
	ROUGHNESS = clamp(0.86 - wear * 0.16 - tar * 0.21 + grain * 0.14, 0.48, 0.98);
	SPECULAR = 0.21;
}
