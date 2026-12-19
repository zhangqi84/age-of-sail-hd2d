# 遗漏交互界面排查清单

2026-12-12　·　NewKoukai2　·　审计基线 `e00f59c2d`

用户以本次消息授权工作包，确认自舰队情报采用图 02 方案 B，其他界面采用图 03–27。图 28、29 是同一页面的手柄和小窗口状态。图号沿用评审图册。下文的调用点、行号和原表现均指改动前，便于对照同一提交复查。

## 交互差异台账（DEC-MODERNIZE）

|图号|实施位置|界面和交互变化|
|---|---|---|
|02、03、04、15、21、25、27–29|`game/ui/info_dossier_view.gd`、`game/ui/hd_dossier_pages.gd`、`game/ui/widgets/hd/hd_archive_sheet.gd`|自舰队用旗舰与提督像，六项数值不滚动。无船时只显示提督和原文。积载按船展示，空舱也可打开。主公以旗帜分国。战斗档案只读当前投影，作战一览按整行翻页。|
|05、06、11、23、24|`core/app/ledger_spec.gd`、`game/ui/hd_ledger_view.gd`、`game/ui/hd_ledger_detail.gd`|分栏对照发现物、商品与建议、物品与操作、行情、分货。发现物名单也接入女侍与收藏家，确认动作分别是讲述和报告。报价与建议保留原揭示步骤。随身物按槽位，港内和海战保留原入口。|
|07、08|`game/ui/fleet/hd_duty_view.gd`、`core/flows/fleet/crew_assign_flow.gd`|岗位比例旁显示本船和人数。配给保留滑条、预设与微调。调整后回到同一行，退出保留已提交的数值。|
|09、10、16–20、26|`game/ui/hd_choice_view.gd`、`game/ui/hd_choice_rows.gd`|选船、选人、海上目标、国家、时段、修理、装备与各类动作采用图文行。剧情短回答并排，长回答纵排。匿名目标不按选项值反查人名，强制选择不显示返回。|
|12–14|`game/story/story_gallery.gd`、`game/ui/system_page.gd`、`game/ui/save/`、`game/ui/preferences_panel.gd`|回想先预览再重看，锁定项不展示情节。非港内存读档与设置使用纸面、页签、设备提示和固定操作区。保留覆盖确认与结局跳过。|
|22|`game/interaction/game_interaction.gd`、`game/ui/hd_confirm_layout.gd`、`game/ui/facility/confirm_card_view.gd`|无专用卡的业务问句进入纸面确认卡，默认选否。已有卡、战斗拦截、系统确认、未绑定文案的阻断继续按原契约处理。|

通用纸面通过 `GameUi` 与 `A3Screens` 分发。可取消页保留返回手段，底边 `HdKeyHints` 随输入设备切换。新增文案同时维护简繁体，打包需同步 `content/text/ui/`。本批未改数值公式、奖励、资格判定或存档结构。P3 表记录保留的专屏和条件性回退，不能据此认定所有回退代码均已删除。

### RC38 按压反馈与并列菜单（2026-12-13，基线 `11042ed1f`）

左键或触屏按住整行时，按钮图文立即下沉并压暗，布局和命中区保持不动。松开确认，拖滚或取消时复原。原生按钮通过 `MenuPress` 接入，整行滚动列表由 `FrameScrollController` 在取得指针时接入。右键仍在按下时返回，键盘和手柄仍操作当前栏。

|并列界面|直接改选|保留的约束|
|---|---|---|
|港内、海上主命令与子菜单|点击露出的其他主命令，按原路径退出当前子流程并重新分派命令。|遮挡区、确认框、必答项和输入姓名期间不直切。|
|设施数量或名单、港内叶子面板、海上委任选港|父栏保留纸面和可见行。点击另一行先取消子层，再校验重开的父菜单和选项值。|不提交未确认的数字或目的港。流程转入对白、退出受阻或目标禁用时停止。|
|人事任命|选人时可换船、换岗位，也可从左栏换业务。|原流程仍检查主角是否指挥活动船。|
|随身物、发现物、积载建议、行情、登陆分货|从左栏改选其他卡片或条目，右栏跟随新选择。|不触发旧物品动作，不提前揭示未查询的数据，不撤销已完成的分货。|

留影改用 `HdMenuSnapshot`，只复制纸面、标题和可见行，避免每次选项确认时同步读回整屏。首开菜单的存档缩略图仍由 `SaveThumbnail` 管理。回归入口见 `test_menu_response.gd`、`test_menu_sidebar_switch.gd`、`test_rc411_guard_counts.gd` 和各专屏用例。

### RC38 城市取景和海上航迹（2026-12-13）

用户确认开关菜单、设置时保持街景原位。取消 A2 命令列开关时把主角移到画面左侧四分之一处的取景偏移。城市镜头限位只计常驻控件，地图边缘也不随临时命令列、按键提示条重排。名签和对白仍按实际可见控件避让。正常行走跟随和王宫区域的拉远、前移保留。RC39 复测补充修复 `RCW-0265`（`DEC-CITY-SIDEMENU-STAY`）：移除 `CityWalkFlow` 沿用 DOS 寄存器 `DI` 在关闭侧栏子菜单后自动多走一步的旧逻辑，并在城内展开主栏与直开侧栏菜单时同步清停点地路径与按住方向，确保走动停步或行进途中开关、直切菜单时均不继续移动或误进门。

海上视图重新进入或船的显示位置单次位移超过两格时，海面从新位置记录尾波。判定沿用旗舰平滑移动的两格上限，比较相邻两次船位更新，连续行驶的累计距离不触发清空。航行坐标、时间和自动航行路线均不变。

### 玩家反馈第 1 批：分栏点击锁定与海港地图快捷键（2026-12-15，基线 `cd8cbdc07`）

- **分栏／选人／商品选择点击锁定**：交易柜台（`TradeDeskView`）、分栏账册与行情表（`HdLedgerView`）、选人／选船／委托名单（`HdPickList`）、选主角（`HeroSelectView`）、选材工作台（`MaterialPickerView`）、战利品分配（`LootDeskView`）及积载工作台（`FleetCargoBoard`）均取消鼠标悬停自动切换已锁定项目，改为悬停仅高亮预览、点击锁定目标、键盘／手柄方向键照常移动；同时在交易柜台与分栏行情表中保留鼠标滚轮位置，不再因悬停或点击下方条目跳滚回顶或清空已确认行情。普通单列命令菜单悬停跟随不变。
- **海港地图快捷键与首进说明透出**：新增可改绑动作 `app_harbor_map`（默认 `M` 键，归入按键设置「移动」组），港内自由行走时按 `M` 直接打开／关闭海港地图（海上及菜单占用时忽略）；首次进城操作说明卡（`CityGuide`）同步新增动态键位说明行（`ui:city_guide.harbor_map`）。
- **两项阻断缺陷同步关闭**：修复积载工作台留有余货按「完成」时丢弃确认卡（`ConfirmCardView`）被压在积载面板之下且退出后面板残留问题；修复王宫（及设施）内触发剧情事件（`story.event_started`）时正文框残留设施透明主题（`StyleBoxEmpty`）导致浅字浮在明亮背景上的低对比问题。

