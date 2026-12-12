# TIME-7/FLEET-4：中文MENU28“侦察”24F9C/250AE与“交涉”25327的纯判定，见sea-scout-negotiate.md。
# 纯函数：不抽随机、不推进时间、不写状态。
class_name SeaScoutRules
extends RefCounted

## 24F9C..24FC2：选格以sea_origin起的24格视窗为界，格号=y*24+x。
const WINDOW: int = 24
## 250FF..25111：显示国籍为6（海盗）时改用人物序号%6伪装。
const PIRATE_NATION: int = 6
const DISGUISES: int = 6
## 25114..25133：人物+2C%10为0→舰队，1..4→商船队，5..9→战舰队（%10/5+1）。
const KIND_GROUP: int = 10
const KIND_SPLIT: int = 5
## 25281..25297：+2C/10==6且不等于3Ch才做海盗识破判定。
const PIRATE_BAND: int = 6
const PIRATE_FLAGSHIP: int = 0x3c
## 252D6：主随机roll(5Ah)<名册最高知识则识破。
const DETECT_ROLL: int = 90
## 2537B..253BD：目的FF表示无目的；5..7且目的参数为主角时按11处理。
const NO_OBJECTIVE: int = 0xff
const HUNT_FIRST: int = 5
const HUNT_LAST: int = 7
const HOSTILE: int = 11


static func cell(origin: Vector2i, value: int) -> Vector2i:
	return origin + Vector2i(value % WINDOW, IntOps.div_trunc(value, WINDOW))


## 24FE6..25025：按港口序找该格上已知港；只认已知（+15位10h），未知港继续找舰队。
static func known_port_at(state: GameState, data: GameData, point: Vector2i) -> PortLocation:
	for location: PortLocation in state.port_locations:
		if not location.known:
			continue
		var definition: PortDef = data.port(location.id)
		if definition != null and Vector2i(definition.world_x, definition.world_y) == point:
			return location
	return null


## 18248（3048）：按舰队序遍历；活动位、10h未置、船长不是主角且恰在该格。
## include_docked：RC-118（DEC-MODERNIZE）侦察选格也认停港舰队（10h 置位）。停港船在 HD 海上画在港口徽标旁、
## 点得中，原版不认会报“连个船影都看不见”；其余条件照原版。
static func fleets_at(
	state: GameState, point: Vector2i, include_docked: bool = false
) -> Array[Fleet]:
	var result: Array[Fleet] = []
	for fleet: Fleet in NpcRules.ordered(state):
		if (
			fleet.status_condition_0
			and (include_docked or not fleet.status_condition_4)
			and fleet.admiral_id != state.player.hero_id
			and state.person(fleet.admiral_id) != null
			and NpcRules.position(fleet) == point
		):
			result.append(fleet)
	return result


## 250F6..25111：显示国籍；海盗按原人物序号%6伪装成其他国。
static func shown_nation(data: GameData, person: Person) -> int:
	if person.nation_id != PIRATE_NATION:
		return person.nation_id
	return original_person(data, person.id) % DISGUISES


static func original_person(data: GameData, person_id: int) -> int:
	var key: String = String(data.key_of(&"persons", person_id)) if data != null else ""
	return key.get_slice(":", 2).to_int() if key.begins_with("original:person:") else person_id


static func fleet_kind(person: Person) -> int:
	var rest: int = person.raw_fleet_index % KIND_GROUP
	return 0 if rest == 0 else IntOps.div_trunc(rest, KIND_SPLIT) + 1


static func pirate_band(person: Person) -> bool:
	return (
		IntOps.div_trunc(person.raw_fleet_index, KIND_GROUP) == PIRATE_BAND
		and person.raw_fleet_index != PIRATE_FLAGSHIP
	)


## 17FBB（2DBB）+252AB..252D4：名册30格跳过空位，取最高知识（+1E）。
static func best_knowledge(state: GameState) -> int:
	var best: int = 0
	for identity: int in state.party.person_ids:
		var person: Person = state.person(identity) if identity >= 0 else null
		if person != null and person.knowledge > best:
			best = person.knowledge
	return best


## 251C1..251C4：速度先CWD再SAR 1，按有符号向零截断。
static func knots(speed: int) -> int:
	return IntOps.div_trunc(IntOps.s16(speed), 2)


## 25341..253BD：读目的+1B与参数+1C；5..7追的是主角时改为11。
static func negotiate_mode(state: GameState, fleet: Fleet) -> int:
	var mode: int = fleet.objective
	if (
		mode >= HUNT_FIRST
		and mode <= HUNT_LAST
		and fleet.objective_argument == state.player.hero_id
	):
		return HOSTILE
	return mode
