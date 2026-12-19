// RC-073 复看：主角被房子、树挡住时的剪影透出（HD-2D 常见做法），作为主角人物材质的 next_pass。
// 顶点段与人物材质共用（hd2d_character_billboard.gdshaderinc），剪影与人物逐像素重合；关深度测试，
// 实心遮挡只补比人物近 occluded_margin 米以上的像素。幽灵层不写深度，挡住主角时在所有幽灵之上重绘一次。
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

// RCW-0281：描边与主体共用当前遮挡状态，压色保留前景层次，多层瓦面叠加也不吞掉人物。
uniform bool outline = false;
uniform vec3 ghost_tint : source_color = vec3(0.94, 0.93, 0.91);
uniform float ghost_xray_alpha : hint_range(0.0, 1.0) = 0.82;

void fragment() {
	vec4 texel = texture(sprite_texture, UV);
	// 在透明像素侧补一圈屏幕像素宽的深色边。
	vec2 step_uv = fwidth(UV);
	if (texel.a < alpha_cut) {
		if (!outline) {
			discard;
		}
		vec2 dx = vec2(step_uv.x, 0.0);
		vec2 dy = vec2(0.0, step_uv.y);
		float edge = max(max(texture(sprite_texture, UV + dx).a, texture(sprite_texture, UV - dx).a),
				max(texture(sprite_texture, UV + dy).a, texture(sprite_texture, UV - dy).a));
		if (edge < alpha_cut) {
			discard;
		}
		ALBEDO = vec3(0.024, 0.017, 0.014);
		ALPHA = 0.78;
	} else if (outline) {
		// 此时深度缓冲可能只有人物自身，不能用实心遮挡的深度差判定。
		ALBEDO = texel.rgb * ghost_tint;
		ALPHA = ghost_xray_alpha;
	} else {
		float scene = view_depth(texture(depth_texture, SCREEN_UV).r, SCREEN_UV, INV_PROJECTION_MATRIX);
		float self = view_depth(FRAGCOORD.z, SCREEN_UV, INV_PROJECTION_MATRIX);
		if (scene > self - occluded_margin) {
			discard;
		}
		ALBEDO = texel.rgb * xray_tint;
		ALPHA = xray_alpha;
	}
}
