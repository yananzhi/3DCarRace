shader_type spatial;
render_mode unshaded;
#include "res://world/tracks/harbor_city/harbor_ground.gdshaderinc"

varying vec2 xz;

void vertex() {
	xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 uv = xz * vec2(0.47, 2.6);
	float swell = mottling(uv * 0.32 + vec2(TIME * 0.12, 0.0));
	float detail = 1.0 - smoothstep(0.4, 2.8, length(fwidth(uv)));
	float ripple = mix(0.5, mottling(uv - vec2(0.0, TIME * 0.37)), detail);
	float glint = smoothstep(0.61, 0.91, ripple * 0.7 + swell * 0.3);
	float sky = 1.0 - clamp(dot(VIEW, NORMAL), 0.0, 1.0);
	ALBEDO = mix(vec3(0.045, 0.105, 0.13), vec3(0.29, 0.40, 0.48),
			sky * (0.18 + 0.52 * swell)) + glint * vec3(0.46, 0.32, 0.19);
}
