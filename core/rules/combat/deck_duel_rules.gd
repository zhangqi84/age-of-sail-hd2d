# 甲板读招单挑的一次交锋结算（docs/design/duel-deck.md §3，照试玩原型 res()/side()）。纯函数，不改状态。
# 结果只给代码与效果来源，界面层再翻成文字（亮牌区大字与紫色标签）。
class_name DeckDuelRules
extends RefCounted

const ATTACK: String = "attack"
const GUARD: String = "guard"
const DODGE: String = "dodge"
const MOVE: String = "move"


## 双方各出一个行动后的结算。返回：
## distance 结算后距离；to_enemy / to_player 推动点数（未换算余额）；adv_player / adv_enemy 谁拿到先手；
## note 结算说明代码；effects 生效的特技、专属牌、名器（Array[Dictionary]：side、source、name、effect）；
## player_card / enemy_card 双方实际用的牌。
static func resolve(
	player: DeckDuelSide,
	enemy: DeckDuelSide,
	distance: int,
	player_key: StringName,
	enemy_key: StringName
) -> Dictionary:
	var a: Dictionary = player.card(player_key)
	var b: Dictionary = enemy.card(enemy_key)
	var far: int = player.catalog.param("max_distance", 3)
	var gap: int = clampi(distance + _num(a, "step") + _num(b, "step"), 1, far)
	var reach_a: bool = kind(a) == ATTACK and _num(a, "reach") >= gap
	var reach_b: bool = kind(b) == ATTACK and _num(b, "reach") >= gap
	var out: Dictionary = {
		"to_enemy": 0,
		"to_player": 0,
		"adv_player": false,
		"adv_enemy": false,
		"note": &"wait",
		"effects": [],
		"player_card": a,
		"enemy_card": b,
		"reach_distance": gap,
	}
	var effects: Array = out["effects"]
	if reach_a and reach_b:
		var speed_a: int = _num(a, "speed") + (1 if player.advantage else 0)
		var speed_b: int = _num(b, "speed") + (1 if enemy.advantage else 0)
		if speed_a > speed_b:
			out.merge({"to_enemy": _num(a, "push"), "adv_player": true, "note": &"faster"}, true)
		elif speed_b > speed_a:
			out.merge({"to_player": _num(b, "push"), "adv_enemy": true, "note": &"slower"}, true)
		else:
			out.merge(
				{"to_enemy": _num(a, "push"), "to_player": _num(b, "push"), "note": &"trade"}, true
			)
	elif reach_a:
		var hit: Array = _hit(a, b, player, enemy, "player", "enemy", effects)
		out.merge(
			{
				"to_enemy": hit[0],
				"to_player": hit[1],
				"adv_player": hit[2],
				"adv_enemy": hit[3],
				"note": hit[4]
			},
			true
		)
	elif reach_b:
		var hit: Array = _hit(b, a, enemy, player, "enemy", "player", effects)
		out.merge(
			{
				"to_player": hit[0],
				"to_enemy": hit[1],
				"adv_enemy": hit[2],
				"adv_player": hit[3],
				"note": hit[4]
			},
			true
		)
	else:
		var swing_a: bool = kind(a) == ATTACK
		var swing_b: bool = kind(b) == ATTACK
		if swing_a and swing_b:
			out["note"] = &"both_short"
		elif swing_a:
			out.merge({"adv_enemy": true, "note": &"player_short"}, true)
		elif swing_b:
			out.merge({"adv_player": true, "note": &"enemy_short"}, true)
		elif kind(a) == MOVE or kind(b) == MOVE:
			out["note"] = &"adjust"
	var after: int = gap
	var to_enemy: int = out["to_enemy"]
	var to_player: int = out["to_player"]
	if (to_enemy > 0 and _num(a, "knockback") > 0) or (to_player > 0 and _num(b, "knockback") > 0):
		after = mini(far, gap + 1)
	out["distance"] = after
	return out


## 只有攻方够得着时：守方出的是架、闪、走步或够不着的攻击。返回 [推守方, 推攻方, 攻方先手, 守方先手, 说明]。
static func _hit(
	x: Dictionary,
	y: Dictionary,
	attacker: DeckDuelSide,
	defender: DeckDuelSide,
	attacker_name: String,
	defender_name: String,
	effects: Array
) -> Array:
	var push: int = _num(x, "push")
	match kind(y):
		GUARD:
			if _num(y, "heavy_guard") > 0:
				if _num(x, "stab") > 0:
					return [push, 0, true, false, &"guard_pierced"]
				effects.append(_effect(defender_name, "exclusive", y, &"heavy_guard"))
				# guard_lead 0：挡下后不拿先手（内容表可配，缺省拿）。
				var lead: bool = DeckDuelCatalog.number(y, "guard_lead", 1) != 0
				return [0, _num(y, "counter"), false, lead, &"heavy_guarded"]
			if _num(x, "break") > 0:
				if _num(x, "stab") > 0 and attacker.gear_value("stab_break") > 0:
					effects.append(
						_gear_effect(
							attacker_name, attacker.gear_source("stab_break"), &"stab_break"
						)
					)
				var broken: int = _num(x, "guard_push") if _num(x, "guard_push") > 0 else push
				return [broken, 0, true, false, &"guard_broken"]
			if _num(x, "twin") > 0:
				effects.append(_effect(attacker_name, "exclusive", x, &"twin_through"))
				return [1, 0, true, false, &"twin_through"]
			if _num(x, "no_counter") > 0:
				effects.append(_effect(attacker_name, "exclusive", x, &"no_counter"))
				return [0, 0, false, false, &"parried_clean"]
			var counter: int = _num(y, "counter")
			var wall: int = defender.skill_value("parry_counter")
			if wall > 0:
				counter = wall
				effects.append(_skill_effect(defender_name, defender, &"parry_counter"))
			return [0, counter, false, true, &"parried"]
		DODGE:
			if _num(x, "stab") > 0:
				return [push, 0, true, false, &"dodge_caught"]
			return [0, 0, false, true, &"dodged"]
		MOVE:
			var extra: int = 0
			if _num(y, "step") < 0:
				extra = attacker.catalog.param("step_into_extra", 1)
				if defender.skill_value("free_step_in") > 0:
					extra = 0
					effects.append(_skill_effect(defender_name, defender, &"free_step_in"))
			return [
				push + extra,
				0,
				true,
				false,
				&"stepped_into" if _num(y, "step") < 0 else &"caught_moving"
			]
	return [push, 0, true, false, &"out_reached"]


static func kind(card_row: Dictionary) -> String:
	return str(card_row.get("kind", ""))


static func _num(card_row: Dictionary, key: String) -> int:
	return DeckDuelCatalog.number(card_row, key, 0)


static func _effect(
	side: String, source: String, card_row: Dictionary, effect: StringName
) -> Dictionary:
	return {"side": side, "source": source, "name": str(card_row.get("name", "")), "effect": effect}


static func _skill_effect(side: String, owner: DeckDuelSide, effect: StringName) -> Dictionary:
	return {"side": side, "source": "skill", "name": owner.skill_name(), "effect": effect}


static func _gear_effect(side: String, gear_name: String, effect: StringName) -> Dictionary:
	return {"side": side, "source": "gear", "name": gear_name, "effect": effect}
