shader_type spatial;
render_mode diffuse_lambert;

uniform vec2 bay = vec2(3.2, 3.65);
uniform vec2 window_size = vec2(0.82, 0.73);
uniform float lit_fraction = 0.3;
uniform int facade_style = 0;
uniform vec4 glass_color : source_color = vec4(0.16, 0.28, 0.39, 1.0);
uniform vec4 warm_light : source_color = vec4(1.0, 0.70, 0.37, 1.0);
uniform vec4 cool_light : source_color = vec4(0.47, 0.80, 0.96, 1.0);

varying vec3 building_position;
varying vec3 local_position;
varying vec3 outward;
varying vec3 local_outward;
varying vec3 cladding;

void vertex() {
	building_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	local_position = VERTEX;
	outward = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	local_outward = NORMAL;
	cladding = COLOR.rgb;
}

float random_cell(vec2 p) {
	return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

void fragment() {
	float face_x = step(0.5, abs(outward.x));
	float side = 1.0 - step(0.5, abs(outward.y));
	float along_wall = mix(building_position.x, building_position.z, face_x);
	float local_along = mix(local_position.x, local_position.z, step(0.5, abs(local_outward.x)));
	vec2 cell = vec2(along_wall, building_position.y) / bay;
	bool curved = facade_style == 3;
	if (curved) {
		cell.x = (atan(local_position.z, local_position.x) / TAU + 0.5) * 27.0;
	}
	vec2 pane = abs(fract(cell) - 0.5);
	vec2 footprint = fwidth(cell);
	vec2 aa = clamp(footprint, vec2(0.002), vec2(0.16));
	vec2 edges = window_size * 0.5;
	float window = (1.0 - smoothstep(edges.x - aa.x, edges.x + aa.x, pane.x))
		* (1.0 - smoothstep(edges.y - aa.y, edges.y + aa.y, pane.y));
	vec3 wall = cladding;
	if (facade_style == 1) {
		// Long glass strips and understated horizontal mullions.
		float band = 1.0 - smoothstep(edges.y - aa.y, edges.y + aa.y, pane.y);
		window = band * (0.85 + window * 0.15);
		wall += (1.0 - smoothstep(0.028, 0.068 + aa.y, abs(pane.y - 0.39))) * 0.035;
	} else if (facade_style == 2) {
		// Round off the top corners of the windows and stagger the masonry joints.
		vec2 arch = vec2(pane.x / edges.x, max(0.0, fract(cell.y) - 0.56) / (edges.y - 0.06));
		window *= 1.0 - smoothstep(0.85, 1.03 + aa.x, length(arch));
		float row = floor(building_position.y * 4.0);
		vec2 mortar = abs(fract(vec2(along_wall * 1.26 + mod(row, 2.0) * 0.5,
			building_position.y * 4.0)) - 0.5);
		float joints = smoothstep(0.42, 0.49, max(mortar.x, mortar.y));
		float detail = 1.0 - smoothstep(0.06, 0.30, length(footprint));
		wall = cladding * (0.95 + 0.12 * random_cell(vec2(floor(along_wall * 1.26), row)) * detail)
			+ vec3(0.060) * joints * detail * side;
	} else if (curved) {
		float reflected = smoothstep(-0.65, 0.95, dot(outward, vec3(-0.46, 0.22, 0.72)));
		wall = mix(cladding * 0.48, cladding * 1.22, reflected);
	}
	float sill = smoothstep(0.018, 0.040, local_position.y + 0.5);
	float frame = curved ? 1.0 : 1.0 - smoothstep(0.44, 0.495, abs(local_along));
	float mask = window * side * sill * frame;
	vec2 room = floor(cell) + floor(mix(building_position.z, building_position.x, face_x)) * 0.081;
	float seed = random_cell(room);
	float lit = step(1.0 - lit_fraction, seed);
	float gradient = mix(0.62, 1.05, fract(cell.y));
	vec3 lamp = mix(cool_light.rgb, warm_light.rgb, step(0.58, random_cell(room + 0.71)));
	vec3 glass = mix(glass_color.rgb * gradient, lamp * gradient, lit * 0.43);
	// Each bay gets a recessed jamb and a blind dropping from its own lintel.
	// Fade the small joinery before it becomes a flickering line at driving speed.
	float joinery = 1.0 - smoothstep(0.035, 0.17, max(footprint.x, footprint.y));
	vec2 phase = fract(cell);
	float blind_drop = 0.06 + 0.52 * random_cell(room + vec2(13.2, 6.1));
	float blind = smoothstep(1.0 - blind_drop - aa.y, 1.0 - blind_drop + aa.y, phase.y);
	blind *= step(0.48, random_cell(room + vec2(7.7, 3.3))) * joinery;
	float upright = 1.0 - smoothstep(0.012, 0.018 + aa.x, abs(phase.x - 0.5));
	float transom = 1.0 - smoothstep(0.012, 0.020 + aa.y, abs(phase.y - 0.69));
	float bars = max(upright, transom) * joinery;
	glass = mix(glass, mix(cladding, glass_color.rgb, 0.45), blind * 0.74);
	glass = mix(glass, cladding * 0.46, bars * 0.85);
	ALBEDO = mix(wall, glass, mask);
	ROUGHNESS = mix(0.74, curved ? 0.24 : 0.34, mask);
	float distant = smoothstep(0.32, 0.75, max(footprint.x, footprint.y));
	EMISSION = lamp * mask * mix(lit * (0.18 + 0.20 * seed), lit_fraction * 0.26, distant) * gradient
		* (1.0 - 0.78 * bars) * (1.0 - 0.66 * blind);
}
