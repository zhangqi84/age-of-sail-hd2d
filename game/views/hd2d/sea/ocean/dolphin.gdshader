// 海豚朝 +X。腰部带动尾柄上下拍水，跃出后收尾弓背。保持头部、眼睛和胸鳍的形状。
shader_type spatial;
render_mode cull_disabled;
instance uniform vec2 stroke = vec2(0.0);

void vertex() {
	float bend = clamp(-VERTEX.x * 2.0, 0.0, 1.0);
	float air = smoothstep(0.0, .29, stroke.y);
	float phase = stroke.x * 13.0 - bend * 2.6;
	float wave = mix(.11, .025, air);
	float lift = wave * sin(phase) - .087 * air;
	VERTEX.y += bend * bend * lift;
	float slope = -4.0 * bend * lift + 5.2 * bend * bend * wave * cos(phase);
	NORMAL = normalize(vec3(NORMAL.x - slope * NORMAL.y, NORMAL.yz));
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = .49;
}
