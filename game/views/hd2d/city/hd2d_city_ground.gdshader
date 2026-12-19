// 城市地面（hd2d-city.md 第 3、4.1 节）：一张平面覆盖整张地图。逐格查材质层号，
// 有材质的格按世界坐标平铺材质贴图（128 像素 = 2 米），没有材质的格（水面等）用类别占位色。
// 平面四周各多出 apron_meters 米（城市取景限位的兜底，hd2d.md §6）：地图外取最近的边缘格，
// 主角贴着地图边、画面角上露出地图外时，看到的是边缘地面的延续而不是背景色。
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// 逐格占位色（地图宽 × 高，左上为第 0 格）。
uniform sampler2D cell_colors : source_color, filter_nearest;
// 逐格材质层号：0 为无材质，n 为材质数组第 n - 1 层（按 n / 255 存在红通道）。
uniform sampler2D cell_layers : filter_nearest;
uniform sampler2DArray materials : source_color, filter_nearest, repeat_enable;
// 米制整城铺装，裁段共用原图坐标。透明边界外仍由原港岸与水面着色。
uniform sampler2D district : source_color, filter_linear, repeat_disable;
uniform vec2 district_size = vec2(0.0);
uniform vec2 district_origin = vec2(0.0);
uniform bool use_materials = false;
// 地图尺寸（米）与一张材质覆盖的米数。
uniform vec2 map_meters = vec2(1.0);
uniform float apron_meters = 0.0;
uniform float tile_meters = 2.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.9;
// 整片地面乘色（paving 的 ground_tint；默认白色不变）。
uniform vec3 ground_tint : source_color = vec3(1.0);
// 石材格（主街、广场、码头）另用的乘色（paving 的 stone_tint；印度普通港砖路不跟土地一起染橙，主导 2026-11-19）。
// stone_tinted 为假时石材格与土地同用 ground_tint。
uniform bool stone_tinted = false;
uniform vec3 stone_tint : source_color = vec3(1.0);
// 大尺度明暗起伏（paving 的 ground_macro）：两层值噪声按世界坐标调制亮度，不按格对齐；幅度 0 为不起伏。
uniform float macro_amount : hint_range(0.0, 0.5) = 0.0;
uniform float macro_scale = 0.08;
// 空地斑驳（paving 的 mottle，RC-051 第二轮，奥斯曼区）：第 mottle_layer 层（空地）上、非室内的格按两层值噪声
// 做同一贴图的深浅起伏（同色系，不混别的贴图），幅度 mottle_amount；0 层或幅度 0 不起伏。街面不受影响。
uniform int mottle_layer = 0;
uniform float mottle_amount : hint_range(0.0, 1.0) = 0.0;
uniform float mottle_scale = 0.15;
// 街面渐隐（paving 的 street_look，RC-051 第二轮第三版）：第 street_layer 层（街面卵石）乘 street_tint 压暗带灰；
// 与别的地面交界按格内双线性的街面占比渐变，叠石块尺度的噪声（幅度 street_fade），石块逐渐稀疏、被沙半埋。
uniform int street_layer = 0;
uniform vec3 street_tint : source_color = vec3(1.0);
uniform float street_fade : hint_range(0.0, 2.0) = 0.0;
// 干草（paving 的 dry，RC-051 第二轮 b；主导 11-22 第二版：去绿后偏灰白像污渍，要与空地同色相、略暗、边缘软过渡）：
// 第 dry_layer 层（原版草地格）改用空地层 dry_base 的贴图乘 dry_shade，再按草地贴图的明暗起伏（相对平均明度 dry_lum）
// 留 dry_detail 的纹理；与空地交界按双线性的草地占比渐变，叠 dry_fade 幅度的噪声。
uniform int dry_layer = 0;
uniform int dry_base = 0;
uniform float dry_shade : hint_range(0.0, 1.5) = 1.0;
uniform float dry_detail : hint_range(0.0, 1.0) = 0.5;
uniform float dry_lum : hint_range(0.01, 1.0) = 0.6;
uniform float dry_fade : hint_range(0.0, 2.0) = 0.0;
// 墙根阴湿带（paving 的 damp）：贴着分户建筑占地（层号图 B 通道）的地面，离墙 damp_cells 格内渐压暗到 damp_shade。
uniform float damp_cells : hint_range(0.0, 1.0) = 0.0;
uniform float damp_shade : hint_range(0.0, 1.0) = 1.0;

