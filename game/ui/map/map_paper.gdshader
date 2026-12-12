// 共用地图面板 HD 皮肤：羊皮纸地图（world-map.md §4.1 的海岸墨线加近岸晕线画法）。
// 输入是每格一个像素的小图：R = 海（模糊过，线性采样后按 0.5 取海岸，海岸成圆滑曲线），
// G = 到对岸的距离（0..1），用于近岸晕线与内陆加深。只画面，不读写游戏状态。
shader_type canvas_item;

uniform vec4 sea_color : source_color = vec4(0.918, 0.851, 0.698, 1.0);
uniform vec4 sea_near : source_color = vec4(0.863, 0.776, 0.588, 1.0);
uniform vec4 land_color : source_color = vec4(0.788, 0.635, 0.416, 1.0);
uniform vec4 land_inland : source_color = vec4(0.682, 0.522, 0.314, 1.0);
uniform vec4 ink : source_color = vec4(0.290, 0.180, 0.090, 1.0);
// 地图在屏幕上的像素尺寸：墨线粗细与晕线间距按屏幕像素算，各分辨率观感一致。
uniform vec2 screen_size = vec2(768.0, 768.0);

// 不用 sin 的哈希：大坐标下 sin 精度不够，会出成块的色斑。
float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void fragment() {
	vec4 cell = texture(TEXTURE, UV);
	float wet = cell.r;
	float reach = cell.g;
	vec2 pixel = UV * screen_size;
	float unit = screen_size.y / 768.0;
	// 海岸墨线：wet 过 0.5 处，按屏幕像素宽约 2 像素。
	float edge = abs(wet - 0.5) / max(fwidth(wet), 1e-4);
	float line = 1.0 - smoothstep(0.9 * unit, 1.9 * unit, edge);
	bool sea = wet > 0.5;
	vec3 color;
	if (sea) {
		color = mix(sea_near.rgb, sea_color.rgb, smoothstep(0.1, 0.55, reach));
		// 近岸晕线：沿海岸一道道细斜线，离岸渐淡。
		float hatch = sin((pixel.x * 0.55 + pixel.y) / (3.2 * unit));
		float near = 1.0 - smoothstep(0.05, 0.4, reach);
		color = mix(color, ink.rgb, step(0.82, hatch) * near * 0.35);
	} else {
		color = mix(land_color.rgb, land_inland.rgb, smoothstep(0.15, 0.85, reach));
		// 陆地上一点起伏斑驳。
		color *= 0.94 + 0.08 * noise(pixel / (22.0 * unit));
	}
	color = mix(color, ink.rgb, line * 0.9);
	// 纸纹与做旧：细颗粒、大块污渍、四边发暗。
	float grain = hash(floor(pixel / max(unit, 1.0)));
	color *= 0.97 + 0.05 * grain;
	color *= 0.93 + 0.09 * noise(pixel / (90.0 * unit));
	vec2 centered = UV - 0.5;
	color *= 1.0 - 0.45 * smoothstep(0.32, 0.72, length(centered));
	COLOR = vec4(color, 1.0);
}
