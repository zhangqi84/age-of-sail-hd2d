// hd2d-battle.md §2、§4.1：舰船脚下的敌我识别环与旗舰标记，平放在水面上随浪起伏。
// 有美术贴花（side_ally、side_enemy、flagship，白色底稿）时取贴图着色；没有时程序画：
// mode 0 实线环（我方），1 虚线环（敌方，色盲友好：线型与颜色都不同），2 旗舰标记（菱形旗徽），
// 3 船身吃水（打磨第二档）：贴船身的椭圆淡投影加一圈随时间翻动的碎白沫，面片按船长、船宽拉伸。
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform int mode = 0;
uniform vec4 tint : source_color = vec4(0.35, 0.65, 1.0, 0.9);
uniform sampler2D decal : source_color, filter_nearest;
uniform bool use_decal = false;
uniform float time = 0.0;
uniform vec4 waves[6];
uniform int wave_n = 0;
uniform float wave_time = 0.0;
uniform float lift = 0.06;

float swell(vec2 x) {
	float h = 0.0;
	for (int i = 0; i < 6; i++) {
		if (i >= wave_n) {
			break;
		}
		vec4 w = waves[i];
		h += w.z * sin(w.x * x.x + w.y * x.y - w.w * wave_time + float(i) * 1.7);
	}
	return h;
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += (swell(w.xz) + lift) / max(length(MODEL_MATRIX[1].xyz), 0.0001);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float a = 0.0;
	if (use_decal) {
		vec4 s = texture(decal, UV);
		ALBEDO = s.rgb * tint.rgb;
		ALPHA = s.a * tint.a;
		if (ALPHA < 0.01) {
			discard;
		}
	} else {
		float r = length(p);
		float px = fwidth(r);
		if (mode == 3) {
			float shadow = (1.0 - smoothstep(0.35, 0.78, r)) * 0.45;
			float ang = atan(p.y, p.x);
			float n = 0.5 + 0.5 * sin(ang * 11.0 + time * 1.7) * sin(ang * 5.0 - time * 1.1);
			float foam = (1.0 - smoothstep(0.02, 0.14, abs(r - 0.58))) * mix(0.35, 1.0, n);
			ALBEDO = mix(vec3(0.02, 0.07, 0.12), vec3(0.94, 0.97, 0.96), foam / (foam + shadow + 0.0001));
			a = max(foam, shadow);
		} else if (mode == 2) {
			float dm = abs(p.x) + abs(p.y);
			a = 1.0 - smoothstep(0.62, 0.62 + px * 2.0, dm);
			float inner = 1.0 - smoothstep(0.34, 0.34 + px * 2.0, dm);
			ALBEDO = mix(tint.rgb, vec3(1.0, 0.97, 0.85), inner * 0.6);
		} else {
			float band = 1.0 - smoothstep(0.07, 0.07 + px * 2.0, abs(r - 0.86));
			float glow = (1.0 - smoothstep(0.0, 0.22, abs(r - 0.86))) * 0.25;
			a = max(band, glow);
			if (mode == 1) {
				float ang = atan(p.y, p.x);
				float dash = step(0.0, sin(ang * 8.0 + time * 0.8));
				a *= mix(0.12, 1.0, dash);
			}
			ALBEDO = tint.rgb;
		}
		ALPHA = a * tint.a;
		if (ALPHA < 0.01) {
			discard;
		}
	}
}