### 玩家反馈第 2 批：港内移动手感、门洞热区与高亮立体选点箭头（2026-12-15，基线 `50d5b9849`）

- **默认跑步＋1.8 倍提速＋贴墙顺滑滑行（`DEC-CITY-RUN-18X`）**：偏好 `city_default_run`（`AppSettings` v12）与 `TravelInput.default_run` 默认开启；城内跑速提至 `6.0` 格/秒、慢走 `2.4` 格/秒（按住 Shift／RT 慢走）；`MoveBody._wall_slide()` 消除八向贴墙斜走法向投影掉速。
- **NPC 1×1 碰撞与门前 2 格禁入（`DEC-CITY-ACTOR-1X1-DOOR-CLEARANCE`）**：`CityActorRules.occupant()` 缩为 1×1 精格碰撞消除街道空气墙，`clear_door_zones()` 与 `update()`（含夜间零随机重置与跨拂晓转昼）禁止漫步路人进入任何有效建筑门 2 格以内，`clear_hero_overlap()` 在城内读档恢复后确定性避开与主角同格的漫步路人。
- **建筑门统一门洞内热区与 NPC 步态平滑（`DEC-CITY-DOOR-HITBOX-TIGHT`）**：`Hd2dCityClick` 取消 4 格大半径吸附，改为镜头射线与门洞竖直平面（±0.9m × 2.5m）及门槛地面条带精确求交，消除透视偏轴偏移，悬停描边与点击一致；`Hd2dCityStroll` 收紧停步宽限至 0.25s、离城重进清空旧队列，并在连续行走下即使 `anim_speed=0` 仍保持路人流畅步态。
- **实心高亮立体选点三角箭头（`#3a`）**：`MenuSelectionStyle.draw_beveled_triangle()` 统一提供带投影、上亮下暗双斜面、高光棱线与深棕描边的立体金三角，接入登陆表、补水表与海上遭遇卡，并加深海上菜单折叠箭头对比度。

### 玩家反馈第 3 批：舰队指令树拆分、水手比例联动滑条与固定市场对白框（2026-12-15，基线 `ab4ac0e81`）

- **港内／海上统一拆分「人事」与「舰队」（`DEC-FLEET-MENU-SPLIT`）**：`GameHud` 主命令列港内扩为 6 项（情报／人事／舰队／指令／随身物／系统），海上扩为 5 项＋停船/出航（情报／人事／舰队／指令／航海）；新增 `FleetMenuFlow`（`city.sidebar.fleet` / `sea.fleet`）收拢队形变更、水手编组、水手比例、积载分配、舰船销毁五项，`OrganizationMenuFlow`（`menu27`）收敛为船长变更与人事变更两项，`CommandMenuFlow`（`menu28`）移除队形变更并保持其余选项值不变；`HdSubPanel`、`SeaSubPanel` 与 `UiSkinHd` 同步接入纸面样式与图标。新增可改绑动作 `app_fleet`（默认 `F` 键，港内／海上直达舰队菜单，同步写入改键页与帮助页），海上主命令列同步支持手柄 `LT` 展开／收起、根子菜单按 `←` 返回命令列及方向键／摇杆上下切项（含舰队与停船/出航）。
- **水手比例三岗位联动滑条（`DEC-CREW-RATIO-SLIDER`）**：`HdDutyView`（`fleet.crew.ratio`）与 `CrewAssignView`（`pub.crew.assign` 右卡）均为驾驶／瞭望／甲板接入横向联动滑条；拖动或点击时经纯整数 `CrewRules.preview_set_ratio` / `set_ratio` 按原版顺位补差保持三项和恒为 100%，松手一次提交并沿用 `panel_polled` 等待态语义；保留全部加减微调钮（热区严格分离）与键盘/手柄操作。
- **交易柜台右侧固定大字号对白框（`DEC-MARKET-DIALOG-FIXED`）**：新增 `TradeDeskDialog` 在 `TradeDeskView` 店员立绘正下方提供固定位置的独立羊皮纸对白框与独立名牌（`30 pt` 自动换行深墨字＋可滚动长文容器，拒因醒目红字，超长人名自适应缩字＋悬浮提示），统一承载市场买卖、还价与道具店的店员台词；道具卖出页次操作按钮下移至底栏三键排布，买卖区的“成交后剩余空舱”与道具说明不再被对白或按钮遮挡。

## 依据与边界

- 以 `docs/art/ui-hd-spec.md` §1.1 和 A0 组件为基础，参照 A2 城市 06、09、12、14、16 与海上 05、06，A3 信息卡、名单、柜台与人事板，A4 标题、主角选择和帮助页。海战指令和系统级确认保留深底金线。
- 在 `core/`、`game/ui/` 逐个核对 126 个带接收者的 UI choose 调用点，含流程转发和条件回退，另列 3 个同名内部调用。按入口核对 `game/interaction/`、战斗视图，补查 `game/` 下 454 个脚本与 7 个场景的文件清单，筛出 151 个含面板、控件、提示等特征的脚本追查。附录一的序号对应源文件与行号，附录二列出相邻输入接口。
- 用户提供的自舰队截图是当前画面的直接证据。其他判断主要来自分发条件、布局和可见内容的静态检查。运行期剧情 ID、宿主切换、缺素材、超长文本和设备组合还需实机核对。没有把每个调用计为一张独立漏网画面，也没有逐一实机打开所有分支。
- **优先级**　P1 明确退回通用信息窗、普通列表或关键信息被挤进对白。P2 有纸面或局部设计，主体和数据仍缺层次，或入口之间差异明显。P3 条件性路径、已有定稿和交互边界，先复核。以下按建议顺序列出，图号与本批实施位置对应。

## 自舰队情报

|图号|取舍|
|---|---|
|02 旗舰版 B · 已选|上半部以旗舰和提督肖像识别整支舰队，航海、战斗水平各一枚印记。下半部左列转向力、推进力、耐久力，右列水手总数、总砲门数、战斗力。六项同时可见。|
|01 肖像版 A|船图让位给较大的头像、罗盘暗纹和行距。图源不足或需要窄版时可采用。|
|25 无船|保留提督名与原提示，不虚构船只和零值。|
|28 手柄 / 29 小窗大字|1920×1080 手柄与 1280×720、150% 目标下的鼠标示意。小窗先缩图和留白，保留字号、纸面按钮和下沿提示空间。|

