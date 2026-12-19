# RC-399（主导 11-26 定方案 A，现代化改动 DEC-MODERNIZE）：开局目标之后，目标条按剧情阶段写“剧情下一站”。
# 只读：按主角与剧情状态查表，返回现代新增的提示文案（ui:goal.story.*），不改规则、不推进剧情、不取随机。
# 表项按顺序匹配，第一条满足的生效；都不满足时不显示（目标条退回只写委托）。
# 条件逐条照原版剧情事件（SNR1，events/snr1.json）核对；出处写在各段注释里，路线说明见 local/gate/joao-route.md。
# 若昂（人物 0）先做、用户看过后补齐其余五位主角（主导 11-26 定：名声种类、剧情变量港、随身道具三种条件；
# 文案直接写做法，只加简短提醒、不写后果）。
class_name StoryGoal
extends RefCounted

## 名声还差这么多、主角又没学地图制作时，“攒名声”一行改写测绘提示（主导 11-26：游戏里唯一告诉玩家
## 靠测绘才攒得够的地方；若昂只靠发现物、港口约 3.8 万，到不了第 5 章的 4 万）。
const CHART_HINT_GAP: int = 5000

## RC-399 复测（11-28）：出港当帧剧情还停在出航那一段，要到出港第 1 天事件才推进；这段时间目标条照样写
## “去港务所出航”。海上时出航条目改写推进后那一段的第一步。主角人物 id → {出航那一段: 第 1 天事件推进到的段}，
## 逐条照 SNR 出港第 1 天事件（sea_day，voyage_day_low_byte 1）的 f0/f1；推进时这些段要看的旗标都已清零
## （f1 清本章旗标；f0 的几段由第 1 天事件或之前的港务所事件清），所以按旗标全为假查推进后那一段。
## 开局表管的出航段（若昂 0.0、卡特琳娜 0.2、奥托 0.1、阿兰 0.2）本表没有表项：开局表停在出航那一步而人已在海上时
## （OpeningGoal.sailing_at_sea），同样写推进后那一段。
const SEA_NEXT: Dictionary[int, Dictionary] = {
	0: {"0.0": "0.1", "1.2": "2.0", "2.1": "2.2", "2.2": "2.3"},
	1: {"0.2": "1.0", "3.1": "3.2", "3.2": "3.3"},
	2: {"0.1": "0.2", "0.3": "1.0"},
	5: {"0.2": "1.0", "1.0": "1.1", "2.0": "2.1"},
}

## “to_port” 取这个值时表示“当前所在港”：剧情只认设施种类、不认港（任意港的酒馆、港务所等）。
const ANY_PORT: int = -2

