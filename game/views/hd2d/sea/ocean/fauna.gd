# 海图动物朝 +X 游动，尺寸以体长为基准。
extends RefCounted

const Form = preload("sculpt.gd")
const DOLPHIN = preload("dolphin.gdshader")
const MILK := Color("ecf6e9")
const INK := Color("112338")


static func dolphin() -> ArrayMesh:
	var m := Form.new()
	var skin := Color("628ca1")
	var width: float = 0.7
	var snout: float = 0.038
	m.tube(
		[
			Vector3(-0.43, 0, 0),
			Vector3(-0.34, -0.025, 0),
			Vector3(-0.13, 0, 0),
			Vector3(0.07, 0.033, 0),
			Vector3(0.24, 0.03, 0),
			Vector3(0.33, 0.018, 0),
			Vector3(0.39, -0.005, 0),
			Vector3(0.49, 0, 0),
			Vector3(0.51, 0, 0)
		],
		[
			0.025,
			0.041,
			0.11 * width,
			0.152 * width,
			0.15 * width,
			0.132 * width,
			snout,
			snout * 0.66,
			0.012
		],
		skin,
		12,
		0.94,
		MILK
	)
	m.tube(
		[
			Vector3(-0.08, 0.085 * width, 0),
			Vector3(-0.13, 0.15 * width, 0),
			Vector3(-0.177, 0.19 * width, 0)
		],
		[0.05, 0.027, 0.002],
		skin,
		5,
		0.35
	)
	for s: float in [-1.0, 1.0]:
		m.tube(
			[Vector3(-0.4, 0, 0), Vector3(-0.44, 0, 0.076 * s), Vector3(-0.51, 0.045, 0.18 * s)],
			[0.043, 0.055, 0.003],
			skin,
			7,
			0.24
		)
		m.tube(
			[
				Vector3(0.14, 0, 0.09 * s * width),
				Vector3(0.04, -0.05, 0.2 * s * width),
				Vector3(-0.11, -0.07, 0.32 * s * width)
			],
			[0.046, 0.035, 0.003],
			skin,
			6,
			0.33,
			MILK
		)
		m.oval(Vector3(0.298, 0.041, 0.133 * s * width), Vector3(0.014, 0.013, 0.008), INK, 5)
	var mesh := m.finish()
	var material := ShaderMaterial.new()
	material.shader = DOLPHIN
	mesh.surface_set_material(0, material)
	return mesh


static func bird() -> ArrayMesh:
	var m := Form.new()
	var color: Color = MILK
	var gold := Color("ffbd39")
	m.tube(
		[
			Vector3(-0.36, 0.038, 0),
			Vector3(-0.13, 0, 0),
			Vector3(0.12, 0.03, 0),
			Vector3(0.22, 0.14, 0),
			Vector3(0.31, 0.13, 0)
		],
		[0.018, 0.064, 0.087, 0.052, 0.04],
		color
	)
	m.tube([Vector3(0.298, 0.14, 0), Vector3(0.405, 0.1, 0)], [0.042, 0.004], gold)
	for i: int in range(-2, 3):
		var p := Vector3(-0.43, 0.065, i * 0.06)
		m.tube([Vector3(-0.16, 0, 0), p * 0.81, p], [0.025, 0.044, 0.003], color, 5, 0.28)
	return m.finish()


static func wing() -> ArrayMesh:
	var m := Form.new()
	var n: int = 6
	for i: int in n:
		var t: float = float(i) / n
		var tip := Vector3(-0.43 + 0.34 * sin(3.9 * t), 0.07 + 0.26 * sin(t * PI), 0.19 + 0.88 * t)
		var start := Vector3(0.056, 0.04, 0.0)
		var bend := Vector3(0.15 - 0.32 * t, 0.14 + 0.07 * t, 0.13 + t * 0.43)
		var c := INK if i >= n - 2 else MILK
		m.tube([start, bend, tip], [0.05, 0.074, 0.006], c, 5, 0.21)
	return m.finish()
