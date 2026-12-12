# gdlint: disable=max-returns
# DEC-LOAD-TRANSACTION：只返回独立候选状态，绝不持有或替换活动会话。
class_name SaveStore
extends RefCounted
const AUTO_SLOTS: PackedStringArray = ["auto_1", "auto_2", "auto_3"]
## 迁移前的旧单自动槽；只读显示/读取，不写入、不删除（C8）。
const LEGACY_AUTO_SLOT: String = "auto"
const SLOTS: PackedStringArray = [
	"slot_01",
	"slot_02",
	"slot_03",
	"slot_04",
	"slot_05",
	"slot_06",
	"slot_07",
	"slot_08",
	"slot_09",
	"slot_10",
	"auto_1",
	"auto_2",
	"auto_3",
	"suspend"
]
var _backend: SaveBackend
var _data: GameData
var _events: EventBus
var _migrations: SaveMigrations


func _init(
	backend: SaveBackend,
	data: GameData = null,
	events: EventBus = null,
	migrations: SaveMigrations = null
) -> void:
	_backend = backend
	_data = data
	_events = events
	_migrations = migrations if migrations != null else SaveMigrations.new()


func save(slot: String, data: SaveData) -> Error:
	if not SLOTS.has(slot) or data == null:
		return ERR_INVALID_PARAMETER
	var validated: SaveData = SaveData.from_dict(data.to_dict())
	if validated == null or not _pack_header_matches(validated):
		return ERR_INVALID_DATA
	var state: GameState = GameState.from_dict(validated.state)
	if state == null or not CalendarRules.valid(state.calendar):
		return ERR_INVALID_DATA
	var error: Error = _backend.write_atomic(
		slot, JSON.stringify(validated.to_dict()).to_utf8_buffer()
	)
	if error == OK and _events != null:
		_events.emit(
			&"persist.saved",
			{"slot": slot, "kind": String(validated.kind), "auto": AUTO_SLOTS.has(slot)}
		)
	elif error != OK:
		Diagnostics.error(&"persist.write_failed", {"slot": slot, "error": error})
	return error


func load(slot: String) -> SaveLoadResult:
	var result: SaveLoadResult = _load(slot)
	if result.error != OK:
		Diagnostics.warn(
			&"persist.load_failed",
			{"slot": slot, "reason": result.reason, "details": result.details}
		)
		if _events != null:
			_events.emit(&"persist.load_failed", {"slot": slot, "reason": result.reason})
	return result


func list() -> Array[SaveSlotInfo]:
	var result: Array[SaveSlotInfo] = []
	var available: PackedStringArray = _backend.list()
	for slot: String in SLOTS:
		if available.has(slot):
			var loaded: SaveLoadResult = self.load(slot)
			if loaded.error == OK:
				result.append(SaveSlotInfo.from_loaded(slot, loaded, _data))
	return result


## #134 只读槽状态；与list相同顺序，保留空槽及损坏槽。逐槽完整校验（保护档取舍等要靠它）。
func list_status() -> Array[SaveSlotStatus]:
	var result: Array[SaveSlotStatus] = []
	var available: PackedStringArray = _backend.list()
	for slot: String in SLOTS:
		result.append(_status_of(slot, available.has(slot)))
	return result


## RC-442（主导 12-01 定方案 A）：存读档菜单专用的槽状态，顺序同 list_status，只做轻量解析（_peek）。
## 逐槽完整读档要反序列化整个 GameState（真实存档每槽约 160 ms，13 槽时打开列表顿 0.7～1 秒）。
## JSON、存档头、版本、内容包这一层与完整读档同一套检查，不过照旧标“损坏”；摘要只建几项
## （SaveSlotInfo.summary_state）。语义变化：只是状态层坏的档（GameState、国家事件、静态引用校验不过）
## 在菜单里按有效档显示，点读档时 load() 照旧完整校验并提示存档损坏。
## 只给菜单显示用：自动槽轮换（next_auto_slot）、保护档取舍（SuspendFlow）仍走完整校验的 list_status。
func list_menu_status() -> Array[SaveSlotStatus]:
	var result: Array[SaveSlotStatus] = []
	var available: PackedStringArray = _backend.list()
	for slot: String in SLOTS:
		result.append(_status_of(slot, available.has(slot), true))
	return result


