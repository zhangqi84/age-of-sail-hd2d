// HD-2D 海战整张海岸绘制图（BattleCoastPaint，docs/art/hd2d-battle-coast-paintings.md §5）。
// 版式：横向 128 px = 1 格、纵向 72 px = 1 格；东、西图 2048×2048，岸线在离海一侧 384 px 处；北、南图 2048×1024，
// 岸线在 y = 900（北）/ 124（南）。横向坐标取平滑后的有符号离岸距离（格），沿岸按世界坐标循环。
// 只用 Mobile 与 Compatibility 也支持的特性。
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D signed_tex : filter_linear;  // 有符号离岸距离（格）：陆上为正，海上为负；覆盖整块 region
// 细格上到最近规则海格的距离（格）。岸线距离取两者的小值（后者先减 hex_inset），画的岸线与过渡带整段收进规则陆地格；
// 岸线距离不超过 sea_clear 处完全透明：规则海格的格心到格边只显示引擎海面（用户 2026-10-24：船不能进到贴图的过渡带）。
// BattleCoastPaint.sea_leaks 按同一算法无头检查。
uniform sampler2D hex_tex : filter_linear;
uniform bool has_hex = false;
uniform float hex_inset = 0.6;
uniform float sea_clear = -0.2;
uniform vec2 region_pos = vec2(0.0);
uniform vec2 region_size = vec2(1.0);
uniform float cell = 2.5;
uniform sampler2D paint_east : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D paint_west : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D paint_north : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D paint_south : source_color, filter_linear_mipmap, repeat_enable;
uniform bool has_east = false;
uniform bool has_west = false;
uniform bool has_north = false;
uniform bool has_south = false;
// 本战场用哪一张（0 东、1 西、2 北、3 南）与岸线位置（格，东西图为世界 x，南北图为世界 z）。
uniform int direction = 0;
uniform float coast_line = 0.0;
// 交界（用户 2026-10-24 嫌岸边发糊、又要求船不进过渡带）：岸线距离从 sea_clear（规则海格的上限）到 fade_to 格
// 淡入；这一段按岸线距离取画里由深到浅的海水和浪带（-1 → 浪），颜色本身由深变浅，看不出透明叠加和硬边。
uniform float fade_to = 0.3;
// RC-450：对齐线外没画浅水渐变、海水为平色的岸图（manifest shore_start_cells，tools/hd2d/coast_shore_start.py 量取），
// 海侧透明度淡入终点往陆侧多加宽 shore_fade 格（= clamp(岸边特征起点 − 0.1, 0, 0.6)，BattleCoastPaint.shore_fade）：
// 只淡掉起点以外的平色深海，淡入终点不越过礁石、崖脚的起点；平色深海渐隐地叠在海面浅水上，不再在规则岸线上接成直线。
// 只动透明度，取图坐标（礁石、房屋、陆地）不变；只加在与挑中岸线同向的岸（乘 same），侧岸、拐角是刚性取的崖身。
// 终点随世界坐标低频噪声往回收 0～20%（不越过起点、不出锯齿）。规则陆格岸线距离约 1.3 格内地面在水面下，底下是浅水。0 为照旧。
uniform float shore_fade = 0.0;

// 沿规则岸线的一道浪沫白边（foam 为最大不透明度，宽约 0.12 格，按世界坐标噪声断续）。
uniform vec3 foam_color = vec3(0.93, 0.95, 0.93);
uniform float foam = 0.0;
// 光照预设的 sprite_tint（不受光的整张画跟着暴风、夜里变暗）。
uniform vec3 tint = vec3(1.0);
// 绘制图整体往海侧挪的格数（用户 2026-10-24：画出来的岸线比规则岸线偏内陆约半格，选引擎挪半格，对所有图生效）。
uniform float coast_shift = 0.5;

varying vec3 wpos;

// RC-419：靠海边缘的淡入段（sea_clear → fade_to）随噪声扭动，岸图截断处不是一条直线。与海面着色器
// shore_bend 同一噪声（同一散列、同一频率与偏移，按世界坐标取值，不随帧变）。edge_warp 为幅度（格），0 为照旧。
// 淡入起点在 [sea_clear, sea_clear + edge_warp]、终点在 fade_to ± edge_warp：规则海格上仍完全透明（sea_leaks 不变），
// 终点不越过地面露出水面的位置（岸线距离约 1.3 格起，见 BattleTerrainFields.PAINT_GROUND_SHELF）。
uniform float edge_warp = 0.0;
uniform float edge_warp_freq = 0.16;
// RC-424：侧岸细沙边与透明度淡入段的扭动幅度（格）。
uniform float side_warp = 0.3;

