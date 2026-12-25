shader_type spatial;
render_mode cull_disabled, unshaded;

uniform sampler2D atlas : source_color, filter_linear_mipmap;
varying float shade;

void vertex() {
	shade = INSTANCE_CUSTOM.b;
	UV = (mix(vec2(0.025), vec2(0.975), UV) + INSTANCE_CUSTOM.rg) * 0.5;
}

void fragment() {
	vec4 leaf = texture(atlas, UV);
	ALBEDO = leaf.rgb * shade;
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.36;
}
