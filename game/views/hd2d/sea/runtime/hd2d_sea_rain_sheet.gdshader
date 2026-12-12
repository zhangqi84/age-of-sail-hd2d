shader_type canvas_item;
// 雨幕：三层不同速度、粗细的斜向雨丝，加一层灰白雨雾；画面四周更浓
float h1(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float streaks(vec2 uv, float scale, float speed, float len, float t) {
	vec2 p = uv * vec2(scale, scale * 0.25);
	p.y += t * speed;
	p.x += p.y * 0.18;
	vec2 c = floor(p);
	vec2 f = fract(p);
	float r = h1(c);
	float x = abs(f.x - (0.2 + 0.6 * r));
	float on = step(0.55, h1(c + 3.1));
	return on * (1.0 - smoothstep(0.0, 0.035, x)) * smoothstep(0.0, len, f.y) * (1.0 - smoothstep(len, len + 0.25, f.y));
}
void fragment() {
	float t = TIME;
	vec2 uv = UV * vec2(1.78, 1.0);
	float s = streaks(uv, 90.0, 9.0, 0.5, t) * 0.5 + streaks(uv + 0.37, 55.0, 6.5, 0.6, t) * 0.35 + streaks(uv + 0.71, 140.0, 12.0, 0.4, t) * 0.25;
	float edge = smoothstep(0.25, 0.85, distance(UV, vec2(0.5)));
	float mist = 0.10 + 0.12 * edge + 0.05 * sin(UV.x * 6.0 + t * 0.7) * sin(UV.y * 4.0 - t * 0.5);
	COLOR = vec4(vec3(0.78, 0.82, 0.86), clamp(s * 0.55 + mist, 0.0, 0.6));
}
