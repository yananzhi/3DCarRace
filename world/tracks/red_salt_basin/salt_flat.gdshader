shader_type spatial;
render_mode diffuse_burley;

uniform bool fine_detail = true;
uniform bool shoulder = false;
uniform bool saltern = false;
uniform vec4 brine_tint : source_color = vec4(0.08, 0.32, 0.34, 1.0);
uniform vec3 sun_direction = vec3(-0.41, 0.46, -0.79);

varying vec3 world_position;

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
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0)), f.x), f.y);
}

float saline_cells(vec2 p) {
	vec2 cell = floor(p);
	vec2 local = fract(p);
	float best = 6.0;
	float runner_up = 6.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 offset = vec2(float(x), float(y));
			vec2 id = cell + offset;
			vec2 seed = vec2(hash21(id), hash21(id + 15.13)) * 0.66 + 0.17;
			vec2 delta = offset + seed - local;
			float d = dot(delta, delta);
			runner_up = min(runner_up, max(best, d));
			best = min(best, d);
		}
	}
	return 1.0 - smoothstep(0.020, 0.105, runner_up - best);
}

float basin(vec2 p, vec2 center, vec2 radii) {
	return (length((p - center) / radii) - 1.0) * min(radii.x, radii.y);
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_position.xz;
	float footprint = max(length(dFdx(p)), length(dFdy(p)));
	float wash = noise2(p * 0.031) * 0.55 + noise2(p * 0.109 + 12.2) * 0.30 + noise2(p * 0.007) * 0.15;
	float dust = hash21(floor(p * 6.4)) - 0.5;
	float grit = (dust * 0.11 + (noise2(p * 1.68) - 0.5) * 0.085)
		* (1.0 - smoothstep(0.04, 0.62, footprint));
	vec3 ochre = mix(vec3(0.16, 0.055, 0.032), vec3(0.33, 0.148, 0.081), wash);
	ochre *= 1.0 + grit * 0.74;
	vec3 surface = ochre;
	float wet = 0.0;
	if (!shoulder) {
		vec2 q = p + (vec2(noise2(p * 0.012), noise2(p * 0.014 + 7.0)) - 0.5) * 46.0;
		float shoreline = basin(q, vec2(564.0, -58.0), vec2(524.0, 166.0));
		shoreline = min(shoreline, basin(q, vec2(335.0, 291.0), vec2(249.0, 155.0)));
		shoreline = min(shoreline, basin(q, vec2(1000.0, 255.0), vec2(155.0, 133.0)));
		shoreline = min(shoreline, basin(q, vec2(122.0, 897.0), vec2(370.0, 69.0)));
		shoreline += (wash - 0.48) * 7.0;
		float edge = max(0.46, footprint * 0.48);
		float crust = (1.0 - smoothstep(13.0, 57.0, shoreline + (wash - 0.52) * 26.0))
			* smoothstep(-1.0, 6.0, shoreline);
		vec3 gypsum = mix(vec3(0.46, 0.53, 0.48), vec3(0.66, 0.68, 0.59), wash);
		if (fine_detail && crust > 0.08 && footprint < 0.9) {
			float cracks = saline_cells(p * 0.66 + vec2(wash) * 0.25);
			gypsum *= 1.0 - cracks * 0.17 * (1.0 - smoothstep(0.10, 0.88, footprint));
		}
		float lamina = cos(shoreline * 0.64 + wash * 9.0) * (1.0 - smoothstep(0.35, 2.0, footprint));
		gypsum *= 1.0 + grit * 0.85 + exp(-abs(shoreline - 8.0) * 0.16) * lamina * 0.043;
		surface = mix(ochre, gypsum, crust);
		wet = saltern ? 1.0 : 1.0 - smoothstep(-edge, edge, shoreline);
		if (wet > 0.0) {
			float depths = saltern ? 0.74 : smoothstep(-2.0, -42.0, shoreline);
			float streak = noise2(p * vec2(0.175, 0.062)) * 0.54 + noise2(p * vec2(0.035, 0.015)) * 0.62;
			float ripples = sin(dot(p, vec2(1.95, 0.71)) + noise2(p * 0.12) * 6.4);
			ripples *= 1.0 - smoothstep(0.12, 1.35, footprint);
			vec3 shallow = mix(vec3(0.29, 0.48, 0.46), vec3(0.49, 0.65, 0.57), streak * 0.45);
			vec3 water = mix(shallow, brine_tint.rgb * (0.87 + streak * 0.20), depths);
			vec3 eye = normalize(CAMERA_POSITION_WORLD - world_position);
			float sky_glaze = pow(1.0 - clamp(eye.y, 0.0, 1.0), 4.4);
			float gleam = pow(max(0.0, dot(reflect(-sun_direction, vec3(0.0, 1.0, 0.0)), eye)), 24.0);
			water = mix(water, vec3(0.53, 0.66, 0.71), sky_glaze * 0.28);
			water += vec3(0.10, 0.09, 0.06) * gleam * (0.76 + ripples * 0.24);
			water *= 1.0 + ripples * 0.022;
			surface = mix(surface, water, wet);
		}
	}
	ALBEDO = surface;
	ROUGHNESS = mix(0.96, 0.49, wet);
	SPECULAR = mix(0.11, 0.18, wet);
}
