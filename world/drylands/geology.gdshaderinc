// Object-independent projection keeps ledges continuous where separate outcrops meet.
uniform sampler2D slab : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D talus : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D mineral : repeat_enable, filter_linear_mipmap;
uniform bool fine = true;
varying vec3 world;
varying vec3 face;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

vec3 stone(vec3 p, vec3 n) {
	vec3 w = n * n;
	w *= w;
	w /= max(dot(w, vec3(1.0)), 0.0001);
	vec3 uv = p * vec3(0.027, -0.034, 0.027);
	vec3 color = texture(slab, uv.zy).rgb * w.x + texture(slab, uv.xy).rgb * w.z;
	color += texture(talus, uv.xz).rgb * w.y;
	vec2 f = (p.xz + vec2(0.45, -0.82) * p.y) * 0.0093;
	float veins = texture(talus, f).g;
	float grit = texture(mineral, f * 2.06).r;
	if (fine) {
		vec2 detail = vec2(p.x - 0.54 * p.z, -p.y + 0.46 * p.z) * 0.124;
		grit = mix(grit, texture(talus, detail).r, 0.74);
	}
	return color * clamp(0.36 + veins * 1.30 + grit * 0.72, 0.50, 1.45);
}