## 主角人物 id → 表项列表（测试可替换 goals）。每项：
## - "phase"：story.personal_phase 写成“章.节”，必填；
## - "flags"：{旗标名: 期望真假}，可选，按 StoryVars(personal) 读；
## - "fame"：冒险名声下限，可选；名声低于它时本项生效（用于“先攒名声”一步）；
## - "text"：文案键后缀，显示 ui:goal.story.<text>；"args"：文案参数（整数），可选；
## - "name_port"：文案第一个参数填这个港此刻的名字（存档里的港口位置：玩家改过名取 custom_name，否则
##   name_text_id；剧情会改名，如若昂 3.14 马萨瓦改“阿克苏姆”，SNR1 2AC0），文案里不写死港名（RC-428）；
## - "to"：目标设施的建筑号（FacilityMenuFlow.BUILDINGS 下标；7 是府邸，5 是王宫），可选；
## - "to_port"：设施所在港；ANY_PORT 为当前港；缺省不高亮；
## - "ports"：to_port 为 ANY_PORT 时限定可用的港号（闭区间 [低, 高]；只写 [低] 表示不设上限），可选；
##   "not_ports"：排除的港号，可选；
## - "fame_kind"：名声下限比哪一种名声，"adventure"（缺省）、"piracy"、"trade"；测绘提示只对冒险名声；
## - "money"：现金下限，可选；现金低于它时本项生效（用于“先攒钱”一步）；
## - "has_item" / "lacks_item"：随身道具（party.item_ids）里有／没有这件物品时本项生效，可选；
## - "to_port_var"：目标港号取本主角剧情变量（如 "v16"），代替 to_port；"not_port_var"：排除该变量记的港；
## - "port_nation"：ANY_PORT 时只在所属国（nation_id & 7）为此值的港高亮，可选；
## - "no_nation_port"：没有任何港属于这个国家时本项才生效（阿兰“先让一个港与奥斯曼结盟”）。
const GOALS: Dictionary[int, Array] = {
	0:
	[
		# 0.1：出港后航行第 3 天剧情（086E）推进到 1.0。
		{"phase": "0.1", "text": "joao.sail3"},
		# 1.0：冒险名声 ≥ 2000 时进任意港务所（0932）。
		{"phase": "1.0", "fame": 2000, "text": "fame", "args": [2000]},
		{"phase": "1.0", "text": "joao.harbor", "to": [3], "to_port": ANY_PORT},
		# 1.1：里斯本、塞维利亚、伊斯坦布尔以外港口的酒馆白天听传闻（09B9 置 flag_0）→ 造船厂单挑（09CD 置 flag_1）
		# → 港务所（09C5）推进到 1.2。
		{
			"phase": "1.1",
			"flags": {"flag_0": false, "flag_1": false},
			"text": "joao.rumor",
			"to": [1],
			"to_port": ANY_PORT,
			"not_ports": [0, 1, 2]
		},
		{
			"phase": "1.1",
			"flags": {"flag_1": false},
			"text": "joao.shipyard",
			"to": [2],
			"to_port": ANY_PORT
		},
		{"phase": "1.1", "text": "joao.back_lisbon", "to": [3], "to_port": ANY_PORT},
		# 1.2：公爵府换装（0D8E 置 flag_5）→ 王宫审判会（0D96 置 flag_2）→ 公爵府辞行（0D8E 置 flag_3）
		# → 里斯本港务所送别皇太子（0D92 置 flag_4）→ 出港第 1 天（0D9E）进第 2 章。RCW-0229 那一段是第三项。
		{
			"phase": "1.2",
			"flags": {"flag_5": false},
			"text": "joao.change",
			"to": [7],
			"to_port": 0
		},
		{"phase": "1.2", "flags": {"flag_2": false}, "text": "joao.trial", "to": [5], "to_port": 0},
		{
			"phase": "1.2",
			"flags": {"flag_3": false},
			"text": "joao.father",
			"to": [7],
			"to_port": 0
		},
		{
			"phase": "1.2",
			"flags": {"flag_4": false},
			"text": "joao.prince",
			"to": [3],
			"to_port": 0
		},
		{"phase": "1.2", "text": "sail", "to": [3], "to_port": 0},
		# 2.0：冒险名声 ≥ 8000 后进任意港（12CD）。
		{"phase": "2.0", "fame": 8000, "text": "fame", "args": [8000]},
		{"phase": "2.0", "text": "any_port"},
		# 2.1、2.2：酒馆听说女海盗（1392/156E 置 flag_0）→ 再进酒馆或进港，一半机会她找上门（置 flag_1）
		# → 港务所（1396/1572 置 flag_2）→ 出港第 1 天（139E/157A）推进。
		{
			"phase": "2.1",
			"flags": {"flag_0": false, "flag_1": false, "flag_2": false},
			"text": "joao.pirate",
			"to": [1],
			"to_port": ANY_PORT
		},
		{
			"phase": "2.1",
			"flags": {"flag_1": false, "flag_2": false},
			"text": "joao.catalina",
			"to": [1],
			"to_port": ANY_PORT
		},
		{
			"phase": "2.1",
			"flags": {"flag_2": false},
			"text": "joao.rock",
			"to": [3],
			"to_port": ANY_PORT
		},
		{"phase": "2.1", "text": "sail"},
		{
			"phase": "2.2",
			"flags": {"flag_0": false, "flag_1": false, "flag_2": false},
			"text": "joao.pirate",
			"to": [1],
			"to_port": ANY_PORT
		},
		{
			"phase": "2.2",
			"flags": {"flag_1": false, "flag_2": false},
			"text": "joao.catalina",
			"to": [1],
			"to_port": ANY_PORT
		},
		{
			"phase": "2.2",
			"flags": {"flag_2": false},
			"text": "joao.rock",
			"to": [3],
			"to_port": ANY_PORT
		},
		{"phase": "2.2", "text": "sail"},
		# 2.3：任意港务所（1750），卡特琳娜舰队追来；2.4、2.5：海上和她交战，开战与战后各推进一节（17D3/1814）。
		{"phase": "2.3", "text": "joao.chase", "to": [3], "to_port": ANY_PORT},
		{"phase": "2.4", "text": "joao.fight_catalina"},
		{"phase": "2.5", "text": "joao.fight_catalina"},
		# 2.6：里斯本以外的酒馆遇阿兰（1889）；2.7：里斯本酒馆（1A05）；2.8：巴士拉酒馆（1A7C）；
		# 2.9：伊斯坦布尔旅馆（1C12）进第 3 章。
		{"phase": "2.6", "text": "joao.alan", "to": [1], "to_port": ANY_PORT, "not_ports": [0]},
		{"phase": "2.7", "text": "joao.carlotta", "to": [1], "to_port": 0},
		{"phase": "2.8", "text": "joao.basra", "to": [1], "to_port": 76},
		{"phase": "2.9", "text": "joao.istanbul", "to": [4], "to_port": 2},
		# 3.0：冒险名声 ≥ 16000 后航行第 5 天（1D2B）；3.1：再进任意港（1DAE）。
		{"phase": "3.0", "fame": 16000, "text": "fame", "args": [16000]},
		{"phase": "3.0", "text": "joao.sail5"},
		{"phase": "3.1", "fame": 16000, "text": "fame", "args": [16000]},
		{"phase": "3.1", "text": "any_port"},
		# 3.2：马萨瓦教会（1F2E）；3.3：马萨瓦府邸（2010）；3.4：马萨瓦任一设施（21C9）；3.5：里斯本公爵府（225D）。
		{"phase": "3.2", "text": "joao.massawa_church", "name_port": 74, "to": [10], "to_port": 74},
		{"phase": "3.3", "text": "joao.massawa_house", "name_port": 74, "to": [7], "to_port": 74},
		{"phase": "3.4", "text": "joao.massawa_leave", "name_port": 74, "to": [3], "to_port": 74},
		{"phase": "3.5", "text": "joao.mother", "to": [7], "to_port": 0},
		# 3.6：马萨瓦府邸先记日期（2375 置 flag_0），下月 10 日后再去推进；3.7：马萨瓦府邸（2477）；
		# 3.8：马萨瓦港务所（25AD）；3.9～3.11：亚丁外海接战伊斯兰舰队两次（26B8/2745/2805）。
		{
			"phase": "3.6",
			"flags": {"flag_0": false},
			"text": "joao.massawa_house",
			"name_port": 74,
			"to": [7],
			"to_port": 74
		},
		{"phase": "3.6", "text": "joao.wait", "name_port": 74, "to": [7], "to_port": 74},
		{"phase": "3.7", "text": "joao.massawa_house", "name_port": 74, "to": [7], "to_port": 74},
		{"phase": "3.8", "text": "joao.massawa_harbor", "name_port": 74, "to": [3], "to_port": 74},
		{"phase": "3.9", "text": "joao.aden"},
		{"phase": "3.10", "text": "joao.aden"},
		{"phase": "3.11", "text": "joao.aden"},
		# 3.12：马萨瓦任一设施，皮耶特交宝杖（285C，随身道具要有空位）；3.13：马萨瓦府邸（298B）；
		# 3.14：马萨瓦港务所（2AEF）进第 4 章。
		{"phase": "3.12", "text": "joao.scepter", "name_port": 74, "to": [3], "to_port": 74},
		{"phase": "3.13", "text": "joao.massawa_house", "name_port": 74, "to": [7], "to_port": 74},
		{"phase": "3.14", "text": "joao.massawa_harbor", "name_port": 74, "to": [3], "to_port": 74},
		# 4.0：冒险名声 ≥ 30000 后进港号 ≤ 93 的酒馆（2BE5）；4.1：长崎港务所（2CEB）进第 5 章。
		{"phase": "4.0", "fame": 30000, "text": "fame", "args": [30000]},
		{"phase": "4.0", "text": "joao.enrique", "to": [1], "to_port": ANY_PORT, "ports": [0, 93]},
		{"phase": "4.1", "text": "joao.nagasaki", "to": [3], "to_port": 99},
		# 5.0：冒险名声 ≥ 40000 后进任意港（2E79）；5.1：里斯本商会（2F05）；5.2：堺的府邸（2FEB）。
		{"phase": "5.0", "fame": 40000, "text": "fame", "args": [40000]},
		{"phase": "5.0", "text": "any_port"},
		{"phase": "5.1", "text": "joao.letter", "to": [6], "to_port": 0},
		{"phase": "5.2", "text": "joao.sakai", "to": [7], "to_port": 98},
		# 5.3：加勒比与南美北岸（港 42～56）白天进港，一成机会有人往酒馆去了（31B1 置 flag_0）→ 同带酒馆单挑（31AD）。
		{"phase": "5.3", "flags": {"flag_0": false}, "text": "joao.caribbean"},
		{"phase": "5.3", "text": "joao.lucia", "to": [1], "to_port": ANY_PORT, "ports": [42, 56]},
		# 5.4：港务所（3382）；5.5：第二天出港迎西班牙舰队（35A3）；5.6：击败神圣王国舰队（37B8）；
		# 5.7：回里斯本公爵府看结局（3C1F）。
		# RC-435：35A3 给马丁内斯派舰队（60～69）设任务 7、参数 0，即追击玩家，不在原地等；5.6 文案只说出海迎战追来的舰队。
		{"phase": "5.4", "text": "joao.lucia_harbor", "to": [3], "to_port": ANY_PORT},
		{"phase": "5.5", "text": "joao.aizeg"},
		{"phase": "5.6", "text": "joao.final"},
		{"phase": "5.7", "text": "joao.ending", "to": [7], "to_port": 0},
	],
	# 卡特琳娜（人物 1，SNR2）：开局表管 0.0～0.2；名声门槛全是海盗名声。她在 0.1 港务所（04A7）改籍海盗，
	# 之后各“进港”事件要求的国籍一直满足，表里不单列。7.7 战后（2C51）直接进结局，没有第 8 章。
	1:
	[
		# 1.0：海盗名声 ≥ 1 后进塞维利亚以外任意港（07BE），放出艾泽格舰队。开局海盗名声是 0。
		{"phase": "1.0", "fame": 1, "fame_kind": "piracy", "text": "catalina.first_fight"},
		{"phase": "1.0", "text": "catalina.not_seville"},
		# 1.1～1.4：和艾泽格的无敌舰队（舰队 15～19）开战（08BB）→ 战后（0917）→ 再开战（0966）→ 战后（09A7）。
		{"phase": "1.1", "text": "catalina.armada"},
		{"phase": "1.2", "text": "catalina.armada"},
		{"phase": "1.3", "text": "catalina.armada"},
		{"phase": "1.4", "text": "catalina.armada"},
		# 2.0：海盗名声 ≥ 1500 后进港号 ≤ 41 的任意港（0B36）；2.1：海盗名声 ≥ 2000 时进任意港的酒馆（0BF3）。
		{
			"phase": "2.0",
			"fame": 1500,
			"fame_kind": "piracy",
			"text": "fame_piracy",
			"args": [1500]
		},
		{"phase": "2.0", "text": "catalina.europe"},
		{
			"phase": "2.1",
			"fame": 2000,
			"fame_kind": "piracy",
			"text": "fame_piracy",
			"args": [2000]
		},
		{"phase": "2.1", "text": "catalina.pub_joao", "to": [1], "to_port": ANY_PORT},
		# 3.0：海盗名声 ≥ 2000 后进任意港（0CA0）；3.1、3.2：进港号 2～41 的港（0D04/0D5E 置 flag_0）
		# → 出港航行第 1 天（0D08/0D62）推进。
		{
			"phase": "3.0",
			"fame": 2000,
			"fame_kind": "piracy",
			"text": "fame_piracy",
			"args": [2000]
		},
		{"phase": "3.0", "text": "any_port"},
		{"phase": "3.1", "flags": {"flag_0": false}, "text": "catalina.search"},
		{"phase": "3.1", "text": "sail"},
		{"phase": "3.2", "flags": {"flag_0": false}, "text": "catalina.search"},
		{"phase": "3.2", "text": "sail"},
		# 3.3：白天（tick 13～51）进港号 2～41 的港（0DF3）；3.4：当天进造船厂（0E4D），错过（置 flag_0）就进港务所（0E51）。
		{"phase": "3.3", "text": "catalina.day_search"},
		{
			"phase": "3.4",
			"flags": {"flag_0": false},
			"text": "catalina.shipyard",
			"to": [2],
			"to_port": ANY_PORT
		},
		{"phase": "3.4", "text": "catalina.harbor", "to": [3], "to_port": ANY_PORT},
		# 4.0：出港航行第 3 天（1089）；4.1：海盗名声 ≥ 8000 后进任意港（109B）；4.2：任意港的酒馆见佩罗（1156），
		# 随机定下若昂所在港 v16。
		{"phase": "4.0", "text": "catalina.sail3"},
		{
			"phase": "4.1",
			"fame": 8000,
			"fame_kind": "piracy",
			"text": "fame_piracy",
			"args": [8000]
		},
		{"phase": "4.1", "text": "any_port"},
		{"phase": "4.2", "text": "catalina.pero", "to": [1], "to_port": ANY_PORT},
		# 4.3～4.8 都在 v16 港：酒馆（1224）→ 酒馆以外的设施（1326）→ 酒馆（136F）→ 交易所以外的设施，
		# 每次四分之一机会（13F6）→ 交易所救桑多（143C）→ 港务所（14FE）进第 5 章。
		{"phase": "4.3", "text": "catalina.pero_port", "to": [1], "to_port_var": "v16"},
		{"phase": "4.4", "text": "catalina.wait_port", "to": [3], "to_port_var": "v16"},
		{"phase": "4.5", "text": "catalina.pub_again", "to": [1], "to_port_var": "v16"},
		{"phase": "4.6", "text": "catalina.look_around", "to": [3], "to_port_var": "v16"},
		{"phase": "4.7", "text": "catalina.exchange", "to": [0], "to_port_var": "v16"},
		{"phase": "4.8", "text": "catalina.harbor_here", "to": [3], "to_port_var": "v16"},
		# 5.0：港号 2～41、不是 v16 也不是休达（26）的港的酒馆（155F）。
		{
			"phase": "5.0",
			"text": "catalina.another_pub",
			"to": [1],
			"to_port": ANY_PORT,
			"ports": [2, 41],
			"not_ports": [26],
			"not_port_var": "v16"
		},
		# 5.1：里斯本酒馆（1717）；5.2：里斯本旅馆（1899）；5.3：休达旅馆（1A5B）；5.4：休达酒馆（1ACC）；
		# 5.5：进亚历山大（1B3B）；5.6：打掉佩罗的舰队（1D15）进第 6 章。
		{"phase": "5.1", "text": "catalina.lucia", "to": [1], "to_port": 0},
		{"phase": "5.2", "text": "catalina.lucia_inn", "to": [4], "to_port": 0},
		{"phase": "5.3", "text": "catalina.ceuta_inn", "to": [4], "to_port": 26},
		{"phase": "5.4", "text": "catalina.ceuta_pub", "to": [1], "to_port": 26},
		{"phase": "5.5", "text": "catalina.alexandria", "to": [3], "to_port": 18},
		{"phase": "5.6", "text": "catalina.pero_fleet"},
		# 6.0：海盗名声 ≥ 15000 后进任意港（1DE9）；6.1：任意海战打掉对方舰队（1E39）。
		{
			"phase": "6.0",
			"fame": 15000,
			"fame_kind": "piracy",
			"text": "fame_piracy",
			"args": [15000]
		},
		{"phase": "6.0", "text": "any_port"},
		{"phase": "6.1", "text": "catalina.battle"},
		# 6.2：进马萨瓦（1F84 置 flag_0）→ 马萨瓦港务所（1F80）；6.3：马萨瓦任一设施（219E）；
		# 6.4、6.5：和伊斯兰舰队开战（2270）、战后（22DC）；6.6：马萨瓦府邸（232B）进第 7 章。
		{"phase": "6.2", "flags": {"flag_0": false}, "text": "catalina.massawa", "name_port": 74},
		{
			"phase": "6.2",
			"text": "catalina.massawa_harbor",
			"name_port": 74,
			"to": [3],
			"to_port": 74
		},
		{
			"phase": "6.3",
			"text": "catalina.massawa_again",
			"name_port": 74,
			"to": [3],
			"to_port": 74
		},
		{"phase": "6.4", "text": "catalina.aden"},
		{"phase": "6.5", "text": "catalina.aden"},
		{
			"phase": "6.6",
			"text": "catalina.massawa_house",
			"name_port": 74,
			"to": [7],
			"to_port": 74
		},
		# 7.0：出港航行第 5 天（249B）；7.1：里斯本以外港的旅馆见阿兰（24E5）；7.2：里斯本公爵府见皮耶特（25AB）。
		{"phase": "7.0", "text": "catalina.sail5"},
		{"phase": "7.1", "text": "catalina.alan", "to": [4], "to_port": ANY_PORT, "not_ports": [0]},
		{"phase": "7.2", "text": "catalina.pieter", "to": [7], "to_port": 0},
		# 7.3：港号 42～56 进港，一成机会看见有人往酒馆跑（27F3，记港号 v0）；7.4：v0 港的酒馆单挑（2854）；
		# 7.5：港号 42～56 的港务所（296B）；7.6：海上接战艾泽格舰队即谈判（2AAF）；
		# 7.7：击败马丁内斯舰队（2C4D/2C51）。7.7 打若昂或艾泽格并确认会作废剧情，只提醒别打友军。
		{"phase": "7.3", "text": "catalina.caribbean"},
		{"phase": "7.4", "text": "catalina.rescue", "to": [1], "to_port_var": "v0"},
		{
			"phase": "7.5",
			"text": "catalina.joao_harbor",
			"to": [3],
			"to_port": ANY_PORT,
			"ports": [42, 56]
		},
		{"phase": "7.6", "text": "catalina.aizeg"},
		{"phase": "7.7", "text": "catalina.final"},
	],
	# 奥托（人物 2，SNR3）：开局表管 0.0、0.1；名声门槛全是海盗名声，3.0、4.0、5.0 另要求英国籍。
	2:
	[
		# 0.2：塞维利亚酒馆找马修（0422 置 flag_2）→ 塞维利亚港务所（043A）推进到 0.3；0.3：出港航行第 1 天（085C）。
		{
			"phase": "0.2",
			"flags": {"flag_2": false},
			"text": "otto.seville_pub",
			"to": [1],
			"to_port": 1
		},
		{"phase": "0.2", "text": "otto.seville_harbor", "to": [3], "to_port": 1},
		{"phase": "0.3", "text": "sail", "to": [3], "to_port": ANY_PORT},
		# 1.0：进任意港（090F）派出西班牙追兵舰队 18；1.1、1.2：与舰队 18 开战（09A2）、战后（09EA）。
		{"phase": "1.0", "text": "any_port"},
		{"phase": "1.1", "text": "otto.pursuer"},
		{"phase": "1.2", "text": "otto.pursuer"},
		# 2.0：海盗名声 ≥ 5000 后进任意港酒馆（0A39）；2.1：交易所遇卡特琳娜（0A97 置 flag_0）→ 酒馆赴约（0A9B）。
		{
			"phase": "2.0",
			"fame": 5000,
			"fame_kind": "piracy",
			"text": "fame_piracy",
			"args": [5000]
		},
		{"phase": "2.0", "text": "otto.tavern", "to": [1], "to_port": ANY_PORT},
		{
			"phase": "2.1",
			"flags": {"flag_0": false},
			"text": "otto.ghost",
			"to": [0],
			"to_port": ANY_PORT
		},
		{"phase": "2.1", "text": "otto.catalina", "to": [1], "to_port": ANY_PORT},
		# 3.0：海盗名声 ≥ 15000 时伦敦酒馆遇皮耶特（0FB9）；3.1：下月同日后进任意港（1223），其间可截击运金船。
		{
			"phase": "3.0",
			"fame": 15000,
			"fame_kind": "piracy",
			"text": "fame_piracy",
			"args": [15000]
		},
		{"phase": "3.0", "text": "otto.london_pub", "to": [1], "to_port": 29},
		{"phase": "3.1", "text": "otto.gold_ship"},
		# 4.0：海盗名声 ≥ 30000 后进任意港务所（125B）；4.1：伦敦王宫（1297 置 flag_0）→ 伦敦商会（129B）。
		{
			"phase": "4.0",
			"fame": 30000,
			"fame_kind": "piracy",
			"text": "fame_piracy",
			"args": [30000]
		},
		{"phase": "4.0", "text": "otto.harbor", "to": [3], "to_port": ANY_PORT},
		{
			"phase": "4.1",
			"flags": {"flag_0": false},
			"text": "otto.henry",
			"to": [5],
			"to_port": 29
		},
		{"phase": "4.1", "text": "otto.guild", "to": [6], "to_port": 29},
		# 4.2～4.6：与西班牙舰队（15～19）开战、战后各推进一节（14ED/1513，160F/1635），战后不论胜负都推进；
		# 4.4：港号 42～56 除圣多明各（48）外任一港（15CE）；4.7：亚马逊河口一带开战，卡特琳娜求情（16DD）。
		{"phase": "4.2", "text": "otto.nantes"},
		{"phase": "4.3", "text": "otto.nantes"},
		{"phase": "4.4", "text": "otto.new_world"},
		{"phase": "4.5", "text": "otto.santo_domingo"},
		{"phase": "4.6", "text": "otto.santo_domingo"},
		{"phase": "4.7", "text": "otto.amazon"},
		# 4.8：出港航行第 5 天（1804）；其间再打舰队 15～19 会被警告（1808），只提醒别打。
		{"phase": "4.8", "text": "otto.spare"},
		# 5.0：海盗名声 ≥ 30000 后进任意港务所（1880）；5.1：港号 0～41 中除六大港外的酒馆遇艾泽格（18BA）。
		{
			"phase": "5.0",
			"fame": 30000,
			"fame_kind": "piracy",
			"text": "fame_piracy",
			"args": [30000]
		},
		{"phase": "5.0", "text": "otto.harbor", "to": [3], "to_port": ANY_PORT},
		{
			"phase": "5.1",
			"text": "otto.aizeg_pub",
			"to": [1],
			"to_port": ANY_PORT,
			"ports": [0, 41],
			"not_ports": [0, 1, 2, 8, 29, 33]
		},
		# 5.2：已应战（flag_3）时进任意港（1BD6）；拒绝过则去塞维利亚司令室重新约战（1BC2）。
		{"phase": "5.2", "flags": {"flag_3": true}, "text": "any_port"},
		{"phase": "5.2", "text": "otto.aizeg_hq", "to": [7], "to_port": 1},
		# 5.3：约定日起出海，波尔多外海遇艾泽格舰队 60（1E16 置 flag_5）→ 打掉舰队（1E2E）；5.4：伦敦王宫（201A）。
		{"phase": "5.3", "flags": {"flag_5": false}, "text": "otto.appointment"},
		{"phase": "5.3", "text": "otto.aizeg_fight"},
		{"phase": "5.4", "text": "otto.ending", "to": [5], "to_port": 29},
	],
	# 恩斯特（人物 3，SNR4）：开局表管 0.0 与“1.0 还在阿姆斯特丹”；名声门槛是冒险名声。他开局就会地图制作，
	# 不出测绘提示；每章阿姆斯特丹府邸见墨卡托时若已另签地图出版商，三种名声减半（0272 等），只提醒勿另签。
	3:
	[
		# 1.0：冒险名声 ≥ 1000 后回阿姆斯特丹港务所（0276）；2.0、3.0：港号 ≥ 43 的港务所，名声 ≥ 5000／20000（0434/05C7）。
		{"phase": "1.0", "fame": 1000, "text": "ernst.fame", "args": [1000]},
		{"phase": "1.0", "text": "ernst.back_amsterdam", "to": [3], "to_port": 33},
		{"phase": "2.0", "fame": 5000, "text": "ernst.fame", "args": [5000]},
		{"phase": "2.0", "text": "ernst.far_harbor", "to": [3], "to_port": ANY_PORT, "ports": [43]},
		{"phase": "3.0", "fame": 20000, "text": "ernst.fame", "args": [20000]},
		{"phase": "3.0", "text": "ernst.far_harbor", "to": [3], "to_port": ANY_PORT, "ports": [43]},
		# 4.0：港号 ≥ 43 的港务所、名声 ≥ 40000 先置 flag_0（0757）→ 再进港号 ≤ 93 的港务所推进到 4.1。
		{
			"phase": "4.0",
			"flags": {"flag_0": false},
			"fame": 40000,
			"text": "ernst.fame",
			"args": [40000]
		},
		{
			"phase": "4.0",
			"flags": {"flag_0": false},
			"text": "ernst.far_harbor",
			"to": [3],
			"to_port": ANY_PORT,
			"ports": [43]
		},
		{"phase": "4.0", "text": "ernst.dream", "to": [3], "to_port": ANY_PORT, "ports": [0, 93]},
		# 4.1：港号 94～97 的港务所（092A）；4.2：堺或长崎港务所（0A55 置 flag_0）→ 同两港再进港或设施（0A59）。
		{"phase": "4.1", "text": "ernst.china", "to": [3], "to_port": ANY_PORT, "ports": [94, 97]},
		{
			"phase": "4.2",
			"flags": {"flag_0": false},
			"text": "ernst.japan",
			"to": [3],
			"to_port": ANY_PORT,
			"ports": [98, 99]
		},
		{"phase": "4.2", "text": "ernst.japan_town"},
		# 4.3：港号 94～99 的港务所或设施打听，随机一次听到黄河（0C68/0C6C 置 flag_0）→ 同带港务所（0C68）；
		# 4.4：长安府邸（0E4F）看结局。
		{
			"phase": "4.3",
			"flags": {"flag_0": false},
			"text": "ernst.yellow_sea",
			"to": [3],
			"to_port": ANY_PORT,
			"ports": [94, 99]
		},
		{
			"phase": "4.3",
			"text": "ernst.yellow_harbor",
			"to": [3],
			"to_port": ANY_PORT,
			"ports": [94, 99]
		},
		{"phase": "4.4", "text": "ernst.changan", "to": [7], "to_port": 97},
	],
	# 皮耶特（人物 4，SNR5）：开局表管 0.0、0.1 与“1.0 还在里斯本”；全程没有海战、单挑、航行天数触发。
	4:
	[
		# 1.0：现金 ≥ 1 万时进港号 ≥ 42 的任意酒馆（045F），买藏金图（87）；随身道具要有空位。
		{"phase": "1.0", "money": 10000, "text": "pieter.save_money", "args": [10000]},
		{"phase": "1.0", "text": "pieter.medal_map", "to": [1], "to_port": ANY_PORT, "ports": [42]},
		# 1.1：照藏金图登陆取水，87 换成黄金藏宝图（97）；随身有 97 时进任意港务所（0685）。
		{"phase": "1.1", "lacks_item": 97, "text": "pieter.medal_dig"},
		{"phase": "1.1", "text": "pieter.medal_harbor", "to": [3], "to_port": ANY_PORT},
		# 2.0：冒险名声 ≥ 10000 时去里斯本府邸（07C6 置 flag_0）→ 里斯本港务所（07CA）。
		{"phase": "2.0", "fame": 10000, "text": "fame", "args": [10000]},
		{
			"phase": "2.0",
			"flags": {"flag_0": false},
			"text": "pieter.duchess",
			"to": [7],
			"to_port": 0
		},
		{"phase": "2.0", "text": "pieter.lisbon_harbor", "to": [3], "to_port": 0},
		# 2.1：港 72～80 的酒馆按运气给线索（0975 置 flag_0、占卜师港记 v16）→ v16 港占卜屋（0971 置 flag_1、
		# 酒馆港记 v18）→ v18 港酒馆给圣人宝杖地图（0975）；背包满时置 flag_2，腾出空位再回 v18 酒馆。
		{
			"phase": "2.1",
			"flags": {"flag_2": true},
			"text": "pieter.free_slot",
			"to": [1],
			"to_port_var": "v18"
		},
		{
			"phase": "2.1",
			"flags": {"flag_1": true},
			"text": "pieter.seer_pub",
			"to": [1],
			"to_port_var": "v18"
		},
		{
			"phase": "2.1",
			"flags": {"flag_0": true},
			"text": "pieter.fortune",
			"to": [11],
			"to_port_var": "v16"
		},
		{
			"phase": "2.1",
			"text": "pieter.arabia",
			"to": [1],
			"to_port": ANY_PORT,
			"ports": [72, 80]
		},
		# 2.2：照宝杖地图登陆取水，88 换成圣人宝杖（98）；随身有 98 时进马萨瓦酒馆（0C54）。
		{"phase": "2.2", "lacks_item": 98, "text": "pieter.scepter_dig"},
		{"phase": "2.2", "text": "pieter.massawa", "name_port": 74, "to": [1], "to_port": 74},
		# 3.0：冒险名声 ≥ 40000 时进任意港务所（0EFE）；3.1：堺、长崎港务所各一次（101F，先到的置 flag_0／flag_1）。
		{"phase": "3.0", "fame": 40000, "text": "fame", "args": [40000]},
		{"phase": "3.0", "text": "pieter.harbor_any", "to": [3], "to_port": ANY_PORT},
		{
			"phase": "3.1",
			"flags": {"flag_0": true},
			"text": "pieter.nagasaki",
			"to": [3],
			"to_port": 99
		},
		{
			"phase": "3.1",
			"flags": {"flag_1": true},
			"text": "pieter.sakai",
			"to": [3],
			"to_port": 98
		},
		{"phase": "3.1", "text": "pieter.japan", "to": [3], "to_port": ANY_PORT, "ports": [98, 99]},
		# 3.2：港 42～56 的港务所，港号 ≥ v16 时救起法布利斯（1190）；3.3：里斯本府邸（14DE）看结局。
		{
			"phase": "3.2",
			"text": "pieter.south_america",
			"to": [3],
			"to_port": ANY_PORT,
			"ports": [42, 56]
		},
		{"phase": "3.3", "text": "pieter.ending", "to": [7], "to_port": 0},
	],
	# 阿兰（人物 5，SNR6）：开局表管 0.0～0.2。
	5:
	# 1.0：伊斯坦布尔还清四位投资人（0664 酒馆、0668 港务所、066C 银行、0670 造船厂，置 flag_0～flag_3；
	[
		# 酒馆、造船厂要现金 ≥ 1 万，港务所、银行要 ≥ 2 万）；有爵位后进伊斯坦布尔（068C 置 flag_4）；出港第 1 天（0690）。
		{
			"phase": "1.0",
			"flags": {"flag_0": false},
			"text": "alan.repay_pub",
			"to": [1],
			"to_port": 2
		},
		{
			"phase": "1.0",
			"flags": {"flag_1": false},
			"text": "alan.repay_harbor",
			"to": [3],
			"to_port": 2
		},
		{
			"phase": "1.0",
			"flags": {"flag_2": false},
			"text": "alan.repay_bank",
			"to": [8],
			"to_port": 2
		},
		{
			"phase": "1.0",
			"flags": {"flag_3": false},
			"text": "alan.repay_yard",
			"to": [2],
			"to_port": 2
		},
		{"phase": "1.0", "flags": {"flag_4": false}, "text": "alan.rank"},
		{"phase": "1.0", "text": "sail", "to": [3], "to_port": ANY_PORT},
		# 1.1：伊斯坦布尔王宫谒见大帝（0DBA）；2.0：现金 ≥ 100 个金块时进设施（0F92 置 flag_0）→ 出港第 1 天（0F96）。
		{"phase": "1.1", "text": "alan.sultan", "to": [5], "to_port": 2},
		{"phase": "2.0", "flags": {"flag_0": false}, "text": "alan.million", "args": [100]},
		{"phase": "2.0", "text": "sail", "to": [3], "to_port": ANY_PORT},
		# 2.1：伊斯坦布尔酒馆见若昂（10D5 置 flag_0）→ 港务所挂船帆（10D9）；2.2：出港与卡特琳娜舰队开战（138E）。
		{"phase": "2.1", "flags": {"flag_0": false}, "text": "alan.joao", "to": [1], "to_port": 2},
		{"phase": "2.1", "text": "alan.sail_flag", "to": [3], "to_port": 2},
		{"phase": "2.2", "text": "alan.decoy"},
		# 2.3：每趟航行到第 5 天计一次（145F），满 6 次置 flag_0 → 伊斯坦布尔酒馆（1433）；
		# 2.4：巴士拉酒馆见萨莎（15C4 置 flag_0）→ 伊斯坦布尔酒馆（1598）进第 3 章。
		{"phase": "2.3", "flags": {"flag_0": false}, "text": "alan.voyages", "args": [6, 5]},
		{"phase": "2.3", "text": "alan.tidia", "to": [1], "to_port": 2},
		{
			"phase": "2.4",
			"flags": {"flag_0": false},
			"text": "alan.basra",
			"to": [1],
			"to_port": 76
		},
		{"phase": "2.4", "text": "alan.tidia", "to": [1], "to_port": 2},
		# 3.0：奥斯曼同盟港 ≥ 30 个后进任意港务所（193E 置 flag_0）→ 伊斯坦布尔银行（191A）。
		{
			"phase": "3.0",
			"flags": {"flag_0": false},
			"text": "alan.allies",
			"args": [30],
			"to": [3],
			"to_port": ANY_PORT
		},
		{"phase": "3.0", "text": "alan.radinan", "to": [8], "to_port": 2},
		# 3.1：威尼斯银行（1B13）答应追债置 flag_0 → 威尼斯港务所（1B17）；拒绝则直接进第 4 章。
		{
			"phase": "3.1",
			"flags": {"flag_0": false},
			"text": "alan.venice_bank",
			"to": [8],
			"to_port": 13
		},
		{"phase": "3.1", "text": "alan.venice_harbor", "to": [3], "to_port": 13},
		# 3.2：里斯本府邸（1D0F 置 flag_0）→ 里斯本港务所（1D13）；3.3：堺的酒馆（1F64 置 flag_1）→ 威尼斯银行交 40 个金块（1F5C）。
		{
			"phase": "3.2",
			"flags": {"flag_0": false},
			"text": "alan.duchess",
			"to": [7],
			"to_port": 0
		},
		{"phase": "3.2", "text": "alan.lisbon_harbor", "to": [3], "to_port": 0},
		{
			"phase": "3.3",
			"flags": {"flag_1": false},
			"text": "alan.sakai",
			"to": [1],
			"to_port": 98
		},
		{"phase": "3.3", "text": "alan.repay_shylock", "args": [40], "to": [8], "to_port": 13},
		# 4.0：伊斯坦布尔王宫谒见大帝（22D9）进第 5 章。
		{"phase": "4.0", "text": "alan.sultan", "to": [5], "to_port": 2},
		# 5.0：贸易名声 ≥ 40000 后进任意港务所（2545 置 flag_0）→ 奥斯曼（国家 2）同盟港的酒馆（2541）。
		# 一个同盟港都没有时先提示结盟（主导 11-26）。
		{
			"phase": "5.0",
			"fame": 40000,
			"fame_kind": "trade",
			"text": "fame_trade",
			"args": [40000]
		},
		{
			"phase": "5.0",
			"flags": {"flag_0": false},
			"text": "alan.harbor",
			"to": [3],
			"to_port": ANY_PORT
		},
		{"phase": "5.0", "no_nation_port": 2, "text": "alan.ally_first"},
		{"phase": "5.0", "text": "alan.ally_pub", "to": [1], "to_port": ANY_PORT, "port_nation": 2},
		# 5.1：巴士拉酒馆（272A）；5.2：伊斯坦布尔酒馆（28D9 置 flag_0）→ 威尼斯银行见夏洛克（2901，初见置 flag_1，
		# 开价“现有金块 + 500”）→ 现金够了再去；5.3：伊斯坦布尔酒馆（2C83）看结局。
		{"phase": "5.1", "text": "alan.basra", "to": [1], "to_port": 76},
		{"phase": "5.2", "flags": {"flag_0": false}, "text": "alan.tidia", "to": [1], "to_port": 2},
		{
			"phase": "5.2",
			"flags": {"flag_1": false},
			"text": "alan.shylock",
			"to": [8],
			"to_port": 13
		},
		{"phase": "5.2", "text": "alan.house_money", "args": [500], "to": [8], "to_port": 13},
		{"phase": "5.3", "text": "alan.ending", "to": [1], "to_port": 2},
	],
}

