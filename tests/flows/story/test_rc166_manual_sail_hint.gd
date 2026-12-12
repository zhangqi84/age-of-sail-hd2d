# 需求：REQ-M09-VM   验收：ACC-M09-VM
# RC-166（RCW-0091，RC5 部分已验）：Codex 原步骤是奥托走完伦敦后不委任、手动航行，经别港港务所出港，
# 到塞维利亚时酒馆不再有饮酒剧情。原版这是“放弃塞维利亚”分支；#915（DEC-MODERNIZE，用户 11-02 选 B）
# 在第一次进别港港务所时补一句写明的提醒。本用例按航行版奥托路线（sail_otto，港口之间真实航海、
# 经港务所出港，不传送）走到 1.1，核对提醒真的出现在手动航行路线上，且第二次照原版放弃。
extends GutTest

const ROUTE: String = "res://tests/scenarios/sail/sail_otto.json"
## sail_otto 第 6 步：出港经港务所两次（SNR3:446），随后航行、靠港推进到 1.1。
const LAST_STEP: int = 6
const LINE: String = "dos-zh:SNR3.MES:byte:00001D01"
const HINT: String = "story:hint.otto_seville_abandon"


class TextRecorder:
	extends RouteInteraction
	var shown: Array[String] = []

	func show_text(ref: TextRef) -> Choice:
		shown.append(String(ref.id))
		return await super.show_text(ref)

	func append_text(ref: TextRef) -> void:
		shown.append(String(ref.id))
		await super.append_text(ref)


var _saved: Array[Dictionary] = []


func before_each() -> void:
	_saved = StoryModernInserts.rows.duplicate()
	# 与 game/main.gd 启动时相同：插句表随程序交付，由表现层读入后交给核心。
	PackFiles.mount_catalog(StoryPresentation.PACK_ROOT)
	StoryModernInserts.rows = StoryModernInserts.load_from(StoryReplay.MODERN_INSERTS)


func after_each() -> void:
	StoryModernInserts.rows = _saved


func test_manual_voyage_shows_abandon_hint_then_abandons() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("本机原版生成数据未配置；不计为通过")
		return
	var data: GameData = GameData.load_from(directory)
	assert_not_null(data)
	if data == null:
		return
	var scenario: Dictionary = JSON.parse_string(PackFiles.read_text(ROUTE))
	var steps: Array = scenario["steps"]
	scenario["steps"] = steps.slice(0, LAST_STEP + 1)
	scenario["target_stage"] = "1.1"
	var driver: RouteDriver = RouteDriver.new(scenario)
	var recorder: TextRecorder = TextRecorder.new()
	driver.interaction_factory = func() -> RouteInteraction: return recorder
	var code: int = await driver.run(data, directory)
	assert_eq(code, 0, "航行版奥托走到 1.1：%s" % JSON.stringify(driver.problems))
	if code != 0:
		return
	var actions: Array[String] = []
	for row: Dictionary in driver.actions:
		actions.append(str(row.get("op", "")))
	assert_false("teleport_port" in actions, "港口之间不传送")
	assert_eq(recorder.shown.count(HINT), 1, "只在第一次进别港港务所时提醒一次")
	var at: int = recorder.shown.find(HINT)
	assert_true(at > 0 and recorder.shown[at - 1] == LINE, "提醒紧跟马修那句：%s" % [recorder.shown])
	var story: StoryState = driver.session.ctx.state.story
	assert_eq(story.personal_values[9], 1, "第二次照原版放弃塞维利亚：v9 置 1")
	var phase: int = story.personal_phase
	assert_eq([phase >> 8, phase & 0xFF], [1, 1], "放弃分支照原版推进到 1.1")
