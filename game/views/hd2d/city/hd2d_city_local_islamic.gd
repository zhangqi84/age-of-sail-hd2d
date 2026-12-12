# 伊斯兰区地域道具低模（docs/art/hd2d-city-islamic-r2.md 第 2 节，照本区 local_1–4 公告板的内容搭）：
# local_1 地毯摊（木架挂三张地毯，地上一张摊开、几卷卷起）、local_2 铜器桌（矮木桌上铜壶、铜盘）、
# local_3 矮圆桌与水烟（圆桌、铜托盘，旁边一张小地毯上立水烟）、local_4 公共饮水亭（sebil：方体、鼓座、
# 圆顶，正面铁栅窗，下面石水槽）。部件与南欧版一样交给 Hd2dCityPropModels 合批；材质 brass、rug 为本区
# prop_brass、prop_rug，地毯按网格 UV 整张贴（一整块小地毯，不平铺）。原点在底面中心，朝南（+z）为正面。
# 2026-11-22 用户批准突尼斯地毯摊（美术 12680736f）：地上那张与水烟桌下小毯改挂美术模型（Hd2dCityPropModels.put_model），
# 挂毯、毯卷改用专用花纹 hd2d:city:islamic:mat:prop_rug_hang、hd2d:city:islamic:mat:prop_rug_roll（材质 rug_hang、
# rug_roll）；件未入库时回退原平面毯与 prop_rug，画面不变。
class_name Hd2dCityLocalIslamic
extends RefCounted

const REGION: StringName = &"islamic"
## 水烟桌下的小地毯模型（美术 4ce848af0，0.50×0.36 米，不缩放）。
const SMALL_RUG: String = "hd2d:city:islamic:model:prop_rug_ground_small"
## 地毯摊地上那张（美术 12680736f）：按摊位宽度居中、比原平面往后 0.15 米（前沿 0.525，整摊不因伸进走道缩小）。
const STALL_RUG: String = "hd2d:city:islamic:model:prop_rug_stall_ground"
const STALL_RUG_AT: Vector3 = Vector3(0.085, 0.0, 0.0)
## 地毯摊那张挂上后，右侧两根立着的毯卷往外让（米），免得和它的卷筒穿插。
const ROLL_SHIFT: float = 0.12


static func build(maker: Hd2dCityPropModels, key: String, t: Transform3D) -> void:
	match key:
		"local_1":
			_rug_stall(maker, t)
		"local_2":
			_brass_table(maker, t)
		"local_3":
			_hookah_table(maker, t)
		"local_4":
			_sebil(maker, t)


## 一张地毯：宽 width、长 length 的面，按网格 UV 整张贴；basis 定朝向（默认朝上平铺）。
static func rug(
	maker: Hd2dCityPropModels,
	t: Transform3D,
	size: Vector2,
	center: Vector3,
	basis: Basis = Basis(),
	part: String = "rug"
) -> void:
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = size
	maker._put(part, plane, t * Transform3D(basis, center))


## 地毯摊：两根立柱加横杆，杆上挂三张地毯（立面朝南），前面地上摊一张，右前方立着几卷。
static func _rug_stall(maker: Hd2dCityPropModels, t: Transform3D) -> void:
	for x: float in [-0.8, 0.8]:
		maker._box("wood", t, Vector3(0.08, 1.8, 0.08), Vector3(x, 0.9, -0.3))
	maker._cyl("wood", t, 0.035, 0.035, 1.75, Vector3(0, 1.72, -0.3), Basis(Vector3.BACK, PI / 2.0))
	var hang: Basis = Basis(Vector3.RIGHT, PI / 2.0)
	for x: float in [-0.5, 0.0, 0.5]:
		rug(maker, t, Vector2(0.44, 1.2), Vector3(x, 1.08, -0.27), hang, "rug_hang")
	var laid: bool = maker.put_model(STALL_RUG, t * Transform3D(Basis(), STALL_RUG_AT))
	if not laid:
		rug(maker, t, Vector2(1.3, 0.75), Vector3(-0.1, 0.012, 0.15))
	var shift: float = ROLL_SHIFT if laid else 0.0
	for spot: Vector3 in [Vector3(0.62 + shift, 0.3, 0.32), Vector3(0.78 + shift, 0.26, 0.12)]:
		maker._cyl("rug_roll", t, 0.07, 0.07, 0.6, spot)


