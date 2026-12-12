# #74：中文静态文本ID绑定；只存ID，不提交原文字节或内容。
class_name CombatText
extends RefCounted

# 中文MAIN DS08DE，caller2BDFA七项；目录跨度已核SHA5854c3fc…，不外推第八项。
const NATION_OFFSETS: Array[int] = [0x3d58d, 0x3d594, 0x3d59b, 0x3d5a6, 0x3d5ab, 0x3d5b2, 0x3d5b7]

const IDS: Dictionary = {
	769: "dos-zh:MESSAGE.DAT:byte:0000572C",
	770: "dos-zh:MESSAGE.DAT:byte:0000573D",
	771: "dos-zh:MESSAGE.DAT:byte:0000574E",
	768: "dos-zh:MESSAGE.DAT:byte:0000571B",
	779: "dos-zh:MESSAGE.DAT:byte:000057D6",
	780: "dos-zh:MESSAGE.DAT:byte:000057F3",
	775: "dos-zh:MESSAGE.DAT:byte:0000578E",
	776: "dos-zh:MESSAGE.DAT:byte:000057A1",
	830: "dos-zh:MESSAGE.DAT:byte:00005E20",
	834: "dos-zh:MESSAGE.DAT:byte:00005EF6",
	813: "dos-zh:MESSAGE.DAT:byte:00005B81",
	816: "dos-zh:MESSAGE.DAT:byte:00005BEC",
	821: "dos-zh:MESSAGE.DAT:byte:00005CBA",
	211: "dos-zh:MESSAGE.DAT:byte:00001D9D",
	219: "dos-zh:MESSAGE.DAT:byte:00001E44",
	557: "dos-zh:MESSAGE.DAT:byte:00003E58",
	558: "dos-zh:MESSAGE.DAT:byte:00003E6B",
	559: "dos-zh:MESSAGE.DAT:byte:00003E9C",
	560: "dos-zh:MESSAGE.DAT:byte:00003EA7",
	561: "dos-zh:MESSAGE.DAT:byte:00003EB1",
	562: "dos-zh:MESSAGE.DAT:byte:00003EB6",
	563: "dos-zh:MESSAGE.DAT:byte:00003EC9",
	564: "dos-zh:MESSAGE.DAT:byte:00003EE0",
	565: "dos-zh:MESSAGE.DAT:byte:00003EF7",
	566: "dos-zh:MESSAGE.DAT:byte:00003F10",
	568: "dos-zh:MESSAGE.DAT:byte:00003F3A",
	569: "dos-zh:MESSAGE.DAT:byte:00003F49",
	787: "dos-zh:MESSAGE.DAT:byte:00005895",
	788: "dos-zh:MESSAGE.DAT:byte:000058C4",
	789: "dos-zh:MESSAGE.DAT:byte:000058FB",
	790: "dos-zh:MESSAGE.DAT:byte:00005923",
	791: "dos-zh:MESSAGE.DAT:byte:0000594E",
	810: "dos-zh:MESSAGE.DAT:byte:00005B0E",
	811: "dos-zh:MESSAGE.DAT:byte:00005B44",
	812: "dos-zh:MESSAGE.DAT:byte:00005B62",
	814: "dos-zh:MESSAGE.DAT:byte:00005B97",
	815: "dos-zh:MESSAGE.DAT:byte:00005BB7",
	817: "dos-zh:MESSAGE.DAT:byte:00005C0F",
	818: "dos-zh:MESSAGE.DAT:byte:00005C41",
	819: "dos-zh:MESSAGE.DAT:byte:00005C67",
	820: "dos-zh:MESSAGE.DAT:byte:00005CA3",
	822: "dos-zh:MESSAGE.DAT:byte:00005CD3",
	824: "dos-zh:MESSAGE.DAT:byte:00005CF1",
	825: "dos-zh:MESSAGE.DAT:byte:00005D0B",
	826: "dos-zh:MESSAGE.DAT:byte:00005D51",
	827: "dos-zh:MESSAGE.DAT:byte:00005D81",
	828: "dos-zh:MESSAGE.DAT:byte:00005DC4",
	829: "dos-zh:MESSAGE.DAT:byte:00005DE8",
	831: "dos-zh:MESSAGE.DAT:byte:00005E37",
	832: "dos-zh:MESSAGE.DAT:byte:00005E7C",
	833: "dos-zh:MESSAGE.DAT:byte:00005E98",
	835: "dos-zh:MESSAGE.DAT:byte:00005F1C",
	836: "dos-zh:MESSAGE.DAT:byte:00005F3E",
	1017: "dos-zh:MESSAGE.DAT:byte:0000714D",
}


static func message(id: int, args: Array = []) -> TextRef:
	if IDS.has(id):
		var identifier: String = IDS[id]
		return TextRef.of(StringName(identifier), args)
	Diagnostics.warn(&"combat.text_binding_missing", {"id": id})
	return TextRef.ui("combat.message", [id])


static func nation(id: int) -> Variant:
	if id >= 0 and id < NATION_OFFSETS.size():
		return TextRef.of(StringName("dos-zh:MAIN.EXE:byte:%08X" % NATION_OFFSETS[id]))
	# TODO(needs-research): 原国家数组仅七项，状态域7暂无名称绑定，不读取邻接技能文本。
	Diagnostics.warn(&"combat.nation_name_missing", {"id": id})
	return ""


## RC-364：833“歼灭了{2}舰队”的国名；国名表越界时原版会读到邻接技能名，这里读作“敌”。
static func fleet_nation(id: int) -> Variant:
	if id >= 0 and id < NATION_OFFSETS.size():
		return nation(id)
	Diagnostics.warn(&"combat.nation_name_missing", {"id": id})
	return TextRef.ui("combat.nation.unknown")


static func defender_intro(id: int, hero: Person, enemy: Person) -> TextRef:
	if id == 818:
		return message(
			id, [TextRef.of(StringName(hero.last_name_text_id)), nation(enemy.nation_id)]
		)
	if id == 819:
		return message(id, [nation(hero.nation_id)])
	return message(id)
