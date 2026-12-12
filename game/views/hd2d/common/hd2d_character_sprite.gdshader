// hd2d-character-walk.md E2、E7（D1 真投影、D4 维持受光）：城市人物公告板的材质。
// 取代 Sprite3D 内建材质：绕竖轴朝向主镜头（阴影绘制时也朝主镜头，影子是人物正面的剪影），
// 最近邻取样、alpha scissor（投影与主绘制同一剪影），按 unlit_mix 在受光结果与原色（乘 unlit_tint）之间插值：
// ALBEDO 乘 (1 - unlit_mix) 走场景光照，EMISSION 补上 unlit_mix 份不受光的原色，夜晚可由 unlit_tint 调色。
// height_scale（2026-10-25 用户批准拉伸补偿）：44° 素材竖直立着会再被俯角压扁一次（约 cos 44° ≈ 0.72），
//   主绘制把竖直方向乘 height_scale（= 1 / cos(俯角)，由 Hd2dCharacter 按当前镜头算好传入）抵消；
//   仍只绕竖轴转，不后仰（后仰贴墙时会插进背后的墙）。阴影绘制不乘，影子按竖直原高的剪影投射。
// pixel_aa / pixel_snap（2026-10-25 主导定，描边闪动修正）：游戏镜头下每个贴图像素占 1.43（720p）到
//   2.15（1080p）个屏幕像素，最近邻取样时每个贴图像素轮流画成 1 或 2 个屏幕像素，人一动描边粗细就跳。
//   pixel_aa：贴图像素内部取原色，只在贴图像素交界处用 fwidth 做约 1 个屏幕像素宽的线性过渡（贴图改线性
//   过滤取样），边缘仍按 alpha_cut 裁切。不用 alpha to coverage：2026-10-25 run22 实测，写了
//   alpha to coverage 的边缘阈值后整个人物在 MSAA 2× 下变成半透明、透明行出现点状黑线。pixel_snap：主绘制时把节点原点投到屏幕后
//   对齐到整像素，整个四边形跟着平移，人物移动时贴图像素与屏幕像素的相对位置不变。阴影绘制两者都不做。
//   屏幕上缩小到不足 1 倍的情况不在此处理（#556）。
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform sampler2D sprite_texture : source_color, filter_linear;
uniform float unlit_mix : hint_range(0.0, 1.0) = 0.0;
uniform vec3 unlit_tint : source_color = vec3(1.0);
uniform float alpha_cut : hint_range(0.0, 1.0) = 0.5;
uniform bool pixel_aa = true;

#include "res://game/views/hd2d/common/hd2d_character_billboard.gdshaderinc"

void fragment() {
	vec2 size = vec2(textureSize(sprite_texture, 0));
	vec2 coord = UV * size;
	vec2 seam = floor(coord + 0.5);
	if (pixel_aa) {
		// 贴图像素交界两侧各约半个屏幕像素内线性过渡，其余取贴图像素中心的原色。
		coord = seam + clamp((coord - seam) / max(fwidth(coord), vec2(1e-4)), -0.5, 0.5);
	} else {
		coord = floor(coord) + 0.5;
	}
	vec4 texel = texture(sprite_texture, coord / size);
	vec3 base = texel.rgb * COLOR.rgb;
	ALBEDO = base * (1.0 - unlit_mix);
	EMISSION = base * unlit_tint * unlit_mix;
	ALPHA = texel.a * COLOR.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
