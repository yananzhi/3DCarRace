shader_type spatial;
render_mode cull_disabled, diffuse_lambert;
#include "res://world/tracks/harbor_city/harbor_ground.gdshaderinc"

uniform bool paint = false;
uniform bool plaza = false;
varying vec3 pos;
varying float wall;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wall = 1.0 - abs(NORMAL.y);
}

void fragment() {
	float s = UV.y;
	float pixel = max(length(dFdx(pos)), length(dFdy(pos)));
	float detail = 1.0 - smoothstep(0.032, 0.19, pixel);
	vec2 plane = mix(pos.xz, vec2(s, pos.y), wall);
	float chips = hash_cell(floor(plane * 24.0)) - 0.5;
	float stain = mottling(plane * vec2(1.15, 2.4));
	vec3 base = COLOR.rgb;
	vec3 spill = vec3(0.0);
	if (plaza) {
		// Long ashlar courses. Fade the joints before they resolve to a single pixel.
		vec2 tile = pos.xz / vec2(3.2, 1.6);
		tile.x += 0.5 * mod(floor(tile.y), 2.0);
		vec2 joint = min(fract(tile), 1.0 - fract(tile)) * vec2(3.2, 1.6);
		float line = 1.0 - smoothstep(0.01, 0.02 + pixel, min(joint.x, joint.y));
		float near_tiles = 1.0 - smoothstep(0.12, 0.6, pixel);
		base *= 0.94 + (hash_cell(floor(tile)) * 0.10 - line * 0.24) * near_tiles;
	} else if (paint) {
		// Abraded edges and aggregate, fading before they affect reading distance.
		float edge = min(UV.x, 1.0 - UV.x) * UV2.x;
		float loss = smoothstep(0.64, 0.94, stain + chips * 0.43 + max(0.0, 0.22 - edge * 8.0));
		base *= 0.96 - loss * 0.53 * detail;
	} else {
		float along = abs(mod(s + 2.0, 4.0) - 2.0);
		float seam = (1.0 - smoothstep(0.009, 0.025 + pixel, along)) * detail;
		base *= 0.85 + stain * 0.19 + chips * 0.14 * detail;
		if (wall > 0.5) {
			float leak = (1.0 - smoothstep(0.0, 0.26, along)) * stain;
			base *= 1.0 - seam * 0.52 - leak * 0.23;
			base *= 0.60 + 0.40 * smoothstep(0.0, 0.34, pos.y);
			float reflector = (1.0 - smoothstep(0.13, 0.15 + pixel, abs(mod(s, 12.0) - 6.0)))
					* (1.0 - smoothstep(0.05, 0.07 + pixel, abs(pos.y - 0.64))) * detail;
			base = mix(base, vec3(0.98, 0.64, 0.23), reflector);
			spill = vec3(0.34, 0.13, 0.01) * reflector;
		} else {
			float margin = min(UV.x, 1.0 - UV.x) * UV2.x;
			base *= 1.0 - 0.28 * seam - 0.18 * (1.0 - smoothstep(0.0, 0.28, margin));
			if (UV2.x > 1.4 && UV2.x < 1.7) {
				float dx = abs(mod(s, 24.0) - 2.0);
				float inset = abs((UV.x - 0.78) * UV2.x);
				float plate = (1.0 - smoothstep(0.40, 0.43 + pixel, dx))
						* (1.0 - smoothstep(0.19, 0.21 + pixel, inset)) * detail;
				float slot = step(0.4, fract(dx * 13.0)) * step(inset, 0.155) * step(dx, 0.37);
				base *= 1.0 - plate * (0.41 + 0.47 * slot);
			}
		}
	}
	spill += shade_street(pos.xz, -VERTEX.z, base);
	ALBEDO = base;
	EMISSION = spill;
	ROUGHNESS = paint ? 0.71 : 0.88;
	SPECULAR = 0.17;
}
