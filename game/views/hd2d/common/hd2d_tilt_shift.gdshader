shader_type canvas_item;
render_mode unshaded;

// hd2d.md §2：移轴（景深的屏幕替代）与移动端便宜辉光；由 T13 验证的着色器正式化。
// Forward+ 与 Mobile 共用，不依赖原生景深。焦带中心 focus_center 由视图给（城市按主角所在行，E6），缺省为画面中部。
uniform sampler2D scene_texture : hint_screen_texture, filter_linear_mipmap;
uniform float strength = 2.0;
uniform float focus_center = 0.52;
uniform float focus_band = 0.16;
uniform bool cheap_glow = false;
// 人物免模糊（post.sprite_sharp，用户 2026-10-25 选定，城市缺省开）：视图每帧给出每个人物贴图整张画布在屏幕上的
// 矩形（UV，xy 左上、zw 右下）与当前帧贴图，着色器把屏幕坐标换算到贴图坐标取 alpha，只有人物的不透明像素
// （外扩约 1 个屏幕像素）不模糊，方框里的背景照常模糊。人物被屋顶等挡住时，挡在前面的那部分也按人物轮廓清晰。
const int MAX_SHARP = 16;
uniform vec4 sharp_rects[MAX_SHARP];
uniform sampler2D sharp_textures[MAX_SHARP] : filter_nearest;
uniform int sharp_count = 0;

// 贴图 t 处及上下左右各 d 处 alpha 的最大值（d 为 1 个屏幕像素折到贴图坐标的长度）。
float cover(sampler2D sprite, vec2 t, vec2 d) {
	float a = texture(sprite, t).a;
	a = max(a, texture(sprite, t + vec2(d.x, 0.0)).a);
	a = max(a, texture(sprite, t - vec2(d.x, 0.0)).a);
	a = max(a, texture(sprite, t + vec2(0.0, d.y)).a);
	return max(a, texture(sprite, t - vec2(0.0, d.y)).a);
}

// 采样器数组只用常量下标，逐个展开（宏写在一行里，不依赖续行）。
#define SHARP(I) if (I < sharp_count) { vec2 span = max(sharp_rects[I].zw - sharp_rects[I].xy, vec2(1e-5)); vec2 t = (SCREEN_UV - sharp_rects[I].xy) / span; if (t.x >= 0.0 && t.y >= 0.0 && t.x <= 1.0 && t.y <= 1.0) { mask = max(mask, step(0.5, cover(sharp_textures[I], t, SCREEN_PIXEL_SIZE / span))); } }

void fragment() {
	float band = smoothstep(focus_band, focus_band + 0.29, abs(SCREEN_UV.y - focus_center));
	float mask = 0.0;
	SHARP(0) SHARP(1) SHARP(2) SHARP(3) SHARP(4) SHARP(5) SHARP(6) SHARP(7)
	SHARP(8) SHARP(9) SHARP(10) SHARP(11) SHARP(12) SHARP(13) SHARP(14) SHARP(15)
	band *= 1.0 - mask;
	COLOR = textureLod(scene_texture, SCREEN_UV, band * strength);
	if (cheap_glow) {
		vec3 spread = textureLod(scene_texture, SCREEN_UV, 4.0).rgb;
		COLOR.rgb += max(spread - vec3(0.7), vec3(0.0)) * 0.25;
	}
}
