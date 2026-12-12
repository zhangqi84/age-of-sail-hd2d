# #72 / MOD10:PREBATTLE:TERRAIN/COAST，中文14005..14222 / 13DCE..14005。
class_name BattleMap
extends RefCounted

const WIDTH: int = 52
const HEIGHT: int = 48
var tiles: PackedByteArray = []
## 地图只属于一次BattleState，会话结束即释放；诊断不可跨海战静默。
var retreat_warning_emitted: bool = false


func _init() -> void:
	tiles.resize(WIDTH * HEIGHT)
	tiles.fill(1)


func available(point: Vector2i) -> bool:
	return (
		point.x >= 0
		and point.x < WIDTH
		and point.y >= 0
		and point.y < HEIGHT
		and (tiles[point.y * WIDTH + point.x] & 0xe0) == 0
	)


## 输入为世界活动缓冲区已取出的6×6字节；跨缝/补边属于采样器，不在这里猜取模。
static func from_samples(samples: PackedByteArray, rng: GameRng) -> BattleMap:
	if samples.size() != 36:
		Diagnostics.error(&"combat.terrain_sample_size")
		return null
	var result: BattleMap = BattleMap.new()
	var classes: PackedByteArray = []
	for value: int in samples:
		classes.append(0x84 if value >= 0x34 else 1)
	# 中文14125：i36别名BP-0E低字节x0=2..38，bit80恒清；只表达非陆谓词。
	classes.append(1)
	for row: int in 6:
		for column: int in 6:
			for y: int in range(row * 8, row * 8 + 8):
				for x: int in range(column * 8 + 2, column * 8 + 10):
					result.tiles[y * WIDTH + x] = classes[row * 6 + column]
	for row: int in 6:
		for column: int in 6:
			if classes[row * 6 + column] & 0x80:
				continue
			for y: int in range(maxi(row * 8 - 4, 0), mini(row * 8 + 12, HEIGHT)):
				# 中文14005..14222：中间6×8=48列，两侧各复制2列，52-4排除这四列。
				for x: int in range(
					maxi(column * 8 - 4, 0) + 2, mini(column * 8 + 12, WIDTH - 4) + 2
				):
					# 原码故意用x/8而非(x-2)/8，重复覆盖每次均按原分类抽随机。
					var index: int = IntOps.div_trunc(y, 8) * 6 + IntOps.div_trunc(x, 8)
					var value: int = 1
					if classes[index] & 0x80:
						value = 0 if rng.roll(2, &"combat.terrain") != 0 else 1
					result.tiles[y * WIDTH + x] = value
	for y: int in HEIGHT:
		for x: int in [0, 1, 50, 51]:
			result.tiles[y * WIDTH + x] = result.tiles[y * WIDTH + (2 if x < 2 else 49)]
	result._coast()
	return result


func _coast() -> void:
	for y: int in HEIGHT:
		for x: int in WIDTH:
			if (tiles[y * WIDTH + x] & 0x80) == 0:
				continue
			var mask: int = 0
			var bit: int = 0x80
			for dy: int in range(-1, 2):
				for dx: int in range(-1, 2):
					if dx == 0 and dy == 0:
						continue
					var near: int = (
						clampi(y + dy, 0, HEIGHT - 1) * WIDTH + clampi(x + dx, 0, WIDTH - 1)
					)
					if (tiles[near] & 0x80) == 0:
						mask |= bit
					bit >>= 1
			tiles[y * WIDTH + x] = coast_tile(mask)


static func coast_tile(mask: int) -> int:
	# 中文13E77..13FDC全256分支；1/4/32/128与英文不同，均8C。
	match mask:
		208, 212, 240, 244:
			return 0x85
		64, 96, 192, 224:
			return 0x86
		104, 105, 232, 233:
			return 0x87
		16, 20, 144, 148:
			return 0x88
		8, 9, 40, 41:
			return 0x89
		22, 23, 150, 151:
			return 0x8a
		2, 3, 6, 7:
			return 0x8b
		1, 4, 11, 15, 32, 43, 47, 128:
			return 0x8c
		_:
			return 0x84