入口为 `core/flows/fleet/info_menu_flow.gd:209–210,267–272`。基线 `game/ui/info_dossier_view.gd:75–86` 只接管人物、舰船、主公与势力板相关内容，舰队 ID 留给通用 InfoWindow。截图里有行被滚框藏住，底部通用选择提示也与只读任务不符。建议在档案视图按 ID 增加独立版式，避免影响可调节型信息窗。

`core/flows/fleet/information_projection.gd:391–443` 原先给出标题、称呼、两级别和三组双值文本，空舰队另走 empty。本次补充只读的提督与旗舰资源标识、分栏值，复用原计算与本地化。肖像按实际角色解析，船图按现役旗舰解析，缺图降级。不能把示例人名和船型写死、拆译文猜数值或展示敌方未揭示数据。

## 按入口复核

### P1 · 优先改的查询窗、名单与操作

|入口|附录一序号或代码|原表现|建议与图号|
|---|---|---|---|
|港内／海上 → 情报 → 自舰队|81、87|通用只读滚框，底部操作文字未体现只读。|02，另看 25、28、29。|
|情报 → 积载情报 → 船只 → 货单|86、87，`information_projection.gd:302`|船名与货单各走一层，货单落回 InfoWindow。|09 → 03，船图与货单并排，保留空舱状态。|
|情报 → 发现物名单 → 详情|84、85，`game/ui/hud/sea_landing_view.gd:13,208`|登陆与女侍入口有图，fleet.information.discovery 未命中这两个 ID。|05，复用已有发现物图片和说明，未解锁内容不提前显示。|
|情报 → 积载一览 → 商品建议|82、83|先选文字货品，再进通用建议窗，物品和发言人脱节。|06，货物图标与数量留在左边，确认选择后再显示建议。|
|海上 → 情报 → 人物／舰船名单|86|海上子层不在 SeaSubPanel 纸面名单内，正文主要是姓名或船名。港内同层按 P2。|10、09，接回已有的人物／舰船档案。|
|海上 → 航海 → 随身物 → 操作|109、110，`game/ui/hud/item_bag_view.gd:73–94`|港内专用背包限定阶段，海上仍走 ItemPicker。|11，把既有物件大图和动作带到海上，保留不能装备等状态。|
|海上 → 航海 → 功能|7|根层纸面，下一层为普通选项，锚定布局可能隐藏提示与返回。|17，沿用图标菜单，运行期追加入口须一并保留。|
|海上 → 人事／指令 → 选船和调整水手比例|71、77、96|选船受宿主影响，比例窗已有加减，却仍借用通用信息窗并隐藏原提示。|09、07，选定船常驻，按岗位同列显示比例、人数和加减。销毁选船单独保留风险提示。|
|海上 → 攻击／交涉／侦察 → 目标，或测量 → 人物|111、117、119、122|目标进入普通文字名单。侦察结果另有专屏。|10，允许时用肖像、旗帜、船影，未知对象保持匿名。|
|海上主动攻击 → 人物资料|118|sea.attack.person 未派给档案页。|21，复用人物模板，保留原字段和可见范围。|
|登陆 → 修理 → 选船／选部位|115、116|两个普通菜单串接，第二步缺少目标船线索。|09、19，保留船只缩略图与名称。|
|登陆 → 村落 → 掠夺后分货|123、124，`core/flows/world/landing_flow.gd:214`|逐层选船、货、数量，难比较船上与待分配资源。|24，沿用分配板的分栏设计，实际入口新增的是粮食，数量边界不变。|
|海战 → 情报 → 根菜单／我方人物、舰船名单|13–15|不在海战信号和命令的专用视图中，七项入口与后续名单仍按普通菜单排。|18 → 10、09，保留禁用状态和焦点。|
|海战 → 情报 → 舰队／人物／提督／舰船详情|18，`core/flows/combat/information_flow.gd:151–173,230–245`|通用档案 ID 与舰队侧不同，多个分支落回 InfoWindow。地图点敌船例外。|02、21、27，独立映射字段，敌方资料以战斗投影为限。|
|海战 → 情报 → 作战一览|17|只读 TableMenuSpec 经 ListPanel 展示，状态与船名层次弱。|15，固定序号与船名，按原状态分列，短行不补假数据。|
|交易所 → 行情 → 类别|50，`core/flows/economy/market/rate_flow.gd:29,43,56`|价格表被拼进对白，类别和价格分散。|23，类别、商品、卖价、买价同屏对齐，保留缺报价、分页与确认时机。|
|标题 → 回想|独立入口 `game/story/story_gallery.gd:104–158`、`game/ui/game_ui_coordinator.gd:109,210`|分组文字按钮、未解锁问号和末尾返回都在滚动内容里。|12，章节场景图和已解锁预览，封蜡遮住未知内容，返回固定。|

### P2 · 有外框，但内容仍需设计

