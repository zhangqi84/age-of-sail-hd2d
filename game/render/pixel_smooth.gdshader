shader_type canvas_item;
render_mode unshaded;
// PR-1：非整数缩放只平滑像素边缘，不对原始纹理生成mipmap。
void fragment() {
	vec2 pixels = UV / TEXTURE_PIXEL_SIZE;
	vec2 width = max(fwidth(pixels), vec2(0.0001));
	vec2 adjusted = floor(pixels) + clamp((fract(pixels) - 0.5) / width + 0.5, 0.0, 1.0);
	COLOR *= texture(TEXTURE, adjusted * TEXTURE_PIXEL_SIZE);
}