## 铜器桌：矮木桌（0.9×0.6，高 0.45），桌上两把细颈铜壶、一只大铜盘、一只圆罐。
static func _brass_table(maker: Hd2dCityPropModels, t: Transform3D) -> void:
	maker._box("wood", t, Vector3(0.9, 0.06, 0.6), Vector3(0, 0.42, 0))
	for x: float in [-0.38, 0.38]:
		for z: float in [-0.24, 0.24]:
			maker._box("wood", t, Vector3(0.07, 0.39, 0.07), Vector3(x, 0.195, z))
	for spot: Vector3 in [Vector3(-0.25, 0.45, -0.1), Vector3(0.05, 0.45, -0.15)]:
		_ewer(maker, t, spot)
	maker._cyl("brass", t, 0.2, 0.18, 0.04, Vector3(-0.1, 0.47, 0.13), Basis(), true, 0, true)
	maker._ball("brass", t, Vector3(0.12, 0.12, 0.12), Vector3(0.28, 0.57, 0.05))
	maker._cyl("brass", t, 0.06, 0.07, 0.06, Vector3(0.28, 0.7, 0.05))


## 细颈铜壶：鼓肚、细颈、壶口；at 是壶底中心。
static func _ewer(maker: Hd2dCityPropModels, t: Transform3D, at: Vector3) -> void:
	maker._ball("brass", t, Vector3(0.1, 0.11, 0.1), at + Vector3(0, 0.11, 0))
	maker._cyl("brass", t, 0.025, 0.04, 0.16, at + Vector3(0, 0.29, 0))
	maker._cyl("brass", t, 0.05, 0.03, 0.05, at + Vector3(0, 0.39, 0))


## 矮圆桌与水烟：圆桌面（半径 0.45、高 0.4）上一只铜托盘；右前方一张小地毯上立水烟（铜座、细杆、烟碗）。
static func _hookah_table(maker: Hd2dCityPropModels, t: Transform3D) -> void:
	maker._cyl("wood", t, 0.45, 0.45, 0.05, Vector3(-0.15, 0.38, -0.1))
	maker._cyl("wood", t, 0.12, 0.18, 0.36, Vector3(-0.15, 0.18, -0.1), Basis(), true, 0, true)
	maker._cyl("brass", t, 0.28, 0.28, 0.02, Vector3(-0.15, 0.415, -0.1))
	# 美术小地毯（0.50×0.36 米，2026-11-22 入库前退回这张平面毯）
	if not maker.put_model(SMALL_RUG, t * Transform3D(Basis(), Vector3(0.4, 0.0, 0.3))):
		rug(maker, t, Vector2(0.5, 0.36), Vector3(0.4, 0.012, 0.3))
	maker._ball("brass", t, Vector3(0.11, 0.12, 0.11), Vector3(0.45, 0.13, 0.3))
	maker._cyl("brass", t, 0.015, 0.02, 0.55, Vector3(0.45, 0.5, 0.3))
	maker._cyl("brass", t, 0.06, 0.035, 0.07, Vector3(0.45, 0.8, 0.3))


## 公共饮水亭（sebil）：1.1 米见方的白灰方体高 1.4，上接八边鼓座与半球圆顶（顶高约 2.3）；正面开铁栅窗，
## 窗下石水槽凸出 0.3。
static func _sebil(maker: Hd2dCityPropModels, t: Transform3D) -> void:
	maker._box("stone", t, Vector3(1.2, 0.1, 1.2), Vector3(0, 0.05, -0.1))
	maker._box("plaster", t, Vector3(1.1, 1.4, 1.1), Vector3(0, 0.8, -0.1))
	maker._box("plaster", t, Vector3(1.2, 0.08, 1.2), Vector3(0, 1.54, -0.1))
	maker._cyl("plaster", t, 0.45, 0.48, 0.22, Vector3(0, 1.69, -0.1), Basis(), true, 8)
	maker._ball("plaster", t, Vector3(0.45, 0.42, 0.45), Vector3(0, 1.8, -0.1))
	maker._box("iron", t, Vector3(0.42, 0.6, 0.02), Vector3(0, 1.0, 0.455))
	maker._box("stone", t, Vector3(0.6, 0.3, 0.3), Vector3(0, 0.25, 0.6))
	maker._box("water", t, Vector3(0.5, 0.02, 0.2), Vector3(0, 0.39, 0.6))
