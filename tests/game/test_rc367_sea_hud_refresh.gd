# 需求：REQ-M13-PRESENT   验收：无（RC-367 外海开船掉帧）
# 原因：日期每步（0.2 秒）都变，资源条一变就整层 _layout，舰队栏、命令列的样式全部重建，每步一帧约 60 毫秒。
# 改为只重排资源条与天气行；核对不再整层重排，且排出来的结果与整层重排一致。
extends GutTest

var _hud: GameHud


func before_each() -> void:
	_hud = GameHud.new()
	add_child_autofree(_hud)
	_hud.set_skin(Theme.new(), ArtResolver.new())
	_hud.set_phase(GameFlow.Phase.SEA)


func test_date_change_does_not_rebuild_fleet_bar() -> void:
	_hud.set_sea_status(_fields("5月17日"), "无风 · 无海流")
	var tags: Array = [["委任：里斯本", false]]
	_hud.fleet_bar.set_tags(tags)
	assert_eq(_hud.fleet_bar._tag_texts, tags)
	_hud.set_sea_status(_fields("5月18日"), "东北风 3 · 无海流")
	assert_eq(_hud.fleet_bar._tag_texts, tags, "整层重排会把纸签清成待重建")
	assert_eq(_hud.top_bar.left_label.text, "5月18日")
	# 无头视口窄，末尾字段可能挪进天气行。
	assert_string_starts_with(_hud.fleet_bar.weather_label.text, "东北风 3 · 无海流")


func test_refresh_matches_full_layout() -> void:
	_hud.set_sea_status(_fields("5月17日"), "无风 · 无海流")
	for date: String in ["5月18日", "12月31日 23:40", "1月1日"]:
		_hud.set_sea_status(_fields(date), "停船 · 东北风 3 · 海流向西 1", [2] as Array[int])
		var quick: Array = _shape()
		_hud._layout()
		assert_eq(quick, _shape(), date)


func _shape() -> Array:
	var bar: HdTopBar = _hud.top_bar
	var rows: Array = [bar.get_rect(), bar.alerts, _hud.fleet_bar.get_rect()]
	for label: Label in bar._labels():
		rows.append([label.text, label.visible, label.get_rect()])
	rows.append(_hud.fleet_bar.weather_label.text)
	return rows


func _fields(date: String) -> Array[String]:
	return [date, "1,000 金币", "食物 3", "淡水 12", "海上 4 天"]
