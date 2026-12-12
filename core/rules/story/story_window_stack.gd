# K11 ST-3：剧情对话窗口栈（C0/C3/C4/C5）。纯规则，不绘制、不读写存档、不消耗随机。
# 依据 snr-display-context.md 与 story-portrait-binding-domains-errata.md（Windows 版已核，
# DOS 版指令次数一致）：当前窗口指针 + 最多 2 层的窗口编号栈，编号只接受 0..3。
# 窗口几何与底图像素由表现层决定，这里只给出栈操作的结果。
class_name StoryWindowStack
extends RefCounted

const SLOT_COUNT: int = 4
const MAX_DEPTH: int = 2
const NONE: int = -1

## 当前窗口编号；NONE 对应原版当前指针为 NULL。
var current: int = NONE
## 栈底在前、栈顶在后。
var stack: Array[int] = []
## 各窗口当前画着的头像成员号（CC/CD 写入）；窗口弹出或全部关闭时清掉。
## 只供现代插句插完后把原头像画回去，不影响原版窗口栈语义。
var faces: Dictionary[int, int] = {}


## C0 n（43D0E0）：n≥4 不生效；已在栈中则只重选；栈未满则压栈；
## 栈满时原函数仍改当前指针但不压栈，这个细节保留。返回 {valid, pushed}。
func open(slot: int) -> Dictionary:
	if slot < 0 or slot >= SLOT_COUNT:
		return {"valid": false, "pushed": false}
	current = slot
	if slot in stack:
		return {"valid": true, "pushed": false}
	if stack.size() < MAX_DEPTH:
		stack.append(slot)
		return {"valid": true, "pushed": true}
	return {"valid": true, "pushed": false}


## C5 n（43D260）：仅当 n<4 且 n 在栈中时切换当前窗口，否则不变。返回是否生效。
func select(slot: int) -> bool:
	if slot < 0 or slot >= SLOT_COUNT or slot not in stack:
		return false
	current = slot
	return true


## C3（43D160）：弹出栈顶一层，再选剩余栈顶，空栈则当前为 NONE。
## 返回被弹出的编号与底图处理：编号非零才恢复底图矩形（434A40）；
## 编号 0 先选窗口 0 并清文字区（43D000）。空栈返回 popped = NONE。
func pop() -> Dictionary:
	if stack.is_empty():
		current = NONE
		return {"popped": NONE, "restore_background": false, "clear_text": false}
	var popped: int = stack.pop_back()
	faces.erase(popped)
	current = stack.back() if not stack.is_empty() else NONE
	return {"popped": popped, "restore_background": popped != 0, "clear_text": popped == 0}


## C4（43D1F0）：清空窗口栈，当前为 NONE。
func close_all() -> void:
	stack.clear()
	faces.clear()
	current = NONE