func _auto_statuses() -> Array[SaveSlotStatus]:
	var result: Array[SaveSlotStatus] = []
	var available: PackedStringArray = _backend.list()
	for slot: String in AUTO_SLOTS:
		result.append(_status_of(slot, available.has(slot)))
	return result


## light：菜单显示用的轻量解析（见 list_menu_status）；否则完整读档校验。
func _status_of(slot: String, exists: bool, light: bool = false) -> SaveSlotStatus:
	var status: SaveSlotStatus = SaveSlotStatus.new()
	status.slot = slot
	status.exists = exists
	if status.exists:
		var loaded: SaveLoadResult = _peek(slot) if light else _load(slot)
		status.valid = loaded.error == OK
		status.reason = loaded.reason
		if status.valid:
			status.info = SaveSlotInfo.from_loaded(slot, loaded, _data)
	return status


## 列表用的轻量读：存档头层与 _decode 同一套；成功时 state 只是摘要用的最小状态。
func _peek(slot: String) -> SaveLoadResult:
	if not SLOTS.has(slot) and slot != LEGACY_AUTO_SLOT:
		return SaveLoadResult.failure(ERR_INVALID_PARAMETER, &"slot")
	var head: SaveLoadResult = _decode_header(_backend.read(slot))
	if head.error != OK:
		return head
	var comparison: Dictionary = head.details["comparison"]
	if comparison["added"] != []:
		# 存档后新装了内容包：开局数据要并进状态，摘要也可能跟着变；这种少见情况仍走完整读档。
		return _load(slot)
	var view: GameState = SaveSlotInfo.summary_state(head.data.state)
	if view == null:
		return SaveLoadResult.failure(ERR_INVALID_DATA, &"state")
	head.state = view
	head.details = {}
	return head


## DEC-M5-PRODUCT：空槽优先，其次无效槽，再按时间选择最旧，平手取靠前。
## C9：每次保存只解码三个自动槽一次，不对全部槽重复完整解码。
func next_auto_slot() -> String:
	var invalid: String = ""
	var oldest: SaveSlotStatus
	for status: SaveSlotStatus in _auto_statuses():
		if not status.exists:
			return status.slot
		if not status.valid:
			if invalid.is_empty():
				invalid = status.slot
		elif oldest == null or status.info.saved_at_unix < oldest.info.saved_at_unix:
			oldest = status
	if not invalid.is_empty():
		return invalid
	return oldest.slot if oldest != null else AUTO_SLOTS[0]


func latest_auto_status() -> SaveSlotStatus:
	return latest_auto_of(_auto_statuses())


## C9：从已算好的槽状态中选最新有效自动槽，供菜单与保护档检查复用同一轮解码。
static func latest_auto_of(statuses: Array[SaveSlotStatus]) -> SaveSlotStatus:
	var latest: SaveSlotStatus
	for status: SaveSlotStatus in statuses:
		if not AUTO_SLOTS.has(status.slot) or not status.valid:
			continue
		if latest == null or status.info.saved_at_unix > latest.info.saved_at_unix:
			latest = status
	return latest


## C8：旧auto仍在（迁移失败或目标已被占用）时的只读状态；不存在返回null。
## 解码失败也返回exists且不可读的状态，原字节与auto.bak保持不动。
func legacy_auto_status() -> SaveSlotStatus:
	if not _backend.list().has(LEGACY_AUTO_SLOT):
		return null
	return _status_of(LEGACY_AUTO_SLOT, true)


