shader_type spatial;
render_mode diffuse_lambert;

uniform sampler2D asphalt : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D gravel : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D weather : repeat_enable, filter_linear_mipmap;
uniform vec4 paving : source_color;
uniform vec4 dust : source_color;
uniform bool shoulder;
uniform bool paint;

varying vec2 ground;

void vertex() {
	ground = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	// Work in world metres so the aggregate doesn't stretch around the inside of a hairpin.
	vec3 stains = texture(weather, ground * 0.011).rgb;
	float grit = texture(asphalt, ground * 0.265).r;
	if (shoulder) {
		float sand = texture(gravel, ground * 0.18).g;
		float tracks = texture(gravel, vec2(UV.x * 1.46, UV.y * 0.032)).r;
		float edge = min(UV.x, 1.0 - UV.x);
		float bank = smoothstep(0.0, 0.15, edge);
		ALBEDO = dust.rgb * (0.27 + sand * 1.26 + tracks * 0.47 + stains.b * 0.18)
			* mix(0.74, 1.0, bank);
		ROUGHNESS = 0.98;
		SPECULAR = 0.08;
	} else if (paint) {
		float intact = smoothstep(0.045, 0.32, grit);
		ALBEDO = mix(paving.rgb, COLOR.rgb, 0.43 + intact * 0.42 + (stains.b - 0.5) * 0.16);
		ROUGHNESS = 0.81;
		SPECULAR = 0.18;
	} else {
		float edge = min(UV.x, 1.0 - UV.x);
		float patches = texture(asphalt, ground.yx * vec2(-0.066, 0.063)).r;
		float joints = 1.0 - smoothstep(0.0, 0.009, abs(fract(UV.x * 2.0 + 0.5) - 0.5));
		float wander = (stains.r - 0.5) * 0.24;
		float lane = abs(fract(UV.x * 4.0 + wander) - 0.5);
		float path = 1.0 - smoothstep(0.018, 0.19, abs(lane - 0.21));
		float rubber = path * (0.34 + stains.g * 0.72);
		vec3 tar = paving.rgb * (0.49 + 0.80 * grit + 0.41 * patches + 0.16 * stains.b);
		tar *= 1.0 - 0.135 * rubber - 0.11 * joints;
		float sand = 1.0 - smoothstep(0.0, 0.049, edge + (grit - 0.34) * 0.045);
		ALBEDO = mix(tar, dust.rgb, sand * (0.10 + 0.29 * stains.r));
		ROUGHNESS = 0.91 - rubber * 0.17;
		SPECULAR = 0.19;
	}
}
