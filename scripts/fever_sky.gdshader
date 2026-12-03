shader_type canvas_item;
render_mode unshaded;
void fragment() {
	vec2 p = UV;
	float t = TIME * 0.60;
	float ribbon = sin(p.y * 9.0 + p.x * 4.0 + 1.3 * sin(4.0*p.x - t) + t);
	vec3 colors = 0.72 + 0.24*cos(6.283*(p.y*0.65 + p.x*0.25 + t*0.16 + vec3(0.0,0.33,0.67)));
	vec2 grid = fract(p * vec2(10.0,16.0) + vec2(t*0.18,-t*0.65)) - 0.5;
	float spark = max(0.0,1.0 - min(abs(grid.x)*6.0+abs(grid.y),abs(grid.y)*6.0+abs(grid.x))*5.0);
	COLOR = vec4(mix(colors, vec3(1.0,0.98,0.90), 0.25 + 0.22*ribbon + 0.26*spark),1.0);
}
