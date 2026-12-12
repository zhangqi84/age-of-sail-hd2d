# #133：中文10B9C/10B16选择器，中文原件SHA5854c3fc…a499bc。
# 完整2 bankbit × 156位置 × 30归一键的原分支替代表；不是玩法规则。
# 来源exports/presentation/dos-v1/families/ui/grid-branch-substitution.json
# source_table_sha256: 8599e89f02a4ef2ff030b66784ade8162457a9f28f495425f2227409f297ce4d
# 有序布局bankbit/cursor/key(1C..39)，zlib压缩仅缩小常量体积。
class_name BattleGridNavigation
extends RefCounted
const COLUMNS: int = 13
const ROWS: int = 12
const KEY_FIRST: int = 0x1c
const KEY_COUNT: int = 30
const ENCODED: String = (
	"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"
)
static var _jumps: PackedByteArray = []


static func next_cursor(cursor: int, key: int, bankbit: int) -> int:
	if cursor < 0 or cursor >= COLUMNS * ROWS or key < KEY_FIRST or key >= KEY_FIRST + KEY_COUNT:
		return cursor
	if _jumps.is_empty():
		_jumps = Marshalls.base64_to_raw(ENCODED).decompress(
			2 * COLUMNS * ROWS * KEY_COUNT, FileAccess.COMPRESSION_DEFLATE
		)
	return _jumps[((bankbit & 1) * COLUMNS * ROWS + cursor) * KEY_COUNT + key - KEY_FIRST]


static func next_cell(cell: Vector2i, key: int, origin: Vector2i) -> Vector2i:
	var relative: Vector2i = cell - origin
	var cursor: int = relative.y * COLUMNS + relative.x
	var next: int = next_cursor(cursor, key, origin.x & 1)
	return origin + Vector2i(next % COLUMNS, IntOps.div_trunc(next, COLUMNS))