static var goals: Dictionary[int, Array] = GOALS


## 奥托侦察期间常驻；按实际命中的表项判断，包含出航首日预告。
static func is_pinned(state: GameState) -> bool:
	return (
		state != null
		and state.player != null
		and state.player.hero_id == 2
		and _entry(state).get("phase") == "0.2"
	)


## 当前主角此刻的剧情下一站文案；没有时返回 null。
static func current(state: GameState) -> TextRef:
	var entry: Dictionary = _entry(state)
	if entry.is_empty():
		return null
	var args: Array = []
	if entry.has("name_port"):
		var named: int = entry["name_port"]
		args.append(_port_name(state, named))
	if state.player.hero_id == 2 and entry.get("phase") == "0.2":
		args.append(0 if StoryVars.new(state.story, "personal").flag("flag_10") else 1)
	var extra: Array = entry.get("args", [])
	args.append_array(extra)
	var key: String = entry["text"]
	var floor_value: int = entry.get("fame", 0)
	if entry.has("fame") and _kind(entry) == &"adventure" and _chart_hint(state, floor_value):
		key = "fame_chart"
	# UX-011：any_port 对应原版普通港 town_context（任意设施）；已靠普通港时改为提示进城内设施，避免误导再次出港。
	if key == "any_port" and state.world.current_port_id >= 0:
		if NationDomain.port(state, state.world.current_port_id) != null:
			key = "any_facility"
	return TextRef.ui("goal.story.%s" % key, args)


