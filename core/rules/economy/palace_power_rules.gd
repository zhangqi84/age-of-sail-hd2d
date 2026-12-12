# 中文2F0B1/2F1E7：王宫势力状况，只统计原版100个普通港；纯值计算，零随机。
class_name PalacePowerRules
extends RefCounted

## 中文DS:B244，按地域0..7的收益除数。
const DIVISORS: Array[int] = [4, 3, 3, 2, 3, 1, 1, 1]
const THRESHOLD: int = 300
const PAGE_ROWS: int = 7
const BROKEN: int = -1


## 2F0B1：地域（经济+1C）等于region、所属（+15&7）等于nation的普通港，按港序。
static func ports(state: GameState, data: GameData, nation: int, region: int) -> Array[int]:
	var ordered: Array[Vector2i] = []
	for location: PortLocation in state.port_locations:
		var ordinal: int = NationDomain.ordinal(data, location.id)
		var port: PortState = state.port(location.id)
		if ordinal < 0 or ordinal >= NationDomain.REGULAR_PORTS or port == null:
			continue
		if port.geography_id == region and (location.nation_id & 7) == nation:
			ordered.append(Vector2i(ordinal, location.id))
	ordered.sort()
	var result: Array[int] = []
	for entry: Vector2i in ordered:
		result.append(entry.y)
	return result


## 2F1E7：返回该地域收益，航路中断返回BROKEN。
## 工业按地域累计WORD；本地域商业累计，bit08（selected）港计两倍，各步取低16。
static func income(state: GameState, data: GameData, nation: int, region: int) -> int:
	if region < 0 or region >= DIVISORS.size():
		return BROKEN
	var industry: Array[int] = []
	industry.resize(DIVISORS.size())
	industry.fill(0)
	var commerce: int = 0
	for location: PortLocation in state.port_locations:
		var ordinal: int = NationDomain.ordinal(data, location.id)
		var port: PortState = state.port(location.id)
		if ordinal < 0 or ordinal >= NationDomain.REGULAR_PORTS or port == null:
			continue
		var area: int = port.geography_id
		if (location.nation_id & 7) != nation or area < 0 or area >= DIVISORS.size():
			continue
		industry[area] = IntOps.u16(industry[area] + port.industry)
		if area == region:
			var weight: int = 2 if location.selected else 1
			commerce = IntOps.u16(commerce + IntOps.u16(weight * port.commerce))
	if not _open(industry, region):
		return BROKEN
	return IntOps.div_trunc(commerce, DIVISORS[region])


## 2F286..2F397：0..2只看本地域；3另需2或4之一；4..7需4..region全部达标。
static func _open(industry: Array[int], region: int) -> bool:
	if region <= 2:
		return industry[region] >= THRESHOLD
	if region == 3:
		return industry[3] >= THRESHOLD and (industry[2] >= THRESHOLD or industry[4] >= THRESHOLD)
	for area: int in range(4, region + 1):
		if industry[area] < THRESHOLD:
			return false
	return true