|入口|序号或代码|原表现|建议与图号|
|---|---|---|---|
|情报 → 主公|87，`game/ui/info_dossier_view.gd:183,268`|已有纸面，金钱、名声与六国关系主要靠两列文字区别。|04，钱币、名声印记、旗帜对齐关系文字与数值。|
|港内 → 情报 → 人物、舰船、商品、发现物名单|82、84、86|已有纸面叶子菜单，名单内容仍多为文字。|10、09、06、05，保留左侧邻接位置。|
|港内人事选船，与销毁选船|71、96，`game/ui/widgets/hd/hd_sub_panel.gd:261`|普通选船与带预览的销毁菜单有差别。|09，优先普通名单。已有预览卡的入口避免重复加大图。|
|指令／码头出航 → 粮食分配|95，`core/flows/economy/harbor_sail_flow.gd:23`|已有滑条、预设、微调，港内有纸面例外。其他宿主仍需核对底色与提示。|08，补水、粮识别和设备提示，保留 50%、100% 和 0–100 调节。|
|公会 → 国家情报，酒馆 → 调查国家／类别|30、93|国家资料卡和调查结果已专门设计，前置选择多用普通文字行。|20，国家配旗帜，类别按 17 用现有语义图标。|
|旅馆 → 休息到指定时刻|37|有已过时段的禁用原因，时刻主要以文字呈现。|26，时段小景、时间列和已过标记。|
|旅馆闲谈／酒馆会面 → 人物动作|35、58|人员名单已有专屏，进入动作菜单后要靠周围对白辨认对象。|10、16，能复用设施人物立绘时只补动作图标和标题。|
|酒馆 → 女侍 → 故事，收藏家 → 报告发现物|60、108|详情有图或有对白，选择层主要为文字。|05，已知发现物缩略图，保留报告资格。|
|制图师／收藏家 → 业务选择|106、107|通用动作菜单，宿主决定是否有设施外框。|17，按测绘、交付等动作组织，检查无设施情形。|
|造船厂／装备 → 炮种选择|79|选择层与其他图文选材、船首像名单有差距。|沿用 09 的选中行和已有船只预览，只列已有类别与价格。|
|剧情事件 → 分支与脚本菜单|103、104|动态 ID 和宿主改变外框，可能只剩选项文本。|16，短回答并排，长回答纵排，剧本强制答题不加取消。|
|游戏内问句 → 无专用卡分支|见下文及附录二|通用深色是非题缺少人物或业务上下文。|22，按已有 ConfirmCardSpec 模板，沿用原默认焦点和风险语义。|
|标题、海上、结局 → 存读档|5、6，`game/ui/save/hd_save_layout.gd:24–50,187,199`|港内已有纸面，其他阶段有头像、日期和专用页签，但仍用另一套底板并隐藏通用提示。|13，统一纸面和操作区，标题仅可读档，保留空槽及异常档处理。|
|标题／系统／海上 → 设置| `game/ui/preferences_panel.gd:122,184–192`、`game/ui/settings_rows.gd:250`|深色分组页，页脚可点击，但常驻键盘文字与其他设备不一致。|14，纸面页签、当前值和说明区，底边按设备切换。帮助与改键独立保留。|

### P3 · 建议保留或先复核的入口

|范围与代码|结论与复核点|
|---|---|
|港内系统、功能、情报、人事、指令，海上根菜单与委任目的港（1、2、76、81、88、101、102）|已有 A2 纸面和图标，不建议整组重画。港内当前委托图标存在空位，核对缺图降级。海上根菜单原定隐藏返回，另评估触摸关闭入口。|
|公会、旅馆、银行、教堂、王宫、酒馆、道具店、交易所、码头、造船厂等设施根层与已有图标子层（3、39、44、56、59、63、67）|检查图标缺失和过长名称。根层离开、设施对白与左下角提示由 FacilityChrome 统筹。酒馆博彩 53、55 的动作要连同牌桌、骰子状态一起看。|
|设施卡片、任务单、选材、补给、舱室、贸易、名单、船详情（附录 H）|A3 已提供信息层次。参考 `game/ui/facility/info_card_view.gd`、`game/ui/a3_screens.gd`。优先复用卡片和名单组件，不重复放标题与返回。|
|水手编组、酬金、队形、积载分配、人事变更（64、78、80、89–92、100）|已有工作板。核对 `game/ui/fleet/fleet_panel_shell.gd:69` 与各板的完成、撤销、返回语义。前四类无独立 HdKeyHints 声明，需按宿主检查。RosterBoard:35,167 已有可点提示条。|
|道具店和交易所买卖、战利品、造船分货旧分支（10、11、32、33、47、48、51、52、65）|常规 HD 走 TradeDesk、LootDesk 或舰队积载板。只在满足旧分支条件时核对名单样式，可共用 09、11、24。缺素材时的主角选择、分配水手、PromptPanel 同理。|
|海图、日志、地图、城市指引、通知、快捷轮盘、登陆与遭遇（26、61、97–99、112–114、120、121、126）|已有独立布局。海图与日志有独立操作位，`game/ui/map/map_panel.gd:123` 有关闭入口。村落／陆地根层明确不可取消。提示、事件对白、当前委托短讯按叙事内容保留，不要求每句对白加卡。|
|海战指令、信号、道具、敌舰队选择、地图点敌舰、遭遇战、战利品、单挑、教学、结局|保留专用 HUD 与美术。对照 `game/ui/combat/hd_battle_hud.gd:236,501`、`hd_battle_fleet_list.gd:280`、HdBattleHintStrip。命令和战斗内标签与查询档案分开评估。|
|标题、主角、出航、开篇、帮助和改键|按 A4 独立布局保留。帮助与改键分别核对 `game/ui/help/hd_help_page.gd`、`game/ui/hd_binding_page.gd`。恢复默认、覆盖存档、退出游戏保留系统确认模板。|
|移动端输入、通用提示回退| `game/platform/mobile_text_input.gd` 的确认取消浮层需做触屏实机核对。`game/ui/widgets/prompt_panel.gd:30` 是辅助显示，不单列为正常菜单。|

## 分发证据及交互检查

1. **先查拦截。** `game/interaction/game_interaction.gd:94,107,279–284` 和 `game/views/hd2d/battle/hd2d_battle_view.gd:595–606` 先处理战斗专用路径。敌舰队选择与点敌船详情见 `hd2d_battle_ship_detail.gd:22–24`。余下才到 `game/ui/game_ui.gd:228,567` 依序尝试 UiScreen 与 A3Screens。舱室还经过 `game/interaction/cabin_relay.gd:63`。
2. **再查通用控件。** GameUi:236 存档另排，:244 的 InfoPanelSpec 交给 `game/ui/widgets/info_window.gd:49`，:251 的 TableMenuSpec 交给 ItemPicker 或 ListPanel。:197–225、619 生成普通 Button 与 Label，通用返回已接 cancel，但外观、位置与底条不统一。表格排版再看 `game/ui/widgets/table_layout.gd:61`。普通菜单见 `game/ui/hd_menu_layout.gd:129–209`，不能把所有回退都描述为裸白字。
3. **按宿主区分。** `game/ui/game_ui_coordinator.gd:292–304` 设置锚点。港内普通叶子可套 HdSubPanel，表格另判，`game/ui/widgets/hd/hd_sub_panel.gd:32,153` 明列粮食分配。海上 `game/ui/hud/sea_sub_panel.gd:11–16,40` 只收五个根 ID 与委任目的港。其余海上叶子可能同时隐藏原返回和提示。设施内 `game/ui/facility/facility_chrome.gd:55,235,261` 提供纸面与共享操作区。行图标取决于 `game/ui/ui_skin_hd.gd:48–141,354`。
4. **提示与点击独立核对。** `game/ui/hud/game_hud.gd:604–625` 中，海上提示受菜单和地图选取状态控制。`game/ui/widgets/hd/hd_key_hints.gd:229` 与 `tests/game/test_rc354_mouse_back.gd` 限定 GameUi 下的返回命中。屏外 HUD 写有 Esc 不等于左键能点。水手比例与粮食分配进入 NO_HINT，两者有鼠标调节控件。可取消的新卡建议固定木框返回，HdKeyHints 用同一取消路径，避免一次点击退出两层。只读页仅提示收起和返回，强制选择按原契约隐藏返回。
5. **问句与数量要看调用实参。** 实际类型为 ConfirmCardSpec、TableMenuSpec、FleetNumberSpec 等。见 `game/interaction/game_interaction.gd:171–186,312,347`。携卡题先用专屏，未携卡的普通是非题可落入 `game/ui/hd_confirm_layout.gd:21–35`。优先复核水手编组（crew_assign_flow:75）、酒馆分配（crew_distribution_flow:63）、王宫（palace_grant_flow:155）、离港（harbor_departure_flow:106）、剧情／任务（story_native_flow:292、task_native_flow:161）、补水与分货（landing_supply_flow:20、world_cargo_flow:19）、收藏／制图（collector_flow:50、cartographer_flow:72）。战前与回合（pre_battle_flow:70、player_move_flow:46、player_turn_flow:35）先排除战斗视图接走的撤退 776 等问句。附录二包含已携卡的对照项。数量与姓名见 `game/ui/widgets/hd_number_input.gd`、`game/ui/widgets/hd/hd_name_card.gd`，编组和酬金可内嵌输入，不能由 SpinBox 的创建代码推断玩家一定看到默认框。

