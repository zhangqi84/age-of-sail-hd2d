# 外部模型户的等比摆放（city_props 的 houses.even_fit；主导 2026-11-20：用户指第乌码头门“像被压褶了”，
# 全港 162 户外部模型里 121 户宽深缩放比偏离等比超过 10%）。开着时 fit 为 footprint 的户：
# - 正面宽高同比（sy = sx，宽度贴满沿街宽），进深只在 tolerance（默认 10%）内跟占地走：
#   - 占地比模型深：进深按宽度比例放到 1 + tolerance 为止，北边多出的一截留作户内空地；
#   - 占地比模型浅：先按 1 − tolerance 往北伸出（伸出的行要走不进去、不属别户，同 fit=width）；
#     伸不出去时整栋等比缩小到进深贴满，按门居中，两侧留空；缩小不低于沿街宽比例的 min_scale（默认 0.8），
#     到了下限仍放不下时进深压到贴满占地，正面照旧宽高同比。
# - 门洞下限（主导 2026-11-20 柯钦平顶屋门比人矮）：doors 登记各件模型原尺寸的门洞 [高, 宽]（模型单位，
#   乘缩放与配置项 scale 即米），等比缩放后门高不低于 door_min[0]（人物身高，默认 1.8 米）、门宽不低于
#   door_min[1]（默认 1.0 米，主导定 B），两者要求的缩放取较大者，作为上面缩小的下限。沿街宽放不下达标尺寸时不硬缩：
#   不跨房型换件（主导 2026-11-21 终版）：只换同名大门洞变体（replace），仍不达标时回退原来的按占地贴满
#   （door_short 记下，普查表据此列给美术补门洞）；等比后比现状高出 height_max 倍以上的同样回退。
# - 门洞补件（美术 f9ff8caea，主导 2026-11-20 排）：replace 为 原件 → 大门洞变体（_door 后缀，原件不动）；开着时
#   footprint 户和 pool 都先换成变体再算，变体缺图（LFS 未入库）时照旧用原件。
# - 门洞补件的门洞下限按 variant_door_min（主导 2026-11-22：用户看图后门洞补件通过，缩到 1.24～1.62 米比例仍协调，
#   印度区凡有补件的户都等比换件；原件仍按 door_min）；门高上限 door_max 与 height_max 对补件照旧。
# - regions：只在列出的文化区开（2026-11-22 开印度；东南亚补给港占地底板、锚牌修好后用户批准一并开）。
# 模型盖不住的占地格只铺院子地面（bare_yards：不按户内压暗、不摆院子装饰与树；主导选 B）。
class_name Hd2dCityHouseEven
extends RefCounted

## 换上窄件时这一户改用的门中心位置（0–1，覆盖配置项 door_x），见 narrow。
const DOOR_X_META: StringName = &"even_door_x"


## 等比摆放的配置（city_props 的 houses.even_fit）；没开时为空表。
## 开关与范围：enabled 为真、且 regions（文化区列表）写了时本区在列（主导 2026-11-22：先只开印度，东南亚待修）。
## regions 也可写“文化区:地图号”只开某张图（日本 B 重制，主导 2026-12-08：只开堺 98、长崎 99，北海道补给港共用地图 100 不动）。
static func rule(geometry: Hd2dCityGeometry) -> Dictionary:
	var map_id: int = geometry.map.map_id if geometry.map != null else -1
	return rule_for(geometry.prop_rules, geometry.region, map_id)


## 同 rule，按道具规则与文化区查（主线程预热时还没有几何对象，map_id 为 -1 时只认整区）。
static func rule_for(prop_rules: Dictionary, region: StringName, map_id: int = -1) -> Dictionary:
	var found: Dictionary = Hd2dSceneDesc.section(
		Hd2dSceneDesc.section(prop_rules, "houses"), "even_fit"
	)
	if not Hd2dSceneDesc.flag(found, "enabled", false):
		return {}
	var raw: Variant = found.get("regions", null)
	if raw is Array:
		var regions: Array = raw
		var own: String = "%s:%d" % [region, map_id]
		if not regions.has(String(region)) and (map_id < 0 or not regions.has(own)):
			return {}
	return found


