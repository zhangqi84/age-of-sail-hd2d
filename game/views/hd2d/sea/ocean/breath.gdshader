// 喷气由细滴与随风散开的冷凝雾组成。根部跟着呼吸孔，上部渐渐留在身后。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
instance uniform float breath;
varying float opacity;

void vertex(){
	float seed = VERTEX.x;
	bool mist = fract(seed * 41.0) < .39;
	float age = breath - seed * 1.02;
	float life = clamp(age / (mist ? 1.35 : .96),0.0,1.0);
	float spread = fract(seed*39.781);
	float width = life * (.16 + .54 * spread);
	float a = seed * 283.0;
	float top = 1.02 + .83 * fract(seed * 83.4);
	float y = top * (mist ? life*(2.1-life) : 3.5*life*(1.0-life));
	vec3 p = vec3(width*cos(a)-life*life*.84,y,width*sin(a));
	float radius = mist ? (.039 + life*.17) : (.011 + .014 * spread);
	opacity = (mist ? .19 : .84) * smoothstep(.0,.085,life) * (1.0 - smoothstep(.34,1.0,life));
	vec4 v = MODELVIEW_MATRIX * vec4(p,1.0);
	v.xy += (UV*2.0 - 1.0) * vec2(radius, radius*(mist ? 1.0 : 1.65));
	POSITION = PROJECTION_MATRIX * v;
}
void fragment(){
	vec2 uv = UV*2.0-1.0;
	ALBEDO = vec3(.73,.94,1.0);
	ALPHA = opacity * (1.0-smoothstep(.0,1.0,dot(uv,uv)));
}
