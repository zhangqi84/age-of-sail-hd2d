# 验收：无（RC8 乙类验证存档，主导 11-11 同意；构造存档，非自然开局，非原版 oracle）
# 一条命令重产四份验证存档，供发布包读档直达：
#   slot_06 构造海战（敌船调弱，RC-066、067、100、090）
#   slot_07 构造海战（玩家旗舰零炮门，RC-077）
#   slot_08 构造单挑（敌船不调，RC-060）
#   slot_09 若昂开局夜 22:00（RC-049 父亲召见夜景；不覆盖母亲夜约）
#   rc056/slot_01、rc056/suspend 奥托伦敦刚出港的海上普通档与恢复档（RC-056，线 6 乙类探针用）
# 前三份照若昂构造海战、单挑场景的录制应答走到第一次出海，在海上等待输入那一刻按正式格式存档；
# 第四份是新游戏后只把钟点拨到 22:00 的构造存档。存档用当前源码与 NEWKOUKAI2_DATA 的数据产，
# RC8 出包后用同一基线重跑即可。
# 用法（在工作树根目录）：
#   NEWKOUKAI2_DATA=<数据目录> godot --headless --path . \
#     -s res://tests/scenarios/setups/make_verify_saves.gd -- <输出目录>
extends "res://tests/scenarios/scenario_runner.gd"

const BATTLE: String = "res://tests/scenarios/joao_constructed_battle.json"
const OTTO_ROUTE: String = "res://tests/scenarios/route_otto.json"
## route_otto 前四步：伦敦王宫召见、拿船，到 0.1 阶段，可以出海。
const OTTO_STEPS: int = 4
const LONDON: int = 29
const DUEL: String = "res://tests/scenarios/joao_constructed_duel.json"
## 22:00（每格 20 分钟）。
const NIGHT_TICK: int = 66
## 敌船调弱：前四艘耐久 2（一炮可沉），第五艘水手 1（打掉水手即俘获）。
## 耐久 1：一炮必沉（RCW-0212 实机耐久 2 的船一炮只掉 1）。
const WEAK_DURABILITY: int = 1
const SINK_SHIPS: Array[int] = [0, 1, 2, 3]
const CAPTURE_SHIP: int = 4
## slot_06 旗舰装炮（若昂这时还没装炮，打不出击沉）：类型 1、10 门，同造船厂装炮规则。
const ARMED: int = 10
const ARMED_TYPE: int = 1
## slot_06 补弹药：若昂出港时船上没有弹药，海战里“攻击”置灰，打不出 RC-066/067/100 的首炮。
## 10 发：旗舰载货量 70，10 门炮重 20、粮水各 13、水手 10，补 30 发会超载（RC14 版存档超载 17 未重算）。
const ARMED_AMMUNITION: int = 10
## slot_06 补钱与货（RC-334 投降没收三分之一的金块、货物分支；原档只有 1 单位货、没有金块）。
## 1 金块 = 10000 金币：22823 显示为 2 金块 2,823 金币，投降后剩 15215（1 金块 5,215）。
const SURRENDER_MONEY: int = 22823
## 补 10 发弹药后载重 67（含原有 1 单位货），货物最多放到 4；取 3（投降后剩 2）。
const SURRENDER_CARGO: int = 3

