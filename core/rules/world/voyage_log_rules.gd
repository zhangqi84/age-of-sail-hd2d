# K10 航海日志（#321）：中文233FF/23485写入、2351E显示的纯规则。
# 出处：docs/research/voyage-log.md。无随机。
class_name VoyageLogRules
extends RefCounted

## 原句柄DS:C8E区：48条×16字节。
const CAPACITY: int = 48
## 2357B/23754：每页6条。
const PAGE_SIZE: int = 6
## 235EE：日期年份基数1501（0x5DD）。
const YEAR_BASE: int = 1501
const KIND_ARRIVAL: int = 0
const KIND_DEPARTURE: int = 1
const KIND_BATTLE: int = 2
const KIND_PORT_FOUND: int = 9
const KIND_PURCHASE: int = 12


## 中文2341D..2343B：(12×年偏移+月)×31+日（年偏移/月/日均为0基BYTE），WORD回绕。
static func date_code(calendar: Calendar) -> int:
	return IntOps.u16((12 * calendar.year_offset + calendar.month) * 31 + calendar.day)


## 中文235CC..235F1：返回(年, 月, 日)，月日为1基。
static func date_parts(code: int) -> Vector3i:
	var days: int = IntOps.u16(code)
	var months: int = days / 31
	return Vector3i(months / 12 + YEAR_BASE, months % 12 + 1, days % 31 + 1)


## 中文23485..2351B：有空位追加在末尾；满48条先丢最旧一条（整体左移）再写末槽。
static func append(log: Array[VoyageLogEntry], entry: VoyageLogEntry) -> void:
	if log.size() >= CAPACITY:
		log.remove_at(0)
	log.append(entry)


## 中文2356B..23581：起始页为最后一页 (n - sign(n)) / 6。
static func last_page(count: int) -> int:
	return IntOps.div_trunc(count - signi(count), PAGE_SIZE)


## 中文236A4..236FC：对手舰队槽十位为国家；≥60为海盗，类别取0；
## 否则个位0→0、1..4→1、5..9→2，对应MENU 52第0..2项。
static func fleet_class(slot: int) -> int:
	if slot >= 60:
		return 0
	var unit: int = slot % 10
	if unit == 0:
		return 0
	return 1 if unit < 5 else 2
