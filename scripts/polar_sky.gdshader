shader_type canvas_item;
render_mode unshaded;

// Angular ice shelves at the horizon keep the play surface visually quiet.
void fragment() {
	vec2 p = UV;
	float light = exp(-length((p - vec2(0.12, 0.08)) * vec2(1.2, 1.9)) * 2.3);
	vec3 sky = mix(vec3(0.027, 0.084, 0.136), vec3(0.17, 0.43, 0.47), light);
	float crest = 0.28 + 0.09 * abs(p.x - 0.24) + 0.047 * abs(fract(p.x * 3.8 + 0.28) * 2.0 - 1.0);
	float face = smoothstep(crest, crest + 0.0015, p.y);
	float fade = exp(-max(p.y - crest, 0.0) * 10.0);
	float facet = fract(p.x * 3.8 + 0.28) < 0.5 ? 0.58 : 0.25;
	sky += face * fade * facet * vec3(0.04, 0.14, 0.16);
	float near_crest = 0.83 + 0.06 * abs(fract(p.x * 2.4 + 0.52) * 2.0 - 1.0);
	sky += smoothstep(near_crest, near_crest + 0.0015, p.y)
			* exp(-max(p.y - near_crest, 0.0) * 9.0) * vec3(0.02, 0.065, 0.082);
	COLOR = vec4(sky, 1.0);
}
