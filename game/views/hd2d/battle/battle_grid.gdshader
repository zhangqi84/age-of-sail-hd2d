// hd2d-battle.md §4.1：战场格子贴花，一个平面画完 52×48 格。范围内格线、移动范围、射程、路径、目标、光标都按格取
// 状态贴图（state，每格一像素），在格内按六边形局部坐标画；有美术贴花（白色底稿，hd2d:battle:grid:*）时取贴图并着色，
// 没有时用程序画法。平面随浪起伏（与海面 hd2d_sea_water.gdshader 的 swell() 同一公式），贴在水面上。
// 六边格约定见 BattleHexProjection：奇数列下移半格，压扁的平顶六边形（宽 4/3、高 1 格）。
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// 每格：R 范围（1/255 移动范围，2/255 射程），G 路径（序号 / 255，0 为无），B 目标（1/255 可选，2/255 悬停），A 保留
uniform sampler2D state : filter_nearest;
uniform vec2 map_size = vec2(52.0, 48.0);
uniform float cell_size = 1.0;
// 规则视窗（格）：x、y、宽、高；保留给视图设置，格线现只画在范围内
uniform vec4 view_rect = vec4(0.0, 0.0, 13.0, 12.0);
uniform vec2 cursor = vec2(-1.0);
uniform float time = 0.0;
uniform float line_alpha = 0.14;
uniform vec4 line_color : source_color = vec4(0.92, 0.95, 1.0, 1.0);
uniform vec4 move_color : source_color = vec4(0.35, 0.71, 0.93, 0.32);
// A2 第 1～3 帧（用户 11-11 选 B）：射程同移动范围的金线海图，格内只淡淡染色；悬停接舷目标时整片改淡红。
uniform vec4 fire_color : source_color = vec4(0.10, 0.16, 0.28, 0.30);
uniform vec4 board_color : source_color = vec4(0.86, 0.33, 0.35, 0.16);
uniform bool board_on = false;
// 射程用安静版金线（主导 11-13 退回：细金线、淡底，外沿辉光收暗收细），移动范围不变。
uniform bool quiet_on = false;
// 目标圈（A2 V3、V4）：可选目标虚线金圈，悬停目标实线亮圈加外发光。
uniform vec4 ring_color : source_color = vec4(0.941, 0.769, 0.275, 1.0);
// 航线画成虚线（A2 V2 炮击弹道）；移动航线为实线。
uniform bool route_dashed = false;
uniform vec4 path_color : source_color = vec4(0.97, 0.82, 0.38, 0.95);
uniform vec4 target_color : source_color = vec4(0.95, 0.30, 0.22, 0.95);
uniform vec4 cursor_color : source_color = vec4(0.98, 0.84, 0.36, 1.0);
uniform sampler2D tex_cell : source_color, filter_nearest;
uniform sampler2D tex_cursor : source_color, filter_nearest;
uniform sampler2D tex_move : source_color, filter_nearest;
uniform sampler2D tex_path : source_color, filter_nearest;
uniform sampler2D tex_fire : source_color, filter_nearest;
uniform sampler2D tex_target : source_color, filter_nearest;
// 位：1 cell，2 cursor，4 move_range，8 move_path，16 fire_range，32 target
uniform int textures_on = 0;
uniform vec4 waves[6];
uniform int wave_n = 0;
uniform float wave_time = 0.0;
uniform float lift = 0.04;
// 移动格子（金线海图，用户 2026-11-06 定，效果图 local/battle-menu/move/gen/gold_*）：外发光按到邻格的距离算，不走后处理。
uniform bool move_on = false;
uniform vec4 gold : source_color = vec4(1.0, 0.74, 0.29, 1.0);
uniform vec4 gold_hot : source_color = vec4(1.0, 0.89, 0.56, 1.0);
uniform vec4 sea_tint : source_color = vec4(0.16, 0.50, 0.56, 1.0);
uniform vec4 blocked_color : source_color = vec4(0.94, 0.22, 0.34, 1.0);
// 光标样式：0 普通方框，1 目的地罗盘，2 到不了（红框加叉）
uniform int cursor_style = 0;
// 航线：以格心为控制点的贝塞尔曲线上的点（正六边形空间），route_box 是外包框，框外不算
uniform vec2 route[64];
uniform int route_n = 0;
uniform vec4 route_box = vec4(0.0);

