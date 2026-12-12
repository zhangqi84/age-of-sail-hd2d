// HD-2D 海上视图：陆地地表（正式版，由原型 sea_ground.gdshader 的“效果图 A0 + 区域过渡”写法整理而来）。
// - 地形按 16 格扇区画；顶点高度从区块的 16 位高度图取（RG 两字节，texelFetch 精确取格点，不插值）。
// - 各区块放在同一个世界坐标里（世界格绝对坐标，1 格 = 1 单位），tile_off 为本块左上角的位置。
//   区块贴图按块内坐标（wpos − tile_off）取；噪声与地表纹理按世界坐标取，相邻块接得上。
// - 散列用整数运算：世界坐标到 2160 格、再乘噪声频率也不失真（GPU 上基于 sin 的散列在大坐标下会丢掉细节）。
// - 地貌档案参数（地表颜色、模式权重等）是预烘焙的逐格参数贴图 pg_*（12 套档案按世界地貌权重混合）。
// - 只用 Mobile 与 Compatibility 渲染器也支持的特性（顶点取贴图、纹理数组、discard）。
shader_type spatial;

#include "hd2d_sea_lamps.gdshaderinc"

uniform sampler2DArray ground : source_color, filter_nearest_mipmap, repeat_enable;  // 层 = 群系 × 2 + 变体（原型 BIOMES 顺序）
uniform sampler2DArray canopy_normal : hint_normal, filter_linear_mipmap, repeat_enable;
// 区块贴图一律 repeat_disable：重复采样时区块边缘的线性过滤会混进另一侧边缘（RC-146，大西洋接缝）。
uniform sampler2D biome : filter_linear, repeat_disable;  // 每格 4 像素：R 原版沙漠格，G 岩地，B 河岸湿土带
uniform sampler2D coast : filter_linear, repeat_disable;  // 每格 8 像素：R 离岸距离（1 为水边，coast_range 格内渐变到 0），G 浮冰
uniform bool river_on = false;
uniform sampler2D pg_tint : source_color, filter_linear, repeat_disable;  // RGB land_tint，A beach_scale/10
uniform sampler2D pg_a : source_color, filter_linear, repeat_disable;  // RGB land_a，A rock_ground
uniform sampler2D pg_b : source_color, filter_linear, repeat_disable;  // RGB land_b，A desert_dunes
uniform sampler2D pg_sand : source_color, filter_linear, repeat_disable;
uniform sampler2D pg_ice_a : source_color, filter_linear, repeat_disable;
uniform sampler2D pg_ice_b : source_color, filter_linear, repeat_disable;
uniform sampler2D pg_rock : source_color, filter_linear, repeat_disable;
uniform sampler2D pg_mode : filter_linear, repeat_disable;  // 地表模式 1–4 的权重（模式 0 = 1 − 合计）
uniform vec2 region_size = vec2(320.0, 215.0);
uniform float coast_range = 2.4;
uniform float canopy_strength = 1.7;
uniform bool canopy_lit = true;  // 低档关：树冠法线贴图那一层光照
uniform vec3 tile_off = vec3(0.0);
uniform sampler2D hmap : filter_nearest, repeat_disable;  // 16 位高度：R 高字节、G 低字节，映射到 hrange
uniform vec2 hgrid = vec2(2561.0, 1721.0);
uniform vec2 hrange = vec2(-1.0, 3.0);
uniform float hscale = 0.9;
// 烘焙（bake_region.py）时水边一带的高度 = shore_slope × 离岸距离 + shore_base（高度图原始单位，未乘 hscale），
// 离岸约 0.27 格以内成立（再往里取陆地起伏）
uniform float shore_slope = 0.35;
uniform float shore_base = -0.02;
uniform bool coast_from_height = true;
// 按坡度上岩石色与明暗，让岸后山坡在俯视下看得出起伏。
// 注意：以下四个参数只有海战（BattleTerrain，按 battle.json 的 land 段）会打开；默认 0，海上视图不受影响。
// 坡度 = 1 − 法线 y；slope_from–slope_to 之间渐变。
uniform float slope_rock = 0.0;
uniform float slope_shade = 0.0;
uniform float slope_from = 0.08;
uniform float slope_to = 0.3;
uniform vec3 slope_tint = vec3(1.0);  // 岩色乘数（海战取暖灰）
// 按离岸距离分区（海战用，默认关）：zone_inland 为离岸格数（R，覆盖整块 region），zone_forest_from 格以内为
// 草原模式（台地草地），以外为森林模式（山坡林冠），交界前后 zone_band 格内按噪声参差过渡。打开后不再用区块的地表模式权重。
uniform bool zone_on = false;
uniform sampler2D zone_inland : filter_linear, repeat_disable;
uniform float zone_forest_from = 3.0;
uniform float zone_band = 0.8;