## #159批准6230864539：读回完整校验后仅删auto；孤立auto.bak永久保留且不恢复。
## 同字节且有效的auto1是此前迁移证明，重启只重试删除，不重复写目标。
func migrate_legacy_auto() -> Error:
	var available: PackedStringArray = _backend.list()
	if not available.has("auto"):
		return OK
	var original: PackedByteArray = _backend.read("auto")
	var error: Error = OK
	if available.has(AUTO_SLOTS[0]):
		if _backend.read(AUTO_SLOTS[0]) != original or _decode(original).error != OK:
			Diagnostics.warn(&"persist.legacy_auto_kept")
			return OK
	else:
		var loaded: SaveLoadResult = _decode(original)
		if loaded.error != OK:
			Diagnostics.warn(&"persist.legacy_auto_invalid", {"reason": loaded.reason})
			return loaded.error
		error = _backend.write_atomic(AUTO_SLOTS[0], original)
		if error == OK:
			var reread: PackedByteArray = _backend.read(AUTO_SLOTS[0])
			if reread != original:
				error = ERR_INVALID_DATA
			else:
				error = _decode(reread).error
	if error == OK:
		error = _backend.remove("auto")
	if error != OK:
		Diagnostics.warn(&"persist.legacy_auto_failed", {"error": error})
	return error


func delete(slot: String) -> Error:
	return _backend.remove(slot) if SLOTS.has(slot) else ERR_INVALID_PARAMETER


func _load(slot: String) -> SaveLoadResult:
	if not SLOTS.has(slot) and slot != LEGACY_AUTO_SLOT:
		return SaveLoadResult.failure(ERR_INVALID_PARAMETER, &"slot")
	return _decode(_backend.read(slot))


## 存档头层：JSON、版本、迁移、SaveData、内容包头、内容包比对与新增包的开局数据是否齐。
## 成功时 data 为 SaveData（状态未合并、未校验），details 带 installed 与 comparison 供 _decode 接着用。
func _decode_header(bytes: PackedByteArray) -> SaveLoadResult:
	if bytes.is_empty():
		return SaveLoadResult.failure(ERR_FILE_CANT_READ, &"read")
	var parser: JSON = JSON.new()
	if parser.parse(bytes.get_string_from_utf8()) != OK or not parser.data is Dictionary:
		return SaveLoadResult.failure(ERR_PARSE_ERROR, &"json")
	var document: Dictionary = parser.data
	if not RecordValidation.check(
		document.get("save_version"), {"type": "integer", "minimum": 0}, {}
	):
		return SaveLoadResult.failure(ERR_INVALID_DATA, &"save_version_invalid")
	var version: int = document["save_version"]
	if version > SaveData.SAVE_VERSION:
		return SaveLoadResult.failure(ERR_FILE_UNRECOGNIZED, &"save_version")
	document = _migrations.migrate(document, version)
	var saved: SaveData = SaveData.from_dict(document)
	if saved == null or not _pack_header_matches(saved):
		return SaveLoadResult.failure(ERR_INVALID_DATA, &"header")
	var installed: Array[Dictionary] = []
	if _data != null:
		installed = _data.packs()
	var comparison: Dictionary = ContentPackPolicy.compare(saved.content_packs, installed)
	if comparison["missing"] != [] or comparison["major_mismatch"] != []:
		return SaveLoadResult.failure(ERR_UNAVAILABLE, &"content_packs", comparison)
	for pack: Dictionary in comparison["added"]:
		var identifier: String = pack["id"]
		if not _data.has_pack_initial(identifier):
			return SaveLoadResult.failure(
				ERR_INVALID_DATA, &"pack_initial_missing", {"id": identifier}
			)
	var result: SaveLoadResult = SaveLoadResult.new()
	result.data = saved
	result.details = {"installed": installed, "comparison": comparison}
	return result


