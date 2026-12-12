# K13 敌对入港与王宫拒入的纯算值（#318）。
# 出处：docs/research/hostile-entry-palace.md；中文MAIN SHA5854c3fc，207C1与2FAE8。
class_name HostileEntryRules
extends RefCounted

## 207C1/2FAE8逃脱判定的上界：R150。
const ESCAPE_BOUND: int = 150
## 2FB4C..2FC14：王宫被捕后友好度直接写100。
const PALACE_CAPTURE_RELATION: int = 100
## 20881：普通设施被捕后友好度BYTE加20。
const PORT_CAPTURE_RELATION_BONUS: int = 20
## 玩家对该国友好度的敌意门槛：普通设施 ≥80 直接放行（207C1 前），王宫严格 >80（2FCAA）；
## 低于它进港、进设施可能撞上敌意事件。界面“敌对”档也读它（用户 11-16 定方案 (i)）。
const SAFE_RELATION: int = 80
## 加入某国时对该国友好度至少设为 100（新国籍的起点）；界面以它为“中立／友好”的分界（用户 11-16 定）。
const JOIN_RELATION: int = 100
## 2FAE8：王宫被捕（445 之后）、逃脱（446 之后）两段之间淡出、延时（59AF）、淡入；原版延时 15×6、20×6。
## 只是演出的长短比例，由表现层换算成现代时长（UiPort.blackout）。
const PALACE_CAPTURE_DELAY: int = 15 * 6
const PALACE_ESCAPE_DELAY: int = 20 * 6


## 中文2080F..2082D：swordplay + floor(battle_level*swordplay/100)，16位比较不回绕。
static func port_escape_score(swordplay: int, battle_level: int) -> int:
	var sword: int = IntOps.u8(swordplay)
	return IntOps.u16(sword + IntOps.div_trunc(IntOps.u8(battle_level) * sword, 100))


## 中文2FB16..2FB25：同一公式但和以8位AL累加，越过255回绕后再与R150比较。
static func palace_escape_score(swordplay: int, battle_level: int) -> int:
	var sword: int = IntOps.u8(swordplay)
	var product: int = IntOps.s16(IntOps.u8(battle_level) * sword)
	return IntOps.u8(sword + IntOps.div_trunc(product, 100))


## 中文2084F..20873：没收额=(现金*3按32位回绕)/4，长整有符号截断除；现金减去该值。
static func port_confiscation(money: int) -> int:
	return IntOps.div_trunc(IntOps.s32(IntOps.u32(money) * 3), 4)


## 中文2FBAF..2FBCE：现金 += (现金<<2按32位)/(-5)，返回加到现金上的增量（通常为负）。
static func palace_money_delta(money: int) -> int:
	return IntOps.div_trunc(IntOps.s32(IntOps.u32(money) * 4), -5)


## 中文2FAF0..2FB05、2FBD2..2FC0E：存款T=s16(百位)*100+余数；T += (T<<2)/(-5)；
## 再按T/100写回WORD百位，余数BYTE取u8(T-100*商)。返回[百位, 余数]。
static func palace_bank_after(hundreds: int, remainder: int) -> Array[int]:
	var total: int = IntOps.s32(IntOps.s16(hundreds) * 100 + IntOps.u8(remainder))
	total = IntOps.s32(total + IntOps.div_trunc(IntOps.s32(total * 4), -5))
	var quotient: int = IntOps.div_trunc(total, 100)
	return [IntOps.s16(quotient), IntOps.u8(total - quotient * 100)]
