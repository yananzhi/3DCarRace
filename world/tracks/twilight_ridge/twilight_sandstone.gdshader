shader_type spatial;
render_mode diffuse_burley, specular_disabled, cull_disabled;

#include "res://world/drylands/geology.gdshaderinc"

void fragment() {
	// Sample the same rock through the arch, the cut and the detached blocks.
	// Keep the red sandstone palette in the mesh; use the scans for relief.
	vec3 n = normalize(face);
	vec3 strata = texture(mineral, world.xz * 0.012).rgb;
	float dip = world.y + dot(world.xz, vec2(0.031, -0.022)) + 1.7 * strata.r;
	vec2 section = vec2(world.x - 0.63 * world.z, dip * 7.5);
	vec3 layers = texture(mineral, section * 0.006).rgb;
	float bed = smoothstep(0.32, 0.68, layers.r);
	float recess = 1.0 - smoothstep(0.21, 0.39, layers.g);
	float stain = smoothstep(0.44, 0.82, strata.b * 0.7 + layers.b * 0.3);
	vec3 scan = stone(world * 1.75, n);
	float grain = dot(scan, vec3(0.43, 0.46, 0.11));
	float dust = smoothstep(0.45, 0.93, n.y + (strata.g - 0.5) * 0.54);
	float toe = 1.0 - smoothstep(-0.18, 0.15 + 1.25 * strata.r, world.y);
	vec3 pigment = mix(vec3(0.86, 0.73, 0.68), vec3(1.07, 1.04, 0.98), bed);
	pigment *= mix(vec3(1.0), vec3(0.54, 0.62, 0.72), stain);
	pigment = mix(pigment, vec3(1.02, 0.98, 0.90), dust * 0.76);
	float value = clamp(0.15 + grain * 1.65, 0.34, 1.06);
	ALBEDO = COLOR.rgb * pigment * value * (1.0 - 0.23 * recess) * (1.0 - 0.28 * toe);
	ROUGHNESS = 0.97;

	// Screen-space surface gradient works without tangents on both kinds of mesh.
	float footprint = length(fwidth(world));
	float fade = 1.0 - smoothstep(0.09, 0.53, footprint);
	float height = 0.14 * grain + 0.09 * layers.r - 0.049 * recess;
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 t = cross(dy, NORMAL);
	vec3 b = cross(NORMAL, dx);
	float det = dot(dx, t);
	vec3 gradient = dFdx(height) * t + dFdy(height) * b;
	NORMAL = normalize(NORMAL - gradient * fade * sign(det) / max(abs(det), 1e-7));
}
