// 城市表面：按世界坐标平铺的材质贴图（hd2d-city.md 第 4.1 节：128 像素 = 2 米 × 2 米），
// 无贴图时用纯色；立面贴花改用网格 UV 取图并按 Alpha 裁切（第 4.2 节，Alpha 只有 0 与 255）。
// 可选遮挡半透明（第 2 节「遮挡（已定：半透明）」）：挡在镜头与主角之间的盒体与其上的贴花，
// 在主角周围的屏幕圆内按有序抖动丢弃像素（抖动格钉在表面上）：圆心一带丢一半，往外渐少，圆边为零（无硬边）；
// 比主角远的面不受影响；挡住主角的整栋房子（fade_box_*）整片按屏幕像素棋盘格半透明。挂牌与人物不用此材质。
// 植被用贴花模式加 billboard_y：只绕竖轴朝向镜头（hd2d.md §5），同样随主角半透明。
// 阴影通道（方向光为正交投影）不丢弃，阴影保持完整。
#ifdef GHOST
// RC-284 透明幽灵通道（hd2d_occluder_ghost.gdshader）：只画挡人那栋在淡出盒内的部分，按 ghost_alpha 混合；
// 不写深度（后面的人物照常画出来），节点不投影（地上的影子由不透明通道的阴影遍照常投）。
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx;
#else
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
#endif

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, filter_nearest, repeat_enable;
uniform bool use_texture = false;
// 顶面另用一张材质（墙类盒体的顶面铺屋顶，hd2d-city.md 第 3 节 top 键）。
uniform sampler2D top_texture : source_color, filter_nearest, repeat_enable;
uniform bool use_top = false;
// 贴花：按网格 UV 取整张贴图，Alpha 低于一半的像素丢弃。
uniform bool use_mesh_uv = false;
// 只绕竖轴朝向镜头的公告板（植被）。
uniform bool billboard_y = false;
// 树冠球面法线（Hd2dCityFloraSpread，补给港）：公告板整片同一法线、整棵树一样亮像纸片，按 UV 给一个球面法线，
// 向光的一侧亮、背光的一侧暗；0 时不变。
uniform float canopy_round : hint_range(0.0, 1.0) = 0.0;
// 阴影通道（方向光是正交投影）里公告板不转向太阳，保持摆放朝向（朝南，城市镜头朝向固定）：转向时投影面和画面里
// 正对镜头的那片交叉，树冠上压出一道斜向的硬阴影线（补给港樱花）。默认关。
uniform bool billboard_fixed_shadow = false;
// 按网格 UV 平铺贴图（城市分户建筑的坡屋面：u 横跨坡面、v 顺坡向下，瓦垄顺坡，hd2d-city.md 第 9.11 节）。
uniform bool use_uv_tiling = false;
// 乘顶点色（城市分户建筑的户色与墙根、檐下压暗，hd2d-city.md 第 9.3 节）。
uniform bool use_vertex_color = false;
// 一张材质覆盖的世界米数。
uniform float tile_meters = 2.0;
// RC-285：按网格 UV 平铺的墙面侧着朝镜头时（|法线·视线| 低于 grazing_flat），最近邻采样的贴图会压成竖条纹，
// 往贴图的平均色 albedo_mean 过渡；grazing_flat 为 0 时不处理（Hd2dCityGrazing 给房屋墙面设）。
uniform vec3 albedo_mean : source_color = vec3(1.0);
uniform float grazing_flat : hint_range(0.0, 1.0) = 0.0;
// RC-285 复看（RCW-0163）：平铺墙面、屋面远看或斜看时一屏像素跨好几个贴图像素，最近邻不带 mipmap 采样
// 出点阵条纹（木筋白墙成行黑点、屋沿一排亮点）。use_tiled_mip 为真时改取 tiled_texture：同一张图带 mipmap、
// 最近邻加各向异性，近看仍是像素格，远看按 mip 取平均不闪（Hd2dCityGrazing.mipmapped 给房屋墙面、屋面设）。
uniform sampler2D tiled_texture : source_color, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform bool use_tiled_mip = false;
uniform float roughness : hint_range(0.0, 1.0) = 0.9;
// 环境光响应（图生 3D 房屋模型，Hd2dCityHouseModels）：小于 1 时经 AO 压低场景环境光对本表面的抬亮，暗部不发灰；直射光不受影响。默认 1 不变。
uniform float ambient_scale : hint_range(0.0, 1.0) = 1.0;
// 自发光（hd2d-city.md 9.13.7：夜里窗里的烛光）；缺省为零，白天与其他材质不发光。
uniform vec3 emission_color : source_color = vec3(0.0);
// 主角身体中心的屏幕坐标（0–1）、半径（以屏幕高度为 1）与主角到镜头的视深（米）；半径为 0 时不淡出。
uniform vec2 focus_uv = vec2(0.5, 0.5);
uniform float focus_radius = 0.0;
uniform float focus_depth = 0.0;
uniform float depth_margin = 0.5;
// 主角脚下的世界 z（镜头在南）：屏幕圆只淡出比这更靠南、真挡在主角前面的面。主角贴门站着时身后的立面越往上
// 越靠近镜头，按深度会被当成挡人的、大片抖动透明（RC-163，RC5 多城）；视图没给时取极小值，照旧全淡。
uniform float focus_z = -1.0e6;
// 主角周围的屏幕圆淡出；树关掉，只在视线穿过整棵树（fade_box_*）时淡出（RC-045 复看：主角身后的柏树不该透）。
uniform bool circle_fade = true;
// 半透明从圆心到圆边的过渡起点（半径的比例）：此内全强度，往外渐弱到零。
uniform float fade_inner : hint_range(0.0, 1.0) = 0.45;
// 圆心处丢弃的像素比例：缺省一半（墙面在 50% 时仍可辨认）；烟囱这类细高的小件全丢（9.13.13）。
uniform float fade_max : hint_range(0.0, 1.0) = 0.5;
// 抖动格钉在表面上（世界坐标每米 dither_per_meter 格，与镜头取整同密度，焦点处约 1 屏幕像素）：
// 网点随墙面一起平移；钉在屏幕像素上时镜头一走网点就在墙上爬动，看起来是建筑在闪（P0 用户试玩反馈）。
uniform float dither_per_meter = 32.0;
// 整栋淡出（RC-073）：挡在镜头与主角之间的房子的包围盒（世界坐标），盒内的面按圆心强度整片半透明，
// 不再只在主角周围开一个小圆洞；最多 FADE_BOXES 个，个数为 0 时不用。
const int FADE_BOXES = 4;
uniform int fade_box_count = 0;
uniform vec3 fade_box_min[FADE_BOXES];
uniform vec3 fade_box_max[FADE_BOXES];
// 各盒的权重（0–1）：挡住主角时渐升、离开后渐降（Hd2dCityFadeRamp，RCW-0041：原来一帧之内整片亮灭）。
uniform float fade_box_weight[FADE_BOXES];
// 各盒的掀顶高度（世界 y）：以上的面（屋顶、烟囱、山墙尖）按权重整片隐去，以下的墙按 box_fade 半透明
// （RC-073 遗留，RC2 塞维利亚、伦敦：屋顶只淡一半时主角像站在屋顶上）。不掀顶时给很大的数。
uniform float fade_box_cut[FADE_BOXES];
// 屋面材质：掀顶时不论高低整片隐去（街面一侧的出檐低于檐口，留着时是主角头顶一道横条，主导 2026-10-28 复看伦敦）。
uniform bool roof_part = false;
// 盒体顶面（use_top，留存盒体铺屋瓦的顶面）同样整片隐去（紧贴掀顶户的留存盒体，Hd2dCityLeftoverBoxes）。
// 墙顶压顶线（Hd2dCityWallCap）：顶点色 alpha 0.1–0.4 记所在墙的朝向（南、北、西、东）。只在所在的户掀顶、
// 且那面墙朝着镜头时画，其余一律丢弃（平时压在屋面下；背着镜头的墙看不见，压顶线单独露出来像线框）。
uniform float cap_min_facing : hint_range(0.0, 1.0) = 0.3;
// 邻户的墙：贴着盒子侧面（neighbour_reach 米内）且朝着盒子里面的竖直面。相邻两户的界墙背靠背在同一平面上，
// 挡人那户的盒子外扩了出檐与余量，会把邻户的山墙也框进去，淡成一片三角形残影（主导 2026-10-29 复看伦敦 (17,30)）。
uniform float neighbour_reach = 0.8;
bool neighbour_face(vec3 facing, vec3 point, vec3 low, vec3 high) {
	if (abs(facing.y) > 0.3) {
		return false;
	}
	// 只量墙法线那一轴到盒子侧面的距离（门位凹口、窗洞的侧壁离侧面远，不受影响）。
	bool along_x = abs(facing.x) >= abs(facing.z);
	float edge = along_x
		? min(point.x - low.x, high.x - point.x)
		: min(point.z - low.z, high.z - point.z);
	vec2 inward = ((low + high) * 0.5 - point).xz;
	return edge < neighbour_reach && dot(facing.xz, inward) > 0.0;
}
vec3 cap_facing(float alpha) {
	if (alpha < 0.15) {
		return vec3(0.0, 0.0, 1.0);
	} else if (alpha < 0.25) {
		return vec3(0.0, 0.0, -1.0);
	} else if (alpha < 0.35) {
		return vec3(-1.0, 0.0, 0.0);
	}
	return vec3(1.0, 0.0, 0.0);
}
// 整栋淡出时丢弃的像素比例。整栋淡出的抖动格按屏幕像素取（不钉在表面上）：钉在表面时每米 32 格与屏幕像素
// 对不齐，大片墙面出现满屏噪点（RC-073 复看）；整片同一强度时屏幕上是均匀的棋盘格，镜头移动也看不出爬动。
// 被挡住的主角另由人物剪影透出（hd2d_character_xray.gdshader）。
uniform float box_fade : hint_range(0.0, 1.0) = 0.5;
// 东西两侧墙（朝向近乎横向）整栋淡出时整片隐去：镜头从南边斜看，侧墙压成细长条，半透明时剩一根亮条或木构斜撑
// 的残影（主导 2026-10-28 复看塞维利亚定 75%，2026-10-29 复看伦敦 (17,30) 改为整片隐去）。
uniform float box_fade_side : hint_range(0.0, 1.0) = 1.0;
// RC-284：真正的透明混合。不透明通道里 blend_boxes 为真的材质（挂了幽灵子节点的）在淡出盒内与主角周围的屏幕圆里
// 整片不画，由同网格的幽灵通道按 ghost_alpha（整栋不透明度）或圆的强度平滑画出；没有幽灵通道的材质照旧抖动（树 2026-11-21 起也挂幽灵通道）。
uniform bool blend_boxes = false;
uniform float ghost_alpha : hint_range(0.0, 1.0) = 0.70;
// 主角周围圆心处的幽灵不透明度（RC-284：幽灵层不写深度，人物剪影透不出来，圆内淡到这里让人物清楚）。
uniform float ghost_core : hint_range(0.0, 1.0) = 0.15;
// 4×4 有序抖动阈值（Bayer）：阈值低于强度一半的像素丢弃，强度为 1 时恰为棋盘格。
const int BAYER[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	bool shadow_pass = PROJECTION_MATRIX[3][3] > 0.5;
	if (billboard_y && !(billboard_fixed_shadow && shadow_pass)) {
		vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz));
		vec3 front = normalize(cross(side, vec3(0.0, 1.0, 0.0)));
		mat4 facing = mat4(
			vec4(side * length(MODEL_MATRIX[0].xyz), 0.0),
			vec4(vec3(0.0, length(MODEL_MATRIX[1].xyz), 0.0), 0.0),
			vec4(front * length(MODEL_MATRIX[2].xyz), 0.0),
			MODEL_MATRIX[3]
		);
		MODELVIEW_MATRIX = VIEW_MATRIX * facing;
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 color = albedo.rgb;
	if (use_mesh_uv) {
		vec4 decal = texture(albedo_texture, UV);
		if (decal.a < 0.5) {
			discard;
		}
		color *= decal.rgb;
		if (billboard_y && canopy_round > 0.0) {
			vec2 c = vec2(UV.x - 0.5, 0.42 - UV.y) * 2.0;
			vec3 sphere = normalize(vec3(c.x, c.y, sqrt(max(0.05, 1.0 - min(dot(c, c), 1.0)))));
			NORMAL = normalize(mix(NORMAL, sphere, canopy_round));
			// 树冠边缘与下沿略压暗（体积感），中心不变。
			color *= mix(1.0 - 0.3 * canopy_round, 1.0, sphere.z);
		}
	} else if (use_uv_tiling) {
		vec3 tiled = use_tiled_mip
			? texture(tiled_texture, UV / tile_meters).rgb
			: texture(albedo_texture, UV / tile_meters).rgb;
		if (grazing_flat > 0.0) {
			float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
			tiled = mix(albedo_mean, tiled, smoothstep(grazing_flat * 0.4, grazing_flat, facing));
		}
		color *= tiled;
	} else if (use_texture) {
		// 朝上的面取 xz，朝南北取 xy，朝东西取 zy；v 轴向下（贴图上方对应高处或北方）。
		vec3 n = abs(world_normal);
		vec2 plane = n.y > 0.5
			? world_position.xz
			: (n.z >= n.x ? vec2(world_position.x, -world_position.y) : vec2(world_position.z, -world_position.y));
		color *= (use_top && n.y > 0.5)
			? texture(top_texture, plane / tile_meters).rgb
			: texture(albedo_texture, plane / tile_meters).rgb;
	}
	if (use_vertex_color) {
		color *= COLOR.rgb;
	}
	ALBEDO = color;
	ROUGHNESS = roughness;
	if (ambient_scale < 0.999) {
		AO = ambient_scale;
		AO_LIGHT_AFFECT = 0.0;
	}
	EMISSION = emission_color;
	bool perspective = PROJECTION_MATRIX[3][3] < 0.5;
	float strength = 0.0;
	float limit = fade_max;
	if (perspective && circle_fade && focus_radius > 0.0 && -VERTEX.z < focus_depth - depth_margin
			&& world_position.z > focus_z) {
		// 圆心一带丢弃一半像素，往外按有序抖动逐渐减少，到圆边为零，边缘没有硬线。
		vec2 offset = (SCREEN_UV - focus_uv) * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0);
		strength = 1.0 - smoothstep(fade_inner, 1.0, length(offset) / focus_radius);
	}
	float box_weight = 0.0;
	float cut_weight = 0.0;
	// 盒子带掀顶（fade_box_cut 小于 1e5）时侧墙整片隐去；不掀顶（RC-284）时侧墙也只半透明，不露出室内。
	bool box_cut = false;
	// 女儿墙（顶点色 alpha 0.6，Hd2dCityHouseRoof.PARAPET_ALPHA）：内侧面贴着盒子侧面又朝里，形同邻户的墙，
	// 但它是本户的，要跟着掀顶隐去（蒙巴萨试点：掀顶后女儿墙内侧飘成一圈线）。
	bool parapet = use_vertex_color && COLOR.a > 0.55 && COLOR.a < 0.65;
	if (perspective) {
		for (int index = 0; index < FADE_BOXES; index++) {
			if (index < fade_box_count
					&& all(greaterThanEqual(world_position, fade_box_min[index]))
					&& all(lessThanEqual(world_position, fade_box_max[index]))
					&& (parapet || !neighbour_face(world_normal, world_position, fade_box_min[index], fade_box_max[index]))) {
				box_weight = max(box_weight, fade_box_weight[index]);
				box_cut = box_cut || fade_box_cut[index] < 1.0e5;
				bool cut_part = roof_part || (use_top && world_normal.y > 0.5);
				if (world_position.y > fade_box_cut[index] || (cut_part && fade_box_cut[index] < 1.0e5)) {
					cut_weight = max(cut_weight, fade_box_weight[index]);
				}
			}
		}
	}
	bool cap = use_vertex_color && COLOR.a > 0.05 && COLOR.a < 0.45;
	if (cap) {
		bool cut_here = false;
		for (int index = 0; index < FADE_BOXES; index++) {
			if (index < fade_box_count && fade_box_cut[index] < 1.0e5
					&& all(greaterThanEqual(world_position, fade_box_min[index]))
					&& all(lessThanEqual(world_position, fade_box_max[index]))
					&& !neighbour_face(cap_facing(COLOR.a), world_position, fade_box_min[index], fade_box_max[index])) {
				cut_here = true;
			}
		}
		vec3 eye = INV_VIEW_MATRIX[3].xyz;
		// 墙要明显朝着镜头（视线与墙法线夹角余弦不小于 cap_min_facing）：近乎侧对镜头的墙本身只剩一条细缝，
		// 它的压顶线却是一整条带子，会横穿街面和人物（主导复看塞维利亚 (62,44)）。
		float facing = dot(cap_facing(COLOR.a), normalize(eye - world_position));
		// 侧墙整片隐去（box_fade_side），它的压顶线也不画，只留朝南（朝镜头）那面墙的。
		bool front = cap_facing(COLOR.a).z > 0.5;
		if (!perspective || !cut_here || !front || facing < cap_min_facing) {
			discard;
		}
	}
	// 贴地的水平面（街面、0.6 米以下的地基顶）不参与整栋淡出：挡人那户的包围盒外扩了出檐，会把墙脚前的路面框进去，
	// 抖成一条栅栏状的网点带（RC-284 伦敦旅馆南侧）。
	if (world_normal.y > 0.5 && world_position.y < 0.6) {
		box_weight = 0.0;
		cut_weight = 0.0;
	}
	bool boxed = box_weight > 0.0;
	// 主角周围的屏幕圆（不在淡出盒里的墙、挂牌、立面贴花、小件）同样交给幽灵通道平滑半透明，不再抖网点。
	bool circled = !boxed && strength > 0.0;
