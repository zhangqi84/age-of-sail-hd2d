// HD-2D 海上视图：海面（正式版，由原型 sea_water.gdshader 的“效果图 A0 + 区域过渡”写法整理而来）。
// - 水色按离岸距离（区块预烘焙的 depth：离岸格数 / 6）由贴岸潟湖色、浅水色渐变到外海、深海；海色参数为逐格参数贴图 pw_*。
// - 浪涌：waves 为几列正弦浪（kx, kz, 振幅, 角频率），顶点起伏（detail ≥ 1）、法线与明暗跟着动，近岸渐小；
//   Hd2dSeaSwell 用同一公式在 CPU 上算船所在处的浪高与坡度。时间用 wave_time（脚本给），不用 TIME。
// - 近岸浪线、航迹（trail：船最近的路线）、船首浪、暴风（垂直风向的碎浪线、零星碎浪、顺风风痕、雨点水花）。
// - 各区块放在同一个世界坐标里，tile_off 为本块左上角；散列用整数运算，世界坐标到 2160 格也不失真。
// - 区块贴图（depth、river、pw_*）一律 repeat_disable：默认重复采样时，线性过滤在区块边缘会混进贴图另一侧边缘的值，
//   大西洋接缝两块并排处画出一道亮竖线（RC-146）。
// - detail：0 低档（不做零星碎浪、法线贴图只取一层）、1 中档、2 高档。只用 Mobile 与 Compatibility 也支持的特性。
// - cell_meters：一格合多少世界米。海上视图 1 格 = 1 米（默认）；城市港内水面（Hd2dCityHarbor）1 格按 5 米，
//   浪、水纹与离岸距离都按格算，起伏高度再换回米。
shader_type spatial;

#include "hd2d_sea_lamps.gdshaderinc"

uniform sampler2D depth_tex : filter_linear, repeat_disable;  // R：离岸格数 / 6（0 岸边 → 1 外海）
uniform sampler2D normal_tex : hint_normal, filter_linear, repeat_enable;
uniform sampler2D river_tex : filter_linear, repeat_disable;  // 每格 8 像素：R 河道内，G 离岸深度（0 岸边 → 1 河心）
uniform bool river_on = false;
uniform sampler2D pw_open : source_color, filter_linear, repeat_disable;  // RGB sea_open，A shore_width/4
uniform sampler2D pw_deep : source_color, filter_linear, repeat_disable;  // RGB sea_deep，A spark/4
uniform sampler2D pw_shore : source_color, filter_linear, repeat_disable;  // RGB sea_shore，A surf/2
uniform sampler2D pw_lagoon : source_color, filter_linear, repeat_disable;  // RGB lagoon，A ripple/4
uniform sampler2D pw_misc : filter_linear, repeat_disable;  // R shore_edge，G 三段浅水的权重
uniform sampler2D pw_river : source_color, filter_linear, repeat_disable;  // RGB 河水色（sea_river），A 海面逆光强度 glare_sea/4
uniform float line_min_surf = 0.0;  // 近岸浪线的浪花量门槛（见“近岸浪线”处）
uniform vec2 region_size = vec2(320.0, 215.0);
uniform vec3 tile_off = vec3(0.0);
uniform vec3 glare_sea_col : source_color = vec3(1.0, 0.85, 0.6);  // 逆光颜色（与画面逆光层同色，视图按镜头处地貌给）
uniform vec2 wind_dir = vec2(1.0, 0.0);
uniform float wind = 0.4;  // 0–1
uniform float storm = 0.0;
uniform int detail = 2;
uniform float cell_meters = 1.0;
// 贴岸碎浪斑点与闪烁高光点的频率倍数：海上 1；城市港内取 cell_meters，斑点回到与海上相同的实际大小（否则放大成方块）。
uniform float fleck_scale = 1.0;
// 高光闪点：spark_gain 为出现概率倍数，spark_focus 为向逆光处收拢的指数；航行与海战分别按场景覆盖。
uniform float spark_gain = 1.0;
uniform float spark_focus = 1.0;
// 航行视图独有，港内和海战默认静流。shape：浪距、推进速度、坡宽比、泡沫门槛。
uniform vec2 current_dir = vec2(0., -1.);
uniform float current_strength = 0.;
uniform float current_phase = 0.;
uniform float current_lateral = 0.;
uniform vec4 current_shape = vec4(2., 0., 1., 1.);
uniform float wave_time = 0.0;
uniform vec4 waves[6];
uniform int wave_n = 0;
uniform float wave_amp_sum = 1.0;
// 顶点起伏整体抬高 swell_rest 倍振幅和：海上为 0（浪绕水面上下）；城市港内为 1（浪谷不低于静水面，
// 不沉到地面层水格占位色下面露出纯色，RC-113）。
uniform float swell_rest = 0.0;
uniform bool wake_on = true;
uniform vec4 trail[16];  // xz 世界坐标，z 时间先后（0 新 1 旧），w 当时的速度比
uniform int trail_n = 0;
uniform vec2 ship_pos = vec2(0.0);
uniform vec2 ship_fwd = vec2(1.0, 0.0);
uniform float ship_len = 2.0;
uniform float ship_speed = 0.0;  // 0–1

