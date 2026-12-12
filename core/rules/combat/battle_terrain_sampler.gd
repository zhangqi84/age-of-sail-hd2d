# #72：中文BD30的72×72活动窗口，物理stride96不等同世界连续行。
# 依据见 docs/research/battle-terrain-window.md。
class_name BattleTerrainSampler
extends RefCounted

const WINDOW: int = 72
const WORLD_WIDTH: int = 2160


## 中文14005..14086：列=(防守x mod 720)-窗口列-2，行=(防守y mod 1080)-窗口行-2，取6×6。
## 装载器 27F62 把 36×36 个大格展开写满整窗 72×72，窗内即世界地形。
static func sample(map: WorldMapDef, player: Vector2i, defender: Vector2i) -> PackedByteArray:
	var result: PackedByteArray = []
	if map == null:
		return result
	var area: Rect2i = NpcRules.window(player)
	var strip: int = IntOps.div_trunc(player.x, 720) * 720
	var start: Vector2i = Vector2i(
		defender.x % 720 - (area.position.x - strip) - 2, defender.y % 1080 - area.position.y - 2
	)
	var outside: bool = false
	for row: int in range(start.y, start.y + 6):
		for column: int in range(start.x, start.x + 6):
			outside = outside or column < 0 or row < 0 or column >= WINDOW or row >= WINDOW
			# 窗外：原版读96行宽余区或分配块外未写的内存，内容不确定；现代按真实世界格取，
			# 东西向绕全球，南北出图按 WorldMapDef 的越界陆格哨兵（产品差异 DEC-2026-10-22）。
			var world: Vector2i = area.position + Vector2i(column, row)
			result.append(map.tile(Vector2i(posmod(world.x, WORLD_WIDTH), world.y)))
	if outside:
		Diagnostics.warn(&"combat.terrain_outside_window", {"start": start, "area": area})
	return result
