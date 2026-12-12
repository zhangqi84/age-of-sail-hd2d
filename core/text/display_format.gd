# 显示格式统一入口（用户 2026-10-26 定）：原文全角数字转半角；金额一律加千分位；人物全名一律带分隔点；
# 持有金钱按原版拆成金块与金币。
# 只改显示，不改原文记录、审校指纹与规则数值。文本服务格式化与界面层都从这里取，不各写一套。
# 人物全名统一用 InformationText.person_name（原版全名模板 MESSAGE 0x381，分隔点由语言包给出）。
class_name DisplayFormat
extends RefCounted

## 一个金块合多少金币（原版持有金钱显示：金块 = 金钱 ÷ 10000，余数为金币）。
const COINS_PER_BAR: int = 10000
## 千分位分隔符的界面键；各语言包可改，缺省为英文逗号。
const MONEY_SEPARATOR_KEY: StringName = &"ui:facility.status.money_separator"
## RC-135：数字与紧跟的量词、单位之间插不可见的连字符 U+2060（WORD JOINER），自动换行不在两者间断开。
## 字体里没有这个字形也不画方块（HarfBuzz 把默认可忽略字符画成零宽空白），见 test_text_unit_join。
const WORD_JOINER: String = "\u2060"
## 简繁共用；只多不少无害，多列一个字只是那处不断行。“金”覆盖金币、金幣、金块。
const UNIT_CHARS: String = "岁歲枚金名艘门門年月日天人个個只隻座次倍箱件份位号號度分秒点點%％"
## RC-171：中文与数字之间的半角空格（“最多 7 个字”）换成不断行空格 U+00A0，宽度不变，换行不在空格处拆开。
const NO_BREAK_SPACE: String = "\u00a0"
const SHIP_SUFFIXES: Array[String] = ["号", "號"]


## 原文里的全角数字（０–９）转半角，逐字一换一，控制符位置不变。
static func halfwidth_digits(text: String) -> String:
	var result: String = text
	for digit: int in 10:
		result = result.replace(char(0xFF10 + digit), char(0x30 + digit))
	return result


## 数字（含千分位、小数点）后面紧跟量词时，返回要插连字符的位置（插在该量词之前），从小到大。
## “第”后紧跟数字也连上（“第\n3名”同样难读）。已插过的不再重复，可以反复调用。
static func unit_joins(text: String) -> Array[int]:
	var result: Array[int] = []
	for index: int in range(1, text.length()):
		var before: String = text[index - 1]
		var current: String = text[index]
		if _is_digit(before) and UNIT_CHARS.contains(current):
			result.append(index)
		elif before == "第" and _is_digit(current):
			result.append(index)
	return result


## RC-171：一边是数字、另一边是中日韩文字的半角空格换成 U+00A0。逐字一换一，控制符位置不变。
static func bind_digit_spaces(text: String) -> String:
	if not text.contains(" "):
		return text
	var result: String = text
	for index: int in range(1, text.length() - 1):
		if text[index] != " ":
			continue
		var before: String = text[index - 1]
		var after: String = text[index + 1]
		if (_is_digit(before) and _is_cjk(after)) or (_is_cjk(before) and _is_digit(after)):
			result = result.left(index) + NO_BREAK_SPACE + result.substr(index + 1)
	return result


## 线 3 规则（2026-11-19）：阿拉伯数字（连同千分位逗号、小数点）与左右紧挨的中日韩文字之间加一个空格，
## 量词、单位也算汉字（“30 天”“1,240 枚”）。挨着标点（全角标点、括号、引号、顿号、冒号）或拉丁字母不加；
## 正负号、百分号不与数字拆开，空格加在符号外侧（“提高 30%”）；原文已有空格的不再加；全角数字先转半角。
## 插入的是 U+00A0，换行不把数字和汉字拆开；数字与量词间原有的 U+2060 随之去掉。只改显示，不改原文。
static func space_digits(text: String) -> String:
	var source: String = halfwidth_digits(text)
	var out: String = ""
	var index: int = 0
	var size: int = source.length()
	while index < size:
		var start: int = index
		var signed: bool = source[index] in ["+", "-"] and index + 1 < size
		if not _is_digit(source[index]) and not (signed and _is_digit(source[index + 1])):
			out += source[index]
			index += 1
			continue
		var end: int = start + (1 if signed else 0)
		while (
			end < size
			and (
				_is_digit(source[end])
				or (source[end] in [",", "."] and end + 1 < size and _is_digit(source[end + 1]))
			)
		):
			end += 1
		if end < size and source[end] in ["%", "％"]:
			end += 1
		# 左邻：跳过 U+2060 看真正的前一个字。
		var left: int = out.length() - 1
		while left >= 0 and out[left] == WORD_JOINER:
			left -= 1
		if left >= 0 and _is_cjk_word(out[left]):
			out = out.left(left + 1) + NO_BREAK_SPACE
		out += source.substr(start, end - start)
		var right: int = end
		while right < size and source[right] == WORD_JOINER:
			right += 1
		if right < size and _is_cjk_word(source[right]):
			out += NO_BREAK_SPACE
			end = right
		index = end
	return out