// 地面分界柔化（hd2d-city.md 9.13.8）：不按格硬切，取四邻格按双线性权重投票，同一材质的权重相加，
// 取权重最大的格；投票前把格内位置按值噪声扰动 edge_wobble 格，分界成不规则的自然曲线，
// 斜处是圆角而不是整格台阶。edge_wobble 为 0 时退回按格硬切。只用于夯土、草地等非石材地面之间。
uniform float edge_wobble : hint_range(0.0, 0.5) = 0.3;
// 扰动噪声的尺度（每米几个起伏）。
uniform float wobble_scale = 1.6;
// 石材格（层号图 G 通道为 1，见 Hd2dCityPaving.stone）：与别的地面不柔化，按格直边分界，
// 贴着非石材地面的一侧留 curb_cells 格宽的收边石（材质压暗 curb_shade，内缘一道深缝）。
uniform float curb_cells : hint_range(0.0, 0.5) = 0.15;
uniform float curb_shade : hint_range(0.0, 1.0) = 0.8;
// 分户建筑占地内的格（层号图 B 通道为 1，Hd2dCityGround.fill_indoor）：沿用最近街面的材质，按室内压暗。
uniform float indoor_shade : hint_range(0.0, 1.0) = 0.6;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

vec3 dried(vec3 color, int layer, vec2 world) {
	if (dry_layer <= 0 || dry_base <= 0 || layer != dry_layer) {
		return color;
	}
	vec3 sand = texture(materials, vec3(world / tile_meters, float(dry_base - 1))).rgb;
	float lum = dot(color, vec3(0.299, 0.587, 0.114));
	return sand * dry_shade * mix(1.0, lum / dry_lum, dry_detail);
}


