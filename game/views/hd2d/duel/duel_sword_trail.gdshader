// 单挑剑影（docs/art/hd2d-duel-trail.md §2）：顶点色带透明度的白色三角带，画在双方人物之上。
// 与索引色精灵同一公告板规则（只绕竖轴朝向镜头），顶点坐标就落在精灵的画面平面里。
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled;

uniform vec4 tint : source_color = vec4(0.980, 0.988, 0.973, 1.0);

void vertex() {
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz));
	vec3 front = normalize(cross(side, vec3(0.0, 1.0, 0.0)));
	mat4 facing = mat4(
		vec4(side * length(MODEL_MATRIX[0].xyz), 0.0),
		vec4(vec3(0.0, length(MODEL_MATRIX[1].xyz), 0.0), 0.0),
		vec4(front * length(MODEL_MATRIX[2].xyz), 0.0),
		MODEL_MATRIX[3]
	);
	MODELVIEW_MATRIX = VIEW_MATRIX * facing;
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	ALBEDO = tint.rgb;
	ALPHA = COLOR.a;
}
