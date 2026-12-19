// 原船网格局部坐标以船长为单位。帆面破孔、桅顶折断和上舷缺口共享一套切面。
// 不拉伸顶点，避免绳索与破帆飘在已断的桅杆上。保留原帆色与国旗色。
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D cloth : source_color, hint_default_white;
uniform vec4 tint : source_color = vec4(1.0);
uniform float rough;
uniform float seed;
uniform float damage;
uniform float height;
uniform bool sail;
uniform bool hull;
uniform bool has_wear = false;
uniform float wear : hint_range(0.0, 1.0) = 0.0;
uniform float wear_seed = 0.0;
uniform float wear_scale = 3.0;
uniform vec3 scorch : source_color = vec3(0.32, 0.27, 0.24);
varying vec3 local;
varying vec3 world;

void vertex(){
	local=VERTEX;
	world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
float hash(vec2 p){
	vec3 q=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float hash3(vec3 p){
	return fract(sin(dot(p,vec3(12.9898,78.233,37.719)))*43758.5453);
}
float noise3(vec3 p){
	vec3 i=floor(p);
	vec3 f=fract(p);
	f=f*f*(3.0-2.0*f);
	float a=mix(mix(hash3(i),hash3(i+vec3(1,0,0)),f.x),mix(hash3(i+vec3(0,1,0)),hash3(i+vec3(1,1,0)),f.x),f.y);
	float b=mix(mix(hash3(i+vec3(0,0,1)),hash3(i+vec3(1,0,1)),f.x),mix(hash3(i+vec3(0,1,1)),hash3(i+vec3(1,1,1)),f.x),f.y);
	return mix(a,b,f.z);
}
void fragment(){
	vec2 uv=vec2(local.x+.73*local.z,local.y);
	float grain=hash(floor(uv*143.)+seed);
	float edge=1.;
	if(hull){
		float offset=fract(seed*.347)*.24-.12;
		vec2 breach=(local.xy-vec2(offset,.096))*vec2(.82,1.3);
		float cut=length(breach)+.019*grain-.12*max(damage-.28,0.);
		if(cut<0.){discard;}
		edge=smoothstep(0.,.018,cut);
	}else{
		if(damage>.65){
			float split=height*(.8-(damage-.65)*.86+.18*local.x)+.019*grain;
			if(local.y>split){discard;}
		}
		if(sail){
			vec2 cell=uv*vec2(9.,12.)+seed;
			float r=hash(floor(cell));
			vec2 p=fract(cell)-vec2(.42+.21*r,.37+.23*r);
			float d=length(vec2(p.x+.53*p.y,p.y*1.36))-.53*damage*(r+.14)+.09*grain;
			if(d<0.){discard;}
			edge=smoothstep(0.,.046,d);
		}
	}
	vec3 pigment=texture(cloth,UV).rgb*tint.rgb;
	vec3 albedo=mix(vec3(.19,.093,.042),pigment,edge);
	// 焦黑在首遍 discard 之后同遍合成，不再保留第二遍 next_pass，避免孔洞和断桅后任意距离物体染暗。
	if(has_wear&&wear>0.0){
		vec3 wp=world*wear_scale+vec3(wear_seed*7.31,wear_seed*3.17,wear_seed*5.53);
		float wn=noise3(wp)*0.65+noise3(wp*2.3)*0.35;
		float wmask=smoothstep(1.0-wear*0.75,1.05-wear*0.75,wn);
		albedo*=mix(vec3(1.0),scorch,wmask*clamp(wear*1.4,0.0,1.0));
	}
	ALBEDO=albedo;
	ROUGHNESS=rough;
}
