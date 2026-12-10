shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec2 shore;

void vertex() {
	shore = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 chop = texture(grain, shore * 0.031 + vec2(TIME * 0.008, 0.0)).rg;
	float phase = UV.x * 2.05 + TIME * 0.19 + chop.r * 0.70 + 0.11 * sin(shore.x * 0.13 + shore.y * 0.07);
	float foam = 1.0 - smoothstep(0.045, 0.19, abs(fract(phase) - 0.5));
	ALBEDO = vec3(0.80, 0.94, 0.90);
	ALPHA = foam * smoothstep(0.23, 0.66, chop.g) * (1.0 - smoothstep(0.03, 1.0, UV.x)) * 0.83;
}