float whash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p)) + ivec2(65536));
	uint h = (q.x * 1597334677u) ^ (q.y * 3812015801u);
	h *= 2654435769u;
	h ^= h >> 15u;
	h *= 2246822519u;
	h ^= h >> 13u;
	return float(h >> 8u) / 16777216.0;
}

float wnoise(vec2 q) {
	vec2 i = floor(q);
	vec2 f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(whash(i), whash(i + vec2(1, 0)), f.x), mix(whash(i + vec2(0, 1)), whash(i + vec2(1, 1)), f.x), f.y);
}

// -1～1，与海面 shore_bend 的扭动同号同形。
float edge_bend(vec2 q) {
	float n = (wnoise(q * edge_warp_freq + vec2(17.3, 5.1)) - 0.5) * 1.5
		+ (wnoise(q * edge_warp_freq * 2.7 + vec2(3.7, 41.9)) - 0.5) * 0.5;
	return clamp(n * 2.0, -1.0, 1.0);
}

// 平面高出水面的量（世界单位，= BattleTerrain.PAINTED_LAND + LIFT）：规则海上（完全透明）的部分压回水面，随浪起伏
// （同 battle_mark 的 swell），高出水面 sea_lift，低于选中圈的 0.06，透明平面也不挡船体与选中圈的深度排序。
uniform float sea_drop = 0.33;
uniform float sea_lift = 0.03;
uniform vec4 waves[6];
uniform int wave_n = 0;
uniform float wave_time = 0.0;

float swell(vec2 x) {
	float h = 0.0;
	for (int i = 0; i < 6; i++) {
		if (i >= wave_n) {
			break;
		}
		vec4 w = waves[i];
		h += w.z * sin(w.x * x.x + w.y * x.y - w.w * wave_time + float(i) * 1.7);
	}
	return h;
}

// 横向（离岸方向）不循环：超出画布按边缘取；沿岸方向由 repeat 循环。
float across(float v) {
	return clamp(v, 0.001, 0.999);
}