## 港此刻的名字：玩家改过名的补给港用新名，否则取存档里的港名（剧情改名后即新名）。
static func _port_name(state: GameState, port_id: int) -> TextRef:
	var location: PortLocation = _location(state, port_id)
	if location == null:
		return TextRef.ui("modern.port_unavailable")
	if not location.custom_name.is_empty():
		return TextRef.ui("name.value", [location.custom_name])
	return TextRef.of(StringName(location.name_text_id))


## 此刻该在当前港海港地图与城市里高亮的建筑号；目标不在本港时为空。
static func targets(state: GameState) -> Array[int]:
	var result: Array[int] = []
	var entry: Dictionary = _entry(state)
	if entry.is_empty() or not (entry.has("to_port") or entry.has("to_port_var")):
		return result
	var here: int = state.world.current_port_id
	if here < 0:
		return result
	var vars: StoryVars = StoryVars.new(state.story, "personal")
	var port: int = entry.get("to_port", ANY_PORT)
	if entry.has("to_port_var"):
		var name: String = entry["to_port_var"]
		port = _var(vars, name)
	if port == ANY_PORT:
		if not _port_allowed(state, entry, vars, here):
			return result
	elif port != here:
		return result
	var buildings: Array = entry.get("to", [])
	for building: int in buildings:
		result.append(building)
	return result


