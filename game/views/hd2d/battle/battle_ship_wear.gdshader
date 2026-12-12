// 船只受损外观（主线二打磨第二档，用户 2026-10-26 选定）：船体材质的 next_pass 乘色层，按耐久把船身烧出焦黑斑块（帆、旗、缆绳不挂）。
// wear 0 时整层为白（不改颜色）；斑块按世界坐标噪声取，seed 区分各船，随 wear 增大由少到多。只是画面。
shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, cull_back, shadows_disabled;

uniform float wear : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 0.0;
uniform float scale = 3.0;
uniform vec3 scorch : source_color = vec3(0.32, 0.27, 0.24);

varying vec3 world;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 p = world * scale + vec3(seed * 7.31, seed * 3.17, seed * 5.53);
	float n = noise(p) * 0.65 + noise(p * 2.3) * 0.35;
	float mask = smoothstep(1.0 - wear * 0.75, 1.05 - wear * 0.75, n);
	ALBEDO = mix(vec3(1.0), scorch, mask * clamp(wear * 1.4, 0.0, 1.0));
}
