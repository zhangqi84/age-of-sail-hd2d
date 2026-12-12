// ⑩ 人事一屏中栏船名前的线稿小图（用户 11-19：线发虚看不清）。768 宽的墨线稿缩到一百多像素，
// 线性或多级纹理缩小会把细线平均成一片浅灰。改成两层：
//   轮廓层：只取浓墨（排线、淡阴影不算），在 thickness/2 个屏幕像素半径内取最大，线宽不小于
//           thickness 个屏幕像素；
//   中间调：覆盖范围内的平均墨量压深后叠上，保留帆面明暗。
// 用户 11-19 再看嫌墨太重：定“轻一档”——墨色与旁边“船长：×××”副文字同级的褐色（ParchmentSkin.MUTED），
// 轮廓线宽约 1.2 屏幕像素，中间调只留淡淡一层；分量低于船名。离线模拟见 local/a3-10/小图三档模拟_*.png。
shader_type canvas_item;

uniform vec4 ink : source_color = vec4(0.431, 0.298, 0.173, 1.0);
uniform float density = 1.6;
// 源纹素 / 屏幕像素：由界面按实际显示尺寸算好传入。
uniform float footprint = 1.0;
// 轮廓线宽（屏幕像素）。
uniform float thickness = 1.2;
uniform float outline = 0.85;
uniform float midtone = 0.35;
// 只有浓过这一段的墨算轮廓（排线、淡阴影不加粗）。
uniform vec2 strong_range = vec2(0.6, 0.95);

// 取墨量：不透明度 × 暗度。直接写在 fragment 里——把内建 TEXTURE 当参数传给函数会报引擎错误。
void fragment() {
	float radius = max(footprint * thickness * 0.5, footprint * 0.5);
	vec2 step_uv = TEXTURE_PIXEL_SIZE * radius / 4.0;
	float inner = footprint * 0.5;
	float strong = 0.0;
	float total = 0.0;
	float count = 0.0;
	for (int x = -4; x <= 4; x++) {
		for (int y = -4; y <= 4; y++) {
			if (x * x + y * y > 17) {
				continue;
			}
			vec2 offset = vec2(float(x), float(y)) * radius / 4.0;
			vec4 tex = textureLod(TEXTURE, UV + vec2(float(x), float(y)) * step_uv, 0.0);
			float dark = 1.0 - dot(tex.rgb, vec3(0.299, 0.587, 0.114));
			float value = tex.a * clamp(dark * density, 0.0, 1.0);
			strong = max(strong, smoothstep(strong_range.x, strong_range.y, value));
			if (length(offset) <= inner) {
				total += value;
				count += 1.0;
			}
		}
	}
	float mean = count > 0.0 ? total / count : 0.0;
	COLOR = vec4(ink.rgb, clamp(max(strong * outline, mean * midtone), 0.0, 1.0));
}