## 中日韩文字且不是标点（CJK 符号与标点 U+3000–303F、全角标点）。
static func _is_cjk_word(character: String) -> bool:
	if not _is_cjk(character):
		return false
	var code: int = character.unicode_at(0)
	if code >= 0x3000 and code <= 0x303F:
		return false
	if code >= 0xFF00 and code <= 0xFF65:
		# 全角区里只有全角拉丁字母算字（不加空格的规则同拉丁字母），其余都是标点与符号。
		return false
	return true


static func _is_cjk(character: String) -> bool:
	var code: int = character.unicode_at(0)
	return (
		(code >= 0x3000 and code <= 0x9FFF)
		or (code >= 0xF900 and code <= 0xFAFF)
		or (code >= 0xFF00 and code <= 0xFFEF)
	)


## RC-243：船名已以“号”结尾时，模板紧跟的“号”不再重复（“绘图号号”）；简繁写法混用也算。
static func repeats_ship_suffix(name: String, after: String) -> bool:
	return name.right(1) in SHIP_SUFFIXES and after.left(1) in SHIP_SUFFIXES


## RC-222：词内每个字之间插 U+2060，自动换行不把一个词拆到两行（“炮\n弹”）。
static func join_word(text: String) -> String:
	var result: String = text
	for index: int in range(text.length() - 1, 0, -1):
		result = result.insert(index, WORD_JOINER)
	return result


## 在 unit_joins 给出的位置插入 U+2060。
static func join_units(text: String, joins: Array[int] = []) -> String:
	var positions: Array[int] = joins if not joins.is_empty() else unit_joins(text)
	var result: String = text
	for offset: int in range(positions.size() - 1, -1, -1):
		result = result.insert(positions[offset], WORD_JOINER)
	return result


static func _is_digit(character: String) -> bool:
	var code: int = character.unicode_at(0)
	return (code >= 0x30 and code <= 0x39) or (code >= 0xFF10 and code <= 0xFF19)


## 金额加千分位：12345 → 12,345，-1234 → -1,234。
static func money(value: int, separator: String = ",") -> String:
	return group_digits(str(value), separator)


## 把已格式化数字串里的整数部分按三位分组；前导空格（定宽补位）与负号保留。
static func group_digits(formatted: String, separator: String = ",") -> String:
	var start: int = 0
	while start < formatted.length() and formatted[start] in [" ", "-"]:
		start += 1
	var digits: String = formatted.substr(start)
	if digits.is_empty() or not digits.is_valid_int():
		return formatted
	var grouped: String = ""
	while digits.length() > 3:
		grouped = separator + digits.right(3) + grouped
		digits = digits.left(digits.length() - 3)
	return formatted.left(start) + digits + grouped


## 数字占位是不是金额：后面紧接“枚金币”“金币”“金块”“枚”（可隔一个空格），或前面紧挨“金币”（可隔空格、冒号），
## 或是数量提示“（0-{n}）”的上限。
## before 是已输出的文字（含前面参数展开的结果），after 是占位之后的文字（下一个参数已展开时取其结果）。
## 返回占位后面紧跟、属于金额的字面零个数（原文“{0:d}000枚金币”以千为单位）；不是金额返回 -1。
static func money_zeros(before: String, after: String) -> int:
	# “{n}枚”后不接“金币”的四句（会计压价建议、酬金、“就{n}枚吧”）也是金额：全部内容里“数字＋枚”只计金币。
	var tail: RegEx = RegEx.create_from_string("^(0*) ?(?:枚?金[币幣块塊]|枚)")
	var found: RegExMatch = tail.search(after)
	if found != null:
		return found.get_string(1).length()
	var head: RegEx = RegEx.create_from_string("金[币幣][ 　:：]*$")
	if head.search(before) != null:
		return 0
	# 数量输入提示的上限“（0-{n}）”（存取款、补给、卸货等，上限可到上万）也加千分位（线 4 RC 评审）。
	var bound: RegEx = RegEx.create_from_string("[（(]0-{1,2}$")
	return 0 if bound.search(before) != null else -1


## 持有金钱（顶栏、主公情报、银行、交易所持金等）：拆成“4 金块 9,986 金币”，金块为 0 时只写金币。
## 价格、报价等单笔金额不拆，直接用 money()。“金块”“金币”与千分位都由语言包给出，界面层用 TextService 显示。
## RC-140：现金按原版存 32 位；原版显示（1fea:CDD6/CE02 调 1000:37EE/3722）是有符号长整除与取余，
## 这里同样先按 signed32 解读，回绕到 2³² 附近的值显示为负数，不显示成四十多万金块。
static func purse(value: int) -> TextRef:
	var signed: int = IntOps.s32(value)
	@warning_ignore("integer_division")
	var bars: int = signed / COINS_PER_BAR
	var coins: int = signed % COINS_PER_BAR
	if bars == 0:
		return TextRef.ui("money.coins", [coins])
	return TextRef.ui("money.purse", [bars, absi(coins)])