#ifdef GHOST
	if (!perspective || !(boxed || circled)) {
		discard;
	}
	float alpha = 1.0;
	if (circled) {
		// 圆心与整栋淡出同样清晰，挂牌等可单独要求更低的不透明度。
		alpha = mix(1.0, min(ghost_core, 1.0 - limit), strength);
	} else if (cut_weight > 0.0) {
		// 掀顶部分（屋顶、檐口以上）随权重整片隐去。
		alpha = 1.0 - cut_weight;
	} else {
		// 主角周围的屏幕圆（focus_uv、focus_radius，与不透明通道同一组参数）里再淡到 ghost_core，人物清楚；
		// 圆外保持 ghost_alpha，看得出这里有栋房子。边缘按 fade_inner 起柔和过渡，没有硬边，也不抖动。
		alpha = ghost_alpha;
		if (focus_radius > 0.0) {
			vec2 away = (SCREEN_UV - focus_uv) * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0);
			alpha = mix(ghost_core, ghost_alpha, smoothstep(fade_inner, 1.0, length(away) / focus_radius));
		}
		alpha = 1.0 - box_weight * (1.0 - alpha);
	}
	if (alpha <= 0.002) {
		discard;
	}
	ALPHA = alpha;
#else
	if (blend_boxes && (boxed || circled)) {
		discard;
	}
#endif
#ifndef GHOST
	if (boxed) {
		// 丢像素的比例取三者最大：主角周围的圆、整栋半透明（box_fade）、檐口以上掀顶（全丢）。
		float wall_fade = (box_cut && abs(world_normal.x) > 0.7) ? box_fade_side : box_fade;
		float level = max(max(strength * limit, box_weight * wall_fade), cut_weight);
		strength = 1.0;
		limit = level;
	}
	if (strength > 0.0) {
		vec3 n = abs(world_normal);
		vec2 surface = n.y > 0.5
			? world_position.xz
			: (n.z >= n.x ? vec2(world_position.x, -world_position.y) : vec2(world_position.z, -world_position.y));
		ivec2 pixel = boxed ? ivec2(FRAGCOORD.xy) & ivec2(3) : ivec2(floor(surface * dither_per_meter)) & ivec2(3);
		float threshold = (float(BAYER[pixel.y * 4 + pixel.x]) + 0.5) / 16.0;
		if (threshold < strength * limit) {
			discard;
		}
	}
#endif
}