## 回归与复核

- `tests/game/test_fleet_dossier.gd` 通过 `GameUi.choose` 打开档案，覆盖 1280×720、1920×1080 各 100%、125%、150%，检查六项值、安全区、字号、提示条、点击、键盘与手柄事件。另测无船、空舱、翻页、残缺战斗资料、调节后焦点和业务确认。数据来源和只读性见 `tests/unit/fleet/test_summary_contracts.gd`。
- `tests/game/test_hd_choice_view.gd`、`tests/game/test_hd_ledger.gd`、`tests/flows/test_ledger_flow.gd` 分别核对名单身份、分栏选择和实际流程顺序。`tests/game/test_hd_market_ledger.gd` 在交易所宿主操作行情。回想、存读档、设置、配给另有对应回归。
- macOS 的 Godot 渲染核图采用示例会话、船只、库存与缩略图。未逐条实机触发全部剧情，Windows、实体手柄、移动触屏和扩展包极长文字仍需跨平台核对。

## 附录图例

T 通用信息／表格，M 普通菜单，A 调节型信息窗，C 港内或海上已有纸面的菜单，F 设施宿主，B 舰队工作板，S 存档专版，H 专用视图，R 条件性回退。混合入口以正文和最后一列为准。分发标签描述审计时的路径，优先级见正文。

## 附录一 · 逐调用点索引

行号以审计基线为准。同一调用可有多个菜单，组内 ID 按源文件和行号顺序对应。