const README: String = """# RC8 乙类验证存档

由 tests/scenarios/setups/make_verify_saves.gd 一条命令产出；构造存档，非自然开局，只用于验证。

## 用法

1. 把 slot_06.json～slot_09.json 拷进发布包的存档目录：
   - macOS：~/Library/Application Support/Godot/app_userdata/NewKoukai2/saves/
   - Windows：%%APPDATA%%\\Godot\\app_userdata\\NewKoukai2\\saves\\
2. 拷之前先看这几个槽有没有正在用的存档，有就先备份，不要覆盖。
3. 标题画面 → 读取 → 选对应的槽。

## slot_06：构造海战（敌船调弱）

- 对应：RC-066 击沉后不卡死、RC-067 战利品分配、RC-100 首炮后再选目标能取消、RC-334 投降没收三分之一（金块与货物分支）。
- 存档点：若昂刚出里斯本港，在海上；NPC 舰队（葡萄牙商船队，提督路易·科斯塔）就在同一格。
  - 旗舰已按造船厂装炮规则装了 10 门炮，并补了 %d 发弹药（若昂这时本来没有弹药，不补就开不了炮）。
  - 持有金钱改成 %s 金币（显示为 2 金块 2,823 金币），旗舰第一格货物改成 %d 单位，
    供验投降的金块与货物分支。
- 敌舰队调弱：前四艘耐久 1（一炮必沉），第五艘水手 1（打掉水手或接舷即俘获），其余照常。
- 读档后会立刻被袭，弹出交战、撤离、投降三选（同格遭遇在读档时就触发）。
- 海战（点“交战”）：
  1. 开局站位由海战随机数决定，第一回合敌船多半不在炮口射界里，“攻击”是暗的，这是正常的。
     先点“移动”→原地转向（左转或右转都行）把舷侧对着敌船，第二回合起“攻击”可用
     （RC14 实测原地右转后第二回合可打）。
  2. RC-100：炮击一艘耐久 1 的敌船，成功后再次进入炮击选目标，点“取消”（也试 Esc、右键），应能退回指令选择，不耗回合。
  3. RC-066：耐久 1 的敌船一炮即沉，有沉船、冒烟着火演出，演出后战斗继续，不卡死。
  4. RC-067：打掉第五艘船的水手（炮击或接舷）即俘获；打赢后分配战利品，各级菜单都能选、能退，不死循环。
- 投降（另读一次档，点“投降”）：RC-334 问句写没收钱财与货物的三分之一；
  确认后金钱 22,823 → 15,215（2 金块 2,823 → 1 金块 5,215），旗舰那格货物 %d → %d，未进海战。
- 预期屏幕：海战画面正常推进；俘获后能为新船指派船长；战利品画面正常，战后回到海上。
- 不适用：RC-090 的手动链路（指令→战斗→开目标人物详情→返回→是）这份档走不到，因为读档就被袭。验 RC-090 改用自然档：出港后在近岸找 NPC 舰队，从指令进战斗。

## slot_07：构造海战（零炮门）

- 对应：RC-077 零炮门炮击相邻时进程崩溃。
- 存档点：同 slot_06，敌船不调，旗舰没有炮（若昂这时本来就没装炮）。
- 读档后做什么：读档即被袭，点“交战”进入海战，把旗舰挪到敌船相邻格，点“炮击”，选相邻敌舰。另外试一次待机，在确认框里点“是”。
- 预期屏幕：不崩溃。炮击给出不能炮击的提示或直接不可选，之后回到指令选择；待机确认后正常进入下一步。

## slot_08：构造单挑

- 对应：RC-060 游戏里任何地方都能退出到标题或桌面；单挑画面是原先最难退出的一处。
- 存档点：同 slot_06，敌船不调，旗舰没有炮。
- 读档后做什么：读档即被袭，点“交战”进入海战；挪一步后，每回合选“原地待命”，等敌旗舰贴近，弹出“敌舰队船长要与我们船长决斗”后进入单挑。单挑中点右上角齿轮。
- 预期屏幕：齿轮里“退出游戏”可用，选了提示本次进度不保存后能退到桌面；“返回标题画面”按设计在海战、单挑中置灰并写明原因。关掉齿轮后回到单挑，单挑照常进行，不跳过、不卡住。

## rc056/slot_01.json、rc056/suspend.json：奥托伦敦刚出港（RC-056）

- 给线 6 的乙类探针用：probe_sea_resume_rc056.gd 读 suspend.json，
  capture_sea_mouse_rc056.gd 读 slot_01.json。拷到 local/rc8-prep/乙类/saves/rc056/。
- 存档点：奥托照主线走到 0.1 阶段（伦敦王宫召见、拿到船），刚出伦敦港，在泰晤士河口外的东岸海上；普通档与恢复档状态相同。
- 手动验证时：恢复档放进存档目录的 suspend.json，启动游戏会提示恢复；普通档可放进空槽读取。之后点水面、点船旁海面、点港口名牌，船都应能走、能靠港。

## slot_09：若昂开局夜 22:00

- 对应：RC-049 剧情页背景纯黑，只覆盖父亲（公爵）召见的夜景；不覆盖母亲（公爵夫人）夜约。
- 母亲夜约要先领船、在酒馆筹资后，22:00 以后再进公爵府才触发；这一档是新游戏直接拨钟，触发的是开局见父亲。
- 存档点：若昂新游戏，里斯本港内，时间拨到 22:00，其余是新游戏原样。
- 读档后做什么：走进公爵府（开局剧情那扇门），看完开局父亲召见那一段。
- 预期屏幕：整段背景都是公爵府室内夜景，不是纯黑；立绘偏暖的夜色（C4 第 4 步，用户选 D）；名牌照说话人挂。
- 不验：母亲夜约与银发饰（本档进不到那段剧情）。
"""