const float ROUND_Y = 1.1547005;
const float APOTHEM = 0.57735027;

varying vec3 wpos;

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

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += swell(w.xz) + lift;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// 最近格心：返回格号（xy）与格内偏移（zw，纵向已乘 ROUND_Y，成为正六边形空间）
vec4 hex_of(vec2 g) {
	int column = int(floor(g.x));
	vec4 best = vec4(0.0, 0.0, 9.0, 9.0);
	float best_d = 1e9;
	for (int c = column - 1; c <= column + 1; c++) {
		float off = (c & 1) != 0 ? 0.5 : 0.0;
		int row = int(floor(g.y - off));
		for (int r = row - 1; r <= row + 1; r++) {
			vec2 d = vec2(g.x - (float(c) + 0.5), (g.y - (float(r) + 0.5 + off)) * ROUND_Y);
			float dd = dot(d, d);
			if (dd < best_d) {
				best_d = dd;
				best = vec4(float(c), float(r), d);
			}
		}
	}
	return best;
}

// 到六边形边的距离（正六边形空间，格心为 APOTHEM，边上为 0）
float edge_of(vec2 d) {
	vec2 a = abs(d);
	float m = max(a.y, dot(a, vec2(0.8660254, 0.5)));
	return APOTHEM - m;
}

// 格内贴图坐标：六边形外接矩形（宽 4/3、高 1 格）映到 0–1
vec2 decal_uv(vec2 d) {
	return vec2(d.x * 0.75 + 0.5, d.y / ROUND_Y + 0.5);
}

vec4 over(vec4 base, vec4 top) {
	float a = top.a + base.a * (1.0 - top.a);
	vec3 c = a > 0.0 ? (top.rgb * top.a + base.rgb * base.a * (1.0 - top.a)) / a : vec3(0.0);
	return vec4(c, a);
}

vec4 tinted(sampler2D t, vec2 uv, vec4 tint) {
	vec4 s = texture(t, uv);
	return vec4(s.rgb * tint.rgb, s.a * tint.a);
}

bool in_move(ivec2 c) {
	if (c.x < 0 || c.y < 0 || c.x >= int(map_size.x) || c.y >= int(map_size.y)) {
		return false;
	}
	return int(texelFetch(state, c, 0).r * 255.0 + 0.5) > 0;
}

// 到邻格的距离：x 是最近的范围内邻格（外发光用），y 是最近的范围外邻格（范围外沿用）
vec2 move_sides(ivec2 c, vec2 d) {
	int odd = c.x & 1;
	ivec2 step_of[6] = ivec2[6](
		ivec2(0, -1), ivec2(0, 1), ivec2(1, odd - 1), ivec2(1, odd), ivec2(-1, odd - 1), ivec2(-1, odd)
	);
	vec2 normal_of[6] = vec2[6](
		vec2(0.0, -1.0), vec2(0.0, 1.0), vec2(0.8660254, -0.5), vec2(0.8660254, 0.5),
		vec2(-0.8660254, -0.5), vec2(-0.8660254, 0.5)
	);
	vec2 near = vec2(9.0);
	for (int i = 0; i < 6; i++) {
		float dist = max(APOTHEM - dot(d, normal_of[i]), 0.0);
		if (in_move(c + step_of[i])) {
			near.x = min(near.x, dist);
		} else {
			near.y = min(near.y, dist);
		}
	}
	return near;
}

