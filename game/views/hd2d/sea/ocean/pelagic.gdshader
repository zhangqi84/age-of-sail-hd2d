// 每只动物只传入动作相位和展鳍程度，肌肉波从腰部向尾端传播。
shader_type spatial;
render_mode cull_disabled;
instance uniform vec2 motion = vec2(0.0, 1.0);
varying vec3 rest;

void vertex(){
	rest = VERTEX;
	float t = motion.x;
	float tail = smoothstep(0.0, .52, -rest.x);
	if (UV2.y > .5) {
		float stroke = sin(t * 3.3 + rest.x * 5.0);
		float dive = smoothstep(3.35, 4.65, t);
		VERTEX.y += tail * (.083 * stroke + .135 * dive);
		VERTEX.z += tail * .033 * cos(t * 2.7 + rest.x * 3.0);
		if (UV2.x == 2.0) {
			VERTEX.y += UV.x * (.028 + .039 * sin(t * 2.6 + rest.z * 2.0)
				- .19 * smoothstep(3.0,3.91,t) - .12*(1.0-smoothstep(.35,1.16,t)));
		}
		NORMAL.x += tail * .26 * stroke * NORMAL.y;
	} else {
		float beat = sin(t * 19.0 + rest.x * 6.0);
		VERTEX.z += tail * beat * mix(.115, .042, motion.y);
		if (UV2.x == 3.0) {
			float fold = (1.0 - motion.y) * UV.x;
			VERTEX.z *= mix(.26, 1.0, motion.y);
			VERTEX.x -= .14 * fold;
			VERTEX.y += UV.x * (.016 * sin(t * 10.0) - .11 * fold);
		}
	}
}

// 色斑固定在静止网格上，以免随摄像机或摆尾滑动。
float fleck(vec2 p){
	vec2 q = floor(p);
	vec2 d = fract(p) - .5;
	float r = fract(dot(fract(q * vec2(.413, .731)), vec2(3.71, 7.49)));
	return smoothstep(.13, .41, .45 - length(d)) * smoothstep(.63, .99, r);
}

void fragment(){
	vec3 c = COLOR.rgb;
	float x = rest.x;
	float h = UV.x;
	float u = UV.y;
	vec2 skin = vec2(x, abs(rest.z) - rest.y*.68);
	float spot = fleck(skin * 53.0) + .45 * fleck(skin * 107.0);
	if (UV2.y > .5) {
		if (UV2.x == 0.0) {
			float jaw = mix(-.31, .21, smoothstep(.25, .51, x));
			float throat = 1.0 - smoothstep(jaw - .1, jaw, h);
			float pleat = .085 * cos(49.0 * u + x * 3.0);
			c = mix(vec3(.012,.027,.052),vec3(.048,.105,.165),smoothstep(.03,1.0,h));
			c += vec3(.023,.039,.043) * smoothstep(.94,1.0,h);
			float dapple = fleck(skin * vec2(24.0, 37.0));
			c += (spot + dapple*.53) * (.068 + .063 * smoothstep(.27,.45,x));
			c += vec3(.01,.021,.027) * sin(rest.z*65.0 + x*26.0) * dapple;
			c = mix(c,vec3(.55,.68,.71) + pleat,throat);
			c *= 1.0 - .85 * smoothstep(.21,.29,x) * (1.0 - smoothstep(.036,.115,abs(h-jaw)));
			float patch = smoothstep(.89,.995,abs(u)) * (1.0-smoothstep(.12,.23,abs(x+.08)));
			c += patch * vec3(.13,.18,.18);
		} else if (UV2.x == 1.0 || UV2.x == 2.0) {
			float rim = smoothstep(.61,.97,abs(u));
			float white = UV2.x == 1.0 ? .36 * smoothstep(.5,1.0,-u) : smoothstep(.17,.61,h + .16*spot);
			c = mix(vec3(.027,.068,.113),vec3(.42,.59,.63),white);
			c += spot * .17 - .39 * c * rim;
			if (UV2.x == 2.0) {
				c *= 1.0 - .68*fleck(rest.xz*38.0);
				c *= 1.0 - .51*smoothstep(.31,.98,u);
			}
			c *= 1.0 - .65 * smoothstep(.83,1.0,h);
		}
	} else if (UV2.x == 0.0) {
		c = mix(vec3(.47,.72,.83),vec3(.008,.045,.147),smoothstep(.04,.87,h));
		c += vec3(.0,.21,.38) * (1.0 - smoothstep(.0,.29,abs(h-.66)));
		c += vec3(.52,.39,.1) * smoothstep(.96,1.0,abs(u));
		// 银鳞、鳃盖暗线和上翘的口裂。
		vec2 scales = vec2(x*48.0, h*4.4);
		scales.x += .5 * mod(floor(scales.y),2.0);
		float flash = smoothstep(.31,.49,length(fract(scales)-.5));
		c *= 1.0 - .18*flash*(1.0-smoothstep(.17,.23,x));
		float gill = abs(x-.215-.076*h*h);
		float mouth = abs(rest.y+.009-.13*(x-.38));
		c *= 1.0 - .68*(1.0-smoothstep(.002,.012,gill))*(1.0-smoothstep(.52,.9,abs(h)));
		c *= 1.0 - .91*(1.0-smoothstep(.002,.007,mouth))*smoothstep(.37,.393,x);
	} else if (UV2.x == 4.0 && x < -.32) {
		c = mix(vec3(.016,.12,.21), c, smoothstep(.023,.138,abs(rest.y)));
		c *= .75 + .25*smoothstep(.0,.61,abs(u));
	} else if (UV2.x == 3.0) {
		float ray = pow(.5 + .5*cos(27.0 * u + 6.0*h), 6.0);
		float tip = smoothstep(.62,.94,h);
		c = mix(vec3(.023,.18,.32),vec3(.043,.37,.5),h);
		c = mix(c,vec3(.015,.085,.18),tip);
		c += vec3(.18,.26,.24) * ray * (1.0-tip);
		c = mix(c,vec3(.58,.82,.86),smoothstep(.57,.94,u));
		c = mix(c,vec3(1.0,.68,.17),smoothstep(.84,.97,h));
	}
	ALBEDO = c;
	ROUGHNESS = .44;
	SPECULAR = .39;
}
