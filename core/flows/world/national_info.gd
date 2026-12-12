# 中文3211E..3239F：仅复制月结/主角名声缓存；查询不取随机，不虚构财富或舰队数。
class_name NationalInfo
extends RefCounted

## 原版渲染器 32FC6 的显示口径：友好度减 100，对各国关系减 30（显示数值，不造关系词）。
const FRIENDSHIP_OFFSET: int = 100
const RELATION_OFFSET: int = 30

var nation_id: int = -1
var profit: int = 0
var friendship: int = 0
var relations: Array[int] = []
var allied: Array[bool] = []
var blockaded: Array[bool] = []
var target_nation: int = 7
var destination_port_id: int = -1


## A3 国家情报卡（只读）：按原版口径换算好的数值。relations 不列这一国自己，每项带同盟、封锁标记；
## 舰队动向（88/853 与 89 句）照旧在卡后另念，target_nation、destination_port_id 供界面需要时取。
func card() -> Dictionary:
	var rows: Array[Dictionary] = []
	for nation: int in relations.size():
		if nation == nation_id:
			continue
		rows.append(
			{
				"nation": nation,
				"value": relations[nation] - RELATION_OFFSET,
				"allied": nation < allied.size() and allied[nation],
				"blockaded": nation < blockaded.size() and blockaded[nation]
			}
		)
	return {
		"nation_id": nation_id,
		"profit": profit,
		"friendship": friendship - FRIENDSHIP_OFFSET,
		"relations": rows,
		"target_nation": target_nation,
		"destination_port_id": destination_port_id
	}


static func read(state: GameState, identifier: int) -> NationalInfo:
	var nation: NationState = BattleWorldCommit.nation(state, identifier)
	var fame: HeroFame = BattleWorldCommit.fame(state)
	if nation == null or fame == null or identifier < 0 or identifier >= fame.relations.size():
		Diagnostics.warn(&"world.national_info_missing", {"nation": identifier})
		return null
	var result: NationalInfo = NationalInfo.new()
	result.nation_id = identifier
	result.profit = IntOps.s16(nation.guild_profit)
	result.friendship = fame.relations[identifier]
	result.relations = nation.relations.duplicate()
	result.allied = nation.allied.duplicate()
	result.blockaded = nation.blockaded.duplicate()
	result.target_nation = nation.target_nation
	result.destination_port_id = nation.merchant_port_id
	return result
