# MOD09:R05 / MOD12:R05：中文六个F4节点；阶段相等不代表执行到了节点。
class_name RouteRules
extends RefCounted
const ENDINGS: Dictionary[int, Array] = {
	0: [5, 7, "dos-zh:SNR1.DAT:instruction:00003C44"],
	1: [7, 7, "dos-zh:SNR2.DAT:instruction:0000308E"],
	2: [5, 4, "dos-zh:SNR3.DAT:instruction:0000202A"],
	3: [4, 4, "dos-zh:SNR4.DAT:instruction:00000F57"],
	4: [3, 3, "dos-zh:SNR5.DAT:instruction:000014EE"],
	5: [5, 3, "dos-zh:SNR6.DAT:instruction:00002D2A"]
}


static func project(state: GameState, observed_node: String = "") -> RouteProgress:
	var result: RouteProgress = RouteProgress.new()
	if state == null:
		return result
	result.hero_id = state.player.hero_id
	result.chapter = state.story.personal_phase & 255
	result.section = state.story.personal_phase >> 8
	if ENDINGS.has(result.hero_id):
		result.ending_node = ENDINGS[result.hero_id][2]
		result.ending_kind = result.hero_id
		result.at_ending_node = not observed_node.is_empty() and observed_node == result.ending_node
	return result