// 范围格：tint 填充（中间略暗，tint.a 为格边浓度），双层金线，外沿更亮
vec4 move_cell(float e, float rim, float px, vec4 tint) {
	vec4 col = vec4(tint.rgb, tint.a * mix(1.0, 0.63, smoothstep(0.0, 0.34, e)));
	float bloom = exp(-rim * 20.0) * 0.20 + exp(-e * 38.0) * 0.10;
	col = over(col, vec4(gold.rgb, bloom));
	float inner = 1.0 - smoothstep(0.004, 0.006 + px * 1.5, abs(e - 0.05));
	col = over(col, vec4(gold.rgb, inner * 0.18));
	float core = 1.0 - smoothstep(0.007, 0.011 + px * 1.5, e);
	col = over(col, vec4(mix(gold.rgb, gold_hot.rgb, 0.35), core * 0.72));
	return col;
}

// 目的地：金框加罗盘圈，四角星
vec4 compass(vec2 d, float e, float px) {
	float pulse = 0.88 + 0.12 * sin(time * 3.0);
	float r = length(d);
	float frame = 1.0 - smoothstep(0.012, 0.016 + px * 1.5, e);
	vec4 col = vec4(gold_hot.rgb, frame * 0.8);
	col = over(col, vec4(gold.rgb, 0.06));
	col = over(col, vec4(gold.rgb, exp(-e * 14.0) * 0.26 * pulse));
	float ring = 1.0 - smoothstep(0.008, 0.012 + px * 1.5, abs(r - 0.31));
	float inner = 1.0 - smoothstep(0.006, 0.009 + px * 1.5, abs(r - 0.25));
	col = over(col, vec4(gold.rgb, exp(-abs(r - 0.31) * 18.0) * 0.26 * pulse));
	col = over(col, vec4(gold_hot.rgb, max(ring, inner * 0.7) * 0.8 * pulse));
	vec2 a = abs(d);
	float star = sqrt(a.x) + sqrt(a.y) - sqrt(0.24);
	col = over(col, vec4(gold.rgb, (1.0 - smoothstep(0.0, 0.02 + px * 4.0, star)) * 0.8 * pulse));
	return col;
}

// 射程格（安静版）：tint 淡底，细金线，外沿只留很淡的一圈
vec4 quiet_cell(float e, float rim, float px, vec4 tint) {
	vec4 col = vec4(tint.rgb, tint.a * mix(1.0, 0.8, smoothstep(0.0, 0.34, e)));
	col = over(col, vec4(gold.rgb, exp(-rim * 34.0) * 0.07));
	float core = 1.0 - smoothstep(0.008, 0.011 + px * 1.5, e);
	col = over(col, vec4(mix(gold.rgb, gold_hot.rgb, 0.45), core * 0.9));
	return col;
}

// 目标圈：地面上的横椭圆（相机斜看再压扁）；hover 为实线亮圈，否则 24 段虚线
vec4 target_ring(vec2 d, float px, bool hover) {
	vec2 radius = hover ? vec2(0.60, 0.49) : vec2(0.56, 0.45);
	vec2 q = d / radius;
	float r = length(q);
	float dist = abs(r - 1.0) * radius.y;
	float width = hover ? 0.026 : 0.02;
	float line = 1.0 - smoothstep(width, width + px * 1.5, dist);
	if (!hover) {
		float turn = (atan(q.y, q.x) / 6.2831853 + 0.5) * 24.0;
		line *= 1.0 - smoothstep(0.58, 0.62, fract(turn));
	}
	float pulse = hover ? 1.0 : 0.85 + 0.15 * sin(time * 4.0);
	vec4 col = vec4(ring_color.rgb, exp(-dist * (hover ? 14.0 : 22.0)) * (hover ? 0.42 : 0.22));
	if (hover) {
		col = over(col, vec4(ring_color.rgb, (1.0 - smoothstep(0.9, 1.0, r)) * 0.10));
	}
	return over(col, vec4(mix(ring_color.rgb, gold_hot.rgb, 0.3), line * pulse));
}

