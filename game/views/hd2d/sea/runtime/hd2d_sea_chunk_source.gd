# 海上区块数据源：区块文件的位置与世界网格常量。
# 区块按 240×135 个世界格划分，全世界 9 列 × 8 行，东西向首尾相接；每块四周多带 40 格边距（大西洋接缝一侧除外）。
# 区块文件为 <根>/cXX_YY.res（XX 列、YY 行，两位数），共用资源为 <根>/shared.res 与 <根>/trees/<名字>.res，
# 格式见 art_source/hd2d/world_map/README.md「区块文件格式」。文件里只有图像、网格、数组与字典，不引用着色器和脚本，
# 代码搬到别的目录（game/views/hd2d/sea/）后数据照样能读。
# 正式视图可以用 ArtResolver 解析出根路径后构造本类；根路径可以是 res://（随包分发）或 user://（下载的资源包）。
class_name Hd2dSeaChunkSource
extends RefCounted

const CHUNK_W: int = 240
const CHUNK_H: int = 135
const WORLD_W: int = 2160
const WORLD_H: int = 1080
const COLS: int = WORLD_W / CHUNK_W
const ROWS: int = WORLD_H / CHUNK_H
const FORMAT: int = 1

var root: String = ""


func _init(root_path: String = "") -> void:
	root = root_path


func path(chunk: Vector2i) -> String:
	return root.path_join("c%02d_%02d.res" % [chunk.x, chunk.y])


func shared_path() -> String:
	return root.path_join("shared.res")


func tree_path(name: String) -> String:
	return root.path_join("trees").path_join(name + ".res")


func has(chunk: Vector2i) -> bool:
	return ResourceLoader.exists(path(chunk))


## 世界格（x 可以超出 0–2160，按东西向环绕取模）所在的区块
static func chunk_of(cell: Vector2) -> Vector2i:
	return Vector2i(
		clampi(floori(fposmod(cell.x, WORLD_W) / CHUNK_W), 0, COLS - 1),
		clampi(floori(cell.y / CHUNK_H), 0, ROWS - 1)
	)


static func wrap_col(col: int) -> int:
	return posmod(col, COLS)
