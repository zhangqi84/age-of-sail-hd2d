# MOD06 pub.gamble/408A00/408E10：点数与标志同排序，0转6后不重排。
# DEC-DEFECTS：取消FF在索引前结束保留选择；不访问flags[255]，已下注不撤回。
class_name DiceHandFlow
extends RefCounted


## stake：本局赌注，附在掷骰文本末参只供赌桌读数牌（A3 酒-14），文本不用。
static func run(ctx: FlowContext, role: int, stake: int = 0) -> Array[int]:
	var dice: Array[int] = [0, 0, 0, 0, 0]
	var flags: Array[int] = [0, 0, 0, 0, 0]
	for turn: int in 3:
		for index: int in 5:
			if flags[index] == 0:
				dice[index] = ctx.rng.main.roll(6, &"pub.dice.roll")
		sort_hand(dice, flags)
		await ctx.ui.show_text(
			TextRef.ui("pub.dice.hand", [role, dice.duplicate(), flags.duplicate(), stake])
		)
		if turn == 2:
			break
		if role == 2:
			var keep: Choice = await PubGambleFlow.ask(ctx, TextRef.ui("pub.dice.keep_hand"))
			if keep.value == 1:
				break
			await hold(ctx, flags)
		else:
			hold_npc(dice, flags)
		if role == 2 and flags.count(2) == 5:
			break
	for index: int in 5:
		if dice[index] == 0:
			dice[index] = 6
	return dice


static func hold_npc(dice: Array[int], flags: Array[int]) -> void:
	# 408D80：重复值双方写1，未匹配旧标志不清；不走玩家的1→2锁定。
	for index: int in 5:
		if dice.count(dice[index]) > 1:
			flags[index] = 1


static func hold(ctx: FlowContext, flags: Array[int]) -> void:
	while true:
		var options: Array[MenuOption] = []
		for index: int in 5:
			options.append(
				MenuOption.make(index, TextRef.ui("pub.dice.hold", [flags[index], index + 1]))
			)
		options.append(MenuOption.make(5, TextRef.ui("pub.dice.done")))
		var choice: Choice = await ctx.ui.choose(MenuSpec.make(&"pub.dice.hold", options))
		if choice.cancelled or choice.value == 5 or choice.value == 255:
			break
		if choice.value >= 0 and choice.value < 5 and flags[choice.value] < 2:
			flags[choice.value] = 1 - flags[choice.value]
	for index: int in flags.size():
		if flags[index] == 1:
			flags[index] = 2


static func sort_hand(dice: Array[int], flags: Array[int]) -> void:
	for index: int in 5:
		for next: int in range(index + 1, 5):
			if dice[index] > dice[next]:
				var value: int = dice[index]
				dice[index] = dice[next]
				dice[next] = value
				value = flags[index]
				flags[index] = flags[next]
				flags[next] = value