varying vec2 gxz;  // 起伏之前的世界坐标

float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p)) + ivec2(65536));
	uint h = (q.x * 1597334677u) ^ (q.y * 3812015801u);
	h *= 2654435769u;
	h ^= h >> 15u;
	h *= 2246822519u;
	h ^= h >> 13u;
	return float(h >> 8u) / 16777216.0;
}

float vnoise(vec2 q) {
	vec2 i = floor(q);
	vec2 f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

// 浪高与两个方向的斜率（x：dh/dx，y：dh/dz，z：h）；与 Hd2dSeaSwell.at() 同一公式
vec3 swell(vec2 x) {
	vec3 r = vec3(0.0);
	for (int i = 0; i < 6; i++) {
		if (i >= wave_n) {
			break;
		}
		vec4 w = waves[i];
		float ph = w.x * x.x + w.y * x.y - w.w * wave_time + float(i) * 1.7;
		r.z += w.z * sin(ph);
		r.xy += w.z * cos(ph) * w.xy;
	}
	return r;
}

// 区块外的离岸距离：false（海上、海战）一律当外海；true（城市港内水面向地图外延伸，hd2d.md §6）取最近的边缘，
// 延伸部分与地图边的水色、浪线连成一片，不在地图边出现深浅分界。
uniform bool clamp_outside = false;

// 贴岸碎浪另用一份离岸距离（depth_tex 的 G）：只有海战绘制岸图打开（RC-372）；海上航行、城市港内不开，一切照旧。
uniform bool surf_own = false;
// RC-424：绘制岸图海战的碎浪不再沿规则岸线排成一条等距等亮的直线（只在 surf_own 时生效）。
// surf_warp：与岸图 edge_bend 同一噪声（同散列、同 shore_warp_freq、同偏移）的扭动幅度，碎浪跟着扭过的岸图边缘走；
// surf_jitter：再叠一层小扰动（幅度）；surf_gate_freq：沿岸成簇、留空的低频门频率；surf_width：碎浪带宽度范围。
uniform float surf_warp = 0.0;
uniform float surf_jitter = 0.0;
uniform float surf_gate_freq = 0.18;
uniform vec2 surf_width = vec2(0.05, 0.18);
// RC-419（第二轮）：碎浪与浅水带的反照率按通道再乘 surf_hue，抵掉黄昏、夜里光色把白浪照成粉褐、青水照灰的偏色；
// 海战按“白天光色 / 当前光色”（各自按亮度归一）算出，只改色相不提亮，亮度仍随光照降。白天与海上视图为 1，照旧。
uniform vec3 surf_hue = vec3(1.0);
// 碎浪明度倍数：海战按“岸图明度（sprite_tint）/ 海面受光明度”算，让碎浪与岸图白沫同亮。1 照旧。
uniform float surf_gain = 1.0;

// RC-419：海战绘制岸图的浅水带与近岸浪线。离岸距离按规则六边格算，纵向岸（陆地在左右）只有很小的格边锯齿，
// 浅水带成了笔直的竖条。shore_warp 为离岸距离的低频扭曲幅度（与离岸距离同单位），shore_warp_freq 为扭曲的
// 空间频率；只按世界坐标取值噪声，同一地点每次形状相同、不随帧变。0 为不扭（海上航行、城市港内不设，一切照旧）。
// lagoon_width、lagoon_sat 为浅水带宽度与潟湖色饱和度的倍数，1 为照旧。
// shore_soft > 0 时浅水带改成向外海渐隐（绘制岸图海战）：靠岸一侧从离岸 0 起就是潟湖色（不淡入：规则六边格的
// 尖角处岸图透明而离岸距离为 0，淡入会在那里露出一排深色梯形），
// 外侧从 shore_width / 2 起经 shore_soft 淡出到深水；整体强度 shore_band，再乘光照预设 sprite_tint 的亮度
// （shore_dim，黄昏、夜里跟着压暗）。0 为照旧（硬边浅水带）。
uniform float shore_warp = 0.0;
uniform float shore_warp_freq = 0.16;
uniform float lagoon_width = 1.0;
uniform float lagoon_sat = 1.0;
uniform float shore_soft = 0.0;
uniform float shore_band = 1.0;
uniform vec3 shore_dim = vec3(1.0);
// shore_dim 压浅水带强度的比例（1 照旧）：光照本身已经压暗浅水，再全量压强度，黄昏只剩贴岸一线青。
uniform float shore_dim_mix = 1.0;
// 近岸浪线的强度倍数：绘制岸图海战里岸图自己画了浪花，浪线压到很淡（不沿浅水带外缘描一道边）。1 为照旧。
uniform float shore_lines = 1.0;

// 只在近岸约 3 倍幅度内起作用：外海的深浅渐变不动。对称扭曲（±1 倍幅度），平均宽度不变。
float shore_bend(vec2 q, float d) {
	if (shore_warp <= 0.0) {
		return 0.0;
	}
	float n = (vnoise(q * shore_warp_freq + vec2(17.3, 5.1)) - 0.5) * 1.5
		+ (vnoise(q * shore_warp_freq * 2.7 + vec2(3.7, 41.9)) - 0.5) * 0.5;
	float near = 1.0 - smoothstep(shore_warp * 2.0, shore_warp * 3.5, d);
	return clamp(n * 2.0, -1.0, 1.0) * shore_warp * near;
}

float surf_dist(vec2 l, float ds) {
	if (!surf_own || any(lessThan(l, vec2(0.0))) || any(greaterThan(l, region_size))) {
		return ds;
	}
	return textureLod(depth_tex, l / region_size, 0.0).g * 6.0;
}

float shore_dist(vec2 l) {
	if (clamp_outside) {
		l = clamp(l, vec2(0.0), region_size);
	} else if (any(lessThan(l, vec2(0.0))) || any(greaterThan(l, region_size))) {
		return 6.0;  // 区块外一律当外海
	}
	return textureLod(depth_tex, l / region_size, 0.0).r * 6.0;
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz / cell_meters;
	gxz = w.xz;
	if (detail >= 1) {
		float att = smoothstep(0.4, 2.5, shore_dist(w.xz - tile_off.xz));
		VERTEX.y += (swell(w.xz).z + wave_amp_sum * swell_rest) * att * cell_meters;
	}
}

// 三个尺度的起伏共同扰动波面，前坡短、后坡长。只在细浪与大浪重叠时翻沫，避免整段浪脊发白。
vec3 current_crest(vec2 q, float fleck) {
	vec2 side = vec2(-current_dir.y, current_dir.x);
	vec2 p = vec2(dot(q, current_dir) / current_shape.x - current_phase, dot(q, side) - current_lateral);
	// 随流移动的短弧各自错开。弧梢渐平，静水间隙消除平行长条和规则网格。
	float pool = vnoise(p * vec2(.46, .53));
	float chop = detail > 0 ? vnoise(p * vec2(3.2, 3.45) + vec2(wave_time * .16, 0.)) : fleck;
	float wrinkle = detail == 2 ? vnoise(p * vec2(7.8, 6.3) - vec2(0., wave_time * .24)) : fleck;
	vec2 slot = vec2(p.x, p.y * .48);
	slot.y += .38 * (pool - .5);
	slot.x += hash(vec2(floor(slot.y), 27.)) + .48 * (pool - .5);
	vec2 cell = floor(slot);
	// 以随流移动的浪峰编号稳定抽去一半，主峰和副峰一起隐去，保留原来的波形、亮度与速度。
	if (hash(cell + vec2(73., 101.)) < .5) { return vec3(0.); }
	// 只在稀疏的水域成簇露出浪尖。门随洋流移动，空白处保持原来的水色和起伏。
	float bank = vnoise(cell * vec2(.33, .60) + vec2(17., 5.));
	float density = .64 * bank + .36 * hash(cell + 29.);
	float active_crest = smoothstep(.67 - .075 * current_strength, .80 - .075 * current_strength, density);
	if (active_crest <= .001) { return vec3(0.); }
	float seed = hash(cell);
	float tilt = hash(cell + 13.) - .5;
	vec2 d = fract(slot) - .5;
	float y = (d.y + .12 * tilt) / (.22 + .20 * seed);
	float tip = 1. - smoothstep(.32, 1., abs(y));
	float ripple = .07 * (chop - .5) + .034 * (wrinkle - .5) + .04 * (fleck - .5);
	float x = d.x + .36 * (seed - .5) + .22 * y * y + .24 * y * tilt + ripple;
	float front = .16 + .042 * wrinkle;
	float lit = (1. - smoothstep(.0, front, x)) * smoothstep(-.12, .014, x);
	float dark = smoothstep(-front * current_shape.z, -.03, x) * (1. - smoothstep(-.11, .018, x));
	float cover = active_crest * tip * (1. - smoothstep(.32, .5, abs(d.x)));
	float spray = .41 * fleck + .22 * wrinkle + .24 * chop + .13 * pool;
	// 用顺流轴上的正弦水平位移导数近似浪头压缩，只在前坡最挤处破碎。
	// 仅用其明暗与泡沫，不改网格位置，船与海面的浪高仍由 swell 决定。
	float compression = max(0., cos(clamp((x - .024) / front, -1., 1.) * PI));
	float foam = smoothstep(current_shape.w - .055, current_shape.w + .055, spray) * compression;
	if (detail == 2 && current_strength > .55) {
		float small = (1. - smoothstep(.02, .13, abs(x + .26 + ripple))) * smoothstep(.38, .68, spray);
		lit += .48 * small;
		foam += small * current_strength * .55;
	}
	float crest = smoothstep(.26, .72, .44 * pool + .56 * chop);
	return cover * vec3(lit * (.12 + crest), dark * (.48 + .64 * chop), min(1., foam));
}

void fragment() {
	vec2 q = gxz;
	vec2 l = q - tile_off.xz;
	vec2 puv = clamp(l / region_size, vec2(0.0), vec2(1.0));
	vec4 o = texture(pw_open, puv);
	vec4 d0 = texture(pw_deep, puv);
	vec4 s0 = texture(pw_shore, puv);
	vec4 l0 = texture(pw_lagoon, puv);
	vec4 m0 = texture(pw_misc, puv);
	vec3 mock_open = o.rgb;
	float shore_width = o.a * 4.0;
	vec3 mock_deep = d0.rgb;
	float spark_amount = d0.a * 4.0;
	vec3 mock_shore = s0.rgb;
	float surf_amount = s0.a * 2.0;
	vec3 lagoon = l0.rgb;
	float ripple_amount = l0.a * 4.0;
	float shore_edge = m0.r;
	float shore3 = m0.g;
	vec4 r0 = texture(pw_river, puv);
	vec3 river_col = r0.rgb;
	float glare_sea = r0.a * 4.0;
	float t = wave_time + 7.3;
	// 水深：像素台阶（每格 32 像素）取一份给色带，平滑坐标取一份给浅水与浪花
	vec2 p = (floor(q * 32.0) + 0.5) / 32.0;
	float dist = shore_dist(p - tile_off.xz);
	dist = max(dist + shore_bend(p, dist), 0.0);
	float ds = shore_dist(l);
	// 固定在接收像素的原始岸距，严禁使用扭曲岸线或航迹采样点的岸距。
	float sea_mask = current_strength > 0. ? smoothstep(detail == 0 ? .55 : .4, 2.5, ds) : 0.;
	float ds_w = ds + shore_bend(q, ds);  // 不截断：渐隐的内缘也跟着扭
	ds = max(ds_w, 0.0);
	shore_width *= lagoon_width;
	lagoon = mix(vec3(dot(lagoon, vec3(0.299, 0.587, 0.114))), lagoon, lagoon_sat);
	float jitter = (vnoise(p * 0.9) - 0.5) * 0.22 + (vnoise(p * 3.1) - 0.5) * 0.08;
	vec3 col = mix(mock_open, mock_deep, smoothstep(1.0, 6.0, dist + jitter * 3.0));
	vec3 deep_c = col;
	// 浅水：贴岸潟湖色 → 浅水色 → 外海（全球区域三段；与 S1 两段写法按 shore3 权重混合）
	float dsn = ds + (vnoise(q * 2.3) - 0.5) * 0.25 * max(1.0, shore_width / 0.7);
	vec3 shallow_c = mix(lagoon, mock_shore, smoothstep(0.0, shore_width * 0.55, dsn));
	float sh3 = smoothstep(shore_width * (1.0 - shore_edge), shore_width, dsn);
	vec3 col3 = mix(shallow_c, col, sh3);
	float sh1 = smoothstep(0.0, 0.7, ds + (vnoise(q * 2.3) - 0.5) * 0.25);
	vec3 col1 = mix(mock_shore, col, sh1);
	float sh = mix(sh1, sh3, shore3);
	col = mix(col1, col3, shore3);
	if (shore_soft > 0.0) {
		float reach = shore_width * 0.5 + shore_soft;
		float outer = 1.0 - smoothstep(shore_width * 0.5, reach, ds_w);
		vec3 band_c = mix(lagoon, mock_shore, smoothstep(0.0, reach, ds_w)) * surf_hue;
		float k = outer * shore_band * mix(1.0, dot(shore_dim, vec3(0.299, 0.587, 0.114)), shore_dim_mix);
		col = mix(deep_c, band_c, k);
		sh = 1.0 - k;
	}
	col += (1.0 - sh) * (vnoise(q * 18.0 + vec2(0.0, t * 0.2)) - 0.5) * vec3(0.05, 0.08, 0.08);
	float rin = 0.0;
	if (river_on) {
		vec2 rv = texture(river_tex, puv).rg;
		sea_mask *= 1. - rv.r;
		rin = rv.r * shore3;
		vec3 rcol = mix(river_col * 1.5 + vec3(0.02, 0.05, 0.04), river_col, smoothstep(0.0, 0.8, rv.g));
		rcol += (vnoise(q * 9.0 + vec2(t * 0.1, 0.0)) - 0.5) * 0.04;
		col = mix(col, rcol, rin);
		spark_amount *= 1.0 - rin;
		ripple_amount *= 1.0 - 0.7 * rin;
	}
	// 贴岸碎浪
	float surf_w = 0.05 + 0.13 * vnoise(q * 1.1 + 2.0);
	float fleck = vnoise(q * 14.0 * fleck_scale + vec2(t * 0.15, 0.0)) * 0.6 + vnoise(q * 31.0 * fleck_scale) * 0.4;
	float surf_d = surf_dist(l, ds);
	float fleck_cut = step(0.5, fleck);
	if (surf_own) {
		// RC-424：位置跟岸图边缘扭动并加小扰动；宽度随沿岸变化；低频门成簇留空；斑点有深有浅、靠岸更密。
		float bend = (vnoise(q * shore_warp_freq + vec2(17.3, 5.1)) - 0.5) * 1.5
			+ (vnoise(q * shore_warp_freq * 2.7 + vec2(3.7, 41.9)) - 0.5) * 0.5;
		// 只取扭动的一部分：离岸距离在岸图边缘以内截成 0，整份扭动往外推会把整段碎浪推出带外（第一轮实拍几乎一粒不剩）。
		surf_d = max(
			surf_d + surf_warp * 0.4 * clamp(bend * 2.0, -1.0, 1.0) + (vnoise(q * 0.9 + 7.0) - 0.5) * 2.0 * surf_jitter, 0.0
		);
		surf_w = mix(surf_width.x, surf_width.y, vnoise(q * 0.7 + 2.0));
		// 成簇留空：低处只稀不断（下限 0.45），空档不超过约 2 格。
		float gate = mix(0.45, 1.0, smoothstep(0.3, 0.55, vnoise(q * surf_gate_freq + vec2(11.0, 3.0))));
		fleck_cut = smoothstep(0.42, 0.62, fleck) * (1.0 - 0.5 * smoothstep(0.0, surf_w, surf_d)) * gate;
	}
	float surf = (1.0 - smoothstep(surf_w * 0.4, surf_w, surf_d)) * fleck_cut;
	col = mix(col, vec3(0.9, 0.95, 0.96) * surf_hue * surf_gain, surf * 0.7 * surf_amount * (1.0 - rin));
	col = mix(col, col * vec3(0.55, 0.6, 0.65), storm);
	// 浪涌
	float foam_add = 0.0;
	float att = smoothstep(0.4, 2.5, dist) * (1.0 - rin);
	vec3 sw = swell(q);
	vec3 swn = normalize(vec3(-sw.x * att, 1.0, -sw.y * att));
	float hn = sw.z / max(wave_amp_sum, 1e-4);
	col *= 1.0 + hn * att * (0.07 + 0.1 * storm);
	float flow = current_strength * sea_mask;
	vec2 wd = normalize(wind_dir);
	float quiet = sea_mask * (.65 + .35 * (1. - max(0., dot(current_dir, wd))));
	vec2 wq = vec2(dot(q, wd), dot(q, vec2(-wd.y, wd.x)));  // x 顺风、y 横风
	if (storm > 0.0) {
		// 暴风：海色压暗偏灰绿；浪尖白沫是垂直风向的一道道碎浪线（弯折、断开、边缘碎成斑点、下风侧拖碎沫），
		// 另有零星冒出又散开的短碎浪（中、高档）、顺风细长风痕、雨点溅起的小水花
		col = mix(col, col * vec3(0.5, 0.58, 0.6) + vec3(0.012, 0.028, 0.03), storm * 0.75);
		float big = smoothstep(-0.1, 0.55, hn + (vnoise(vec2(wq.x * 0.45, wq.y * 0.3) + 7.0) - 0.5) * 0.8);
		float bend = vnoise(vec2(wq.x * 0.3, wq.y * 0.45)) * 5.0 + vnoise(vec2(wq.x * 0.9, wq.y * 1.3) + 3.0) * 1.5;
		float ph2 = wq.x * 2.5 - wave_time * 1.7 + bend;
		float line_c = smoothstep(0.86, 0.99, sin(ph2));
		float trail_c = smoothstep(0.3, 0.95, sin(ph2 - 0.8)) * 0.4;
		float seg = smoothstep(0.32, 0.58, vnoise(vec2(wq.x * 0.8, wq.y * 0.55) + vec2(-wave_time * 0.25, 13.0)));
		float fine = vnoise(q * 8.0 + wd * wave_time * 0.8) * 0.5 + vnoise(q * 19.0 - wd * wave_time) * 0.3 + vnoise(q * 41.0) * 0.2;
		float speck = smoothstep(0.38, 0.62, fine);
		float crest_f = (line_c * mix(speck, 1.0, line_c * line_c) + trail_c * speck * speck) * seg * big;
		if (detail >= 1) {
			vec2 cs = vec2(1.4, 0.9);
			vec2 cc = floor(wq / cs);
			float hh = hash(cc + 31.0);
			float lf = fract(wave_time * 0.3 + hh * 7.0);
			vec2 ctr = (cc + vec2(0.25 + 0.5 * hash(cc + 5.0), 0.25 + 0.5 * hash(cc + 9.0))) * cs;
			vec2 dl = wq - ctr - vec2(lf * 0.35, 0.0);
			float len_c = 0.25 + 0.35 * hash(cc + 2.0);
			float dash = 1.0 - smoothstep(0.6, 1.0, length(vec2(dl.x / (0.06 + 0.05 * lf), dl.y / (len_c * (0.4 + 0.6 * lf)))));
			dash *= step(0.68, hash(cc + floor(wave_time * 0.3 + hh * 7.0) * 3.7)) * smoothstep(0.0, 0.15, lf) * (1.0 - smoothstep(0.55, 1.0, lf));
			crest_f = max(crest_f, dash * speck * (0.5 + 0.5 * big));
		}
		// 把破碎水沫锁在实际迎风坡和浪峰。复用上面的噪声，不增加纹理采样。
		if (detail >= 1 && wake_on) {
			float lip = smoothstep(.29, .66, hn + (fine - .48) * .48);
			float face = smoothstep(-.12, .21, -dot(sw.xy, wd));
			col = mix(col * (.76 + .31 * face), vec3(.029,.194,.209), lip * .65 * att);
			crest_f = max(crest_f * .64, lip * (.26 + .86 * speck) * (.53 + .47 * face));
		}
		float streak = vnoise(vec2(wq.x * 0.1 - wave_time * 0.15, wq.y * 4.0));
		streak = smoothstep(0.72, 0.84, streak) * (0.3 + 0.7 * vnoise(vec2(wq.x * 0.7, wq.y * 9.0)));
		vec2 sc2 = floor(q * 6.0);
		float tt2 = wave_time * 2.2 + hash(sc2) * 9.0;
		float life = fract(tt2);
		float splash = step(0.94, hash(sc2 + floor(tt2) * 7.3)) * (1.0 - life) * step(length(fract(q * 6.0) - 0.5), 0.1 + 0.22 * life);
		crest_f = mix(crest_f, speck * smoothstep(.64, .87, fine), quiet);
		streak *= 1. - quiet;
		foam_add = max(foam_add, (crest_f * 0.9 + streak * 0.22) * storm * att + splash * 0.45 * storm);
	}
	// 近岸浪线：随浪涌节奏一道道推向岸边，宽窄断续（暴风时更宽更密）
	float sl = sin(dist * 6.5 + wave_time * (1.4 + storm) + vnoise(q * 0.6) * 5.0);
	float band = (1.0 - smoothstep(0.1, 0.8 + storm * 1.4, dist)) * smoothstep(0.03, 0.15, dist);
	float brk = smoothstep(0.4, 0.65, vnoise(q * 2.2 + 3.0)) * (0.5 + 0.5 * vnoise(q * 9.0));
	// line_min_surf（港内按区给，缺省 0 不起作用）：浪花量低于它的近岸不画浪线（北欧港静水面上一道道淡色弧线，
	// 主导 2026-11-21 斯德哥尔摩 37）。海上视图不设，画面不变。
	float line_gate = line_min_surf > 0.0 ? smoothstep(line_min_surf * 0.6, line_min_surf, surf_amount) : 1.0;
	foam_add = max(foam_add, smoothstep(0.9, 0.99, sl) * band * brk * (0.35 + 0.45 * storm) * surf_amount * line_gate * shore_lines * (1.0 - rin));
	if (flow > 0.) {
		vec3 ridge = current_crest(q, fleck);
		float power = sea_mask * (.20 + .80 * current_strength);
		col = mix(col, col * vec3(.21, .39, .65), power * ridge.y);
		col += vec3(.015, .082, .101) * power * ridge.x;
		col = mix(col, vec3(.94, .92, .79), ridge.z * sea_mask * (.020 + .128 * current_strength) * smoothstep(.44, .82, fleck));
		vec2 slope = current_dir * (ridge.x - ridge.y * .6) * power * .125;
		swn = normalize(vec3(swn.xz * (1. - .68 * quiet) + slope, swn.y).xzy);
	}
	if (wake_on && trail_n > 1) {
		float along = dot(current_dir, ship_fwd) * flow;
		vec2 side = vec2(-ship_fwd.y, ship_fwd.x);
		float across = dot(current_dir, side) * flow;
		vec2 drift = ship_len * (.35 * across * side - .25 * max(0., along) * ship_fwd);
		// 航迹：到船走过的折线的最近距离与那一点的时间先后，统一算一次；两道波臂越往后越宽越淡，中间一条翻白的水
		float bd = 99.0;
		float age = 1.0;
		float spd = 0.0;
		for (int i = 0; i < 15; i++) {
			if (i + 1 >= trail_n) {
				break;
			}
			vec4 a = trail[i];
			vec4 b = trail[i + 1];
			a.xy += drift * a.z * a.z;
			b.xy += drift * b.z * b.z;
			vec2 ab = b.xy - a.xy;
			float tt3 = clamp(dot(q - a.xy, ab) / max(dot(ab, ab), 1e-5), 0.0, 1.0);
			float d = length(q - (a.xy + ab * tt3));
			if (d < bd) {
				bd = d;
				age = mix(a.z, b.z, tt3);
				spd = mix(a.w, b.w, tt3);
			}
		}
		age *= 1. - .24 * max(0., along);
		float w = ship_len * (0.07 + 0.3 * age);
		float arm = exp(-pow(abs(bd - w) / (0.04 + 0.07 * age), 2.0)) * 0.55;
		float wash = (1.0 - smoothstep(0.0, w * 0.6, bd)) * (1.0 - age) * 0.45;
		float wk = (arm + wash) * (1.0 - age) * (1.0 - age) * spd;
		wk *= smoothstep(0.25, 0.6, vnoise(q * 11.0 + vec2(wave_time * 0.5, 0.0)) * 0.6 + vnoise(q * 27.0) * 0.4 + 0.12);
		// 船首浪：船体两侧贴着一圈白浪，船头最浓、往后渐淡，随船速变宽
		vec2 rel = q - ship_pos;
		float al = dot(rel, ship_fwd);
		float ac = dot(rel, vec2(-ship_fwd.y, ship_fwd.x));
		float e = length(vec2(al / (ship_len * 0.5), ac / (ship_len * 0.13)));
		float bow = (1.0 - smoothstep(1.0, 1.25 + 0.35 * ship_speed + .57 * max(0., -along), e)) * step(0.9, e) * smoothstep(-0.7, 0.9, al / (ship_len * 0.5)) * ship_speed;
		bow *= 1. - .35 * max(0., along);
		if (detail >= 1) {
			bow += max(0., -clamp(ac / (.07 * ship_len), -1., 1.) * across) * .65 * (1. - smoothstep(.0, .42, abs(e - 1.08)));
		}
		bow *= smoothstep(0.2, 0.5, vnoise(q * 14.0 + vec2(wave_time, 0.0)) + 0.15);
		foam_add = max(foam_add, max(wk, bow * 0.9) * (1.0 - rin));
	}
	foam_add = clamp(foam_add, 0.0, 1.0);
	col = mix(col, vec3(0.9, 0.94, 0.95), foam_add);
	// 细碎波光（效果图 A0）：法线纹理的明暗起伏，外海细亮纹，随时间闪烁的高光点（画面上方更密）
	vec2 sc = q * 0.9;
	vec3 n1 = texture(normal_tex, sc + wind_dir * t * 0.02).rgb;
	vec3 n2 = detail >= 1 ? texture(normal_tex, sc * 1.7 - wind_dir.yx * t * 0.015).rgb : n1;
	float rip = (n1.x + n2.y - 1.0) * (1. - quiet * .65);
	float glare = clamp((1.0 - SCREEN_UV.x) * (1.0 - SCREEN_UV.y) * 1.8, 0.0, 1.0);
	vec3 n3 = texture(normal_tex, q * 2.3 + wind_dir * t * 0.03).rgb;
	vec3 alb = col + (rip * 0.9 + (n3.x - 0.5) * 1.1 * (1. - .40 * sea_mask)) * vec3(0.08, 0.13, 0.2) * ripple_amount;
	float crest = smoothstep(0.62, 0.8, n3.x * 0.6 + rip * 0.4 + 0.2) * max(0.0, ripple_amount - 1.0) * smoothstep(1.0, 2.5, dist);
	alb += vec3(0.16, 0.2, 0.22) * crest * (0.5 + glare);
	vec2 sp = floor(q * 22.0 * fleck_scale);
	float tw = floor(t * 3.0 + hash(sp) * 7.0);
	float spark_p = (0.00015 + pow(glare, spark_focus) * 0.006 * spark_amount) * spark_gain;
	spark_p *= 1. - .68 * sea_mask;
	float spark = step(1.0 - spark_p, hash(sp + tw * 13.1)) * step(0.35, rip + 0.5);
	alb += vec3(0.05, 0.07, 0.08) * glare * glare;
	ALBEDO = alb;
	EMISSION = vec3(1.0, 0.95, 0.85) * spark * 0.7 * (1.0 - storm);
	float gd = length((SCREEN_UV - vec2(0.12, -0.15)) * vec2(1.0, 1.4));
	float gf = pow(1.0 - smoothstep(0.0, 0.95, gd), 1.6) * glare_sea * (1.0 - storm);
	EMISSION += mix(ALBEDO * 1.6, glare_sea_col, 0.3) * gf;
	EMISSION *= 1.0 - foam_add;
	if (lamp_count > 0) {
		EMISSION += alb * lamp_light(vec3(gxz.x, 0.0, gxz.y), swn);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(swn, 0.0)).xyz);
	NORMAL_MAP = normalize(mix(n1, n2, 0.5));
	NORMAL_MAP_DEPTH = (0.9 + wind * 0.4 + storm) * (1. - quiet * .72);
	ROUGHNESS = mix(0.4, 0.85, storm);
	SPECULAR = 0.18 * (1.0 - 0.7 * storm);
}