// 到不了：红色细框加叉
vec4 refused(vec2 d, float e, float px) {
	vec4 col = vec4(blocked_color.rgb, exp(-e * 16.0) * 0.26);
	float frame = 1.0 - smoothstep(0.005, 0.008 + px * 1.5, abs(e - 0.025));
	float inner = 1.0 - smoothstep(0.002, 0.004 + px * 1.5, abs(e - 0.07));
	col = over(col, vec4(blocked_color.rgb, max(frame * 0.95, inner * 0.4)));
	vec2 a = abs(d);
	float cross = abs(a.x - a.y) * 0.7071;
	float arm = 1.0 - smoothstep(0.007, 0.01 + px * 1.5, cross);
	arm *= 1.0 - smoothstep(0.17, 0.18, max(a.x, a.y));
	col = over(col, vec4(blocked_color.rgb, arm * 0.8));
	return col;
}

// 航线：由细变粗的金带，末端带箭头
vec4 route_line(vec2 p, float px) {
	float best = 9.0;
	float at = 0.0;
	for (int i = 0; i + 1 < route_n; i++) {
		vec2 a = route[i];
		vec2 ab = route[i + 1] - a;
		float h = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
		float dist = length(p - a - ab * h);
		if (dist < best) {
			best = dist;
			at = (float(i) + h) / float(route_n - 1);
		}
	}
	float half_width = mix(0.01, 0.04, at);
	float body = 1.0 - smoothstep(half_width, half_width + px * 1.5 + 0.004, best);
	vec2 tip = route[route_n - 1];
	vec2 along = normalize(tip - route[route_n - 2]);
	vec2 v = p - tip;
	float back = -dot(v, along);
	float side = abs(dot(v, vec2(-along.y, along.x)));
	float head = 1.0 - smoothstep(0.0, px * 1.5 + 0.006, side - back * 0.72);
	head *= step(0.0, back) * step(back, 0.3);
	if (route_dashed) {
		body *= 1.0 - smoothstep(0.5, 0.56, fract(at * 20.0));
	}
	float shape = max(body, head);
	vec4 col = vec4(gold.rgb, exp(-best * 18.0) * 0.26 * mix(0.3, 1.0, at));
	col = over(col, vec4(mix(gold.rgb, gold_hot.rgb, 0.2 + 0.6 * at), shape * 0.85));
	return col;
}

