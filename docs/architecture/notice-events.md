# 通知卡片事件清单（核心层 → 界面）

> 2026-11-03 用户定做一整套通知卡片（短讯卡、大事卡、系统框换皮、补给不足警告），清单见主检出 `local/notice-audit-2026-11-03.md`。
> 界面由线 4 做；核心层（线 2）只补齐事件载荷，**不改原版对话文字和流程**，对话照旧显示。
> 事件都经 `ctx.events`（`EventBus`）发出，界面在 `GameEvent.type` / `GameEvent.data` 里取。下表“新增”指本次加的键或事件，其余键原来就有。

## 一、事件一览

| 卡片 | 事件 | 载荷 | 何时发 |
|---|---|---|---|
| 升级（乙） | `fleet.level_up` | `id` 人物、`kind`（`navigation`/`battle`）、`levels` 升了几级、**新增** `level` 升级后等级、**新增** `abilities`：`{属性键: 增量}`，只列涨了的 | 人物得经验跨过门槛（靠港航海经验、战斗经验） |
| 名声（乙） | `world.fame_changed` | `kind`（`trade`/`piracy`/`adventure`）、**新增** `delta` 增减值、`value` 变化后值、`source` 原因 | 值有变化才发；同一次结算多项名声变化各发一条 |
| 授爵晋升（甲）/降爵 | **新增** `fame.rank_changed` | `old`、`new`、`source` | 爵位变化（剧情交差 +1、海战外交降为 0 等） |
| 战利品（乙/甲） | **新增** `combat.loot` | `item_id`（无物品为 -1）、`money`（物品那条为 0） | 海战胜利掠夺：得物品一条、得金钱一条（金钱可能为 0） |
| 海战结果（甲） | `combat.ended` | `result_code`、**新增** `outcome`（`victory`/`night`/`fled`/`defeat`/`cancelled`/`surrender`）、**新增** `sunk` 本场击沉敌船数、**新增** `captured` 本场俘获数 | 海战结束（读档替换状态时不发） |
| 得船（甲/乙） | `fleet.ship_acquired` | `ship_uid`、**新增** `type_id`、`source`（`shipyard`、`capture`、`story` 等，取各调用方传入值） | 买船、旧船、王宫赐船、剧情给船；**新增**俘获敌船也发（`source = capture`） |
| 伙伴加入（甲） | `fleet.person_joined` | `id`、`source`（**新增** 酒馆雇用为 `pub`；剧情为 `story`） | 人物进入舰队 |
| 港口易主 / 同盟港（乙） | `world.port_owner_changed` | `port`、`nation` 新控制国、**新增** `previous` 原控制国、**新增** `ally`（新控制国是主角现属国即为 true）、`cause`（`investment`/`diplomacy`/调用方原因） | 港口控制国变化 |
| 报告报酬（乙） | **新增** `world.report_rewarded` | `kind`（`discovery` 收藏家报告发现物 / `chart` 制图学者测绘报告）、`site_id`（测绘为 -1）、`money` 实际入账金额、`fame` 冒险名声 | 报告完成、钱和名声入账之后 |
| 瞭望发现（乙，现代化） | `world.lookout_notice`（已有） | `id` 发现物或港口编号、`port`（`true` 为港口、`false` 为村落） | 海上瞭望首次发现未知港口或激活村落时一次，短讯“发现村落／附近海岸发现了一处村落”或“发现港口／附近海域发现 {港名}”，海面同步刷新显现村落（DEC-SEA-VILLAGE-DISCOVERY，2026-12-13） |
| 补给不足（乙，现代化） | `fleet.supplies_low`（**载荷改了**） | `kind`（`food`/`water`）、`days` 按当前人数与配给还够几天、`empty` 是否已耗尽 | 每种补给：剩余天数从门槛（3 天）以上降到门槛及以下时一次；耗尽时一次。原载荷 `{food, water}` 已取消（之前没有界面在用） |
| 存档成功（乙） | `persist.saved` | `slot`、**新增** `kind`（`manual`/`auto`/`ending`/`suspend`）、**新增** `auto`（是否自动槽） | 每次写档成功；自动存档另有 `app.autosaved`（已接角标） |
| 舰船销毁（乙，现代化） | `fleet.ship_scrapped`（**新增**） | `name` 船名（销毁前取，字符串或文本引用） | 港内、海上“人事→舰船销毁”确认并销毁一条船后一次（A2 城市 11，主导 11-18） |
| 粮食分配（乙，现代化） | `fleet.rations_set`（**新增**） | `water`、`food` 收起时的配给百分比 | 粮食分配面板收起时，比打开时有改动才发一次（A2 城市 13，主导 11-18） |
| 酬金调整（乙，现代化） | `fleet.wage_changed`（已有） | `person_id`、`slot` 名册槽（新薪从槽里取） | 酬金设定成交后一次，短讯“酬金已调整／{名}　月薪 N 金币”（A3 舰-06，用户 11-20 批准分镜） |
| 伙伴离队（乙，现代化） | `fleet.person_left`（已有） | `id` 离队者人物 id | 码头离队挽留任一步答否、伙伴留港离开船队后一次，短讯“离开了船队／{名}”（A3 码-01，主导 11-20） |
| 船坞寄存、取回、交换（乙，现代化） | `fleet.ship_moored`（**新增**） | `action`（0 寄存／1 取回／2 交换）、`name` 动的船名（换槽前取，字符串或文本引用）、`other` 交换时取回的船名（否则空串） | 码头船坞确认并换槽成功后一次，紧接店员完成句；短讯“已寄存在船坞／{船名}”等，交换写“寄存 X”“取回 Y”两行（A3 码-05） |
| 剧情拦下设施（乙，现代化） | `story.building_blocked`（**新增**） | `port_id` 港口、`building` 建筑号 | 进门后剧情建筑钩子把设施拦下（原版 f8，normal_return 为假）、整个钩子没出任何文字或提问时一次；短讯“眼下进不去／手头还有要紧的事，先去办吧。”，不给方向提示（RC-357，主导 11-23） |
| 离开赌桌（乙，现代化） | `economy.gamble_settled`（**新增**） | `net` 本次净输赢（正为赢） | 酒馆二十一点或骰子离桌时，净输赢绝对值超过 500 且身上还有钱时一次；短讯“离开赌桌／赢了（输了）××金币”。原对白“本次现金变动”改由短讯代替（A3 酒-14） |