void fragment() {
	vec2 world = UV * (map_meters + 2.0 * apron_meters) - apron_meters;
	vec2 cells = vec2(textureSize(cell_layers, 0));
	vec2 local = clamp(world / map_meters, vec2(0.0), vec2(0.9999)) * cells;
	vec2 wobble = vec2(
		value_noise(world * wobble_scale), value_noise(world * wobble_scale + vec2(17.3, 9.1))
	) - 0.5;
	vec2 p = local - 0.5 + wobble * 2.0 * edge_wobble;
	ivec2 base = ivec2(floor(p));
	vec2 f = clamp(p - floor(p), 0.0, 1.0);
	ivec2 top = ivec2(cells) - 1;
	ivec2 corner[4] = ivec2[4](
		clamp(base, ivec2(0), top),
		clamp(base + ivec2(1, 0), ivec2(0), top),
		clamp(base + ivec2(0, 1), ivec2(0), top),
		clamp(base + ivec2(1, 1), ivec2(0), top)
	);
	float weight[4] = float[4]((1.0 - f.x) * (1.0 - f.y), f.x * (1.0 - f.y), (1.0 - f.x) * f.y, f.x * f.y);
	int layer[4];
	for (int k = 0; k < 4; k++) {
		layer[k] = int(round(texelFetch(cell_layers, corner[k], 0).r * 255.0));
	}
	// 没有材质的格（层号 0：盒体脚下、水下）不投票，免得占位色鼓到街面上；四角都没有材质时取最近格。
	int best = -1;
	float best_score = 0.0;
	for (int k = 0; k < 4; k++) {
		if (layer[k] == 0) {
			continue;
		}
		float score = 0.0;
		for (int m = 0; m < 4; m++) {
			score += layer[m] == layer[k] ? weight[m] : 0.0;
		}
		if (score > best_score) {
			best_score = score;
			best = k;
		}
	}
	ivec2 nearest = clamp(ivec2(floor(local)), ivec2(0), top);
	vec3 here_all = texelFetch(cell_layers, nearest, 0).rgb;
	vec2 here = here_all.rg;
	bool stone = here.g > 0.5;
	if (best >= 0 && texelFetch(cell_layers, corner[best], 0).g > 0.5) {
		stone = true;
	}
	if (best < 0 || edge_wobble <= 0.0 || stone) {
		best = 0;
		corner[0] = nearest;
		layer[0] = int(round(texelFetch(cell_layers, nearest, 0).r * 255.0));
	}
	vec3 color = texelFetch(cell_colors, corner[best], 0).rgb;
	if (use_materials && layer[best] > 0) {
		color = dried(
			texture(materials, vec3(world / tile_meters, float(layer[best] - 1))).rgb,
			layer[best],
			world
		);
	}
	if (dry_layer > 0 && dry_base > 0 && dry_fade > 0.0 && use_materials && !stone) {
		vec2 q = local - 0.5;
		ivec2 qb = ivec2(floor(q));
		vec2 qf = clamp(q - floor(q), 0.0, 1.0);
		ivec2 qc[4] = ivec2[4](
			clamp(qb, ivec2(0), top),
			clamp(qb + ivec2(1, 0), ivec2(0), top),
			clamp(qb + ivec2(0, 1), ivec2(0), top),
			clamp(qb + ivec2(1, 1), ivec2(0), top)
		);
		float qw[4] = float[4](
			(1.0 - qf.x) * (1.0 - qf.y), qf.x * (1.0 - qf.y), (1.0 - qf.x) * qf.y, qf.x * qf.y
		);
		float dry_share = 0.0;
		float base_share = 0.0;
		for (int k = 0; k < 4; k++) {
			vec3 texel = texelFetch(cell_layers, qc[k], 0).rgb;
			int l = int(round(texel.r * 255.0));
			if (texel.b < 0.5 && l == dry_layer) {
				dry_share += qw[k];
			} else if (texel.b < 0.5 && l == dry_base) {
				base_share += qw[k];
			}
		}
		if (dry_share > 0.0 && dry_share < 1.0 && dry_share + base_share > 0.999) {
			float grit = value_noise(world * 3.0 + vec2(5.3, 1.9)) * 0.6
				+ value_noise(world * 7.0 + vec2(8.1, 2.7)) * 0.4;
			float a = smoothstep(0.25, 0.75, dry_share + (grit - 0.5) * dry_fade);
			vec3 sand = texture(materials, vec3(world / tile_meters, float(dry_base - 1))).rgb;
			vec3 grass = texture(materials, vec3(world / tile_meters, float(dry_layer - 1))).rgb;
			color = mix(sand, dried(grass, dry_layer, world), a);
			layer[best] = a > 0.5 ? dry_layer : dry_base;
		}
	}
	if (street_layer > 0 && use_materials && !stone) {
		vec2 q = local - 0.5;
		ivec2 qb = ivec2(floor(q));
		vec2 qf = clamp(q - floor(q), 0.0, 1.0);
		ivec2 qc[4] = ivec2[4](
			clamp(qb, ivec2(0), top),
			clamp(qb + ivec2(1, 0), ivec2(0), top),
			clamp(qb + ivec2(0, 1), ivec2(0), top),
			clamp(qb + ivec2(1, 1), ivec2(0), top)
		);
		float qw[4] = float[4](
			(1.0 - qf.x) * (1.0 - qf.y), qf.x * (1.0 - qf.y), (1.0 - qf.x) * qf.y, qf.x * qf.y
		);
		float share = 0.0;
		int other = 0;
		float other_weight = -1.0;
		for (int k = 0; k < 4; k++) {
			vec3 texel = texelFetch(cell_layers, qc[k], 0).rgb;
			int l = int(round(texel.r * 255.0));
			if (l == street_layer && texel.b < 0.5) {
				share += qw[k];
			} else if (l > 0 && texel.b < 0.5 && texel.g < 0.5 && qw[k] > other_weight) {
				other = l;
				other_weight = qw[k];
			}
		}
		vec3 cobble = texture(materials, vec3(world / tile_meters, float(street_layer - 1))).rgb
			* street_tint;
		if (share > 0.0 && share < 1.0 && other > 0) {
			float grit = value_noise(world * 5.0) * 0.6
				+ value_noise(world * 11.0 + vec2(3.1, 7.7)) * 0.4;
			float a = smoothstep(0.3, 0.7, share + (grit - 0.5) * street_fade);
			vec3 sand = dried(
				texture(materials, vec3(world / tile_meters, float(other - 1))).rgb, other, world
			);
			color = mix(sand, cobble, a);
			layer[best] = a > 0.5 ? street_layer : other;
		} else if (layer[best] == street_layer) {
			color = cobble;
		}
	}
	if (here.g > 0.5 && curb_cells > 0.0) {
		// 到四边里贴着有材质的非石材格那几边的最近距离（格）。
		vec2 inner = local - vec2(nearest);
		float edge = 1.0;
		ivec2 side[4] = ivec2[4](ivec2(-1, 0), ivec2(1, 0), ivec2(0, -1), ivec2(0, 1));
		float gap[4] = float[4](inner.x, 1.0 - inner.x, inner.y, 1.0 - inner.y);
		for (int k = 0; k < 4; k++) {
			vec2 next = texelFetch(cell_layers, clamp(nearest + side[k], ivec2(0), top), 0).rg;
			if (next.r > 0.0 && next.g < 0.5) {
				edge = min(edge, gap[k]);
			}
		}
		if (edge < curb_cells) {
			color *= edge > curb_cells - 0.025 ? curb_shade * 0.7 : curb_shade;
		}
	}
	if (mottle_layer > 0 && mottle_amount > 0.0 && use_materials && here_all.b < 0.5
			&& layer[best] == mottle_layer) {
		float blot = value_noise(world * mottle_scale) * 0.7
			+ value_noise(world * mottle_scale * 3.1 + vec2(11.9, 47.2)) * 0.3;
		color *= 1.0 + mottle_amount * (smoothstep(0.25, 0.75, blot) - 0.5) * 2.0;
	}
	if (here_all.b > 0.5) {
		color *= indoor_shade;
	} else if (damp_cells > 0.0) {
		vec2 inner = local - vec2(nearest);
		float near_wall = 1.0;
		ivec2 side[4] = ivec2[4](ivec2(-1, 0), ivec2(1, 0), ivec2(0, -1), ivec2(0, 1));
		float gap[4] = float[4](inner.x, 1.0 - inner.x, inner.y, 1.0 - inner.y);
		for (int k = 0; k < 4; k++) {
			if (texelFetch(cell_layers, clamp(nearest + side[k], ivec2(0), top), 0).b > 0.5) {
				near_wall = min(near_wall, gap[k]);
			}
		}
		color *= mix(damp_shade, 1.0, smoothstep(0.0, damp_cells, near_wall));
	}
	if (macro_amount > 0.0) {
		float wave = value_noise(world * macro_scale) * 0.65
			+ value_noise(world * macro_scale * 2.7 + vec2(31.7, 5.3)) * 0.35;
		color *= 1.0 + macro_amount * (wave - 0.5) * 2.0;
	}
	ALBEDO = color * (stone_tinted && here.g > 0.5 ? stone_tint : ground_tint);
	// RCW-0282：原图四边以外保留程序地面，避免 repeat_disable 把边缘纹素拉满外裙。
	if (district_size.x > 0.0 && district_size.y > 0.0) {
		vec2 site = (world + district_origin) / district_size;
		if (site.x >= 0.0 && site.x < 1.0 && site.y >= 0.0 && site.y < 1.0) {
			vec4 stone = texture(district, site);
			ALBEDO = mix(ALBEDO, stone.rgb, stone.a);
		}
	}
	ROUGHNESS = roughness;
}