void fragment() {
	vec2 g = wpos.xz / cell_size;
	vec4 h = hex_of(g);
	vec2 cell = h.xy;
	vec2 d = h.zw;
	if (any(lessThan(cell, vec2(0.0))) || any(greaterThanEqual(cell, map_size))) {
		discard;
	}
	vec4 s = texelFetch(state, ivec2(cell), 0);
	int range_kind = int(s.r * 255.0 + 0.5);
	int path_step = int(s.g * 255.0 + 0.5);
	int target_kind = int(s.b * 255.0 + 0.5);
	bool target = target_kind > 0;
	bool is_cursor = all(equal(cell, cursor));
	float e = edge_of(d);
	float px = fwidth(e);
	vec2 uv = decal_uv(d);
	vec4 col = vec4(0.0);
	vec2 flat_pos = vec2(g.x, g.y * ROUND_Y);
	// 导数要在分支外取：航线外包框边上相邻像素走不同分支，框内取 fwidth 会画出一道竖线。
	float flat_px = length(fwidth(flat_pos));
	if (move_on) {
		vec2 sides = move_sides(ivec2(cell), d);
		if (range_kind == 1) {
			col = move_cell(e, sides.y, px, vec4(sea_tint.rgb, 0.27));
		} else if (range_kind == 2) {
			col = quiet_cell(e, sides.y, px, board_on ? board_color : fire_color);
		} else if (sides.x < 0.5) {
			col = vec4(gold.rgb, exp(-sides.x * (quiet_on ? 30.0 : 15.0)) * (quiet_on ? 0.06 : 0.20));
		}
	}
	// 格线：只在移动范围与射程内淡淡画出（效果图第四轮、用户 2026-10-22 看 #441），范围外不画格、不勾视窗外框
	float line = 1.0 - smoothstep(0.0, px * 1.5 + 0.012, e);
	if (range_kind == 2 && !move_on) {
		if ((textures_on & 1) != 0) {
			col = over(col, tinted(tex_cell, uv, vec4(line_color.rgb, line_alpha * 1.6)));
		} else {
			col = over(col, vec4(line_color.rgb, line * line_alpha));
		}
	}
	if (range_kind == 1 && !move_on) {
		vec4 f = (textures_on & 4) != 0
			? tinted(tex_move, uv, move_color)
			: vec4(move_color.rgb, move_color.a * (0.75 + 0.25 * (1.0 - smoothstep(0.0, 0.12, e))));
		col = over(col, f);
	} else if (range_kind == 2 && !move_on) {
		vec4 f = (textures_on & 16) != 0
			? tinted(tex_fire, uv, fire_color)
			: vec4(fire_color.rgb, fire_color.a * (0.75 + 0.25 * (1.0 - smoothstep(0.0, 0.12, e))));
		col = over(col, f);
	}
	if (path_step > 0 && route_n == 0) {
		if ((textures_on & 8) != 0) {
			col = over(col, tinted(tex_path, uv, path_color));
		} else {
			float r = length(d);
			float dot_a = 1.0 - smoothstep(0.13, 0.13 + px * 2.0, r);
			float ring = (1.0 - smoothstep(0.0, px * 2.0, abs(r - 0.24))) * 0.6;
			col = over(col, vec4(path_color.rgb, max(dot_a, ring) * path_color.a));
		}
	}
	if (target && (move_on || target_kind == 3)) {
		// 3：情报舰队名单标出的舰队（帧 17），不在选格时也画实线亮圈。
		col = over(col, target_ring(d, px, target_kind >= 2));
	} else if (target) {
		float pulse = 0.75 + 0.25 * sin(time * 6.0);
		if ((textures_on & 32) != 0) {
			col = over(col, tinted(tex_target, uv, vec4(target_color.rgb, target_color.a * pulse)));
		} else {
			float band = 1.0 - smoothstep(0.0, px * 2.0, abs(e - 0.06));
			float corner = step(0.25, abs(d.x)) + step(0.25, abs(d.y));
			col = over(col, vec4(target_color.rgb, band * min(corner, 1.0) * target_color.a * pulse));
		}
	}
	if (is_cursor && cursor_style == 1) {
		col = over(col, compass(d, e, px));
	} else if (is_cursor && cursor_style == 2) {
		col = over(col, refused(d, e, px));
	} else if (is_cursor) {
		// 2 帧闪烁（hd2d-battle.md §4.1 cursor）
		float blink = mod(floor(time * 3.0), 2.0) < 0.5 ? 1.0 : 0.72;
		if ((textures_on & 2) != 0) {
			col = over(col, tinted(tex_cursor, uv, vec4(cursor_color.rgb, cursor_color.a * blink)));
		} else {
			float frame = 1.0 - smoothstep(0.0, px * 2.0, abs(e - 0.035) - 0.02);
			col = over(col, vec4(cursor_color.rgb, frame * cursor_color.a * blink));
			col = over(col, vec4(cursor_color.rgb, 0.16 * blink));
		}
	}
	if (
		route_n > 1 && flat_pos.x > route_box.x && flat_pos.y > route_box.y
		&& flat_pos.x < route_box.z && flat_pos.y < route_box.w
	) {
		col = over(col, route_line(flat_pos, flat_px));
	}
	if (col.a < 0.003) {
		discard;
	}
	ALBEDO = col.rgb;
	ALPHA = col.a;
}