var output: String = ""
var jobs: Array[Dictionary] = []
var current: Dictionary = {}
var produced: Array[Dictionary] = []
var _saved: bool = false


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("用法：-- <输出目录>")
		quit(2)
		return
	output = args[0]
	DirAccess.make_dir_recursive_absolute(output)
	jobs = [
		{
			"slot": "slot_06",
			"name": "battle_weak",
			"scenario": BATTLE,
			"weak": true,
			"cannons": ARMED,
			"ammunition": ARMED_AMMUNITION,
			"money": SURRENDER_MONEY,
			"cargo": SURRENDER_CARGO
		},
		{
			"slot": "slot_07",
			"name": "battle_no_guns",
			"scenario": BATTLE,
			"weak": false,
			"cannons": 0
		},
		{"slot": "slot_08", "name": "duel", "scenario": DUEL, "weak": false, "cannons": -1},
	]
	_next_job.call_deferred()


func _next_job() -> void:
	if jobs.is_empty():
		await _night_save()
		await _otto_sea_saves()
		_finish_all()
		return
	reset_run_state()
	_saved = false
	current = jobs.pop_front()
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(str(current["scenario"])))
	var definition: Dictionary = parsed
	definition["verify_fixture"] = true
	var setup: Array = definition["setup"]
	if current["weak"]:
		setup.append_array(_weak_enemy_setup())
	var path: String = "user://verify_%s.json" % str(current["name"])
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(definition))
	file.close()
	run(path)


## 按开局真实值逐项写 old，ConstructedSaveSetup 会核对旧值。
func _weak_enemy_setup() -> Array[Dictionary]:
	var data: GameData = GameData.load_from(OS.get_environment("NEWKOUKAI2_DATA"))
	var rows: Array = data.initial_state()["fleets"][2]["ships"]
	var changes: Array[Dictionary] = []
	for index: int in SINK_SHIPS:
		changes.append(
			{
				"path": "/fleets/2/ships/%d/durability" % index,
				"old": rows[index]["durability"],
				"new": WEAK_DURABILITY,
				"reason": "RC-066/067 验证：一炮可沉，保证能打出击沉。"
			}
		)
	changes.append(
		{
			"path": "/fleets/2/ships/%d/crew" % CAPTURE_SHIP,
			"old": rows[CAPTURE_SHIP]["crew"],
			"new": 1,
			"reason": "RC-067 验证：水手打光即俘获，保证能打出俘获。"
		}
	)
	return changes


## 录制应答第一次要海上输入时（刚出港、还没遭遇）按正式格式存档，然后结束这一份。
func checkpoint(index: int, expected: String) -> void:
	if failed or _saved or not expected.begins_with("sea_input"):
		return
	_saved = true
	var state: GameState = session.ctx.state
	var resume: StringName = SaveEntryFlow.save_resume(session)
	if resume != &"sea":
		failure("出港后应在海上，实际恢复点 %s" % resume)
		return
	# 改炮只动存档副本，不碰正在跑的会话。
	var copy: GameState = GameState.from_dict(state.to_dict())
	var cannons: int = current["cannons"]
	if cannons >= 0 and not ConstructedSaveSetup.set_flagship_cannons(copy, ARMED_TYPE, cannons):
		failure("改不了旗舰炮数")
		return
	var ammunition: int = current.get("ammunition", 0)
	if ammunition > 0 and not ConstructedSaveSetup.set_flagship_ammunition(copy, ammunition):
		failure("改不了旗舰弹药")
		return
	var money: int = current.get("money", -1)
	if money >= 0:
		copy.player.money = money
	var cargo: int = current.get("cargo", 0)
	if cargo > 0 and not ConstructedSaveSetup.set_flagship_cargo(copy, session.ctx.data, cargo):
		failure("改不了旗舰货物")
		return
	var saved: SaveData = SaveData.capture(copy, _now(), &"manual", resume)
	saved.game_time_seconds = session.sample_elapsed()
	if not _write(str(current["slot"]), saved, session.ctx.data):
		return
	print("VERIFY_SAVE %s %s 应答 %d" % [current["slot"], current["name"], index])
	session.abandon_for_quit()


func finish(_data: GameData) -> void:
	cleanup_constructed()
	if not _saved:
		failure("没走到出海就结束了")
		return
	_next_job.call_deferred()


func failure(message: String) -> void:
	if failed:
		return
	failed = true
	printerr("验证存档 %s 失败：%s" % [current.get("name", "?"), message])
	cleanup_constructed()
	quit(1)


