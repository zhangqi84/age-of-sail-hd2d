# 验收：无（测试辅助：在新进程里跑探针脚本，带超时保护）
# 用例里起子 Godot 一律走这里，不要直接 OS.execute 阻塞等待：
# 11-15 复验时 hd2d_release_probe、quit_facility_menu_probe 的子进程挂住，父进程 0% CPU 干等，
# 整条复验队列停摆两小时。这里用 create_process 起子进程、轮询是否结束，超时就杀掉并判失败；
# 输出经 --log-file 写到文件，结束后读回，超时也能拿到已写出的部分。
class_name GodotSubprocess
extends RefCounted

## 默认超时（秒）。探针正常几秒内结束，并发负载下也远小于这个值。
const DEFAULT_TIMEOUT: float = 120.0
const POLL_MSEC: int = 50


## 在新进程里无头运行 script（res:// 路径），返回 {code, output, timed_out, log}。
## code：子进程退出码；超时或起不来时为 -1。output：子进程日志全文。
static func run_script(
	script: String, timeout: float = DEFAULT_TIMEOUT, extra: PackedStringArray = PackedStringArray()
) -> Dictionary:
	var folder: String = OS.get_user_data_dir().path_join("subprocess-logs")
	DirAccess.make_dir_recursive_absolute(folder)
	var log_path: String = folder.path_join(
		(
			"%s-%d-%d.log"
			% [script.get_file().get_basename(), OS.get_process_id(), Time.get_ticks_usec()]
		)
	)
	var arguments: PackedStringArray = PackedStringArray(
		[
			"--headless",
			"--log-file",
			log_path,
			"--path",
			ProjectSettings.globalize_path("res://"),
			"-s",
			script
		]
	)
	arguments.append_array(extra)
	var result: Dictionary = {"code": -1, "output": "", "timed_out": false, "log": log_path}
	var pid: int = OS.create_process(OS.get_executable_path(), arguments)
	if pid <= 0:
		result["output"] = "子进程起不来：%s" % script
		return result
	var started: int = Time.get_ticks_msec()
	var limit: int = int(timeout * 1000.0)
	while OS.is_process_running(pid):
		if Time.get_ticks_msec() - started > limit:
			OS.kill(pid)
			result["timed_out"] = true
			break
		OS.delay_msec(POLL_MSEC)
	if not result["timed_out"]:
		result["code"] = OS.get_process_exit_code(pid)
	var text: String = ""
	if FileAccess.file_exists(log_path):
		text = FileAccess.get_file_as_string(log_path)
	# 探针脚本解析或加载失败时 Godot 照样以 0 退出，这里按失败处理。
	if not result["timed_out"] and text.contains('Failed to load script "%s"' % script):
		result["code"] = -1
		text = "探针脚本加载失败（%s）：\n%s" % [script, text]
	if result["timed_out"]:
		text = "子进程 %d 秒未结束，已杀掉（%s）。已写出的日志：\n%s" % [int(timeout), script, text]
	result["output"] = text
	return result


## 探针（extends SceneTree）在 _initialize 开头调用：把 user:// 换成本进程独占的目录，
## 免得并行分片、不同工作树的探针同时写默认用户目录下同名的合成数据包而互相踩坏。
static func isolate_user_dir(tag: String) -> void:
	var name: String = (
		"NewKoukai2-tests/%s-%d-%d" % [tag, OS.get_process_id(), Time.get_ticks_usec()]
	)
	ProjectSettings.set_setting("application/config/use_custom_user_dir", true)
	ProjectSettings.set_setting("application/config/custom_user_dir_name", name)
	DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir())


## 探针内部的看门狗：seconds 秒后还没退出就打印标记并以 124 退出。
## 探针协程中途报错中断时 quit() 永远走不到，进程会一直空转；有了它，父进程能拿到日志和失败码。
static func arm_watchdog(tree: SceneTree, seconds: float, tag: String) -> void:
	tree.create_timer(seconds, true, false, true).timeout.connect(
		func() -> void:
			print("%s WATCHDOG 探针 %d 秒未结束，自行退出" % [tag, int(seconds)])
			tree.quit(124)
	)