## RC-409：一条配置可能用到的全部件——model 列的各件，加 choose 可能换上的窄件（narrow）与门洞补件（replace）。
## 主线程预热（Hd2dCityHouseModels.warm）按它备齐模型、拆面与调色，后台搭城线程里不再现读、现调。
static func candidates(
	prop_rules: Dictionary, region: StringName, art: ArtResolver, ids: Array[String]
) -> Array[String]:
	var found: Dictionary = rule_for(prop_rules, region)
	var result: Array[String] = ids.duplicate()
	if found.is_empty():
		return result
	for id: String in ids:
		var narrow: String = Hd2dSceneDesc.text(
			Hd2dSceneDesc.section(Hd2dSceneDesc.section(found, "narrow"), id), "model", ""
		)
		var door: String = str(Hd2dSceneDesc.section(found, "replace").get(id, ""))
		for other: String in [narrow, door]:
			if not other.is_empty() and not result.has(other) and indexed(art, other):
				result.append(other)
	return result


## 这件是不是门洞补件（replace 的同名 _door 变体或 narrow 的窄件）。
static func is_variant(found: Dictionary, id: String) -> bool:
	if Hd2dSceneDesc.section(found, "replace").values().has(id):
		return true
	var narrow: Dictionary = Hd2dSceneDesc.section(found, "narrow")
	for key: Variant in narrow:
		if Hd2dSceneDesc.text(Hd2dSceneDesc.section(narrow, str(key)), "model", "") == id:
			return true
	return false


## 门洞下限要求的最小缩放（乘配置项 scale 之前）：doors 里没登记这件时为 0（不设下限）。
static func door_scale(found: Dictionary, entry: Dictionary, id: String) -> float:
	var raw: Variant = Hd2dSceneDesc.section(found, "doors").get(id, [])
	var door: Array = raw if raw is Array else []
	if door.size() < 2:
		return 0.0
	var high: float = door[0]
	var wide: float = door[1]
	# 门洞补件按 variant_door_min（主导 2026-11-22 用户看图后：补件门缩到 1.24～1.62 米比例仍协调，不再按 1.8 卡）
	var least_key: String = "door_min"
	if found.has("variant_door_min") and is_variant(found, id):
		least_key = "variant_door_min"
	var least_raw: Variant = found.get(least_key, [])
	var least: Array = least_raw if least_raw is Array else []
	if least.size() < 2:
		least = [1.8, 1.0]
	var least_high: float = least[0]
	var least_wide: float = least[1]
	var factor: float = clampf(Hd2dSceneDesc.number(entry, "scale", 1.0), 0.1, 2.0)
	return maxf(least_high / maxf(high, 0.01), least_wide / maxf(wide, 0.01)) / factor


## 门高上限允许的最大缩放（乘配置项 scale 之前）：doors 里没登记这件或没写 door_max 时不设上限。
static func door_cap(found: Dictionary, entry: Dictionary, id: String) -> float:
	var raw: Variant = Hd2dSceneDesc.section(found, "doors").get(id, [])
	var door: Array = raw if raw is Array else []
	var most: float = Hd2dSceneDesc.number(found, "door_max", 0.0)
	if door.size() < 2 or most <= 0.0:
		return INF
	var high: float = door[0]
	var factor: float = clampf(Hd2dSceneDesc.number(entry, "scale", 1.0), 0.1, 2.0)
	return most / maxf(high, 0.01) / factor


