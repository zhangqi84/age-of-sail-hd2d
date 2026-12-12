// HD-2D 海上视图：港口夜灯照在地面、海面上的暖光（NAV-23，代替每港一盏 OmniLight3D）。
// 实测（Apple M4，1080p 高档）画面里只要有一盏点光整帧就多约 1 ms；改在地面、海面着色器里自己算灯光：
// 每块最多 MAX_LAMPS 盏（离镜头焦点最近的，由 Hd2dSeaChunk.set_lamps 给），结果当自发光加上（× 本处反照率），
// 与漫反射被点光照亮等价，开销只有夜里几次乘加。衰减照 Godot 点光：窗口 (1 − (d/range)^4)^2、
// 按距离一次方衰减（omni_attenuation = 1）、N·L；Godot 给点光的强度在光源数据里乘了 π，与兰伯特的 1/π 抵消，
// 这里也不除 π。lamp_color 为线性色 × 强度 × 增益。
// 地面、海面着色器 #include 本文件；白天 lamp_count = 0，循环一次也不跑。
const int MAX_LAMPS = 4;  // 与 Hd2dSeaChunk.MAX_LAMPS 一致

uniform int lamp_count = 0;
uniform vec4 lamps[MAX_LAMPS];  // xyz：灯的世界坐标
uniform vec3 lamp_color = vec3(0.0);
uniform float lamp_range = 3.0;

// p：世界坐标，n：世界法线；返回照到这里的光（乘上反照率后当自发光）
vec3 lamp_light(vec3 p, vec3 n) {
	float sum = 0.0;
	for (int i = 0; i < min(lamp_count, MAX_LAMPS); i++) {
		vec3 to = lamps[i].xyz - p;
		float d = max(length(to), 1e-4);
		float nd = d / lamp_range;
		nd *= nd;
		nd *= nd;
		float window = max(1.0 - nd, 0.0);
		window *= window;
		sum += window / d * max(dot(n, to / d), 0.0);
	}
	return lamp_color * sum;
}