func _decode(bytes: PackedByteArray) -> SaveLoadResult:
	var head: SaveLoadResult = _decode_header(bytes)
	if head.error != OK:
		return head
	var saved: SaveData = head.data
	var installed: Array[Dictionary] = []
	var listed: Array = head.details["installed"]
	installed.assign(listed)
	var comparison: Dictionary = head.details["comparison"]
	for pack: Dictionary in comparison["added"]:
		var identifier: String = pack["id"]
		saved.state = ContentPackPolicy.merge_initial(saved.state, _data.pack_initial(identifier))
		if saved.state.is_empty():
			return SaveLoadResult.failure(ERR_INVALID_DATA, &"pack_initial", {"id": identifier})
	# 规则/数据版本不相等仅诊断；模型Schema里的现代版本字段同步为当前版本。
	var meta: Dictionary = saved.state.get("meta", {})
	if (
		saved.rules_version != SaveData.RULES_VERSION
		or meta.get("rules_version") != SaveData.RULES_VERSION
	):
		Diagnostics.warn(&"persist.rules_version_mismatch", {"saved": saved.rules_version})
	if _data != null and saved.data_version != _data.data_version():
		Diagnostics.warn(
			&"persist.data_version_mismatch",
			{"saved": saved.data_version, "current": _data.data_version()}
		)
	meta["rules_version"] = SaveData.RULES_VERSION
	meta["content_packs"] = installed.duplicate(true)
	if _data != null:
		meta["data_version"] = _data.data_version()
	saved.content_packs = installed.duplicate(true)
	saved.state["meta"] = meta
	if not _restore_nation_events(saved.state):
		return SaveLoadResult.failure(ERR_INVALID_DATA, &"nation_events")
	_restore_slot_health(saved.state)
	var state: GameState = GameState.from_dict(saved.state)
	if state == null or not CalendarRules.valid(state.calendar):
		return SaveLoadResult.failure(ERR_INVALID_DATA, &"state")
	if _data != null and not _static_references(saved.state):
		return SaveLoadResult.failure(ERR_INVALID_DATA, &"static_references")
	var result: SaveLoadResult = SaveLoadResult.new()
	result.data = saved
	result.state = state
	return result


func _static_references(state: Dictionary) -> bool:
	var targets: Dictionary = {}
	for table: StringName in [&"goods", &"ship_types", &"trade_regions"]:
		var ids: Dictionary = {}
		for identifier: int in _data.ids(table):
			ids[identifier] = true
		targets[String(table)] = ids
	return StateReferences.validate(state, targets)


func _pack_header_matches(saved: SaveData) -> bool:
	var meta: Variant = saved.state.get("meta")
	if not meta is Dictionary:
		return false
	var object: Dictionary = meta
	return (
		object.get("content_packs", []) == saved.content_packs
		and object.get("rules_version") is String
		and object.get("data_version") is String
	)


# v4 及更早的档没有库存槽残留健康度：按当前数据包开局表（原版模板值）补齐，只补缺键。
# 数据包本身也没有这张表时保持缺省，建船按 0 处理并诊断（ShipRules.acquire_at）。
func _restore_slot_health(document: Dictionary) -> void:
	if document.has("inventory_slot_health") or _data == null:
		return
	var initial: Variant = _data.initial_state().get("inventory_slot_health")
	if initial is Array:
		var rows: Array = initial
		document["inventory_slot_health"] = rows.duplicate()


# #84 批准6209175240：WD-3之前旧档没有外交事件字段，取同国初态而非全FF。
# 只补缺键；新档的损坏值交给Schema拒绝，不修补其内容，不改变SAVE_VERSION。
func _restore_nation_events(document: Dictionary) -> bool:
	var rows_value: Variant = document.get("nations")
	if not rows_value is Array:
		return false
	var rows: Array = rows_value
	var defaults: Dictionary = {}
	if _data != null:
		var initial: Dictionary = _data.initial_state()
		var nations: Array = initial.get("nations", [])
		for row: Dictionary in nations:
			defaults[row.id] = row.get("event_port_ids")
	for value: Variant in rows:
		if not value is Dictionary:
			return false
		var row: Dictionary = value
		if row.has("event_port_ids"):
			continue
		var events: Variant = defaults.get(row.get("id"))
		if not events is Array:
			Diagnostics.warn(&"persist.nation_events_initial_missing")
			return false
		var initial_events: Array = events
		row["event_port_ids"] = initial_events.duplicate()
	return true
