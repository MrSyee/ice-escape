shader_type canvas_item;
render_mode unshaded;

void fragment() {
	float top = 1.0 - smoothstep(0.0, 0.12, UV.y);
	float foot = smoothstep(0.80, 0.98, UV.y);
	float soft_light = (1.0 - UV.y) * (1.1 - 0.4 * UV.x);
	COLOR.rgb *= 0.86 + soft_light * 0.36 - foot * 0.16;
	COLOR.rgb += vec3(0.018, 0.035, 0.039) * top;
}
