// 局部破水的亮边与散开的碎沫，仅覆盖动物身边的小片海面。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
instance uniform vec3 wash;
void fragment(){
	vec2 p = UV*2.0 - 1.0;
	float t = wash.x;
	float a = atan(p.y,p.x);
	float ripple = sin(a*13.0+2.0*t) * .028 + sin(a*23.0-t)*.03;
	float d = length(p)+ripple;
	if (wash.z > .5) {
		// 头部的水向两侧排开，沿着背部渐次破碎。
		d = length(vec2(p.x*.83, p.y*(.93+.24*p.x))) + ripple;
	}
	float lace = sin(p.x*65.0+t*5.0+sin(p.y*37.0))*sin(p.y*45.0-t*2.5);
	float edge = abs(d-.64-lace*.079);
	float ring = 1.0-smoothstep(.01,.125,edge);
	float outer = 1.0-smoothstep(.0,.04,abs(d-.87));
	ALBEDO = mix(vec3(.06,.39,.55),vec3(.84,1.0,1.0),ring);
	float broken = mix(1.0, smoothstep(-.78,.28,p.x+.41*sin(8.0*a+t*3.0)+.58*lace),wash.z);
	ALPHA = broken * wash.y * (.36 + .39*smoothstep(-.5,.4,lace)) * (.4*outer + max(ring,.57*(1.0-smoothstep(.54,.89,d))));
}
