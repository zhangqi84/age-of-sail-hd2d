// 城市人物公告板的顶点段（hd2d_character_sprite 与被挡时的剪影 hd2d_character_xray 共用，两者须逐像素重合）：
// 绕竖轴朝向主镜头、height_scale 拉伸补偿、pixel_snap 原点对齐屏幕像素；说明见 hd2d_character_sprite.gdshader。
// 定义 SHADOW_HIDDEN 时阴影绘制整个丢到裁剪空间外（剪影不投影）。
uniform float height_scale = 1.0;
uniform bool pixel_snap = true;

void vertex() {
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 right = normalize(cross(up, MAIN_CAM_INV_VIEW_MATRIX[2].xyz));
	vec3 back = normalize(cross(MAIN_CAM_INV_VIEW_MATRIX[0].xyz, up));
	// 阴影绘制的视点不是主镜头：此时不拉伸，影子按竖直原高的剪影。
	bool shadow_pass = distance(INV_VIEW_MATRIX[3].xyz, MAIN_CAM_INV_VIEW_MATRIX[3].xyz) > 0.001;
	if (!shadow_pass) {
		up *= height_scale;
	}
	mat4 facing = mat4(vec4(right, 0.0), vec4(up, 0.0), vec4(back, 0.0), MODEL_MATRIX[3]);
	mat4 scale = mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0)
	);
	MODELVIEW_MATRIX = VIEW_MATRIX * facing * scale;
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	// 着色器只要写了 POSITION，引擎就不再做缺省投影；必须每条路径都写（2026-10-25 run24：只在对齐时写，
	// 关掉 pixel_snap 时人物与投影整个消失）。
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
#ifdef SHADOW_HIDDEN
	if (shadow_pass) {
		POSITION = vec4(0.0, 0.0, -2.0, 1.0);
	}
#endif
	if (!shadow_pass && pixel_snap) {
		vec4 origin = PROJECTION_MATRIX * VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
		vec2 pixel = (origin.xy / origin.w * 0.5 + 0.5) * VIEWPORT_SIZE;
		vec2 shift = (round(pixel) - pixel) / VIEWPORT_SIZE * 2.0;
		POSITION.xy += shift * POSITION.w;
	}
}
