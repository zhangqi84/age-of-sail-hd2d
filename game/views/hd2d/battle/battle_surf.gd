# 海战贴岸碎浪的离岸距离（RC-372）：岸图整段收进规则陆地格（BattleTerrain.PAINT_INSET），外圈约一格是看得见的海面，
# 按规则陆地算离岸距离一律为 0，碎浪铺满整圈。这里按画出来的岸线往海侧量，写进 depth_tex 的 G。
class_name BattleSurf
extends RefCounted

## 岸图边缘半透明的一小段（格）：碎浪从这里往海侧起算。
const EDGE: float = 0.1


static func offshore(signed_cells: float, hex_cells: float, cell_size: float) -> float:
	var reach: float = minf(signed_cells, hex_cells - BattleTerrain.PAINT_INSET)
	return maxf(0.0, -reach - EDGE) * cell_size


## 粗格 at 处的值；signed 为粗格（每格 COARSE 点），hex 为细格（每格 FINE 点）。
static func offshore_at(
	signed: PackedFloat32Array,
	hex: PackedFloat32Array,
	at: Vector2i,
	grid_width: int,
	cell_size: float
) -> float:
	var ratio: float = float(BattleTerrain.FINE) / BattleTerrain.COARSE
	var fine: int = (
		floori((at.y + 0.5) * ratio) * grid_width * BattleTerrain.FINE
		+ floori((at.x + 0.5) * ratio)
	)
	var coarse: int = at.y * grid_width * BattleTerrain.COARSE + at.x
	return offshore(signed[coarse] / BattleTerrain.COARSE, hex[fine], cell_size)
