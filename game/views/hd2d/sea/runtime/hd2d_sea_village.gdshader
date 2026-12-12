// 海上村落标记（茅草屋群，用户 2026-11-18 定方向 1）：一张公告板精灵的一层（地基层或屋子层）。
// 精灵已按固定海上镜头（俯角 55°、朝北）画好，所以面片始终正对镜头、不受场景打光（unshaded）。
// 颜色按美术给的 sRGB 公式算（nk2-art-packs/wip/village_plaque/village.json 的说明），最后再转线性：
//   地基层：灰度 / 0.75 × ground_tint；屋子层：原色；夜晚逐通道乘 mix(1, night_multiply, night)
//   （night_multiply 按层分别给：地基用地貌的 night_multiply，屋子用 house_night_multiply）。
// 【重要】夜里的暖光不在这里画（用户 11-21 晚定：不要窗灯，照港口夜景打一束柔光）：夜间光照的调色查找表（LUT）把 3D 画面最亮处压成偏蓝的灰（约 90,98,109），
// 3D 里的暖光写进 ALBEDO 或 EMISSION、HDR 倍数多大都透不出橙色（线 7 11-21 实测）；柔光和港口暖光一样画在
// 3D 之后的 2D 层（Hd2dSeaVillageGlow，挂在 Hd2dSeaPortGlow 下）。
// 美术取色来自最终画面，而精灵还要过场景的曝光与色调映射：线性色乘 exposure_gain（参考曝光 ÷ 当前曝光）抵掉昼夜曝光差。
// 面片底部比锚点低，会插进地面：顶点沿视线往镜头拉近 lift 米再投影（屏幕位置不变），深度测试仍对船与地形生效。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;

uniform sampler2D layer_tex : filter_linear_mipmap, repeat_disable;
uniform bool is_ground = false;
uniform vec3 ground_tint = vec3(0.75);
uniform vec3 night_multiply = vec3(1.0);
uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform float exposure_gain = 1.0;
uniform float lift = 3.0;

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void vertex() {
	mat4 facing = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	vec4 view = VIEW_MATRIX * facing * vec4(VERTEX, 1.0);
	float distance = length(view.xyz);
	view.xyz *= max(distance - lift, distance * 0.5) / distance;
	POSITION = PROJECTION_MATRIX * view;
}

void fragment() {
	vec4 texel = texture(layer_tex, UV);
	vec3 multiply = mix(vec3(1.0), night_multiply, night);
	vec3 base = is_ground ? texel.r / 0.75 * ground_tint * multiply : texel.rgb * multiply;
	ALBEDO = to_linear(clamp(base, 0.0, 1.0)) * exposure_gain;
	ALPHA = texel.a;
}