|序|调用位置|路径|归类|分发与条件|
|---:|---|---|---|---|
|1|`core/app/city_side_menu_flow.gd:73`|港内系统|C|city.sidebar.options → HdSubPanel|
|2|`core/app/city_side_menu_flow.gd:120`|港内功能|C|city.sidebar.functions → HdSubPanel|
|3|`core/app/facility_menu_flow.gd:123`|进入设施|F|facility.* → FacilityChrome 根菜单|
|4|`core/app/new_game_flow.gd:18`|新游戏选主角|H|app.heroes → HeroSelectView，缺档案会回退|
|5|`core/app/save_entry_flow.gd:19`|存读档|S|SaveMenuSpec → HdSaveLayout|
|6|`core/app/save_entry_flow.gd:266`|结局留档|S|SaveMenuSpec → HdSaveLayout|
|7|`core/app/sea_options_flow.gd:20`|海上航海→功能|M|app.sea_options|
|8|`core/app/title_flow.gd:19`|标题|H|app.title → TitleMenu + HdTitleScreen|
|9|`core/app/ui_port.gd:133`|交互端口|转发|按上游 ID 判定，非独立画面|
|10|`core/flows/combat/battle_cargo_flow.gd:15`|战利品分配 → 选船|R|combat.cargo.ship / item，HD 常规走 LootDesk|
|11|`core/flows/combat/battle_cargo_flow.gd:53`|战利品分配 → 选货|R|combat.cargo.ship / item，HD 常规走 LootDesk|
|12|`core/flows/combat/battle_session.gd:77`|战斗会话|转发|按上游 ID 判定，非独立画面|
|13|`core/flows/combat/information_flow.gd:31`|海战情报 → 根菜单|M|combat.information|
|14|`core/flows/combat/information_flow.gd:64`|海战情报 → 人物名单|M|combat.information.people|
|15|`core/flows/combat/information_flow.gd:95`|海战情报 → 舰船名单|M|combat.information.ships|
|16|`core/flows/combat/information_flow.gd:131`|海战情报→选敌舰队|H|combat.information.fleets → Hd2dBattleFleets|
|17|`core/flows/combat/information_flow.gd:226`|海战情报→作战表|T|combat.information.operations → ListPanel|
|18|`core/flows/combat/information_flow.gd:245`|海战情报→详情|T|舰队、提督、人物、舰船走 InfoWindow，点敌船例外，见正文|
|19|`core/flows/combat/loot_desk_flow.gd:19`|战利品→俘获、分配、确认|H|LootDeskSpec → LootDeskView|
|20|`core/flows/combat/loot_desk_flow.gd:26`|战利品→俘获、分配、确认|H|LootDeskSpec → LootDeskView|
|21|`core/flows/combat/loot_desk_flow.gd:57`|战利品→俘获、分配、确认|H|LootDeskSpec → LootDeskView|
|22|`core/flows/combat/loot_desk_flow.gd:80`|战利品→俘获、分配、确认|H|LootDeskSpec → LootDeskView|
|23|`core/flows/combat/loot_desk_flow.gd:86`|战利品→俘获、分配、确认|H|LootDeskSpec → LootDeskView|
|24|`core/flows/combat/player_order_flow.gd:18`|海战 → 信号|H|combat.signal → BattleSignals|
|25|`core/flows/combat/player_order_flow.gd:48`|海战 → 命令|H|combat.orders → BattleOrders|
|26|`core/flows/combat/pre_battle_flow.gd:99`|海上遭遇|H|combat.encounter → SeaEncounterView|
|27|`core/flows/economy/facilities/facility_dialog.gd:50`|设施对白|转发|按上游 ID 判定，非独立画面|
|28|`core/flows/economy/facilities/fortune_card.gd:103`|占卜 → 签文|H|InfoCardSpec → InfoCardView|
|29|`core/flows/economy/facilities/fortune_mates_flow.gd:24`|占卜 → 伙伴|H|PickListSpec 或其子类 → HdPickList|
|30|`core/flows/economy/facilities/guild_country_info_flow.gd:16`|公会 → 国家选择|F|guild.country|
|31|`core/flows/economy/facilities/guild_country_info_flow.gd:34`|公会 → 国家资料|H|InfoCardSpec → InfoCardView|
|32|`core/flows/economy/facilities/item_shop_buy_flow.gd:24`|道具店 → 买入|R|item_shop.buy / sell，常规 HD 走 TradeDeskFlow|
|33|`core/flows/economy/facilities/item_shop_sell_flow.gd:31`|道具店 → 卖出|R|item_shop.buy / sell，常规 HD 走 TradeDeskFlow|
|34|`core/flows/economy/facilities/lodge_gossip_flow.gd:25`|旅馆 → 闲谈|H|PickListSpec 或其子类 → HdPickList|
|35|`core/flows/economy/facilities/lodge_gossip_flow.gd:118`|旅馆 → 人物动作|F|lodge.person.action|
|36|`core/flows/economy/facilities/lodge_port_info_flow.gd:16`|旅馆 → 港口资料|H|InfoCardSpec → InfoCardView|
|37|`core/flows/economy/facilities/lodge_rest_until_flow.gd:25`|旅馆 → 休息到指定时刻|F|lodge.rest_until|
|38|`core/flows/economy/facilities/palace_aid_card.gd:37`|王宫 → 援助|H|InfoCardSpec → InfoCardView|
|39|`core/flows/economy/facilities/palace_grant_flow.gd:61`|王宫 → 选项|F|palace.grant|
|40|`core/flows/economy/facilities/palace_grant_flow.gd:227`|王宫 → 势力|H|PowerBoardSpec → InfoDossierView，同屏消化 ports 页|
|41|`core/flows/economy/facilities/palace_grant_flow.gd:281`|王宫 → 势力所属港口|H|PowerBoardSpec → InfoDossierView，同屏消化 ports 页|
|42|`core/flows/economy/facilities/permit_certificate.gd:38`|许可证明|H|InfoCardSpec → InfoCardView|
|43|`core/flows/economy/harbor_dialog.gd:70`|码头对白|转发|按上游 ID 判定，非独立画面|
|44|`core/flows/economy/harbor_moor_flow.gd:31`|码头 → 寄泊|F|harbor.moor|
|45|`core/flows/economy/harbor_moor_flow.gd:123`|码头 → 寄泊选船|H|PickListSpec 或其子类 → HdPickList|
|46|`core/flows/economy/harbor_supply_flow.gd:31`|码头补给|H|SupplyTableSpec → SupplyTableView|
|47|`core/flows/economy/market/buy_flow.gd:34`|交易所 → 买入选商品|R|market.buy、sell 两级，HD 设施走 TradeDesk|
|48|`core/flows/economy/market/buy_flow.gd:84`|交易所 → 买入选船|R|market.buy、sell 两级，HD 设施走 TradeDesk|
|49|`core/flows/economy/market/buy_flow.gd:186`|交易与还价|H|TradeDeskSpec → TradeDeskView|
|50|`core/flows/economy/market/rate_flow.gd:29`|交易所行情|F|market.rate|
|51|`core/flows/economy/market/sell_flow.gd:24`|交易所 → 卖出选船|R|market.buy、sell 两级，HD 设施走 TradeDesk|
|52|`core/flows/economy/market/sell_flow.gd:63`|交易所 → 卖出选商品|R|market.buy、sell 两级，HD 设施走 TradeDesk|
|53|`core/flows/economy/pub/blackjack_flow.gd:46`|酒馆 → 纸牌动作|F|pub.blackjack.action|
|54|`core/flows/economy/pub/crew_distribution_flow.gd:77`|酒馆分配水手|H|CrewAssignSpec → CrewAssignView，缺条件转数量卡|
|55|`core/flows/economy/pub/dice_hand_flow.gd:51`|酒馆 → 保留骰子|F|pub.dice.hold|
|56|`core/flows/economy/pub/gamble_flow.gd:21`|酒馆 → 博彩|F|pub.gamble|
|57|`core/flows/economy/pub/meet_flow.gd:29`|酒馆 → 会面名单|H|PickListSpec 或其子类 → HdPickList|
|58|`core/flows/economy/pub/meet_flow.gd:108`|酒馆 → 会面动作|F|pub.person.action|
|59|`core/flows/economy/pub/waitress_flow.gd:45`|酒馆 → 女侍|F|pub.waitress|
|60|`core/flows/economy/pub/waitress_flow.gd:101`|酒馆 → 女侍故事|F|pub.waitress.story|
|61|`core/flows/economy/pub/waitress_flow.gd:109`|酒馆 → 女侍讲述|H|pub.waitress.discovery → SeaLandingView|
|62|`core/flows/economy/pub/waitress_flow.gd:132`|女侍赠礼|H|ItemMenuSpec → ItemBagView（港内）|
|63|`core/flows/economy/pub/waitress_flow.gd:217`|酒馆 → 女侍话题|F|pub.waitress.topic|
|64|`core/flows/economy/shipyard/cargo_allocate_flow.gd:37`|积载分配|H|CargoBoardSpec → FleetCargoBoard，顺序早于 HdPickList|
|65|`core/flows/economy/shipyard/cargo_allocate_flow.gd:210`|积载旧流程选货|R|shipyard.cargo.item，按工作台回包分支|
|66|`core/flows/economy/shipyard/new_flow.gd:92`|造船选材|H|MaterialPickSpec → MaterialPickerView|
|67|`core/flows/economy/shipyard/remodel_flow.gd:13`|造船厂 → 改造|F|shipyard.remodel|
|68|`core/flows/economy/shipyard/remodel_flow.gd:90`|改造 → 船首像|H|PickListSpec 或其子类 → HdPickList|
|69|`core/flows/economy/shipyard/shipyard_ui.gd:97`|造船详情|H|ShipDetailSpec → ShipDetailView|
|70|`core/flows/economy/shipyard/shipyard_ui.gd:151`|造船、酒馆与码头 → 选船卡|H|PickListSpec 或其子类 → HdPickList|
|71|`core/flows/economy/shipyard/shipyard_ui.gd:152`|舰队 → 水手比例选船|M|city.sidebar.crew_ratio.ship，港内 C，海上 M（原归人事，Batch 3 迁入舰队）|
|72|`core/flows/economy/trade_desk_flow.gd:38`|交易与还价|H|TradeDeskSpec → TradeDeskView（含右侧固定对白框 TradeDeskDialog）|
|73|`core/flows/economy/trade_desk_flow.gd:70`|交易与还价|H|TradeDeskSpec → TradeDeskView|
|74|`core/flows/economy/trade_desk_flow.gd:95`|交易与还价|H|TradeDeskSpec → TradeDeskView|
|75|`core/flows/economy/trade_desk_flow.gd:115`|交易与还价|H|TradeDeskSpec → TradeDeskView|
|76|`core/flows/fleet/command_menu_flow.gd:36`|指令|C|city.sidebar.menu28、sea.menu28（队形变更迁入舰队，余项值不变）|
|77|`core/flows/fleet/crew_assign_flow.gd:25`|舰队 → 水手比例|A|fleet.crew.ratio → HdDutyView（含三岗位联动滑条）|
|78|`core/flows/fleet/crew_assign_flow.gd:72`|舰队 → 水手编组|B|FleetCrewBoard|
|79|`core/flows/fleet/equip_flow.gd:32`|装备 → 炮种|F|fleet.cannon|
|80|`core/flows/fleet/formation_flow.gd:37`|舰队 → 队形|B|FleetFormationBoard|
|80b|`core/flows/fleet/fleet_menu_flow.gd:41`|舰队|C|city.sidebar.fleet → HdSubPanel、sea.fleet → SeaSubPanel（Batch 3 新增）|
|81|`core/flows/fleet/info_menu_flow.gd:40`|情报|C|fleet.information|
|82|`core/flows/fleet/info_menu_flow.gd:125`|情报 → 积载一览|M|fleet.information.goods，港内 C，海上 M|
|83|`core/flows/fleet/info_menu_flow.gd:159`|情报 → 商品建议|T|fleet.information.advice → InfoWindow|
|84|`core/flows/fleet/info_menu_flow.gd:189`|情报 → 发现物|M|fleet.information.discoveries，港内 C，海上 M|
|85|`core/flows/fleet/info_menu_flow.gd:200`|情报 → 发现物详情|T|fleet.information.discovery → InfoWindow|
|86|`core/flows/fleet/info_menu_flow.gd:240`|情报 → 人物或船只名单|M|fleet.information.people、ships，港内 C，海上 M|
|87|`core/flows/fleet/info_menu_flow.gd:272`|情报→详情|T / H|fleet.information.fleet、cargo → InfoWindow，person、ship、lord → InfoDossierView|
|88|`core/flows/fleet/organization_menu_flow.gd:35`|人事|C|city.sidebar.menu27、sea.menu27（仅船长变更、人事变更）|
|89|`core/flows/fleet/post_assign_flow.gd:38`|人事变更 → 职位|H|RosterPickSpec → RosterBoard|
|90|`core/flows/fleet/post_assign_flow.gd:55`|人事变更 → 人选|H|RosterPickSpec → RosterBoard|
|91|`core/flows/fleet/post_assign_flow.gd:92`|船长变更 → 船只|H|RosterPickSpec → RosterBoard|
|92|`core/flows/fleet/post_assign_flow.gd:120`|船长变更 → 人选|H|RosterPickSpec → RosterBoard|
|93|`core/flows/fleet/pub_investigation_flow.gd:68`|酒馆调查|F|pub.investigation.nation / class|
|94|`core/flows/fleet/pub_investigation_flow.gd:93`|酒馆 → 调查结果|H|InfoCardSpec → InfoCardView|
|95|`core/flows/fleet/ration_flow.gd:31`|指令或出航 → 粮食分配|A|city.sidebar.rations|
|96|`core/flows/fleet/scrap_ship_flow.gd:26`|舰队 → 销毁选船|M|city.sidebar.scrap.ship，港内 C，海上 M（原归人事，Batch 3 迁入舰队）|
|97|`core/flows/fleet/sea_chart_flow.gd:17`|航海图 → 全图|H|SeaChartView|
|98|`core/flows/fleet/sea_chart_flow.gd:27`|航海图 → 细图|H|SeaChartView|
|99|`core/flows/fleet/voyage_log_flow.gd:57`|航海日志|H|VoyageLogView|
|100|`core/flows/fleet/wage_set_flow.gd:41`|指令 → 酬金|B|FleetWageBoard|
|101|`core/flows/navigation/auto_pilot_flow.gd:61`|航海委任目的港|C|voyage.auto_port → SeaSubPanel|
|102|`core/flows/navigation/sea_menu_flow.gd:42`|航海|C|sea.29、sea.46|
|103|`core/flows/story/event_runner.gd:136`|剧情 → 选择分支|M|story.choice，按宿主阶段分流|
|104|`core/flows/story/story_native_flow.gd:187`|剧情 → 脚本菜单|M|ref.id，按宿主阶段分流|
|105|`core/flows/story/task_entry_flow.gd:25`|委托 → 名单|H|PickListSpec 或其子类 → HdPickList|
|106|`core/flows/world/cartographer_flow.gd:12`|制图师 → 业务|F|world.cartographer|
|107|`core/flows/world/collector_flow.gd:19`|收藏家 → 业务|F|world.collector|
|108|`core/flows/world/collector_flow.gd:77`|收藏家 → 报告发现物|F|world.discovery.report|
|109|`core/flows/world/item_use_flow.gd:32`|随身物 → 选道具|T|item.pick，海上 ItemPicker，港内和海战另判|
|110|`core/flows/world/item_use_flow.gd:53`|随身物 → 操作|T|item.action，海上 ItemPicker，港内和海战另判|
|111|`core/flows/world/item_use_flow.gd:306`|测量→选人|M|item.measure.person|
|112|`core/flows/world/landing_flow.gd:76`|登陆 → 村落或陆地|H|world.village、world.land 不可取消 → SeaLandingView|
|113|`core/flows/world/landing_flow.gd:153`|登陆 → 发现|H|world.discovery_card → SeaLandingView|
|114|`core/flows/world/landing_supply_flow.gd:41`|登陆 → 泉水补水选船|H|world.water.ship → SeaLandingView|
|115|`core/flows/world/landing_supply_flow.gd:69`|登陆 → 修理选船|M|world.repair.ship|
|116|`core/flows/world/landing_supply_flow.gd:94`|登陆 → 修理部位|M|world.repair.component|
|117|`core/flows/world/sea_attack_flow.gd:66`|海上 → 攻击选目标|M|sea.attack.target|
|118|`core/flows/world/sea_attack_flow.gd:88`|主动攻击→人物|T|sea.attack.person → InfoWindow|
|119|`core/flows/world/sea_negotiate_flow.gd:42`|海上 → 交涉选目标|M|voyage.negotiate.target|
|120|`core/flows/world/sea_scout_flow.gd:39`|侦察结果|H|voyage.scout.panel → SeaEncounterView|
|121|`core/flows/world/sea_scout_flow.gd:51`|侦察结果|H|voyage.scout.panel → SeaEncounterView|
|122|`core/flows/world/sea_scout_flow.gd:102`|海上 → 侦察选目标|M|voyage.scout.fleet|
|123|`core/flows/world/world_cargo_flow.gd:15`|登陆 → 分配选船|M|world.cargo.ship|
|124|`core/flows/world/world_cargo_flow.gd:49`|登陆 → 分配选货|M|world.cargo.item|
|125|`core/flows/world/world_dialog.gd:72`|世界对白|转发|按上游 ID 判定，非独立画面|
|126|`game/ui/hud/city_guide.gd:33`|城市 → 教学|H|InfoCardSpec → InfoCardView|

