shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;

// Sun visibility, rock colour and occlusion are baked on the full DEM before
// simplification. Fade them together so that the backlit cliffs keep detail.
uniform sampler2D light_map : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D sandstone : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 sun;
uniform bool mesas;
varying vec3 world;

void vertex() {
	world = VERTEX;
}

void fragment() {
	vec3 rock = texture(light_map, UV).rgb;
	if (mesas) {
		// Vertical projection keeps bedding legible on near-vertical caprock.
		float dip = world.y + dot(world.xz, vec2(0.025, -0.017));
		vec2 wall = vec2(world.x + 0.81 * world.z, -dip);
		float fissure = texture(sandstone, wall * vec2(0.024, 0.015)).g;
		float bed = texture(sandstone, wall * vec2(0.009, 0.064)).r;
		rock *= clamp(0.42 + fissure * 0.81 + bed * 0.49, 0.57, 1.26);
	}
	vec3 ray = world - CAMERA_POSITION_WORLD;
	float warm = pow(max(dot(normalize(ray), sun), 0.0), 7.0);
	float air = 1.0 - exp(-length(ray) * (0.00130 + warm * 0.00051));
	vec3 haze = mix(vec3(0.66, 0.55, 0.59), vec3(0.87, 0.62, 0.46), warm);
	ALBEDO = mix(rock, haze, air);
}
