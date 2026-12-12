# RC-165（主导 11-02 定）：系统旁白与结算提示（花了多少钱、得到什么之类）不挂名牌、不出像章，只有角色真正开口
# 才挂。说话人立绘在场期间印出的旁白，以及设施里没有立绘说话人时不是店员说的提示，都登记在这里。
# 清单来自盘点（共享笔记 rc165-narration-audit.md）。带变体的界面键（如 ui:bank.message）按“键#变体号”登记。
class_name DialogNarration
extends RefCounted

const KEYS: Dictionary[String, bool] = {
	# 立绘在场期间的旁白与结算提示。
	"ui:pub.treat_short": true,
	"ui:wage.prompt": true,
	"ui:fleet.nav_level_up": true,
	"ui:world.message#437": true,
	"ui:harbor.depart_no_food": true,
	"ui:harbor.depart_no_water": true,
	"ui:harbor.depart_no_supply": true,
	# 主导 11-02 裁定：只陈述结果、不对着船长说的句子算旁白（带“船长”、第一人称或语气词的算开口）。
	"ui:pub.message#121": true,
	"ui:pub.message#140": true,
	"dos-zh:MESSAGE.DAT:byte:00001547": true,
	"ui:world.message#431": true,
	"ui:world.message#434": true,
	# 王宫形势：“{地域}的航路中断了。”“{地域}方面的收益为N。”（经 ui:world.join2 拼句，见 SHELLS）。
	"dos-zh:MESSAGE.DAT:byte:000031A3": true,
	"dos-zh:MESSAGE.DAT:byte:000031B2": true,
	"ui:lodge.nobody": true,
	"ui:pub.crew.total": true,
	# 设施里没有立绘说话人时的提示（数额输入、行情与结算，不是店员开口）。
	"ui:city.closed": true,
	"ui:guild.national_info": true,
	"ui:lodge.port_info": true,
	"ui:harbor.quantity": true,
	"ui:harbor.limit_empty": true,
	"ui:harbor.limit_full": true,
	"ui:harbor.name": true,
	"ui:market.quantity": true,
	"ui:market.sell_quantity": true,
	"ui:pub.bottles": true,
	"ui:pub.bet": true,
	"ui:pub.blackjack.start": true,
	"ui:pub.blackjack.again": true,
	"ui:pub.blackjack.player": true,
	"ui:pub.dice.start": true,
	"ui:pub.dice.again": true,
	"ui:pub.dice.bet_prompt": true,
	"ui:pub.dice.raise": true,
	"ui:pub.dice.hand#0": true,
	"ui:pub.dice.hand#1": true,
	"ui:pub.dice.hand#2": true,
	"ui:pub.dice.keep_hand": true,
	"ui:pub.waitress.gift_confirm": true,
	"ui:shipyard.crew_capacity": true,
	"ui:shipyard.gun_capacity": true,
	"ui:shipyard.guns_removed": true,
	"ui:shipyard.finished": true,
	"ui:shipyard.cargo.quantity": true,
	"ui:shipyard.cargo.quantity_supply": true,
	"ui:shipyard.figurehead_price": true,
	"ui:fleet.cannon_count": true,
	"ui:fleet.cannon_price": true,
	"ui:shipyard.exchange_flagship": true,
}

## 拼句外壳：同一外壳里有的是开口（国王“{地域}没有我们的港口。”），按里面那句判。
const SHELLS: Dictionary[String, bool] = {"ui:world.join2": true, "ui:fleet.cannon_note": true}


static func is_narration(ref: TextRef) -> bool:
	if ref == null:
		return false
	var key: String = String(ref.id)
	if KEYS.has(key):
		return true
	if SHELLS.has(key):
		for part: Variant in ref.args:
			var inner: TextRef = part if part is TextRef else null
			if is_narration(inner):
				return true
		return false
	if not ref.args.is_empty() and ref.args[0] is int:
		var variant: int = ref.args[0]
		return KEYS.has("%s#%d" % [key, variant])
	return false