## 第一条满足的表项；没有时返回空字典。
static func _entry(state: GameState) -> Dictionary:
	if state == null or state.story == null or state.player == null:
		return {}
	var entries: Array = goals.get(state.player.hero_id, [])
	if entries.is_empty():
		return {}
	var phase: String = OpeningGoal.phase_text(state.story.personal_phase)
	var vars: StoryVars = StoryVars.new(state.story, "personal")
	var at_sea: bool = state.world.current_port_id < 0
	for entry: Dictionary in entries:
		if not _matches(state, entry, phase, vars):
			continue
		if at_sea and entry.get("text", "") == "sail":
			var ahead: Dictionary = _after_departure(state, entries, phase, vars)
			if ahead.is_empty():
				continue
			return ahead
		return entry
	if at_sea and OpeningGoal.sailing_at_sea(state):
		return _after_departure(state, entries, phase, vars)
	return {}


## 海上、出港第 1 天事件之前：出航那一段推进后的第一条目标（旗标按全为假查）；没有对应表项时为空。
static func _after_departure(
	state: GameState, entries: Array, phase: String, vars: StoryVars
) -> Dictionary:
	if state.party.days_at_sea != 0:
		return {}
	var table: Dictionary = SEA_NEXT.get(state.player.hero_id, {})
	var next: String = table.get(phase, "")
	if next.is_empty():
		return {}
	for entry: Dictionary in entries:
		if entry.get("text", "") != "sail" and _matches(state, entry, next, vars, true):
			return entry
	return {}


