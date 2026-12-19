// 透明附加绘制，不写深度，沿用主图的裁切和抗锯齿坐标。仅在裁切外侧绘制。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;

#define SHADOW_HIDDEN
#include "res://game/views/hd2d/common/hd2d_character_billboard.gdshaderinc"

uniform sampler2D sprite_texture : source_color, filter_linear;
uniform float alpha_cut = 0.5;
uniform bool pixel_aa = true;
uniform vec3 rim_color : source_color = vec3(0.25098, 0.15294, 0.10980);
uniform float rim_alpha = 0.93;
uniform float rim_width = 1.40;

void fragment() {
	vec2 size = vec2(textureSize(sprite_texture, 0));
	vec2 coord = UV * size;
	vec2 seam = floor(coord + 0.5);
	vec2 pixel = max(fwidth(coord), vec2(1e-4));
	vec2 sample_center = pixel_aa ? seam + clamp((coord - seam) / pixel, -0.5, 0.5) : floor(coord) + 0.5;
	float center = texture(sprite_texture, sample_center / size).a;
	if (center >= alpha_cut) {
		discard;
	}
	vec2 step_uv = pixel * rim_width / size;
	float outer = 0.0;
	for (int i = 0; i < 12; i++) {
		float angle = float(i) * (TAU / 12.0);
		vec2 offset_uv = step_uv * vec2(cos(angle), sin(angle));
		outer = max(outer, textureLod(sprite_texture, UV + offset_uv, 0.0).a);
	}
	ALBEDO = rim_color;
	ALPHA = smoothstep(0.04, 0.86, outer) * rim_alpha * COLOR.a;
}
