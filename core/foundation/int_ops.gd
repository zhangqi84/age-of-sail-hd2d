# K01 F-1：定宽运算；基础契约 §1 / ACC-X-WIDTH。
class_name IntOps
extends RefCounted


## 取低8位，模拟原版无符号字节回绕。
static func u8(x: int) -> int:
	return x & 0xff


## 低8位按二进制补码解释；不对原值直接夹取。
static func s8(x: int) -> int:
	var value: int = u8(x)
	return value - 0x100 if value >= 0x80 else value


## 取低16位，保留原版乘法截断次序。
static func u16(x: int) -> int:
	return x & 0xffff


## 低16位按二进制补码解释。
static func s16(x: int) -> int:
	var value: int = u16(x)
	return value - 0x10000 if value >= 0x8000 else value


## 取低32位；Godot 的64位 int 可以容纳完整无符号结果。
static func u32(x: int) -> int:
	return x & 0xffffffff


## 低32位按二进制补码解释。
static func s32(x: int) -> int:
	var value: int = u32(x)
	return value - 0x100000000 if value >= 0x80000000 else value


## 基础契约 §1：整数除法向零取整，不转浮点；除数必须非零。
@warning_ignore("integer_division")
static func div_trunc(a: int, b: int) -> int:
	return a / b


## 基础契约 §1：余数符号随被除数，配合 div_trunc。
static func mod_trunc(a: int, b: int) -> int:
	return a % b


## 夹入闭区间，调用方负责提供 lo <= hi 的合法范围。
static func clamp_range(x: int, lo: int, hi: int) -> int:
	return clampi(x, lo, hi)
