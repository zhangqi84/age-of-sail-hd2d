# 窗洞外沿的灰泥窗框、窗台与底层铁栅（从 Hd2dCityHouseMesh._window 拆出）。分户规则 window_frame 为假时
# 不画窗框窗台、window_bars 为假时底层窗不加铁栅：西非村落的无框小窗洞只有洞口和木板或草帘（hd2d-city.md 9.38）。
class_name Hd2dCityWindowTrim
extends RefCounted


## hole 为窗洞（世界 x、高度 v），face 为墙面 z；ground 为底层窗。frame、frame_out、sill 取窗户规则 rules。
static func build(
	mesh: Hd2dCityHouseMesh,
	spec: Dictionary,
	rules: Dictionary,
	hole: Rect2,
	face: float,
	ground: bool,
	trim: Color
) -> void:
	var u0: float = hole.position.x
	var u1: float = hole.end.x
	var v0: float = hole.position.y
	var v1: float = hole.end.y
	if ground and Hd2dSceneDesc.flag(spec, "window_bars", true):
		var bars: int = 3
		for index: int in bars:
			var x: float = lerpf(u0, u1, (index + 1.0) / (bars + 1.0))
			mesh.box(
				"flat",
				Vector3(x - 0.015, v0, face - 0.06),
				Vector3(x + 0.015, v1, face - 0.03),
				Hd2dCityHouseMesh.IRON_COLOR
			)
		mesh.box(
			"flat",
			Vector3(u0, (v0 + v1) * 0.5 - 0.015, face - 0.06),
			Vector3(u1, (v0 + v1) * 0.5 + 0.015, face - 0.03),
			Hd2dCityHouseMesh.IRON_COLOR
		)
	if not Hd2dSceneDesc.flag(spec, "window_frame", true):
		return
	var frame: float = Hd2dSceneDesc.number(rules, "frame", 0.15)
	var out: float = Hd2dSceneDesc.number(rules, "frame_out", 0.03)
	var sill: float = Hd2dSceneDesc.number(rules, "sill", 0.1)
	mesh.box("flat", Vector3(u0 - frame, v0, face), Vector3(u0, v1 + frame, face + out), trim)
	mesh.box("flat", Vector3(u1, v0, face), Vector3(u1 + frame, v1 + frame, face + out), trim)
	mesh.box("flat", Vector3(u0, v1, face), Vector3(u1, v1 + frame, face + out), trim)
	mesh.box(
		"flat", Vector3(u0 - frame, v0 - sill, face), Vector3(u1 + frame, v0, face + sill), trim
	)
