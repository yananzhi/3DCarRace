shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform bool vortex = false;
uniform float flame_scale = 1.0;
uniform float phase;
uniform float nozzle_height;
uniform float power = 1.0;
uniform float reach = 1.0;
varying float flicker;

void vertex() {
	flicker = 1.0;
	if (vortex) {
		float flow = TIME * 36.0 - UV.y * 14.0;
		float ripple = sin(flow + UV.x * 6.28);
		VERTEX.xy *= 1.0 + ripple * 0.17 * UV.y;
		VERTEX.y += 0.07 * sin(flow * 0.58 + UV.x * 3.14) * UV.y * UV.y;
		float flutter = 0.105 * sin(TIME * 23.0) + 0.055 * sin(TIME * 59.0);
		VERTEX.z *= 1.0 + flutter * 0.13;
	} else {
		// Follow the 10.7 and 14.1 Hz pulses in the nitro jet sound.
		flicker = 1.0 + 0.065 * sin(TIME * 67.0 + phase) + 0.045 * sin(TIME * 89.0 - phase);
		vec2 p = UV * 2.0 - 1.0;
		if (UV2.x < 0.5) {
			// Rotate around the exhaust axis, keeping the root fixed in the pipe.
			vec3 eye = (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz) * mat3(MODEL_MATRIX);
			vec2 across = vec2(eye.y, -eye.x) / max(length(eye.xy), 0.001);
			VERTEX.xy = across * p.x * (0.26 * flame_scale);
			VERTEX.z *= reach * flicker * (0.15 + 0.85 * power);
		} else if (UV2.x < 1.5) {
			VERTEX = vec3(p * 0.29, 0.0) * mat3(MODELVIEW_MATRIX);
			VERTEX.z += 0.04;
			VERTEX *= flame_scale;
		} else {
			VERTEX = vec3(p.x * 0.68, 0.027 - nozzle_height, 0.44 + p.y * 1.12);
			VERTEX.xz *= flame_scale;
		}
	}
}

float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise2d(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(hash(cell), hash(cell + vec2(1, 0)), f.x),
			mix(hash(cell + vec2(0, 1)), hash(cell + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	float axial = UV.y;
	if (vortex) {
		float facing = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.75);
		float twist = UV.x * 12.56637 - axial * 25.0 + TIME * 12.0;
		float helix = smoothstep(0.5, 1.0, cos(twist));
		float pulse = smoothstep(0.28, 1.0, cos(axial * 51.0 - TIME * 14.0));
		float core = smoothstep(0.23, 0.92, facing + 0.18 * pulse - 0.16 * axial);
		float burn = core + 0.18 * helix + 0.24 * (1.0 - axial);
		vec3 plasma = mix(vec3(1.0, 0.01, 0.09), vec3(1.0, 0.30, 0.015), smoothstep(0.1, 0.84, burn));
		ALBEDO = mix(plasma, vec3(1.0, 0.96, 0.74), smoothstep(0.85, 1.37, burn));
		ALPHA = (0.04 + 0.55 * facing + 0.28 * helix + 0.22 * core) * (1.0 - smoothstep(0.60, 1.0, axial));
	} else if (UV2.x < 0.5) {
		// Carry eddies downstream. Fine streaks tear away from the cooler edges.
		float across = UV.x * 2.0 - 1.0;
		float flow = axial * 6.5 - TIME * 18.0;
		float drift = noise2d(vec2(phase, flow)) - 0.5;
		float x = across - drift * axial * 0.65;
		float swirl = noise2d(vec2(x * 3.2 + phase, flow + x * drift));
		float streak = noise2d(vec2(x * 9.0 - phase, flow * 1.7 + swirl));
		float eddy = (swirl - 0.5) * 0.65 + (streak - 0.5) * 0.35;
		float width = 0.27 + 0.46 * smoothstep(0.0, 0.29, axial) - 0.50 * axial;
		float r = abs(x) / width;
		float hot = exp(-r * r * 9.0) * (1.0 - smoothstep(0.025, 0.47, axial));
		float edge = r - eddy * (0.35 + axial);
		float plume = 1.0 - smoothstep(0.08, 1.2, edge);
		float fade = 1.0 - smoothstep(0.26, 0.96, axial - eddy * 0.59);
		float burn = 0.67 * hot + plume * (0.54 + eddy * 0.72);
		vec3 gas = mix(vec3(0.34, 0.13, 0.94), vec3(0.06, 0.51, 1.0), plume);
		ALBEDO = mix(gas, vec3(0.75, 0.95, 1.0), smoothstep(0.62, 1.2, burn));
		ALPHA = power * min(1.0, burn + 0.12 * plume) * fade * (1.0 - smoothstep(0.79, 1.0, axial));
	} else {
		vec2 p = UV * 2.0 - 1.0;
		float dist = dot(p, p);
		if (UV2.x < 1.5) {
			// The exhaust mouth stays luminous even when looking down the jet.
			float spark = exp(-dist * 36.0);
			ALBEDO = mix(vec3(0.18, 0.46, 1.0), vec3(0.93, 1.0, 1.0), spark);
			ALPHA = power * flicker * (0.28 * exp(-dist * 4.5) + spark);
		} else {
			ALBEDO = vec3(0.16, 0.36, 1.0);
			ALPHA = 0.15 * power * flicker * exp(-dist * 4.2) / (1.0 + 2.0 * nozzle_height);
		}
	}
}
