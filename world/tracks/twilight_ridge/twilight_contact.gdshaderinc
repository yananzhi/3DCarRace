// Linear masks from authoring/light: sun occlusion, contact and warm spill.
uniform sampler2D ground_light : filter_linear_mipmap, repeat_disable;
uniform bool realtime_shadows = false;

void shade_ground(vec2 xz, vec3 eye, inout vec3 albedo, out vec3 spill) {
	vec2 uv = (xz + vec2(384.0, 352.0)) / vec2(768.0, 384.0);
	vec2 edge = min(uv, 1.0 - uv);
	vec3 mask = texture(ground_light, uv).rgb * smoothstep(0.0, 0.035, min(edge.x, edge.y));
	// As the last directional split fades, hand long shadows to the static layer.
	float shadow = realtime_shadows ? smoothstep(98.0, 138.0, length(eye)) : 1.0;
	albedo *= (1.0 - 0.36 * mask.g) * (1.0 - vec3(0.36, 0.29, 0.19) * mask.r * shadow);
	spill = vec3(0.17, 0.081, 0.024) * mask.b;
}
