# A3 委托名单（只读字段）：照常是 story.tasks 菜单，另带每行的委托（种类 mode 给火漆图标），
# 作答值不变（行号 row）。A3 会-03（定稿帧 06，问题 9 选 A）：名单＋委托书卡，卡上写种类与一句说明，
# 卡内两钮“听听看”（进委托邀请）“再看看”（留在名单）；目的港、期限、报酬仍在点进去后的对白里说。
class_name TaskOfferMenuSpec
extends PickListSpec

const DETAIL: StringName = &"commission"
const LISTEN: int = 0
const BROWSE: int = 1

## 与 options 同序。
var offers: Array[TaskOffer] = []


static func of(options: Array[MenuOption], rows: Array[TaskOffer]) -> TaskOfferMenuSpec:
	var spec: TaskOfferMenuSpec = TaskOfferMenuSpec.new()
	spec.id = &"story.tasks"
	spec.title = TextRef.ui("menu.story.tasks")
	spec.options = options.duplicate()
	spec.offers = rows.duplicate()
	spec.detail = DETAIL
	for offer: TaskOffer in spec.offers:
		spec.rows.append(
			{
				"icon": seal(offer.mode),
				"desc": TextRef.ui("story.task_offer_desc", [offer.mode]),
				"foot": TextRef.ui("story.task_offer_foot")
			}
		)
	spec.actions = [
		MenuOption.make(LISTEN, TextRef.ui("story.task_offer_listen")),
		MenuOption.make(BROWSE, TextRef.ui("story.task_offer_browse"))
	]
	return spec


## 委托种类火漆（commission.seal.m01–m05：输送、购入、信件、征剿、催债）；其他种类不放图。
static func seal(mode: int) -> StringName:
	if mode >= 1 and mode <= 5:
		return StringName("commission.seal.m%02d" % mode)
	return &""
