# K01 F-2：REQ-M03-RNG / MOD-03:EFFECTIVE:R01。
# 来源：state-catalog/dos-v1/rng/rng-contract.json、rng-state-domains.json。
class_name GameRng
extends RefCounted

# 两个已核 LCG 族；乘积在64位 int内可精确表示，再取低32位。
const MAIN_MULTIPLIER: int = 0x41c64e6d
const MAIN_INCREMENT: int = 0x3039
const STORY_MULTIPLIER: int = 0x5d588b65
const STORY_INCREMENT: int = 1
const RANDOM_MASK: int = 0x7fff

var seed_state: int = 0:
	set(value):
		seed_state = IntOps.u32(value)

var _source: StringName = &"main"
var _trace_enabled: bool = false
var _entries: Array[RngTraceEntry] = []


## 基础模块 §4：工厂接收持久化32位种子；不从引擎时间取种子。
static func create_main(seed: int) -> GameRng:
	var result: GameRng = GameRng.new()
	result.seed_state = seed
	return result


## 剧情源独立；分发重设和 EC/ED 片段接口由剧情模块处理。
static func create_story(seed: int) -> GameRng:
	var result: GameRng = GameRng.new()
	result._source = &"story"
	result.seed_state = seed
	return result


## 扩展随机沿用 main 算法，追踪身份保持独立。
static func create_ext(seed: int) -> GameRng:
	var result: GameRng = create_main(seed)
	result._source = &"ext"
	return result


## rng-contract algorithm_families：上界按u16解释；0不推进，1也推进。
## main 取更新后 bits16..30；story 取 bits8..22；均无符号取余。
func roll(bound: int, tag: StringName) -> int:
	var effective_bound: int = IntOps.u16(bound)
	var before: int = seed_state
	var value: int = 0
	if effective_bound != 0:
		var sample: int
		if _source == &"story":
			seed_state = IntOps.u32(seed_state * STORY_MULTIPLIER + STORY_INCREMENT)
			sample = (seed_state >> 8) & RANDOM_MASK
		else:
			seed_state = IntOps.u32(seed_state * MAIN_MULTIPLIER + MAIN_INCREMENT)
			sample = (seed_state >> 16) & RANDOM_MASK
		value = IntOps.mod_trunc(sample, effective_bound)
	if _trace_enabled:
		var entry: RngTraceEntry = RngTraceEntry.new()
		entry.source = _source
		entry.tag = tag
		entry.bound = effective_bound
		entry.before_state = before
		entry.after_state = seed_state
		entry.value = value
		_entries.append(entry)
	return value


## 基础契约 §2：始终消耗一次R100，不对0或100百分比短路。
func chance_percent(p: int, tag: StringName) -> bool:
	return roll(100, tag) < p


## MOD-13:EFFECTIVE:R03 / DEC-RNG-INPUT：丢弃 n 次 R100。
func idle_draws(count: int) -> void:
	for index: int in range(count):
		roll(100, &"ui.menu.idle")


func set_trace(on: bool) -> void:
	_trace_enabled = on


func trace() -> Array[RngTraceEntry]:
	return _entries.duplicate()
