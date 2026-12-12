# 资源包 .nkp 读包器（格式见 docs/architecture/nkp-format.md，写包工具 tools/pack/nkp.py）。
# open 只读文件头、包元数据与索引；条目按偏移单独读取，解压后按索引 SHA-256 校验。
# 不缓存条目内容（缓存归调用方）。城市几何会在后台线程取贴图，读文件句柄要加锁。
class_name NkpReader
extends RefCounted

const MAGIC := "NKPACK01"
const VERSION := 1
const HEADER_SIZE := 40
## 索引每条 ID 之后的定长部分：codec、type、reserved、offset、stored、raw、sha256。
const ENTRY_SIZE := 52
const CODEC_STORE := 0
const CODEC_DEFLATE := 1
const TYPE_BINARY := 0
const TYPE_PNG := 1
const TYPE_L8 := 2
const TYPE_RGBA8 := 3
const TYPE_JSON := 4
const TYPE_TEXT := 5
const TYPE_GLB := 6
const TYPE_AUDIO := 7

var path: String = ""
var _meta: Dictionary = {}
## 条目 ID → [codec, type, offset, stored, raw, sha256 十六进制]
var _entries: Dictionary = {}
var _order: PackedStringArray = PackedStringArray()
var _file: FileAccess
var _lock: Mutex = Mutex.new()


## 读文件头、包元数据与索引；任一处不符返回 false，读包器保持空。
func open(pack_path: String) -> bool:
	_reset()
	var file: FileAccess = FileAccess.open(pack_path, FileAccess.READ)
	if file == null or file.get_length() < HEADER_SIZE:
		return false
	var head: PackedByteArray = file.get_buffer(HEADER_SIZE)
	var count: int = head.decode_u32(16)
	var meta_length: int = head.decode_u32(20)
	var index_offset: int = head.decode_u64(24)
	var index_length: int = head.decode_u32(32)
	if not _header_fits(head, file.get_length(), meta_length, index_offset, index_length):
		return false
	var meta: Variant = {}
	if meta_length > 0:
		meta = JSON.parse_string(file.get_buffer(meta_length).get_string_from_utf8())
	if not meta is Dictionary:
		return false
	file.seek(index_offset)
	if not _read_index(
		file.get_buffer(index_length), count, HEADER_SIZE + meta_length, index_offset
	):
		_reset()
		return false
	_meta = meta
	_file = file
	path = pack_path
	return true


func meta() -> Dictionary:
	return _meta


func has(id: String) -> bool:
	return _entries.has(id)


func ids() -> PackedStringArray:
	return _order


## 条目内容类型（TYPE_*）；没有该条目返回 -1。
func type_of(id: String) -> int:
	return _field(id, 1)


## 解压后的字节数；没有该条目返回 -1。
func raw_size(id: String) -> int:
	return _field(id, 4)


## 存储方式（CODEC_*）；没有该条目返回 -1。
func codec_of(id: String) -> int:
	return _field(id, 0)


## 索引里记录的解压后内容 SHA-256（十六进制小写）；没有该条目返回空串。
func sha256_of(id: String) -> String:
	var row: Array = _entries.get(id, [])
	if row.is_empty():
		return ""
	var digest: String = row[5]
	return digest


## 只读存储字节，不解压、不校验（单挑帧这类播放时才解压的用；解压后用 verify 校验）。
func read_stored(id: String) -> PackedByteArray:
	var offset: int = _field(id, 2)
	var stored: int = _field(id, 3)
	if offset < 0 or _file == null:
		return PackedByteArray()
	_lock.lock()
	_file.seek(offset)
	var bytes: PackedByteArray = _file.get_buffer(stored)
	_lock.unlock()
	return bytes if bytes.size() == stored else PackedByteArray()


## 按偏移读取，需要时解压，校验长度与 SHA-256；不符或没有该条目返回空。
func read(id: String) -> PackedByteArray:
	if not _entries.has(id):
		return PackedByteArray()
	var stored: PackedByteArray = read_stored(id)
	if stored.size() != _field(id, 3):
		return PackedByteArray()
	var content: PackedByteArray = stored
	if _field(id, 0) == CODEC_DEFLATE:
		content = stored.decompress(_field(id, 4), FileAccess.COMPRESSION_DEFLATE)
	return content if verify(id, content) else PackedByteArray()


## 调用方自己解压的内容是否与索引的长度和 SHA-256 一致。
func verify(id: String, content: PackedByteArray) -> bool:
	if not _entries.has(id) or content.size() != _field(id, 4):
		return false
	var digest: HashingContext = HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(content)
	return digest.finish().hex_encode() == sha256_of(id)


## 索引行的整数字段（0 codec、1 type、2 offset、3 stored、4 raw）；没有该条目返回 -1。
func _field(id: String, column: int) -> int:
	var row: Array = _entries.get(id, [])
	if row.is_empty():
		return -1
	var value: int = row[column]
	return value


func _reset() -> void:
	path = ""
	_meta = {}
	_entries = {}
	_order = PackedStringArray()
	_file = null


static func _header_fits(
	head: PackedByteArray, length: int, meta_length: int, index_offset: int, index_length: int
) -> bool:
	return (
		head.slice(0, 8).get_string_from_ascii() == MAGIC
		and head.decode_u32(8) == VERSION
		and head.decode_u32(12) == 0
		and head.decode_u32(36) == 0
		and index_offset + index_length == length
		and HEADER_SIZE + meta_length <= index_offset
	)


func _read_index(index: PackedByteArray, count: int, data_start: int, data_end: int) -> bool:
	var at: int = 0
	var previous: PackedByteArray = PackedByteArray()
	for entry: int in count:
		if at + 2 > index.size():
			return false
		var length: int = index.decode_u16(at)
		at += 2
		if length < 1 or at + length + ENTRY_SIZE > index.size():
			return false
		var name: PackedByteArray = index.slice(at, at + length)
		at += length
		var row: Array = [
			index[at],
			index[at + 1],
			index.decode_u64(at + 4),
			index.decode_u32(at + 12),
			index.decode_u32(at + 16),
			index.slice(at + 20, at + 52).hex_encode()
		]
		var reserved: int = index.decode_u16(at + 2)
		at += ENTRY_SIZE
		var id: String = name.get_string_from_utf8()
		if not _row_fits(row, reserved, data_start, data_end) or not _after(previous, name):
			return false
		if _entries.has(id):
			return false
		previous = name
		_entries[id] = row
		_order.append(id)
	return at == index.size()


static func _row_fits(row: Array, reserved: int, data_start: int, data_end: int) -> bool:
	var codec: int = row[0]
	var offset: int = row[2]
	var stored: int = row[3]
	var raw: int = row[4]
	if reserved != 0 or codec not in [CODEC_STORE, CODEC_DEFLATE]:
		return false
	if codec == CODEC_STORE and stored != raw:
		return false
	return offset >= data_start and offset + stored <= data_end


## 索引按 ID 的 UTF-8 字节序严格升序。
static func _after(previous: PackedByteArray, name: PackedByteArray) -> bool:
	if previous.is_empty():
		return true
	for index: int in mini(previous.size(), name.size()):
		if previous[index] != name[index]:
			return name[index] > previous[index]
	return name.size() > previous.size()
