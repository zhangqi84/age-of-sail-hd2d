# K14 PS-1：core只依赖抽象存储，不依赖Node、平台或文件系统。
@abstract class_name SaveBackend
extends RefCounted
@abstract func write_atomic(name: String, bytes: PackedByteArray) -> Error
@abstract func read(name: String) -> PackedByteArray
@abstract func list() -> PackedStringArray
@abstract func remove(name: String) -> Error
