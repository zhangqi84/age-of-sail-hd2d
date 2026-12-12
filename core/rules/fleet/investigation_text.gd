# R7：复用DOS中文MESSAGE冻结目录；规则沿用已核DOS-EN调查报告，不新增文本含义。
class_name InvestigationText
extends RefCounted

const MESSAGES: Dictionary[int, int] = {
	126: 0x1455,
	127: 0x145e,
	128: 0x1467,
	129: 0x1470,
	533: 0x3c53,
	534: 0x3c68,
	535: 0x3c7d,
	536: 0x3c8c,
	537: 0x3cb0,
	538: 0x3cc5,
	539: 0x3ce4,
	540: 0x3ce9,
	541: 0x3cf4,
	542: 0x3d03,
	543: 0x3d10,
	544: 0x3d21,
	548: 0x3dab,
	549: 0x3dba,
	550: 0x3dd1,
	551: 0x3de0,
	553: 0x3e06,
	554: 0x3e2b,
	556: 0x3e45,
}
const CLASSES: Array[int] = [0x63a, 0x63f, 0x648, 0x653, 0x65e, 0x667]


static func message(code: int, args: Array = []) -> TextRef:
	return TextRef.of(StringName("dos-zh:MESSAGE.DAT:byte:%08X" % MESSAGES[code]), args)


static func nation(identifier: int) -> TextRef:
	return InformationText.main(CombatText.NATION_OFFSETS[identifier])


static func fleet_class(nation_id: int, category: int) -> TextRef:
	return InformationText.menu(CLASSES[category + (3 if nation_id == NationDomain.PIRATES else 0)])
