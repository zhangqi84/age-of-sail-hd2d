// HD-2D 海战陆地第六轮：陡坎岩壁（BattleCliffs）。岩石取区块地表纹理数组的岩石层（层 6、7，同 hd2d_sea_ground 的 layer(3)），
// 去饱和后乘岩色；横向岩层条纹、墙脚湿暗、墙顶略亮，看得出是一道坎。只用 Mobile 与 Compatibility 也支持的特性。
shader_type spatial;
render_mode cull_disabled;

uniform sampler2DArray ground : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_layers = false;
uniform vec3 rock_tint = vec3(0.62, 0.56, 0.48);
uniform float brightness = 1.9;
// 岸崖贴图（美术 hd2d:battle:land:{set}:mat:*）：有图时墙面用 cliff，墙顶 1 单位叠 cliff_top，水面以上 1 单位叠 cliff_foot。
uniform sampler2D cliff_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D cliff_top_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D cliff_foot_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform bool use_cliff = false;
uniform bool use_cliff_top = false;
uniform bool use_cliff_foot = false;
uniform float tint_amount = 0.0;  // 美术贴图已按岩性配色，默认不再乘区块岩色

varying vec3 wpos;
varying float crest;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	crest = UV2.y;
}

float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p)) + ivec2(65536));
	uint h = (q.x * 1597334677u) ^ (q.y * 3812015801u);
	h *= 2654435769u;
	h ^= h >> 15u;
	return float(h >> 8u) / 16777216.0;
}

void fragment() {
	vec3 rock = vec3(0.55);
	if (use_layers) {
		vec3 a = texture(ground, vec3(UV * 1.3, 6.0)).rgb;
		vec3 b = texture(ground, vec3(UV.yx * 0.9 + 0.37, 7.0)).rgb;
		rock = vec3(dot(mix(a, b, 0.5), vec3(0.3, 0.5, 0.2)));
	}
	// 岩层：按高度的横向条纹，带一点沿岸的错动。
	float band = fract(wpos.y * 1.7 + hash(floor(UV * 3.0)) * 0.35);
	rock *= 0.82 + 0.3 * smoothstep(0.1, 0.5, band) * (1.0 - smoothstep(0.75, 0.95, band));
	vec3 col = rock * rock_tint * brightness;
	if (use_cliff) {
		col = texture(cliff_tex, UV).rgb * mix(vec3(1.0), rock_tint * brightness, tint_amount);
		if (use_cliff_foot) {
			float fv = 1.0 - wpos.y;
			if (fv > 0.0 && fv < 1.0) {
				vec4 foot = texture(cliff_foot_tex, vec2(UV.x, fv));
				col = mix(col, foot.rgb, foot.a);
			}
		}
		if (use_cliff_top) {
			float tv = crest - wpos.y;
			if (tv > 0.0 && tv < 1.0) {
				vec4 top = texture(cliff_top_tex, vec2(UV.x, tv));
				col = mix(col, top.rgb, top.a);
			}
		}
	}
	// 墙脚贴水湿暗，墙顶受光略亮。
	if (!use_cliff_foot) {
		col *= mix(0.55, 1.0, smoothstep(-0.3, 0.6, wpos.y));
	}
	ALBEDO = col;
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
