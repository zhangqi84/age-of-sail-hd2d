# A3 ⑥ 王-08／王-10 证书卡（定稿帧 04 证书卡）：许可证发到背包后居中出一张卷轴证书——
# 王室火漆、证书名（物品名）、细线、居中正文（持有人），落款“××国王”居中淡墨。只写证书本身与原版已告知玩家的内容（主导 11-16）：
# 免税证加两行——免交两成购买税（原句 763）、每年 4 月和 10 月更换新证（原句 873）；私掠许可证不加规则说明。
# 只读展示，不改状态、不取随机；任意键收下。右下“获得 ××”短讯由界面听 economy.item_granted 出。
class_name PermitCertificate
extends RefCounted

const CREST: StringName = &"commission.crest.royal"


static func spec(ctx: FlowContext, item_id: int, nation: int, tax: bool = false) -> InfoCardSpec:
	var card: InfoCardSpec = InfoCardSpec.card(
		TaskUi.item(ctx, item_id), CREST, InfoCardSpec.PLACE_CENTER
	)
	card.backdrop = FortuneCard.BACKDROP
	card.plain_title = true
	var body: Array[TextRef] = []
	if tax:
		body.append_array(
			[TextRef.ui("palace.certificate.tax_rule"), TextRef.ui("palace.certificate.tax_renew")]
		)
	body.append(
		TextRef.ui(
			"palace.certificate.holder", [InformationText.person_name(ctx.services.economy.hero())]
		)
	)
	card.centered(body)
	var signer: Array[TextRef] = [
		TextRef.ui("palace.certificate.signer", [CombatText.nation(nation)])
	]
	card.sign(signer)
	return card


## 发证成功后出卡；读档或离开设施后不出。
static func present(d: FacilityDialog, item_id: int, nation: int, tax: bool = false) -> void:
	if d.valid():
		await d.ctx.ui.choose(spec(d.ctx, item_id, nation, tax))
