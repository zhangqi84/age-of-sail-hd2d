# RC-378：--script 工具（拍图、录像、性能探针）统一的退出入口，代替直接 SceneTree.quit()。
# 直接 quit() 时，GameMain 底下挂起的流程协程和会话留到引擎清理阶段才析构，macOS 上会在 recursive_mutex
# 加锁失败处中止（退出码 134，线 8 12-03/12-04 查明），拍图明明成功也被记成失败。这里先走游戏自己的退出收尾
# （GameMain.prepare_shutdown：放弃会话、展开挂起的流程），摘下并释放 GameMain，等几帧让延后释放跑完，
# 再按原退出码退出。收尾卡住（看门狗超时退出时常见）则兜底直接 quit。只给工具脚本用，游戏不经过这里。
class_name ToolQuit
extends RefCounted

## 释放 GameMain 后再等的帧数（与 #1752 release_story_ending_walk 相同）。
const SETTLE_FRAMES: int = 4
## 收尾超过这么多秒仍没退出，直接 quit（流程卡死时不让工具挂住）。
const FALLBACK_SECONDS: float = 10.0

static var _quitting: bool = false


## 代替 quit(code)。不必 await：与 quit 一样调用后照常往下走，几帧后进程退出；重复调用以第一次的退出码为准。
static func quit(tree: SceneTree, code: int = 0) -> void:
	if _quitting:
		return
	_quitting = true
	tree.create_timer(FALLBACK_SECONDS, true, false, true).timeout.connect(
		func() -> void: tree.quit(code)
	)
	_finish(tree, code)


## 已经开始退出（收尾期间脚本仍在往下走，拍图类脚本据此不再出图）。
static func quitting() -> bool:
	return _quitting


static func _finish(tree: SceneTree, code: int) -> void:
	for main: GameMain in _mains(tree.root):
		await main.prepare_shutdown()
		if not is_instance_valid(main):
			continue
		var parent: Node = main.get_parent()
		if parent != null:
			parent.remove_child(main)
		main.queue_free()
	for frame: int in SETTLE_FRAMES:
		await tree.process_frame
	tree.quit(code)


static func _mains(node: Node) -> Array[GameMain]:
	var found: Array[GameMain] = []
	for child: Node in node.get_children():
		if child is GameMain:
			found.append(child as GameMain)
		else:
			found.append_array(_mains(child))
	return found
