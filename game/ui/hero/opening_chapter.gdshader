// 开场章题卡的底图：主角油画轻度模糊并压暗（A4 新-09 定稿帧）。
// 9×9 取样、间距不超过 2 个纹素（配合线性过滤取样之间不留空隙，不出网格纹）；只在章题卡显示时运行。
shader_type canvas_item;

uniform float radius = 1.7;
uniform vec4 shade : source_color = vec4(0.02, 0.03, 0.06, 1.0);
uniform float dim = 0.55;

void fragment() {
	vec3 sum = vec3(0.0);
	for (int x = -4; x <= 4; x++) {
		for (int y = -4; y <= 4; y++) {
			sum += texture(TEXTURE, UV + vec2(float(x), float(y)) * radius * TEXTURE_PIXEL_SIZE).rgb;
		}
	}
	COLOR = vec4(mix(sum / 81.0, shade.rgb, dim), COLOR.a);
}
