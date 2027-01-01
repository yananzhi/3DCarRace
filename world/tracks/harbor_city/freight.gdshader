shader_type spatial;
render_mode diffuse_lambert;

uniform sampler2D masks : filter_linear_mipmap_anisotropic, repeat_disable;
varying vec3 paint;
varying float steel;

void vertex() {
	// Each instance selects a strip; keep the two faces inside their gutters.
	UV = vec2(UV.x, (clamp(UV.y, 0.012, 0.988) + round(COLOR.a * 3.0)) * 0.25);
	steel = UV2.x;
	paint = mix(COLOR.rgb, vec3(UV2.y), steel);
}

void fragment() {
	vec3 finish = paint;
	float corrosion = 0.0;
	if (UV.x > 0.0) {
		vec3 layer = texture(masks, UV).rgb;
		corrosion = layer.g;
		finish *= layer.r * 1.09;
		finish = mix(finish, vec3(0.39, 0.21, 0.13), corrosion);
		if (UV2.y < -1.5) {
			bool doors = UV.x > 0.6;
			float u = doors ? (UV.x - 0.601) / 0.226 : (UV.x - 0.003) / 0.59;
			float v = fract(UV.y * 4.0);
			float detail = 1.0 - smoothstep(0.01, 0.04, fwidth(u));
			float rib = doors ? abs(fract(u * 2.0) - 0.5) : fract(u * 20.0);
			finish *= 1.0 - 0.25 * detail * smoothstep(0.35, 0.55, rib);
			if (doors) {
				finish = mix(finish, vec3(0.64), detail * (1.0 - smoothstep(0.01, 0.05, abs(rib - 0.3))));
			}
			finish *= 0.61 + 0.39 * smoothstep(0.0, 0.05, min(min(u, 1.0-u), min(v, 1.0-v)));
		}
		finish = mix(finish, vec3(0.93, 0.91, 0.81), layer.b);
	}
	ALBEDO = finish;
	ROUGHNESS = mix(0.56, 0.34, steel) + corrosion * 0.28;
	METALLIC = steel * 0.46;
}
