// HD-2D 海上视图：港口徽标被夜灯照亮的那一份（NAV-23）。夜灯改由地面、海面着色器自己算以后（见 hd2d_sea_lamps.gdshaderinc），
// 徽标照不到；夜里给徽标叠一层：本处颜色 × 灯光，加色混合，与漫反射被点光照亮等价。白天不挂。
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform bool use_tex = true;
uniform vec3 base_color = vec3(1.0);
// 线性灯色 × 强度
uniform vec3 glow = vec3(0.0);

void fragment() {
	vec3 albedo = use_tex ? texture(albedo_tex, UV).rgb * base_color : base_color;
	ALBEDO = albedo * glow;
}
