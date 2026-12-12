# 世界消息的原文参数：按中文 MAIN 压栈的实体字段给出显示名，只换显示，不改选项值与状态。
class_name WorldText
extends RefCounted


## 中文 3A0C7 登陆 430/431：类别名表 DS:0952[类别&7]。
static func category(value: int) -> TextRef:
	return TextRef.ui("world.category", [value & 7])


## 中文 32832 报酬 486..490、收藏家报告列表：发现物名称（COLONY 目录）。
static func discovery(ctx: FlowContext, identifier: int) -> TextRef:
	var text_id: String = ""
	if ctx.services.story != null:
		text_id = ctx.services.story.runner.text_context.colony_names.get(identifier, "")
	if text_id.is_empty():
		return TextRef.ui("world.discovery_name_unbound", [identifier])
	return TextRef.of(StringName(text_id))


## 中文 328B0 传闻 492：经度方位串、经度、纬度方位串、纬度（方位串取自 MENU.DAT）。
static func rumor_args(coordinates: Dictionary) -> Array:
	return [
		TextRef.ui("world.direction", ["west" if coordinates.west else "east"]),
		coordinates.longitude,
		TextRef.ui("world.direction", ["north" if coordinates.north else "south"]),
		coordinates.latitude
	]


## 中文 39F9D..39FB1：村落时“从村落”（439）不等键接 440，同一是否框。
static func village_landing() -> Array:
	return [TextRef.ui("world.fragment", [439]), TextRef.ui("world.fragment", [440])]


## 中文 32E79..32E9D：783、纬度、经度、784 在同一框内接续显示。
static func locate_args(coordinates: Dictionary) -> Array:
	return [
		TextRef.ui("world.fragment", [783]),
		TextRef.ui("world.fragment", [coordinates.latitude_message, coordinates.latitude]),
		TextRef.ui("world.fragment", [coordinates.longitude_message, coordinates.longitude]),
		TextRef.ui("world.fragment", [784])
	]


## 中文 1EF64/1EFD0/1EA2B：失事与失踪提示取船记录名（5C7A）。
static func ship(state: GameState, uid: int) -> Variant:
	var value: Ship = state.ship(uid)
	if value == null:
		return ""
	return InformationText.ship_name(value)


## 中文 2A22/26C2：“{0:s}先生”取人物记录 +0D 姓氏。
static func last_name(person: Person) -> Variant:
	return (
		person.custom_last_name
		if not person.custom_last_name.is_empty()
		else TextRef.of(StringName(person.last_name_text_id))
	)


## 中文 399A0：发现物卡（48×48 小图、名称、类别、难度档、说明，等键关窗）。
## 登陆搜到（39C9F）与情报查看（39AAC）共用同一张卡。
static func discovery_card(ctx: FlowContext, identifier: int, key: StringName) -> InfoPanelSpec:
	var names: Dictionary[int, String] = {}
	var descriptions: Dictionary[int, String] = {}
	if ctx.services.story != null:
		names = ctx.services.story.runner.text_context.colony_names
		descriptions = ctx.services.story.runner.text_context.colony_descriptions
	var spec: InfoPanelSpec = InfoPanelSpec.new()
	spec.id = key
	var info: Dictionary = DiscoveryPresentation.project(identifier, names, descriptions)
	spec.title = info["title"]
	var fields: Array[Dictionary] = info["fields"]
	spec.fields.assign(fields)
	spec.discovery_id = identifier
	return spec
