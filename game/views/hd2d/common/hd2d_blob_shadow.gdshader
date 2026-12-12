// 单挑人物脚下的程序椭圆影子（用户 2026-10-22 定：素材不画脚影，由程序画半透明椭圆）。
// 平放在地面略上方的四边形，按 UV 到中心的距离算椭圆，边缘一圈渐淡；不受光、不写深度、不投影。
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 shadow_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float opacity : hint_range(0.0, 1.0) = 0.35;
// 从这个半径（椭圆半径的比例）起往外渐淡到边缘。
uniform float soft_from : hint_range(0.0, 1.0) = 0.6;

void fragment() {
	float distance = length((UV - vec2(0.5)) * 2.0);
	ALBEDO = shadow_color.rgb;
	ALPHA = opacity * (1.0 - smoothstep(soft_from, 1.0, distance));
}
