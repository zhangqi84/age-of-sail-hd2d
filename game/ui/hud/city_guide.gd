# 城市操作说明（用户 2026-11-24）：走路时底边不再常驻提示条，这台机器第一次能在城市里自由走动时说明一次——
# 左键走、右键跑、右下角船锚开菜单。用现有信息卡（InfoCardSpec 居中羊皮纸卡），任意键收起后记进偏好
# city_guide_seen，不进存档。直接问表现层，不经 UiPort，不取规则随机。按当前设备出文案（键盘同鼠标那版），看过一种就不再出。
class_name CityGuide
extends RefCounted

const LINES: Dictionary[StringName, Array] = {
	&"mouse": ["walk", "run", "keys", "harbor_map", "fleet", "menu"],
	&"controller": ["pad_stick", "pad_cross", "pad_menu"],
	&"touch": ["touch_walk", "touch_run", "menu"],
}


## 用脚本启动（-s：GUT、截图夹具）时不自动说明，否则每个进城市的脚本都会停在卡上；用例传 scripted 为假。
static func attach(
	main: GameMain, scripted: bool = Engine.get_main_loop().get_script() != null
) -> void:
	if not scripted:
		main.session.city_guide = show_once.bind(main)


static func show_once(main: GameMain) -> void:
	var seen: bool = main.preferences["city_guide_seen"]
	if not await present(main.session.interaction, seen, main.ui._device):
		return
	SeenFlags.remember(main, "city_guide_seen", true)


## 返回是否说明过（看完收起后）；已看过时不出。
static func present(interaction: Interaction, seen: bool, device: StringName) -> bool:
	if seen:
		return false
	await interaction.choose(card(device))
	return true


static func card(device: StringName) -> InfoCardSpec:
	var texts: Array[TextRef] = []
	for key: String in LINES.get(device, LINES[&"mouse"]):
		# 设置“默认跑步”打开时，方向键、十字键两行说法反过来；键名按当前键位取。
		var flips: bool = key in ["keys", "pad_cross"] and TravelInput.default_run
		var args: Array = []
		if key == "keys":
			args = [run_key()]
		elif key == "harbor_map":
			args = [harbor_map_key()]
		elif key == "fleet":
			args = [fleet_key()]
		texts.append(TextRef.ui("city_guide." + key + ("_run" if flips else ""), args))
	return InfoCardSpec.card(TextRef.ui("city_guide.title"), &"", InfoCardSpec.PLACE_CENTER).lines(
		texts
	)


## “按住改走／跑”的键盘键现在叫什么（第一个键位；没绑键时为空）。
static func run_key(text: TextService = null) -> String:
	var caps: Array[PackedStringArray] = GameInputBindings.binding_caps(
		&"app_run", "keyboard", text
	)
	return caps[0][1] if not caps.is_empty() else ""


## “海港／航海地图”的键盘快捷键现在叫什么（第一个键位；没绑键时为空）。
static func harbor_map_key(text: TextService = null) -> String:
	var caps: Array[PackedStringArray] = GameInputBindings.binding_caps(
		&"app_harbor_map", "keyboard", text
	)
	return caps[0][1] if not caps.is_empty() else ""


## “舰队”菜单的键盘快捷键现在叫什么（第一个键位；没绑键时为空）。
static func fleet_key(text: TextService = null) -> String:
	var caps: Array[PackedStringArray] = GameInputBindings.binding_caps(
		&"app_fleet", "keyboard", text
	)
	return caps[0][1] if not caps.is_empty() else ""
