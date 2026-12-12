shader_type canvas_item;
// 雾：雾噪声铺满屏幕，按两层不同比例叠加，画面四周更浓；近处由环境深度雾补
uniform float amount = 0.42;
// 海战用（默认值下与海上画面完全相同）：drift 为两层噪声的漂移速度（UV/秒，远层减半，形成层次）；
// far_bias 0–1 让画面上方（俯视镜头的远处）更浓、下方更淡。
uniform vec2 drift = vec2(0.0);
uniform float far_bias = 0.0;
// 海上（RC-161）：clear_radius > 0 时以 clear_center（画面 UV，旗舰所在处）为圆心、半径按画面高度计，圈内不起雾，
// 往外 clear_soft 内渐浓；max_alpha 为雾层不透明度上限。默认值（半径 0、上限 0.85）与原来完全相同，海战不受影响。
uniform vec2 clear_center = vec2(0.5, 0.55);
uniform float clear_radius = 0.0;
uniform float clear_soft = 0.2;
uniform float max_alpha = 0.85;
// RC-352：雾噪声贴图（hd2d:fx:fog_noise）是分成几档的平涂色块、边缘是硬的，直接取样时暴风雨画面上会冒出
// 硬边的平涂团块（盘点 11-22，海上帧 22）。取样时以 blur（贴图 UV）为半径做 3×3 加权平均，把档与档之间的硬边
// 抹成渐变；不改贴图，海战与海上同一条。
uniform float blur = 0.035;

// TEXTURE 不能当参数传进自定义函数（引擎报 custom_samplers 错误），所以用宏在 fragment 里内联取样
#define NOISE(uv) texture(TEXTURE, uv).r
#define SOFT_NOISE(uv) ((NOISE(uv) * 4.0 \
	+ (NOISE(uv + vec2(blur, 0.0)) + NOISE(uv - vec2(blur, 0.0)) + NOISE(uv + vec2(0.0, blur)) + NOISE(uv - vec2(0.0, blur))) * 2.0 \
	+ NOISE(uv + vec2(blur, blur)) + NOISE(uv + vec2(-blur, blur)) + NOISE(uv + vec2(blur, -blur)) + NOISE(uv - vec2(blur, blur))) / 16.0)

void fragment() {
	vec2 a = UV * vec2(3.0, 1.7);
	vec2 near_uv = a + vec2(0.11, 0.07) + drift * TIME;
	vec2 far_uv = a * 0.53 + vec2(0.4, 0.2) + drift * 0.5 * TIME;
	float n = SOFT_NOISE(near_uv) * 0.6 + SOFT_NOISE(far_uv) * 0.4;
	float edge = smoothstep(0.0, 0.7, distance(UV, vec2(0.5, 0.55)));
	float depth = mix(1.0, 1.55 - UV.y * 1.25, far_bias);
	float clear = 1.0;
	if (clear_radius > 0.0) {
		vec2 d = (UV - clear_center) * vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
		clear = smoothstep(clear_radius, clear_radius + clear_soft, length(d));
	}
	COLOR = vec4(vec3(0.92, 0.93, 0.92), clamp(amount * (0.3 + n * 0.9) * (0.25 + edge * 1.2) * depth * clear, 0.0, max_alpha));
}
