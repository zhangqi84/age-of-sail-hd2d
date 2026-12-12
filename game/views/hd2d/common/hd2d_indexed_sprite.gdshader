// 索引色精灵（单挑人物，hd2d-battle.md §4.3）：一张 L8 画布存色板序号，逐帧由脚本刷新；
// 片元按序号最近邻取色板（129×1，序号 0 透明）。只绕竖轴朝向镜头（hd2d.md §5），与 Hd2dBillboard 一致。
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D indices : filter_nearest;
uniform sampler2D palette : source_color, filter_nearest;
// 素材朝向与要显示的朝向相反时水平翻转。
uniform bool flip_h = false;
uniform float roughness : hint_range(0.0, 1.0) = 0.9;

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
	ivec2 size = textureSize(indices, 0);
	vec2 uv = vec2(flip_h ? 1.0 - UV.x : UV.x, UV.y);
	ivec2 texel = clamp(ivec2(uv * vec2(size)), ivec2(0), size - 1);
	int index = int(round(texelFetch(indices, texel, 0).r * 255.0));
	if (index == 0) {
		discard;
	}
	ALBEDO = texelFetch(palette, ivec2(index, 0), 0).rgb;
	ROUGHNESS = roughness;
}