static func _matches(
	state: GameState, entry: Dictionary, phase: String, vars: StoryVars, cleared: bool = false
) -> bool:
	if entry.get("phase", "") != phase:
		return false
	if entry.has("fame"):
		var floor_value: int = entry["fame"]
		if _fame(state, _kind(entry)) >= floor_value:
			return false
	if entry.has("money"):
		var money_floor: int = entry["money"]
		if state.player.money >= money_floor:
			return false
	if entry.has("has_item"):
		var wanted: int = entry["has_item"]
		if not state.party.item_ids.has(wanted):
			return false
	if entry.has("lacks_item"):
		var unwanted: int = entry["lacks_item"]
		if state.party.item_ids.has(unwanted):
			return false
	if entry.has("no_nation_port"):
		var nation: int = entry["no_nation_port"]
		for location: PortLocation in state.port_locations:
			if (location.nation_id & 7) == nation:
				return false
	var flags: Dictionary = entry.get("flags", {})
	for name: String in flags:
		var expected: bool = flags[name]
		if (false if cleared else vars.flag(name)) != expected:
			return false
	return true


static func _port_allowed(state: GameState, entry: Dictionary, vars: StoryVars, port: int) -> bool:
	var excluded: Array = entry.get("not_ports", [])
	if excluded.has(port):
		return false
	if entry.has("not_port_var"):
		var name: String = entry["not_port_var"]
		if _var(vars, name) == port:
			return false
	if entry.has("port_nation"):
		var nation: int = entry["port_nation"]
		var location: PortLocation = _location(state, port)
		if location == null or (location.nation_id & 7) != nation:
			return false
	var span: Array = entry.get("ports", [])
	if span.size() >= 1:
		var low: int = span[0]
		if port < low:
			return false
	if span.size() == 2:
		var high: int = span[1]
		return port <= high
	return true


## 名声差 CHART_HINT_GAP 以上、主角还不会地图制作时给测绘提示。
static func _chart_hint(state: GameState, floor_value: int) -> bool:
	if floor_value - _fame(state, &"adventure") < CHART_HINT_GAP:
		return false
	var hero: Person = state.person(state.player.hero_id)
	return hero != null and not hero.skills.has("cartography")


static func _kind(entry: Dictionary) -> StringName:
	var kind: String = entry.get("fame_kind", "adventure")
	return StringName(kind)


static func _fame(state: GameState, kind: StringName) -> int:
	for fame: HeroFame in state.hero_fame:
		if fame.id == state.player.hero_id:
			match kind:
				&"piracy":
					return fame.piracy
				&"trade":
					return fame.trade
				_:
					return fame.adventure
	return 0


static func _var(vars: StoryVars, name: String) -> int:
	var value: Variant = vars.read(name)
	if value is int:
		var number: int = value
		return number
	return -1


static func _location(state: GameState, port: int) -> PortLocation:
	for location: PortLocation in state.port_locations:
		if location.id == port:
			return location
	return null