同名内部调用另计三处。`core/flows/fleet/pub_investigation_flow.gd:35,45` 经本文件 :68 转发。`core/app/interaction.gd:17` 的 app.options 为基类默认实现，实际 GameInteraction.open_settings 直接打开设置。排除 AI 决策、支援规则、注释和函数定义。

## 附录二 · 相邻输入接口

按调用位置列出直接与封装入口，行号不代表独立画面。卡片、数量及姓名分发见正文。

|文件|调用及行号|
|---|---|
|`core/app/city_side_menu_flow.gd`|confirm 137|
|`core/app/new_game_flow.gd`|confirm 33,69、input_name 45|
|`core/app/save_entry_flow.gd`|confirm 36,47,272|
|`core/app/sea_options_flow.gd`|confirm 40|
|`core/app/suspend_flow.gd`|confirm 92|
|`core/app/title_flow.gd`|confirm 41|
|`core/app/ui_port.gd`|confirm 169,200、input_number 235、input_name 255|
|`core/flows/combat/battle_cargo_flow.gd`|confirm_ref 26、input_number 64|
|`core/flows/combat/battle_session.gd`|confirm 89|
|`core/flows/combat/capture_flow.gd`|confirm_ref 48、input_name 108|
|`core/flows/combat/duel_challenge_flow.gd`|confirm_ref 29|
|`core/flows/combat/player_move_flow.gd`|confirm 46|
|`core/flows/combat/player_turn_flow.gd`|confirm 35|
|`core/flows/combat/pre_battle_flow.gd`|confirm 70|
|`core/flows/economy/bank/bank_flow.gd`|input_number 77|
|`core/flows/economy/facilities/church_donate_flow.gd`|input_number 18|
|`core/flows/economy/facilities/facility_dialog.gd`|confirm 45|
|`core/flows/economy/facilities/guild_country_info_flow.gd`|confirm 19|
|`core/flows/economy/facilities/item_shop_sell_flow.gd`|confirm 72|
|`core/flows/economy/facilities/lodge_gossip_flow.gd`|confirm 148|
|`core/flows/economy/facilities/palace_defect_flow.gd`|confirm 20|
|`core/flows/economy/facilities/palace_grant_flow.gd`|confirm 155,172|
|`core/flows/economy/facilities/palace_ship_flow.gd`|input_name 50|
|`core/flows/economy/harbor_departure_flow.gd`|confirm 106,118|
|`core/flows/economy/harbor_dialog.gd`|confirm 64|
|`core/flows/economy/harbor_moor_flow.gd`|confirm 96|
|`core/flows/economy/harbor_sail_flow.gd`|confirm 19|
|`core/flows/economy/harbor_supply_flow.gd`|input_number 69|
|`core/flows/economy/market/buy_flow.gd`|confirm 57、input_number 96,181|
|`core/flows/economy/market/invest_flow.gd`|input_number 59|
|`core/flows/economy/market/sell_flow.gd`|input_number 76|
|`core/flows/economy/pub/crew_distribution_flow.gd`|confirm 28,63、input_number 50|
|`core/flows/economy/pub/gamble_flow.gd`|input_number 33、confirm 44|
|`core/flows/economy/pub/meet_flow.gd`|confirm 240|
|`core/flows/economy/pub/pub_ui.gd`|confirm 13|
|`core/flows/economy/pub/recruit_crew_flow.gd`|confirm 32、input_number 63|
|`core/flows/economy/pub/treat_flow.gd`|input_number 45|
|`core/flows/economy/pub/waitress_flow.gd`|confirm 147|
|`core/flows/economy/shipyard/capacity_flow.gd`|confirm 20,44、input_number 26,35|
|`core/flows/economy/shipyard/cargo_allocate_flow.gd`|confirm 59、confirm_cancellable 63、input_number 228|
|`core/flows/economy/shipyard/delivery_flow.gd`|confirm 35|
|`core/flows/economy/shipyard/new_flow.gd`|confirm 101|
|`core/flows/economy/shipyard/purchase_gate.gd`|confirm 38,50|
|`core/flows/economy/shipyard/remodel_flow.gd`|confirm 96|
|`core/flows/economy/shipyard/repair_flow.gd`|confirm 78|
|`core/flows/economy/shipyard/sell_flow.gd`|confirm 72|
|`core/flows/economy/shipyard/shipyard_ui.gd`|confirm 49,264、input_number 297|
|`core/flows/economy/supply_port_rename_flow.gd`|input_name 13|
|`core/flows/fleet/crew_assign_flow.gd`|confirm 75、input_number 87|
|`core/flows/fleet/equip_flow.gd`|input_number 58、confirm 84|
|`core/flows/fleet/formation_flow.gd`|confirm_cancellable 54|
|`core/flows/fleet/rename_ship_flow.gd`|input_name 30|
|`core/flows/fleet/scrap_ship_flow.gd`|confirm 38|
|`core/flows/fleet/wage_set_flow.gd`|input_number 104|
|`core/flows/navigation/voyage_service.gd`|confirm 320|
|`core/flows/story/story_native_flow.gd`|confirm 292|
|`core/flows/story/task_native_flow.gd`|confirm 161|
|`core/flows/world/cartographer_flow.gd`|confirm 72|
|`core/flows/world/collector_flow.gd`|confirm 50|
|`core/flows/world/item_use_flow.gd`|confirm 240|
|`core/flows/world/landing_flow.gd`|ask 40,42,102,195、confirm_text 181|
|`core/flows/world/landing_supply_flow.gd`|confirm 20、number 57,103|
|`core/flows/world/sea_attack_flow.gd`|confirm 98,107|
|`core/flows/world/skill_teaching_flow.gd`|confirm 148|
|`core/flows/world/treasure_map_flow.gd`|confirm 34|
|`core/flows/world/world_cargo_flow.gd`|confirm 19、number 58|
|`core/flows/world/world_dialog.gd`|confirm 47,64、input_number 80|