## RC-049：新游戏后只把钟点拨到 22:00，进公爵府即触发夜约。
func _night_save() -> void:
	var data: GameData = GameData.load_from(OS.get_environment("NEWKOUKAI2_DATA"))
	var tick: int = data.initial_state()["calendar"]["tick"]
	var changes: Array[Dictionary] = [
		{
			"path": "/calendar/tick",
			"old": tick,
			"new": NIGHT_TICK,
			"reason": "RC-049 验证：开局直接到 22:00，进公爵府看夜景夜约。"
		}
	]
	var directory: String = "user://m5a_constructed_%d_night" % OS.get_process_id()
	var built: Dictionary = await ConstructedSaveSetup.build(data, changes, directory, 12345, true)
	if built.get("error", FAILED) != OK:
		failure("夜约构造存档失败：" + JSON.stringify(built))
		return
	var store: SaveStore = SaveStore.new(UserDirSaveBackend.new(directory), data)
	var loaded: SaveLoadResult = store.load("slot_01")
	if loaded.error != OK:
		failure("夜约构造存档读不回")
		return
	# 从状态重新导出，免得 JSON 读回的数字变成浮点写进存档。
	var night: SaveData = SaveData.capture(loaded.state, _now(), &"manual", &"port")
	if _write("slot_09", night, data):
		print("VERIFY_SAVE slot_09 night")
	constructed_directory = directory
	cleanup_constructed()


## RC-056：奥托照路线前四步走到 0.1 阶段（伦敦，有船），再按 VoyageService.depart 出港那几项改成海上，
## 位置就是伦敦出港格（泰晤士河口外的东岸）。写普通档与恢复档各一份，供线 6 的探针与截图脚本读。
func _otto_sea_saves() -> void:
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(OTTO_ROUTE))
	var definition: Dictionary = parsed
	var steps: Array = definition["steps"]
	definition["steps"] = steps.slice(0, OTTO_STEPS)
	definition.erase("expect")
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var data: GameData = GameData.load_from(directory)
	var driver: RouteDriver = RouteDriver.new(definition)
	await driver.run(data, directory)
	var state: GameState = GameState.from_dict(driver.session.ctx.state.to_dict())
	var fleet: Fleet = state.player_fleet()
	if state.world.current_port_id != LONDON or fleet == null or fleet.ships.is_empty():
		failure("奥托没在伦敦拿到船")
		return
	state.world.current_port_id = -1
	state.world.loaded_port_id = -1
	state.party.days_at_sea = 0
	state.voyage.anchored = false
	fleet.heading = 8
	var normal: SaveData = SaveData.capture(state, _now(), &"manual", &"sea")
	var suspend: SaveData = SaveData.capture(state, _now(), &"suspend", &"sea")
	if _write("slot_01", normal, data, "rc056") and _write("suspend", suspend, data, "rc056"):
		print("VERIFY_SAVE rc056 slot_01 suspend")


## 先经 SaveStore 校验（与游戏写档同一校验），再把同样的字节写到输出目录。
func _write(slot: String, saved: SaveData, data: GameData, folder: String = "") -> bool:
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var store: SaveStore = SaveStore.new(backend, data)
	var error: Error = store.save(slot, saved)
	if error != OK:
		failure("%s 写档校验失败：%s" % [slot, error_string(error)])
		return false
	var loaded: SaveLoadResult = store.load(slot)
	if loaded.error != OK:
		failure("%s 读不回" % slot)
		return false
	var target: String = output.path_join(folder)
	DirAccess.make_dir_recursive_absolute(target)
	var file: FileAccess = FileAccess.open(target.path_join(slot + ".json"), FileAccess.WRITE)
	file.store_buffer(backend.files[slot])
	file.close()
	var info: SaveSlotInfo = SaveSlotInfo.from_loaded(slot, loaded, data)
	produced.append(
		{
			"slot": folder.path_join(slot) if not folder.is_empty() else slot,
			"port_id": info.port_id,
			"date": [info.date.year, info.date.month, info.date.day],
			"tick": loaded.state.calendar.tick,
			"resume": String(loaded.data.resume_point)
		}
	)
	return true


func _now() -> int:
	return int(Time.get_unix_time_from_system())


func _finish_all() -> void:
	var file: FileAccess = FileAccess.open(output.path_join("README.md"), FileAccess.WRITE)
	file.store_string(
		(
			README
			% [
				ARMED_AMMUNITION,
				String.num_int64(SURRENDER_MONEY),
				SURRENDER_CARGO,
				SURRENDER_CARGO,
				PreBattleRules.surrender_goods(SURRENDER_CARGO, false)
			]
		)
	)
	file.close()
	print("VERIFY_SAVES " + JSON.stringify(produced))
	quit(0 if produced.size() == 6 else 1)
