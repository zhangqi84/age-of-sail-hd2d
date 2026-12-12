# 开局引导（用户 10-26 选定，RC1 已知问题 3）：设施命令灰掉时给玩家看的原因与下一步。
# 只读镜像 FacilityMenuFlow.command_enabled 的各分支，不改可用性，也不进规则层菜单；
# 文案为现代新增（ui:facility.locked.*），不冒充原版台词。分支增删时两处一起改。
class_name FacilityLockReason
extends RefCounted

## command_enabled 里没船之外的各分支：设施/命令 → 原因键；未列出的一律 unavailable。
const KEYS: Dictionary[String, String] = {
	"pub/recruit_crew": "recruited_today",
	"pub/waitress": "no_waitress",
	"shipyard/used_ship": "no_used_ship",
	"harbor/moor": "capital_only",
	"lodge/port_info": "not_at_capital",
	"palace/gold": "own_nation",
	"palace/ship": "own_nation",
	"fortune/mates": "no_mates",
}
## 有“下一步”文案的原因。
const WITH_NEXT: Array[String] = ["no_ship", "recruited_today", "no_used_ship", "own_nation"]


## 返回 [原因, 下一步]；下一步可为 null。命令可用时返回空数组。
static func of(
	ctx: FlowContext, facility: StringName, command: StringName, port_id: int
) -> Array[TextRef]:
	var result: Array[TextRef] = []
	if FacilityMenuFlow.command_enabled(ctx, facility, command, port_id):
		return result
	var key: String = _key(ctx, facility, command)
	result.append(TextRef.ui("facility.locked.%s" % key))
	result.append(TextRef.ui("facility.locked.%s_next" % key) if key in WITH_NEXT else null)
	return result


static func _key(ctx: FlowContext, facility: StringName, command: StringName) -> String:
	var active: bool = false
	var fleet: Fleet = ctx.state.player_fleet()
	if fleet != null:
		for ship: FleetShip in fleet.ships:
			active = active or ship.activity == 1
	if (
		not active
		and (
			(facility == &"market" and command in [&"buy", &"sell"])
			or (facility == &"pub" and command in [&"recruit_crew", &"dismiss_crew"])
			or (facility == &"harbor" and command in [&"sail", &"supply"])
		)
	):
		return "no_ship"
	var key: String = KEYS.get("%s/%s" % [facility, command], "unavailable")
	return key
