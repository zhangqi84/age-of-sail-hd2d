// RC-121：航海图的羊皮纸地图面（docs/art/world-map.md §4.1：程序绘制、限在羊皮纸色相内）。
// 地形码贴图每格一个字节（WorldMapDef 原样上传，最近点取样）；海陆界在着色器里按 2×2 双线性插值，
// 放大看细图时海岸是圆滑曲线而不是格子台阶。未测绘的测绘格平涂一块，没有轮廓（原版颜色 13）。
shader_type canvas_item;

uniform sampler2D terrain : filter_nearest, repeat_enable;
uniform sampler2D charted : filter_nearest, repeat_enable;
// 画面 UV → 世界 UV：xy 起点，zw 跨度。全图起点 x = -30/90（原版整图右移 30 列）。
uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec2 cells = vec2(2160.0, 1080.0);
uniform vec2 chart_cells = vec2(90.0, 45.0);
// 细图：四象限 [左上, 右上, 左下, 右下] 是否已测绘；全图时不用。
uniform bool detail = false;
uniform vec4 quadrants = vec4(1.0);
uniform vec4 sea : source_color = vec4(0.91, 0.83, 0.68, 1.0);
uniform vec4 shallow : source_color = vec4(0.85, 0.75, 0.58, 1.0);
uniform vec4 land : source_color = vec4(0.79, 0.66, 0.48, 1.0);
uniform vec4 forest : source_color = vec4(0.71, 0.61, 0.43, 1.0);
uniform vec4 mountain : source_color = vec4(0.61, 0.48, 0.35, 1.0);
uniform vec4 desert : source_color = vec4(0.88, 0.74, 0.50, 1.0);
uniform vec4 ice : source_color = vec4(0.94, 0.92, 0.86, 1.0);
uniform vec4 ink : source_color = vec4(0.27, 0.19, 0.12, 1.0);
// A4（用户 11-18 选 图-1 A＋图-3 B）：未测绘区平涂暖黄褐纸色（取自定稿帧 图-02，214/194/152），界面在上面摆古海图纹样；与已测绘区交界描一道墨边。
uniform vec4 uncharted : source_color = vec4(0.839, 0.761, 0.596, 1.0);

float code_at(vec2 cell) {
	return floor(texture(terrain, (cell + 0.5) / cells).r * 255.0 + 0.5);
}

// 外海 1，海岸码（0x01..0x33，可航）偏水 0.6，陆地 0（MoveRules.passable：码 < 0x34 可航）。
float water_of(float code) {
	return code < 0.5 ? 1.0 : (code < 52.0 ? 0.6 : 0.0);
}

float water_smooth(vec2 position) {
	vec2 base = floor(position - 0.5);
	// 插值权重再过一次 smoothstep，等值线拐角圆一些，不是 45° 台阶。
	vec2 f = smoothstep(0.0, 1.0, position - 0.5 - base);
	float a = water_of(code_at(base));
	float b = water_of(code_at(base + vec2(1.0, 0.0)));
	float c = water_of(code_at(base + vec2(0.0, 1.0)));
	float d = water_of(code_at(base + vec2(1.0, 1.0)));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// 离岸晕线用的宽域平均：3×3 个平滑水量，间隔 2 格（不取整格，免得出方块残影）。
float water_wide(vec2 position) {
	float total = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			total += water_smooth(position + vec2(float(x), float(y)) * 2.0);
		}
	}
	return total / 9.0;
}

vec3 land_color(float code) {
	if (code >= 52.0 && code < 64.0) {
		return mountain.rgb;
	}
	if (code == 65.0 || code == 73.0) {
		return forest.rgb;
	}
	if (code == 81.0) {
		return ice.rgb;
	}
	if (code == 89.0 || (code >= 105.0 && code < 116.0)) {
		return desert.rgb;
	}
	return land.rgb;
}

void fragment() {
	vec2 world = region.xy + UV * region.zw;
	world.x = fract(world.x);
	vec2 position = world * cells;
	float pixel = length(fwidth(position));
	float water = water_smooth(position);
	float edge = clamp(0.5 - (water - 0.5) / max(fwidth(water), 1e-4), 0.0, 1.0);
	vec3 paper = land_color(code_at(floor(position)));
	float code = code_at(floor(position));
	// 河湖码（0x42..0x47、0x4A..0x4F）不挡船时已归水；挡船的内陆河道画一道淡水线。
	if ((code >= 66.0 && code < 72.0) || (code >= 74.0 && code < 80.0)) {
		paper = mix(paper, shallow.rgb, 0.7);
	}
	float wide = water_wide(position);
	vec3 water_color = mix(shallow.rgb, sea.rgb, smoothstep(0.55, 0.95, wide));
	// 近岸两道晕线：宽域水量的两个等值线（原 world-map.md 示意画法）。
	float rings = 0.0;
	for (int i = 0; i < 2; i++) {
		float level = 0.72 + float(i) * 0.12;
		float width = max(fwidth(wide), 1e-4);
		rings = max(rings, 1.0 - smoothstep(0.0, 1.2, abs(wide - level) / width));
	}
	water_color = mix(water_color, ink.rgb, rings * 0.22 * step(pixel, 0.6));
	vec3 color = mix(water_color, paper, edge);
	// 海岸墨线：在 0.5 等值线上画约 1.2 像素宽。
	float line = 1.0 - smoothstep(0.6, 1.4, abs(water - 0.5) / max(fwidth(water), 1e-4));
	color = mix(color, ink.rgb, line * 0.85);
	vec2 unit = floor(world * chart_cells);
	bool shown = texture(charted, (unit + 0.5) / chart_cells).r > 0.5;
	if (detail) {
		int quadrant = (UV.x < 0.5 ? 0 : 1) + (UV.y < 0.5 ? 0 : 2);
		shown = quadrants[quadrant] > 0.5;
		// 22924..22972：没测绘的象限平涂海色（原版颜色 9）。
		color = shown ? color : sea.rgb;
	} else {
		// 交界墨边：测绘格坐标在屏幕上偏 1.5 像素取样，与本格测绘状态不同就描墨（约 2 像素宽）。
		vec2 chart_position = world * chart_cells;
		vec2 reach = fwidth(chart_position) * 1.5;
		float differ = 0.0;
		for (int i = 0; i < 4; i++) {
			vec2 offset = vec2(i == 0 ? reach.x : (i == 1 ? -reach.x : 0.0),
					i == 2 ? reach.y : (i == 3 ? -reach.y : 0.0));
			vec2 probe = floor(chart_position + offset);
			probe.x = mod(probe.x, chart_cells.x);
			bool other = texture(charted, (probe + 0.5) / chart_cells).r > 0.5;
			differ = max(differ, (other != shown && probe.y >= 0.0 && probe.y < chart_cells.y) ? 1.0 : 0.0);
		}
		if (!shown) {
			color = uncharted.rgb;
		}
		color = mix(color, ink.rgb, differ * 0.8);
	}
	COLOR = vec4(color, 1.0);
}
