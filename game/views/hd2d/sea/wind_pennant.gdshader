// 风去向固定在世界平面。以相机朝向展开旗宽，避免俯视时南北风旗变成细线。
shader_type spatial;
render_mode unshaded, cull_disabled, world_vertex_coords;

uniform vec2 wind_dir = vec2(0., -1.);
uniform float wind_strength = 0.;
uniform vec4 shape; // 仰角、展长、累计周期、低帧减振
uniform vec4 flag_color : source_color;
uniform bool flutter = true;
varying float shade;

void vertex() {
	float u = UV.x;
	float level = wind_strength * 7.;
	float knots = min(4., floor((level + 1.5) * .5));
	float wave = sin(TAU * (u * knots - shape.z));
	float length_full = length(MODEL_MATRIX[0].xyz) * .265;
	float fall = cos(shape.x) * shape.y;
	float reach = sin(shape.x) * shape.y;
	vec3 axis = vec3(wind_dir.x, 0., wind_dir.y);
	vec3 eye = INV_VIEW_MATRIX[2].xyz;
	// 北向轻风压低下垂量，保留沿目标方向的投影。静风只垂叠。
	float along = dot(axis, eye);
	float visible = sqrt(max(.01, 1. - along * along));
	float loss = -along * eye.y / visible;
	if (level > 0.) {
		vec4 anchor = PROJECTION_MATRIX * VIEW_MATRIX * MODEL_MATRIX[3];
		float pixels = .5 * VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1].y) * length_full / max(.001, anchor.w);
		float minimum = max(.20, 6. / max(pixels, 1.)) * min(level, 1.);
		if (loss > .001) {
			fall = min(fall, max(0., (reach * visible - minimum) / loss));
		}
		reach = max(reach, (minimum + fall * loss) / visible);
	}
	vec3 normal_side = normalize(cross(axis, eye));
	float lift = min(1., level);
	vec3 side = mix(INV_VIEW_MATRIX[0].xyz * .53, normal_side, lift);
	float ripple = wave * mix(.063, .034, wind_strength);
	if (flutter && level >= 4.5) {
		ripple += smoothstep(.8, 1., u) * .024 * sin(TAU * (u * 6. - shape.z * 2.));
	}
	vec3 offset = (axis * reach - vec3(0., fall, 0.)) * u;
	offset += side * ((UV.y - .5) * .256 + ripple * shape.w * lift * u);
	VERTEX = MODEL_MATRIX[3].xyz + offset * length_full;
	shade = 1. + wave * .15 * lift;
}

void fragment() {
	float y = abs(UV.y - .5) * 2.;
	float edge = 1. - .17 * (1. - y) - UV.x;
	if (edge < 0.) { discard; }
	float level = wind_strength * 7.;
	float bands = min(3., floor((level + 1.5) * .5));
	float x = (UV.x - .20) / .215;
	vec3 red = mix(vec3(.58, .016, .017), flag_color.rgb, .22);
	vec3 gold = vec3(1., .69, .105);
	vec3 c = UV.x < .14 ? flag_color.rgb : red;
	if (min(flag_color.r, min(flag_color.g, flag_color.b)) > .68) {
		c = UV.x < .14 ? vec3(.98, .91, .74) : vec3(.63, .013, .015);
	}
	if (x >= 0. && x < bands && fract(x) < .43) { c = gold; }
	if (y > .73 || edge < .044) { c = gold; }
	if (y > .86 || edge < .024 || UV.x < .032) { c = vec3(.095, .018, .008); }
	ALBEDO = c * shade;
}