// RC-308：画布往内陆只有约 12.5～13 格（东西图 (2048-384)/128、南北图 900/72），离挑中的那条岸线更远的陆地
// （镜头推到另一侧岸、或岛的另一头）原先夹到画布边缘一列，拉成水平或竖直条纹。超出 inland_from 格后在
// [inland_from, inland_to] 里来回镜像取图（不跳接、不拉伸）。BattleCoastPaint.fold_inland 按同一算法无头检查。
uniform float inland_from = 3.0;
// 平铺取图段（= BattleCoastPaint.TILE_FROM、INLAND_TILE）：各图的城堡、灯塔、大宅都在 7 格以内，这一段是林地、草坡，又避开再往内的小塔。
const float tile_from = 7.0;
const float inland_tile = 1.8;
float fold_inland(float a, float inland_to) {
	if (a <= inland_to) {
		return a;
	}
	float span = max(inland_to - inland_from, 0.5);
	float m = mod(a - inland_from, 2.0 * span);
	return inland_from + span - abs(m - span);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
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

float reach(vec2 p) {
	vec2 uv = (p - region_pos) / region_size;
	float d = textureLod(signed_tex, uv, 0.0).r;
	if (has_hex) {
		d = min(d, textureLod(hex_tex, uv, 0.0).r - hex_inset);
	}
	return d;
}

// 与挑中岸线不同向的岸边不能沿用横岸图（会拉成条纹）：取画里同一离岸距离那一行的平均色，得到干净的
// 浅海、浪、沙滩过渡，再加一点世界坐标噪声。BattleCoastPaint.side_weight 按同一算法无头检查。
uniform sampler2D row_tex : source_color, filter_linear;  // BattleCoastPaint.row_profile：离岸 -2～2 格
uniform vec3 sand_color : source_color = vec3(0.86, 0.78, 0.63);
vec3 row_color(float ax) {
	return textureLod(row_tex, vec2(across((ax + 2.0) / 4.0), 0.5), 0.0).rgb;
}

vec3 paint(float along, float ax) {
	ax = fold_inland(ax, direction <= 1 ? 12.9 : 12.4);
	if (direction == 0) {
		return texture(paint_east, vec2(across((384.0 + ax * 128.0) / 2048.0), along * 72.0 / 2048.0)).rgb;
	} else if (direction == 1) {
		return texture(paint_west, vec2(across((1664.0 - ax * 128.0) / 2048.0), along * 72.0 / 2048.0)).rgb;
	} else if (direction == 2) {
		return texture(paint_north, vec2(along * 128.0 / 2048.0, across((900.0 - ax * 72.0) / 1024.0))).rgb;
	}
	return texture(paint_south, vec2(along * 128.0 / 2048.0, across((124.0 + ax * 72.0) / 1024.0))).rgb;
}

// 内陆平铺取图：平铺处坐标跳变，用连续的屏幕导数取 mipmap，免得接缝上出一道糊线。d1、d2 为（离岸，沿岸）格数的导数。
vec3 paint_inner(float along, float m, vec2 d1, vec2 d2) {
	if (direction <= 1) {
		vec2 k = vec2(direction == 0 ? 128.0 : -128.0, 72.0) / 2048.0;
		vec2 at = vec2((direction == 0 ? 384.0 : 1664.0) / 2048.0 + m * k.x, along * k.y);
		return direction == 0 ? textureGrad(paint_east, at, d1 * k, d2 * k).rgb
			: textureGrad(paint_west, at, d1 * k, d2 * k).rgb;
	}
	vec2 n = vec2(128.0 / 2048.0, (direction == 2 ? -72.0 : 72.0) / 1024.0);
	vec2 q = vec2(along * n.x, (direction == 2 ? 900.0 : 124.0) / 1024.0 + m * n.y);
	return direction == 2 ? textureGrad(paint_north, q, d1.yx * n, d2.yx * n).rgb
		: textureGrad(paint_south, q, d1.yx * n, d2.yx * n).rgb;
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float d = reach(w.xz);
	// 只压完全透明的那段（岸线距离低于 sea_clear 再往外 0.1 格起）：可见部分不位移，否则网格每格两段的插值
	// 在 34° 镜头下会把浪带扭成扇贝（10-24 南地点实拍）。
	float sea = 1.0 - smoothstep(sea_clear - 0.4, sea_clear - 0.1, d);
	VERTEX.y -= sea * (sea_drop - sea_lift - swell(w.xz));
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	float d = reach(p);
	vec2 cells = p / cell;
	// 刚性铺法（用户 2026-10-24：按离岸距离弯曲取图会把房子剪切、拉斜）：整张图只平移，不弯曲、不旋转。
	// 横向按世界坐标减去本战场岸线位置 coast_line（格）；纵向（沿岸）按世界坐标循环。图里的纵向 72 px/格
	// 已是 34° 俯视的压缩，平铺在地面上用 34° 镜头看回到原图比例。
	float a = 0.0;  // 取图用的离岸格数（正向内陆）
	if (direction == 0) {
		a = cells.x - coast_line + coast_shift;
	} else if (direction == 1) {
		a = coast_line - cells.x + coast_shift;
	} else if (direction == 2) {
		a = coast_line - cells.y + coast_shift;
	} else {
		a = cells.y - coast_line + coast_shift;
	}
	// 岸线附近一律按规则离岸距离取图（用户 2026-10-24：交界发糊、不自然）：海侧取画的浅海与浪，陆侧取画的沙滩
	// 与礁石，画的浪带总贴着规则岸线；离岸 0.6–1.2 格起平滑回到刚性取图。规则岸线比画的岸线更往内陆时，画的
	// 陆地在规则海上不露出来；更往海里伸时，规则陆地压到画的沙滩带（钉一列取会拉出横纹，这里按距离取）。
	// 只动过渡带，带里不放房屋（版式约定）。
	// 权重按未截断的规则距离算：离两条岸线都超过 1.2 格的内陆完全回到刚性取图（房屋不变形）。
	// 淡入段 [sea_clear, fade_to] 取图从离岸 -1 格（画里较深的海）到浪带，之后按斜率 1 接沙滩。
	float t = (d - sea_clear) / max(fade_to - sea_clear, 0.01);
	float rule = clamp(
		d >= fade_to ? coast_shift - 0.4 + (d - fade_to) : mix(-1.0, coast_shift - 0.4, t), -4.0, 0.9
	);
	// 挑中岸线自己的过渡带：权重照旧取 min(a, 岸线距离)。
	float depth = min(a, d + coast_shift);
	// 挑中岸线的离岸方向与沿岸方向（格坐标：x 为世界 x，y 为世界 z）。
	vec2 across_axis = direction == 0 ? vec2(1.0, 0.0) : direction == 1 ? vec2(-1.0, 0.0)
		: direction == 2 ? vec2(0.0, -1.0) : vec2(0.0, 1.0);
	vec2 along_axis = direction <= 1 ? vec2(0.0, 1.0) : vec2(1.0, 0.0);
	float along = dot(cells, along_axis);
	// 规则岸线与挑中岸线错开的程度：错开处不再把取图坐标从岸线距离揉到刚性坐标（会拉丝），改为颜色淡入淡出。
	float gap = d + coast_shift - a;
	float e = cell;
	vec2 g = vec2(reach(p + vec2(e, 0.0)) - reach(p - vec2(e, 0.0)),
		reach(p + vec2(0.0, e)) - reach(p - vec2(0.0, e)));
	float facing = dot(g, across_axis) / max(length(g), 0.001);
	// 岸角上两条岸线距离相当，但朝向已经转过去：同样算错开。
	float turned = (1.0 - smoothstep(0.2, 0.6, facing)) * (1.0 - smoothstep(0.9, 1.5, d));
	// 与挑中岸线同向的岸（参差一格以内）照原样，只有错开更多才换；不同向的岸早换。
	float same = smoothstep(0.6, 0.9, facing);
	// RC-424：只有与挑中岸线同向的岸按规则岸线距离取浪带、岸脚；朝向转过去的岸（侧岸、拐角）一律刚性取图。
	// 原来拐角处也按距离取，北岸的崖脚、浪带沿圆角绕过去，崖脚转角成一个向下的尖角加一团灰白（n2 实拍）。
	float ax = mix(rule, a, max(smoothstep(0.6, 1.2, depth), 1.0 - same));
	vec3 col = paint(along, ax);
	float apart = max(smoothstep(mix(0.4, 0.9, same), mix(0.9, 1.3, same), abs(gap)), turned);
	// 导数与带 mipmap 的取样都放在分支外。
	vec2 d1 = vec2(dFdx(a), dFdx(along));
	vec2 d2 = vec2(dFdy(a), dFdy(along));
	vec3 beach = paint(along, rule);
	// RC-419（第三轮）：behind 直岸的过渡带取到岸图离岸约 1.25 格（浅水、浪之后的沙滩、礁石段，各图房屋在约 1.5 格以外）。
	float rule_far = d >= fade_to ? min(coast_shift - 0.4 + (d - fade_to), 1.25) : rule;
	vec3 beach_far = paint(along, rule_far);
	float inner_a = fold_inland(max(a, 0.6), direction <= 1 ? 12.9 : 12.4);
	if (apart > 0.0) {
		vec3 land = paint_inner(along, inner_a, d1, d2);
		// RC-308（RCW-0217）：陆地在挑中岸线上并没有断（或整块在海那一侧）时，不画沙滩、崖脚：取更深的内陆
		// 正向平铺（不镜像，不重复城堡），每块沿岸错开，接缝淡入淡出。BattleCoastPaint.behind_weight 同一算法。
		float behind = smoothstep(0.4, 0.8, gap) * (1.0 - smoothstep(inland_from, inland_from + 1.0, a));
		if (behind > 0.0) {
			float n = floor((a - inland_from) / inland_tile);
			float m = mod(a - inland_from, inland_tile) + tile_from;
			vec3 inner = paint_inner(along + n * 5.3, m, d1, d2);
			float seam = (m - tile_from) / 0.8;
			if (seam < 1.0) {
				inner = mix(paint_inner(along + (n - 1.0) * 5.3, m + inland_tile, d1, d2), inner, seam);
			}
			land = mix(land, inner, behind);
		}
		// RC-424：边界噪声改细（原 2.3、6 的低频只能缓慢起伏，拐角看着像被涂抹）。
		float wobble_side = (noise(cells * 4.5) - 0.5) * 0.4 + (noise(cells * 11.0) - 0.5) * 0.2;
		float shore = rule + wobble_side * 0.4;
		// 靠陆一段一律落到文化区沙色：西图一类的岸边两格内只有水和礁石，行平均取不到沙。
		vec3 sand = mix(row_color(clamp(shore, -1.0, 0.1)), sand_color, smoothstep(-0.1, 0.15, shore));
		sand *= 0.97 + 0.06 * noise(cells * 15.0);
		// RC-424：沙带带上内陆图的明暗（崖面阴影、林地暗部），不再是一块平色。
		float lit = dot(land, vec3(0.299, 0.587, 0.114)) / max(dot(row_color(0.5), vec3(0.299, 0.587, 0.114)), 0.05);
		sand *= clamp(lit, 0.7, 1.15);
		vec3 edge = mix(sand, beach, smoothstep(0.75, 0.95, facing));
		// RC-424：错开处只留约 0.2 格细沙边，内陆图画到边上（原来半格宽从崖顶到崖脚一整条平涂沙色，拐角成一团
		// 竖向米黄）。阈值不随朝向变，扭动用世界坐标噪声 edge_bend：拐点两条边连续，不出尖。BattleCoastPaint.side_rim 同一算法。
		float side_bend = edge_bend(p + vec2(31.7, 12.9));
		float rim = smoothstep(0.35, 0.55, d + coast_shift + side_bend * side_warp * 0.5);
		// RC-419（第三轮）：与挑中岸线同向、规则岸线却比挑中岸线更靠海（gap > 0.8，视窗跟船挪到另一块岸时常见）的直岸，原来同
		// 侧岸一样只留细沙边，林地一直画到水边，岸图的浅水、浪、沙、礁石整段被顶掉，只剩一条等宽点带。这里改为同正常
		// 分支一样按规则岸线距离取完整过渡带：规则岸线内约 0.6～1.2 格才回到内陆图（取图离岸约 0.4～1.25 格），回内陆的
		// 位置随世界坐标噪声扭动约 ±0.3 格，浅水、沙滩宽窄不一，内缘不成直线。侧岸、拐角（same 低）照旧。
		// BattleCoastPaint.behind_keep、shore_rim 同一算法（不含噪声）。
		float keep = same * smoothstep(0.4, 0.8, gap);
		rim = mix(rim, smoothstep(1.1, 1.7, d + coast_shift + side_bend * 0.3), keep);
		edge = mix(edge, beach_far, keep);
		col = mix(col, mix(edge, land, rim), apart);
	}
	float bend = edge_warp > 0.0 ? edge_bend(p) : 0.0;
	// RC-424：侧岸（朝向转过去）的淡入段加宽并随世界坐标噪声扭动约 side_warp 格，岸图不沿规则岸线直切、房屋不贴直线断。
	// 起点只往内陆挪（规则海格上仍完全透明），终点最多往内陆 0.15 + side_warp 格。
	float side_fade = (1.0 - same) * (1.0 - smoothstep(0.9, 1.5, d));
	float side_shift = edge_bend(p + vec2(31.7, 12.9));
	float alpha = smoothstep(
		sea_clear + edge_warp * (bend * 0.5 + 0.5) + side_fade * side_warp * (side_shift * 0.5 + 0.5),
		fade_to + edge_warp * bend + side_fade * (0.15 + side_warp * side_shift)
			+ shore_fade * same * (0.9 + 0.1 * edge_bend(p + vec2(7.1, 23.3))),
		d
	);
	// 浪沫：可选的一道补充白边，贴着规则岸线靠海一侧，随世界坐标噪声起伏（画里已有浪，默认关）。
	float wobble = noise(cells * 3.0) - 0.5;
	float line = 1.0 - smoothstep(0.0, 0.12, abs(d + 0.1 + wobble * 0.08));
	float foam_alpha = line * foam * smoothstep(0.25, 0.65, noise(cells * 1.7 + vec2(5.3, 1.1)));
	col = mix(col, foam_color, foam_alpha);
	ALBEDO = col * tint;
	ALPHA = max(alpha, foam_alpha) * smoothstep(sea_clear, 0.0, d);
}
