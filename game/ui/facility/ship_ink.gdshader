// 船-03（用户 11-18 选 A）：墨线稿重着色为深褐墨，印在羊皮纸面板上。线稿是透明底墨线，
// 按“不透明度 × 暗度”取墨量，颜色统一换成 ink；纸面不另铺底色。
shader_type canvas_item;

uniform vec4 ink : source_color = vec4(0.231, 0.141, 0.078, 1.0);
uniform float density = 1.6;

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float dark = 1.0 - dot(tex.rgb, vec3(0.299, 0.587, 0.114));
	COLOR = vec4(ink.rgb, tex.a * clamp(dark * density, 0.0, 1.0));
}