## 户摆这件模型（box 为转过 yaw 的包围盒）的等比缩放；没开、该项不是 footprint、或门洞下限要求的缩放
## 超出沿街宽时返回零向量（照旧 placement 的按占地贴满）。
static func scale(
	houses: Hd2dCityHouses, house: Hd2dCityHouses.House, entry: Dictionary, box: AABB, id: String
) -> Vector3:
	var found: Dictionary = rule(houses.geometry)
	if found.is_empty() or Hd2dSceneDesc.text(entry, "fit", "footprint") != "footprint":
		return Vector3.ZERO
	var tolerance: float = clampf(Hd2dSceneDesc.number(found, "tolerance", 0.1), 0.0, 0.5)
	var size: Vector3 = Vector3(
		maxf(box.size.x, 0.001), maxf(box.size.y, 0.001), maxf(box.size.z, 0.001)
	)
	var across: float = (house.wx1 - house.wx0) / size.x
	var deep: float = (house.wz1 - house.wz0) / size.z
	var need: float = door_scale(found, entry, id)
	# 严格比较（主导 2026-11-20：122 港差 0.0006 落在容差里，无头与发布模式包围盒略有出入就一换一回退）。
	if need > across:
		return Vector3.ZERO
	var result: Vector3
	var reach: float = across * (1.0 - tolerance)
	var extra: int = ceili((size.z * reach - (house.wz1 - house.wz0)) / houses.cell_meters - 0.001)
	if deep >= across * (1.0 - tolerance):
		result = Vector3(across, across, minf(deep, across * (1.0 + tolerance)))
	elif Hd2dCityHouseModels.rows_free(houses, house, extra):
		result = Vector3(across, across, reach)
	else:
		var least: float = across * clampf(Hd2dSceneDesc.number(found, "min_scale", 0.8), 0.1, 1.0)
		var shrink: float = clampf(deep / (1.0 - tolerance), maxf(least, need), across)
		result = Vector3(shrink, shrink, deep)
	# 门高上限（主导 2026-11-20：110 日本小屋等比后门高 3.12 米、是人物两倍高，反而显大）：门超过 door_max
	# 米时整栋按比例缩回，不再放大（按门居中，两侧留空）。
	var top: float = door_cap(found, entry, id)
	if result.x > top:
		result *= top / result.x
	# 高度上限（主导 2026-11-21：果阿一排等比后几乎顶到顶栏）：等比后的高比现状摆法（按占地贴满）高出 height_max 倍
	# 以上时不等比，回退现状摆法。
	var most: float = Hd2dSceneDesc.number(found, "height_max", 0.0)
	if most > 0.0 and result.y > before_height_scale(house, entry, size) * most:
		return Vector3.ZERO
	return result


## 变体比原件高（美术拉高了门所在那层墙）：等比后的变体高与原件现状摆法的高比，超过 height_max 倍为真。
static func _taller_than_allowed(
	found: Dictionary,
	house: Hd2dCityHouses.House,
	entry: Dictionary,
	art: ArtResolver,
	id: String,
	box: AABB,
	even: Vector3
) -> bool:
	var most: float = Hd2dSceneDesc.number(found, "height_max", 0.0)
	var original: AABB = Hd2dCityHouseModels.model_box(art, id, entry)
	if most <= 0.0 or original.size == Vector3.ZERO:
		return false
	var before: float = original.size.y * before_height_scale(house, entry, original.size)
	return box.size.y * even.y > before * most


## 现状摆法（按占地贴满）的高度缩放：宽、深两向缩放的平均，配置写了 height 时按它（同 placement）。
static func before_height_scale(
	house: Hd2dCityHouses.House, entry: Dictionary, size: Vector3
) -> float:
	var height: float = Hd2dSceneDesc.number(entry, "height", 0.0)
	if height > 0.0:
		return height / size.y
	return ((house.wx1 - house.wx0) / size.x + (house.wz1 - house.wz0) / size.z) * 0.5


## 窄件（主导 2026-11-21 (a)：同房型按占地选宽窄件，不算换房型）：narrow 里登记了 id 的
## {model, max_width}，本户沿街宽不超过 max_width 格且窄件有图时用窄件，否则仍是 id。
static func narrowed(
	found: Dictionary, art: ArtResolver, house: Hd2dCityHouses.House, id: String, entry: Dictionary
) -> String:
	var spec: Dictionary = Hd2dSceneDesc.section(Hd2dSceneDesc.section(found, "narrow"), id)
	var other: String = Hd2dSceneDesc.text(spec, "model", "")
	if other.is_empty() or house.x1 - house.x0 > int(Hd2dSceneDesc.number(spec, "max_width", 0.0)):
		return id
	if (
		not indexed(art, other)
		or Hd2dCityHouseModels.model_box(art, other, entry).size == Vector3.ZERO
	):
		return id
	return other


