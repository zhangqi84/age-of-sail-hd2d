# 模型户正面贴到门所在那一行（日本 B 重制，主导 2026-12-08：长崎学者宅进深 10 格，门在户的第 8 行，
# 模型正面按户南沿摆，门格落进模型里，主角站进门格被正立面挡住）。模型配置写了 door_front 时，
# 换模型的户里有一扇有效设施门、且门所在行不是户的最南一行：门行以南的几行并进院子（不归户、照铺地面），
# 户的南沿收到门行南沿，模型正面就贴在门前。没有设施门的民居不动。
# 门行以南只有一行时不收：原版设施门格在户的倒数第二行、最南一行是带门洞的下半立面（长崎旅馆、堺酒馆等），
# 收掉这一行会让门前多出一排围栏院子（12-08 v4 实拍）。门行以南两行及以上才是门落进模型（学者宅）。
class_name Hd2dCityDoorFront
extends RefCounted


## 户里第一扇有效设施门所在的行；没有时为 -1。门位按挂牌同一套判定（Hd2dCitySigns.is_valid_door）。
static func door_row(houses: Hd2dCityHouses, house: Hd2dCityHouses.House) -> int:
	var map: CityMapDef = houses.geometry.map
	for door: Dictionary in map.doors:
		var x: int = door["x"]
		var y: int = door["y"]
		var building: int = door["building_id"]
		if x < house.x0 or x >= house.x1 or y < house.z0 or y >= house.z1:
			continue
		if Hd2dCitySigns.is_valid_door(map, Vector2i(x, y), building):
			return y
	return -1


## 门行以南的行并进院子、户南沿收到门行（门行以南至少两行才收；户至少留 3 行进深，不够时不动）。返回让出的行数。
static func trim(houses: Hd2dCityHouses, house: Hd2dCityHouses.House) -> int:
	var row: int = door_row(houses, house)
	if row < 0 or house.z1 - (row + 1) < 2 or row + 1 - house.z0 < 3:
		return 0
	var rows: int = house.z1 - (row + 1)
	for y: int in range(row + 1, house.z1):
		for x: int in range(house.x0, house.x1):
			var cell: Vector2i = Vector2i(x, y)
			if houses._covered.get(cell) == house:
				houses._covered.erase(cell)
				houses.yards[cell] = true
	house.z1 = row + 1
	house.notch_depth = 0
	houses._shape(house)
	return rows
