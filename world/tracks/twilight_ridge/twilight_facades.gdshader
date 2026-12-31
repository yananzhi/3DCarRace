shader_type spatial;
render_mode diffuse_burley, cull_disabled;

uniform bool skyline = false;
uniform bool glazing = false;
varying vec2 wall;
varying float upright;
varying float block;
varying flat float style;

float hash21(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 n = MODEL_NORMAL_MATRIX * NORMAL;
	upright = 1.0 - abs(n.y);
	wall = vec2(dot(p.xz, vec2(n.z, -n.x)), p.y);
	block = dot(p.xz, n.xz);
	style = floor(UV.x / 32.0);
	if (skyline) {
		wall = vec2(UV.y, UV.x - style * 32.0);
		// Quantize the plane before hashing: a tiny difference between two
		// ends of a rotated wall must not interpolate different window seeds.
		block = hash21(floor(vec2(block * 2.0, n.z * 20.0) + 0.5));
	}
}

float plaster(vec2 p) {
	vec2 cell = floor(p);
	vec2 t = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(hash21(cell), hash21(cell + vec2(1.0, 0.0)), t.x),
		mix(hash21(cell + vec2(0.0, 1.0)), hash21(cell + vec2(1.0)), t.x), t.y);
}

void fragment() {
	vec2 pixel = fwidth(wall);
	float footprint = max(pixel.x, pixel.y);
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.92;
	SPECULAR = 0.16;
	if (glazing) {
		// Recessed, opaque rooms. Shift objects behind the glass, keeping the
		// mullions and reflected sky at the front plane. Fade detail at speed.
		vec2 blur = max(fwidth(UV), vec2(0.002));
		if (UV.x > 1.5) {
			bool shop = UV.x > 3.5;
			float room_id = floor((UV.y + 0.5) * 0.5);
			vec2 st = UV - vec2(shop ? 4.0 : 2.0, room_id * 2.0);
			float close_up = 1.0 - smoothstep(0.04, 0.19, max(blur.x, blur.y));
			float lit = step(0.68, COLOR.r);
			float facing = abs(dot(NORMAL, VIEW));
			vec3 eye = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
			float seed = hash21(vec2(room_id));
			vec3 normal = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
			float shift = dot(eye.xz, vec2(-normal.z, normal.x));
			vec2 room = st - vec2(0.16 * shift, 0.22 * eye.y);
			vec2 border = min(st, 1.0 - st);
			float reveal = smoothstep(0.0, 0.11, min(border.x, border.y * 0.66));
			float screen;
			if (shop) {
				float row = floor(room.y * 4.0);
				float item = hash21(vec2(floor(room.x * 19.0), row) + seed);
				float top = 0.32 + 0.52 * item;
				float stock = 1.0 - smoothstep(top - 0.045, top + 0.045, fract(room.y * 4.0));
				screen = 1.0 - (0.74 - item * 0.32) * stock * (1.0 - smoothstep(0.46, 0.66, room.y));
			} else {
				float drape = smoothstep(0.14 * seed, 0.06 + 0.14 * seed, abs(room.x - 0.5));
				screen = mix(0.19, 0.73 + 0.18 * sin(room.x * 83.0), drape);
			}
			float shade = mix(0.68, screen * (0.43 + 0.57 * reveal), close_up);
			vec3 tint = mix(vec3(0.09, 0.12, 0.17), vec3(0.39, 0.235, 0.14), lit);
			float fresnel = 0.11 + 0.53 * pow(1.0 - min(facing, 1.0), 3.0);
			vec3 reflection = mix(vec3(0.13, 0.105, 0.12), vec3(0.38, 0.45, 0.57), smoothstep(-0.11, 0.19, -eye.y));
			ALBEDO = tint * shade;
			EMISSION = mix(lit * vec3(0.95, 0.53, 0.21) * shade, reflection, fresnel);
			ROUGHNESS = 0.23;
			SPECULAR = 0.45;
		}
	} else if (skyline) {
		vec2 st = fract(wall);
		vec2 edge = max(pixel * 0.58, vec2(0.005));
		float detail = 1.0 - smoothstep(0.18, 0.52, footprint);
		float fine = 1.0 - smoothstep(0.046, 0.20, footprint);
		bool brick = style == 1.0;
		bool office = style == 3.0;
		vec2 pane = brick ? vec2(0.26, 0.32) : vec2(0.34, 0.30);
		if (style > 1.5) {
			pane = office ? vec2(0.47, 0.34) : vec2(0.39, 0.38);
		}
		vec2 offset = st - 0.5;
		vec2 distance_in = pane - abs(offset);
		vec2 coverage = smoothstep(-edge, edge, distance_in);
		float opening = coverage.x * coverage.y * detail;
		float frame = 1.0 - smoothstep(0.01 - edge.x, 0.019 + edge.x, abs(offset.x));
		float glass = opening * (1.0 - frame * fine * 0.85);
		float room = hash21(floor(wall) + floor(block * 137.0));
		float blind = 1.0 - smoothstep(0.17 + 0.68 * room - edge.y, 0.20 + 0.68 * room + edge.y, st.y);
		float recess = smoothstep(0.0, 0.12 + edge.y, min(pane.y - offset.y, distance_in.x));
		float reveal = mix(0.42, 1.0, recess) * mix(0.43, 1.0, blind);
		float floor_line = 1.0 - smoothstep(0.03, 0.07 + edge.y, abs(offset.y + 0.43));
		float pier = smoothstep(0.38 - edge.x, 0.42 + edge.x, abs(offset.x));
		float lintel = smoothstep(0.28, 0.34, offset.y) * (1.0 - pier);
		vec3 finish = COLOR.rgb * (1.0 + detail * (0.13 * pier - 0.31 * lintel - 0.19 * floor_line));
		vec3 eye = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
		vec3 sky = mix(vec3(0.15, 0.12, 0.16), vec3(0.40, 0.45, 0.55), smoothstep(0.05, 0.58, -eye.y));
		float fresnel = 0.13 + 0.42 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
		vec3 interior = mix(vec3(0.052, 0.065, 0.10), vec3(0.15, 0.18, 0.24), room) * reveal;
		float occupied = smoothstep(0.81, 0.93, room);
		ALBEDO = mix(finish, interior, opening);
		ROUGHNESS -= 0.62 * glass;
		SPECULAR += 0.12 * glass;
		EMISSION = glass * mix(occupied * reveal * vec3(0.68, 0.40, 0.21), sky, fresnel);
	} else {
		// Ground splash follows the paving; narrow streaks run down the
		// plaster, while wind-scoured grit is visible only at close range.
		vec2 p = wall + vec2(block, 0.0);
		float wear = plaster(p * vec2(1.65, 0.42));
		float splash = 1.0 - smoothstep(-0.14, 0.34 + 0.83 * wear, wall.y);
		float streak = plaster(p * vec2(6.2, 0.65));
		float fine = 1.0 - smoothstep(0.045, 0.21, footprint);
		float grit = (hash21(floor(p * 19.0)) - 0.5) * (1.0 - smoothstep(0.02, 0.07, footprint));
		float finish = 0.14 * (wear - 0.5) + 0.095 * (streak - 0.5) * fine + 0.19 * grit;
		ALBEDO *= vec3(1.0) + upright * (finish - vec3(0.20, 0.24, 0.27) * splash);
	}
}