## 补件在 hd2d 美术索引里登记了（补件入库前 main 上没有：不登记时不去取图，免得严格模式记成缺图）。
static func indexed(art: ArtResolver, id: String) -> bool:
	return Hd2dCityHouseStyle.available(art, {"requires": [id]})


## 门洞补件：replace 里登记了 id 的大门洞变体、且变体有图时换成变体，否则仍是 id。
static func replaced(found: Dictionary, art: ArtResolver, id: String, entry: Dictionary) -> String:
	var other: String = str(Hd2dSceneDesc.section(found, "replace").get(id, id))
	if other == id or not indexed(art, other):
		return id
	if Hd2dCityHouseModels.model_box(art, other, entry).size == Vector3.ZERO:
		return id
	return other


## 这一户用哪件（主导 2026-11-21 终版：不跨房型换件）：replace 里有同名大门洞变体（_door）且有图时先用变体；
## 变体（或原件）等比摆得下（门洞达标、高度不超上限）就用它；摆不下时回退原件、按占地贴满（现状摆法），
## door_short 记 [原件, 试过的件]，普查表据此列给美术补门洞。
static func choose(
	houses: Hd2dCityHouses, house: Hd2dCityHouses.House, entry: Dictionary, id: String
) -> String:
	var found: Dictionary = rule(houses.geometry)
	if found.is_empty() or Hd2dSceneDesc.text(entry, "fit", "footprint") != "footprint":
		return id
	var art: ArtResolver = houses.geometry.art
	var tried: String = narrowed(found, art, house, id, entry)
	if tried == id:
		tried = replaced(found, art, id, entry)
	else:
		# 窄件的门不一定在正中（house_flat_s_door 在 0.27 处），按窄件登记的 door_x 对门
		var spec: Dictionary = Hd2dSceneDesc.section(Hd2dSceneDesc.section(found, "narrow"), id)
		if spec.has("door_x"):
			house.set_meta(DOOR_X_META, Hd2dSceneDesc.number(spec, "door_x", 0.5))
	var box: AABB = Hd2dCityHouseModels.model_box(art, tried, entry)
	if box.size == Vector3.ZERO:
		return tried
	var even: Vector3 = scale(houses, house, entry, box, tried)
	if even != Vector3.ZERO and not _taller_than_allowed(found, house, entry, art, id, box, even):
		if tried != id:
			houses.door_swaps[Vector2i(house.x0, house.z0)] = [id, tried]
		return tried
	houses.door_short[Vector2i(house.x0, house.z0)] = [id, tried]
	house.remove_meta(DOOR_X_META)
	return id


## 等比摆放后模型盖不住的占地格记进 bare_yards（分户后、铺地面前调用；box 为这件的包围盒）。
static func yard(
	houses: Hd2dCityHouses, house: Hd2dCityHouses.House, entry: Dictionary, box: AABB
) -> void:
	if box.size == Vector3.ZERO:
		return
	var even: Vector3 = scale(houses, house, entry, box, Hd2dCityHouseModels.pick(house, entry))
	if even == Vector3.ZERO:
		return
	var cell: float = houses.cell_meters
	var place: Transform3D = Hd2dCityHouseModels.placement(house, entry, box, 0.0, cell, even)
	var cover: AABB = place * box
	for z: int in range(floori(house.wz0 / cell), ceili(house.wz1 / cell)):
		for x: int in range(floori(house.wx0 / cell), ceili(house.wx1 / cell)):
			var center: Vector2 = (Vector2(x, z) + Vector2(0.5, 0.5)) * cell
			var inside: bool = (
				center.x > cover.position.x
				and center.x < cover.end.x
				and center.y > cover.position.z
				and center.y < cover.end.z
			)
			if not inside:
				houses.bare_yards[Vector2i(x, z)] = true