| 遭遇卡（A2 海上 10、11、12，现代化） | **新增** `sea.encounter_shown` / `sea.encounter_hidden` | shown：`fleet_uid` 舰队、`layout`（`row` 底部横排／`talk` 对白上方横排／`column` 右上竖排）、`hostile` 对方来袭、`disguised` 国籍按侦察口径（海盗未识破显示伪装国）；hidden 无载荷 | 侦察情报窗前后、交涉对白前后（对方开战前先收起）、被袭三选前后（`SeaEncounterCue`）。只影响表现，不改流程、文字与取随机 |
| 登陆点与登陆菜单（A2 海上 15、16、17，现代化） | **新增** `sea.landing_points` / `sea.landing_menu` | points：`cells` 能登陆（陆地或港口）的邻点 `[[x, y], …]`，空数组为收起；menu：`village` 是否村落、`friendship` 本次登陆累计的友好度 | 登陆选点前后、登陆菜单每次打开前（`SeaLandingCue`）。只影响表现（锚标、村落面板的友好度读数），不改流程、文字与取随机 |

属性键（`abilities` 的键）取 `GrowthRules.ATTRIBUTES`：`leadership`、`seamanship`、`knowledge`、`intuition`、`courage`、`swordplay`、`charm`、`luck`。文字标签请走现有 `InformationProjection.ABILITY_LABELS` 或线 3 定的界面文案。

## 二、`source` 取值（名声与爵位）

| 值 | 来源 |
|---|---|
| `world.lookout`、`world.discovery_report`、`world.chart_report` | 瞭望发现、报告发现物、测绘报告（`WorldService.add_fame`） |
| `combat` | 海战结算（`WorldService.commit_battle_fame`，含外交与降爵） |
| `investment` | 投资使港口转入本国时的商业名声 |
| `story` | 剧情脚本写名声或爵位（SNR 字节码经 `StoryProjection.set_field`；王宫委托交差的“爵位 +1”即在此） |

## 三、实现位置（核对用）

- 名声与爵位：`core/rules/world/fame_events.gd`（`FameEvents`）统一发；`WorldService.add_fame / emit_fame / commit_battle_fame`、`InvestmentWorldCommit`、`StoryProjection.set_field` 调用。
- 升级：`FleetService.add_experience`，增量由 `GrowthRules.snapshot / raised_since` 前后比对得出，不碰随机。
- 战利品：`LootFlow.run`；海战结果计数：`BattleSession.enemy_sunk / captured`（`AttackFlow._finish`、`CaptureFlow.run` 计数），`CombatService` 发 `combat.ended`。
- 得船：`FleetService._ship_acquired`（含 `capture_battle_ship`）。
- 港口易主：`WorldService.set_port_owner`、`InvestmentWorldCommit.apply`、`NationDiplomacy`。
- 报告报酬：`CollectorFlow.report`、`CartographerFlow`。
- 补给不足：`FleetService.daily_consumption`，天数 `SupplyRules.days_left`，门槛 `FleetService.SUPPLY_LOW_DAYS = 3`。
- 存档：`SaveStore.save`。

## 四、给界面的提示

- 事件和原版对话同时出现：对话照旧显示并等键，卡片应当不挡对话、或在对话关掉后再弹，由界面决定。
- `combat.loot` 与 `combat.ended` 的先后：掠夺在战斗结算里，先于 `combat.ended`；战报卷轴若要一次列全，可在收到 `combat.ended` 时汇总本场收到的 `combat.loot`、`fleet.ship_acquired(capture)`。
- 读档或返回标题替换状态后，旧会话的事件不会再发；界面按新会话重置即可。
