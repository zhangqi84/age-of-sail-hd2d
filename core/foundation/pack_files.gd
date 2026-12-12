# 资源包挂载表（docs/architecture/nkp-format.md 第 8 节）：把 .nkp 条目挂到“目录/root/条目 ID”路径上，
# 读文件的地方统一经这里：先查已挂载的包，查不到再读散放文件。调用方的路径与资源 ID 不变。
# 包清单 packs.json 与包同目录；同一路径由多个包提供时，后挂载的生效（基础 → 扩展 → 补丁）。
# 扩展包（包 ID 以 ext_ 开头，extensibility.md）只能新增：路径已由基础包或散放文件提供时整包拒绝；
# 补丁包可以覆盖。
class_name PackFiles
extends RefCounted

const CATALOG := "packs.json"
const LAYER_BASE := "base"
const LAYER_EXT := "ext"
const LAYER_PATCH := "patch"
## 清单里各层的挂载先后
const LAYERS: Array[String] = [LAYER_BASE, LAYER_EXT, LAYER_PATCH]

## 已挂载的清单目录 → 包数（同一目录只挂一次）
static var _catalogs: Dictionary = {}
## 完整路径 → [NkpReader, 条目 ID]
static var _entries: Dictionary = {}
## 挂载表版本：挂载或清空一次加一。按路径记住内容的缓存据此失效（ArtResolver）。
static var generation: int = 0
static var _lock: Mutex = Mutex.new()


## 挂载 directory 下 packs.json 列出的全部包；没有清单返回 0。重复调用不重复挂载。
## 清单每行 {"file", "sha256", "layer", ...}，layer 缺省为 base；按 base → ext → patch 挂载，同层按清单顺序。
## 整包 SHA 由发布核对负责，启动时不逐包读全文。
static func mount_catalog(directory: String) -> int:
	_lock.lock()
	if _catalogs.has(directory):
		var known: int = _catalogs[directory]
		_lock.unlock()
		return known
	var count: int = 0
	var path: String = directory.path_join(CATALOG)
	var catalog: Variant = (
		JSON.parse_string(FileAccess.get_file_as_string(path))
		if FileAccess.file_exists(path)
		else null
	)
	var document: Dictionary = catalog if catalog is Dictionary else {}
	var rows: Array = document.get("packs", [])
	for layer: String in LAYERS:
		for raw: Variant in rows:
			var row: Dictionary = raw if raw is Dictionary else {}
			if str(row.get("layer", LAYER_BASE)) != layer:
				continue
			var file: String = str(row.get("file", ""))
			if file.is_empty() or ".." in file.split("/") or file.is_absolute_path():
				Diagnostics.error(&"pack.catalog_row_invalid", {"catalog": path, "file": file})
				continue
			if _mount(directory.path_join(file), directory, layer):
				count += 1
	for raw: Variant in rows:
		var row: Dictionary = raw if raw is Dictionary else {}
		if not str(row.get("layer", LAYER_BASE)) in LAYERS:
			Diagnostics.error(&"pack.catalog_row_invalid", {"catalog": path, "row": row})
	_catalogs[directory] = count
	_lock.unlock()
	return count


## 挂载单个包，条目挂到 base/root/ID。打不开或扩展包要覆盖已有路径时返回 false。
static func mount(pack_path: String, base: String, layer: String = LAYER_BASE) -> bool:
	_lock.lock()
	var mounted: bool = _mount(pack_path, base, layer)
	_lock.unlock()
	return mounted


## 清空挂载表（测试与换内容包后重载用）。
static func unmount_all() -> void:
	_lock.lock()
	_catalogs.clear()
	_entries.clear()
	generation += 1
	_lock.unlock()


static func is_packed(path: String) -> bool:
	_lock.lock()
	var packed: bool = _entries.has(path)
	_lock.unlock()
	return packed


static func exists(path: String) -> bool:
	return is_packed(path) or FileAccess.file_exists(path)


## 文件原文：包里有就从包里读（已按条目 SHA 校验），否则读散放文件；都没有返回空。
## 线程安全（RC-485 审计）：查挂载表持 _lock，取到条目后立即放锁再做文件 I/O，避免持锁阻塞或并发读写 _entries。
static func read_bytes(path: String) -> PackedByteArray:
	var row: Array = _lookup(path)
	if not row.is_empty():
		var reader: NkpReader = row[0]
		var id: String = row[1]
		return reader.read(id)
	if not FileAccess.file_exists(path):
		return PackedByteArray()
	return FileAccess.get_file_as_bytes(path)


static func read_text(path: String) -> String:
	return read_bytes(path).get_string_from_utf8()


## 内容的 SHA-256 十六进制：包内条目直接取索引里的摘要（打包时按原文计算，与散放文件相同），
## 否则同 FileAccess.get_sha256；都没有返回空串。
static func sha256(path: String) -> String:
	var row: Array = _lookup(path)
	if not row.is_empty():
		var reader: NkpReader = row[0]
		var id: String = row[1]
		return reader.sha256_of(id)
	return FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""


## 目录存在：有散放目录，或有包里的条目挂在它下面。
static func dir_exists(directory: String) -> bool:
	return DirAccess.dir_exists_absolute(directory) or not packed_under(directory).is_empty()


## directory 下一层的文件名（散放文件与包内条目合起来，去重排序），同 DirAccess.get_files_at。
static func files_at(directory: String) -> PackedStringArray:
	var names: PackedStringArray = (
		DirAccess.get_files_at(directory)
		if DirAccess.dir_exists_absolute(directory)
		else PackedStringArray()
	)
	var prefix: String = directory.trim_suffix("/") + "/"
	for path: String in packed_under(directory):
		var name: String = path.substr(prefix.length())
		if not "/" in name and not name in names:
			names.append(name)
	names.sort()
	return names


## directory 下（含子目录）由包提供的全部路径，排序后返回；不含散放文件。
static func packed_under(directory: String) -> PackedStringArray:
	var prefix: String = directory.trim_suffix("/") + "/"
	var result: PackedStringArray = PackedStringArray()
	_lock.lock()
	for key: String in _entries:
		if key.begins_with(prefix):
			result.append(key)
	_lock.unlock()
	result.sort()
	return result


static func _lookup(path: String) -> Array:
	_lock.lock()
	var row: Array = _entries.get(path, [])
	_lock.unlock()
	return row


static func _mount(pack_path: String, base: String, layer: String) -> bool:
	var reader: NkpReader = NkpReader.new()
	if not reader.open(pack_path):
		Diagnostics.error(&"pack.open_failed", {"pack": pack_path})
		return false
	var root: String = str(reader.meta().get("root", ""))
	var pack_id: String = str(reader.meta().get("pack", ""))
	if root.is_absolute_path() or ".." in root.split("/") or not layer in LAYERS:
		Diagnostics.error(&"pack.meta_invalid", {"pack": pack_path})
		return false
	var prefix: String = base.path_join(root) if not root.is_empty() else base
	var paths: PackedStringArray = PackedStringArray()
	for id: String in reader.ids():
		paths.append(prefix.path_join(id))
	if layer == LAYER_EXT:
		if not pack_id.begins_with("ext_"):
			Diagnostics.error(&"pack.ext_id_invalid", {"pack": pack_path, "id": pack_id})
			return false
		for path: String in paths:
			if _entries.has(path) or FileAccess.file_exists(path):
				Diagnostics.error(&"pack.ext_override", {"pack": pack_id, "path": path})
				return false
	for index: int in paths.size():
		_entries[paths[index]] = [reader, reader.ids()[index]]
	generation += 1
	return true