varying vec3 wpos;
varying vec3 wnrm;

float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p)) + ivec2(65536));
	uint h = (q.x * 1597334677u) ^ (q.y * 3812015801u);
	h *= 2654435769u;
	h ^= h >> 15u;
	h *= 2246822519u;
	h ^= h >> 13u;
	return float(h >> 8u) / 16777216.0;
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float hm(ivec2 t) {
	vec2 rg = texelFetch(hmap, clamp(t, ivec2(0), ivec2(hgrid) - 1), 0).rg;
	return mix(hrange.x, hrange.y, (rg.r * 65280.0 + rg.g * 255.0) / 65535.0) * hscale;
}

void vertex() {
	vec2 l = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz - tile_off.xz;
	vec2 st = region_size / (hgrid - 1.0);
	ivec2 t = ivec2(round(l / st));
	VERTEX.y = hm(t);
	NORMAL = normalize(vec3(hm(t - ivec2(1, 0)) - hm(t + ivec2(1, 0)), 2.0 * st.x, hm(t - ivec2(0, 1)) - hm(t + ivec2(0, 1))));
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 layer(int b, vec2 uv) {
	float v = step(0.5, vnoise(uv * 0.33 + (b == 0 ? 0.0 : float(b) * 7.13)));
	return texture(ground, vec3(uv * 0.5, float(b * 2) + v)).rgb;
}

// 地表模式取色：0 森林底色（base）、1 雪原、2 沙丘、3 草原、4 水田。fixed_desert：非沙漠档案里的原版沙漠格混入固定沙色的比例
vec3 land_col(int mode, vec2 q, vec3 base, vec3 land_a, vec3 land_b, float fixed_desert) {
	vec3 col = base;
	if (mode == 1) {
		float n = vnoise(q * 1.7) * 0.6 + vnoise(q * 6.0) * 0.4;
		col = mix(land_b, land_a, smoothstep(0.25, 0.75, n));
		float rk = smoothstep(0.68, 0.74, vnoise(q * 9.0 + 3.0)) * step(0.35, vnoise(q * 2.2));
		col = mix(col, vec3(0.42, 0.41, 0.4), rk * 0.9);
		col *= 0.9 + 0.12 * vnoise(q * 20.0);
	} else if (mode == 2) {
		float dn = vnoise(q * 0.55) * 0.65 + vnoise(q * 1.6) * 0.35;
		float ridge = fract(q.x * 0.55 + q.y * 0.95 + dn * 2.2);
		float shade = smoothstep(0.0, 0.55, ridge) * (1.0 - smoothstep(0.62, 0.72, ridge));
		float rip = sin((q.x * 2.4 + q.y * 4.1 + dn * 6.0) * 6.2832) * 0.5 + 0.5;
		col = mix(land_b, land_a, clamp(0.45 + shade * 0.4 + (dn - 0.5) * 0.5 + (rip - 0.5) * 0.06, 0.0, 1.0));
		col *= 0.92 + 0.16 * vnoise(q * 9.0);
		col = mix(col, mix(vec3(0.5, 0.36, 0.22), vec3(0.66, 0.5, 0.31), clamp(dn * 0.7 + rip * 0.35, 0.0, 1.0)), fixed_desert);
	} else if (mode == 4) {
		vec2 g = vec2(q.x * 1.9 + vnoise(q * 0.6) * 1.1, q.y * 2.3 + vnoise(q * 0.6 + 5.0) * 1.1);
		vec2 cell = floor(g);
		vec2 fr = fract(g);
		float k = hash(cell);
		col = mix(land_b, land_a, 0.45 + 0.55 * k);
		col *= 0.95 + 0.1 * vnoise(q * 14.0);
		col *= 0.93 + 0.07 * sin((k > 0.5 ? fr.x : fr.y) * 56.0);
		vec3 wcol = vec3(0.015, 0.075, 0.085);
		vec3 wlit = vec3(0.04, 0.17, 0.17);
		if (k > 0.975) {
			col = mix(col, mix(wcol, wlit, vnoise(q * 3.0)), 0.6);
		}
		float bund = 1.0 - smoothstep(0.0, 0.035, min(min(fr.x, 1.0 - fr.x), min(fr.y, 1.0 - fr.y)));
		col = mix(col, land_a * 1.1 + vec3(0.05, 0.04, 0.0), bund * 0.5);
		float n0 = vnoise(q * 0.3 + 9.0);
		vec2 gr = vec2(vnoise((q + vec2(0.05, 0.0)) * 0.3 + 9.0) - n0, vnoise((q + vec2(0.0, 0.05)) * 0.3 + 9.0) - n0) / 0.05;
		float ch = abs(n0 - 0.5) / max(length(gr), 0.03);
		float cw = 0.04 + 0.08 * vnoise(q * 0.7 + 2.0);
		col = mix(col, col * vec3(0.62, 0.7, 0.5), (1.0 - smoothstep(cw, cw * 2.4, ch)) * 0.7);
		float wet = 1.0 - smoothstep(cw * 0.6, cw, ch);
		col = mix(col, mix(wcol, wlit, smoothstep(0.0, cw, ch) * 0.8 + 0.2 * vnoise(q * 6.0)), wet);
	} else if (mode == 3) {
		float n = vnoise(q * 0.8) * 0.55 + vnoise(q * 4.0) * 0.3 + vnoise(q * 15.0) * 0.15;
		col = mix(land_b, land_a, smoothstep(0.2, 0.8, n));
		col *= 0.9 + 0.2 * vnoise(q * 22.0);
	}
	return col;
}

void fragment() {
	vec2 lxz = wpos.xz - tile_off.xz;
	if (any(lessThan(lxz, vec2(0.0))) || any(greaterThan(lxz, region_size))) {
		discard;  // 扇区超出本块的部分（大西洋接缝处两块并排显示时不重叠）
	}
	vec2 puv = clamp(lxz / region_size, vec2(0.0), vec2(1.0));
	vec4 t0 = texture(pg_tint, puv);
	vec4 ta = texture(pg_a, puv);
	vec4 tb = texture(pg_b, puv);
	vec3 land_tint = t0.rgb;
	float beach_scale = t0.a * 10.0;
	vec3 land_a = ta.rgb;
	float rock_ground = ta.a;
	vec3 land_b = tb.rgb;
	float dunes = tb.a;
	vec3 sand_tint = texture(pg_sand, puv).rgb;
	vec3 ice_a = texture(pg_ice_a, puv).rgb;
	vec3 ice_b = texture(pg_ice_b, puv).rgb;
	vec3 rock_tint = texture(pg_rock, puv).rgb;
	vec4 m = texture(pg_mode, puv);
	float mw[5] = {max(0.0, 1.0 - m.r - m.g - m.b - m.a), m.r, m.g, m.b, m.a};
	vec2 texel = (floor(wpos.xz * 64.0) + 0.5) / 64.0;
	vec2 buv = (texel - tile_off.xz) / region_size;
	vec4 a = texture(biome, buv);
	vec2 b = texture(coast, buv).rg;
	vec2 q = wpos.xz;
	if (zone_on) {
		float edge = texture(zone_inland, (wpos.xz - tile_off.xz) / region_size).r + (vnoise(q * 0.45) - 0.5) * zone_band * 2.0;
		float fw = smoothstep(zone_forest_from - zone_band, zone_forest_from + zone_band, edge);
		mw[0] = fw;
		mw[1] = 0.0;
		mw[2] = 0.0;
		mw[3] = 1.0 - fw;
		mw[4] = 0.0;
	}
	vec3 col = layer(0, q) * land_tint;
	float cv = step(0.5, vnoise(q * 0.33));
	// 沙漠格（原版 0x59）画沙丘；沙丘比例按沙漠层平滑过渡，阈值上叠低频噪声
	float dz = smoothstep(0.25, 0.75, a.r + (vnoise(q * 0.7 + 3.0) - 0.5) * 0.3) * dunes;
	float add_d = (mw[0] + mw[3] + mw[4]) * dz;
	float fixed_desert = add_d / max(mw[2] + add_d, 0.0001);
	float keep = 1.0 - dz;
	mw[2] += add_d;
	mw[0] *= keep;
	mw[3] *= keep;
	mw[4] *= keep;
	vec3 base = col;
	col = vec3(0.0);
	for (int mi = 0; mi < 5; mi++) {
		if (mw[mi] > 0.004) {
			col += mw[mi] * land_col(mi, q, base, land_a, land_b, fixed_desert);
		}
	}
	float rg = rock_ground * smoothstep(0.35, 0.75, a.g + (vnoise(q * 1.9) - 0.5) * 0.35);
	// 离岸距离（格）。烘焙贴图在陆地遮罩外（海里）写的是 0，按线性插值取时，水边每格 8 像素的阶梯处会从“贴水”
	// 跳成“离岸很远”，斜着走的海岸上沙滩断成一排锯齿（用户 2026-10-21）。水边 0.27 格以内改按地形高度反推：
	// 高度在网格里连续插值，等值线是平滑曲线；再往里用贴图
	float cb = texture(coast, lxz / region_size).r;
	float cd = cb > 0.001 ? (1.0 - cb) * coast_range : coast_range;
	if (coast_from_height) {
		float cd_h = max(wpos.y / hscale - shore_base, 0.0) / shore_slope;
		cd = mix(cd_h, max(cd, cd_h), smoothstep(0.18, 0.27, cd_h));
	}
	if (canopy_lit && cd > 0.72 && mw[0] >= 0.5 && rg < 0.5) {
		vec3 nm = texture(canopy_normal, vec3(q * 0.5, cv)).rgb * 2.0 - 1.0;
		vec3 nw = normalize(wnrm + vec3(nm.x, 0.0, nm.y) * canopy_strength / max(nm.z, 0.2));
		NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	}
	vec3 rk3 = layer(3, q);
	col = mix(col, vec3(dot(rk3, vec3(0.3, 0.5, 0.2))) * rock_tint, rg);
	// 海岸：水边 → 宽窄不一的沙滩 → 橄榄色草地 → 参差的林缘（照效果图 A0）
	if (cd < coast_range) {
		float ws = (0.05 + 0.12 * smoothstep(0.3, 0.8, vnoise(q * 0.9))) * beach_scale + (vnoise(q * 9.0) - 0.5) * 0.03;
		float wg = ws + 0.04 + 0.16 * vnoise(q * 1.3 + 4.0) + (vnoise(q * 11.0) - 0.5) * 0.05;
		vec3 sand_c = mix(layer(4, q) * vec3(1.0, 0.92, 0.75), vec3(0.62, 0.5, 0.3), 0.45) * sand_tint;
		vec3 grass_c = mix(vec3(0.06, 0.1, 0.025), vec3(0.11, 0.14, 0.04), vnoise(q * 6.0)) * (0.8 + 0.4 * vnoise(q * 23.0));
		if (cd < ws) {
			col = sand_c * mix(0.78, 1.0, smoothstep(0.0, 0.06, cd));
		} else if (cd < wg && mw[0] >= 0.5) {
			col = mix(sand_c * 0.85, grass_c, smoothstep(ws, ws + 0.05, cd));
		}
	}
	// 浮冰（原版 0x51）：一块块白色冰板，板间蓝灰裂缝
	if (b.g > 0.5) {
		vec2 g = q * 0.75;
		vec2 ig = floor(g);
		float md = 9.0;
		float md2 = 9.0;
		for (int yy = -1; yy <= 1; yy++) {
			for (int xx = -1; xx <= 1; xx++) {
				vec2 c2 = ig + vec2(float(xx), float(yy));
				vec2 pnt = c2 + vec2(hash(c2), hash(c2 + 7.7));
				float dd = length(g - pnt);
				if (dd < md) { md2 = md; md = dd; } else if (dd < md2) { md2 = dd; }
			}
		}
		float crack = 1.0 - smoothstep(0.1 + 0.08 * hash(ig), 0.2 + 0.08 * hash(ig), md2 - md);
		col = mix(ice_b, ice_a, vnoise(q * 3.0));
		col *= 1.0 + 0.08 * (1.0 - smoothstep(0.2, 0.34, md2 - md));
		col = mix(col, vec3(0.01, 0.07, 0.17), crack);
	}
	if (slope_rock > 0.0 || slope_shade > 0.0) {
		float sl = 1.0 - clamp(wnrm.y, 0.0, 1.0);
		float steep = smoothstep(slope_from, slope_to, sl + (vnoise(q * 1.3) - 0.5) * 0.08);
		col = mix(col, vec3(dot(rk3, vec3(0.3, 0.5, 0.2))) * rock_tint * 1.1 * slope_tint, steep * slope_rock);
		col *= 1.0 - slope_shade * smoothstep(0.0, slope_to, sl);
	}
	// 水下（被海面遮住，只在岸线边缘露出）：压暗偏蓝
	if (wpos.y < 0.0) {
		col = mix(col, vec3(0.2, 0.32, 0.36), clamp(-wpos.y * 4.0, 0.0, 0.7));
	}
	if (river_on) {
		float rb = a.b * dunes;
		col = mix(col, col * vec3(0.58, 0.56, 0.48), rb * 0.55);
	}
	ALBEDO = col;
	if (lamp_count > 0) {
		EMISSION = col * lamp_light(wpos, normalize(wnrm));
	}
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}
