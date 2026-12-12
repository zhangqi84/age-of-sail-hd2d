// RC-073 复看：主角被房子、树挡住时的剪影透出（HD-2D 常见做法），作为主角人物材质的 next_pass。
// 顶点段与人物材质共用（hd2d_character_billboard.gdshaderinc），剪影与人物逐像素重合；关深度测试，
// 只在场景深度（不透明面）比人物近 occluded_margin 米以上的像素画人物本身的颜色（略压暗、半透明），没被挡的像素丢弃，
// 被挡面抖动丢掉的像素本来就露出人物，剪影只补在没丢的那些像素上。阴影绘制不画。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, blend_mix, shadows_disabled;

#define SHADOW_HIDDEN
#include "res://game/views/hd2d/common/hd2d_character_billboard.gdshaderinc"

uniform sampler2D sprite_texture : source_color, filter_nearest;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform float alpha_cut : hint_range(0.0, 1.0) = 0.5;
// 被挡像素上画人物本身的颜色乘 xray_tint、不透明度 xray_alpha：保持人物原色，不像平涂剪影那样整个人发白
// （主导 2026-10-28 看 r3 白天图）；不受光，夜里暗处也看得出人形。
uniform vec3 xray_tint : source_color = vec3(0.92, 0.9, 0.86);
uniform float xray_alpha : hint_range(0.0, 1.0) = 0.75;
// 挡在前面的面要比人物近这么多米才算挡住：贴地、贴墙站，或站在门位凹口里被自家门楼前沿（凸出 0.25 米、
// 凹口进深不到 1 米）盖住头顶时不冒剪影；真挡人的房子、树都在几米外。
uniform float occluded_margin = 1.0;

float view_depth(float raw, vec2 uv, mat4 inverse_projection) {
	vec4 view = inverse_projection * vec4(uv * 2.0 - 1.0, raw, 1.0);
	return -view.z / view.w;
}

void fragment() {
	vec4 texel = texture(sprite_texture, UV);
	if (texel.a < alpha_cut) {
		discard;
	}
	float scene = view_depth(texture(depth_texture, SCREEN_UV).r, SCREEN_UV, INV_PROJECTION_MATRIX);
	float self = view_depth(FRAGCOORD.z, SCREEN_UV, INV_PROJECTION_MATRIX);
	if (scene > self - occluded_margin) {
		discard;
	}
	ALBEDO = texel.rgb * xray_tint;
	ALPHA = xray_alpha;
}
