// 风浪打碎时飞出的水滴。固定世界锚点，每滴对应一个三角形，全部由同一次绘制完成。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform vec4 waves[6];
uniform float clock;
uniform vec2 wind;
uniform float rest;
uniform float strength;
varying float opacity;
void vertex(){
	vec2 center=MODEL_MATRIX[3].xz;
	vec2 q=VERTEX.xz+floor((center-VERTEX.xz+4.)/8.)*8.;
	float seed=VERTEX.y;
	float life=fract(clock*(1.23+.7*seed)+seed*14.);
	float age=life*.58;
	float height=0.;
	for(int i=0;i<6;i++){
		vec4 w=waves[i];
		height+=w.z*sin(dot(q,w.xy)-(clock-age)*w.w+float(i)*1.7);
	}
	float peak=smoothstep(.045,.24,height);
	vec2 drift=wind*age*(1.+seed);
	float arc=age*(.58-age)*(2.8+4.*seed);
	opacity=strength*peak*(1.-life)*(1.-smoothstep(2.65,3.95,length(q-center)));
	VERTEX=vec3(q.x-center.x+drift.x,rest+height+arc,q.y-center.y+drift.y);
	VERTEX.xz+=wind*UV.y*.074+vec2(wind.y,-wind.x)*UV.x*.029;
	VERTEX.y+=UV.y*.047*(1.-2.*life);
}
void fragment(){
	ALBEDO=vec3(.65,.87,1.);
	ALPHA=opacity;
}
