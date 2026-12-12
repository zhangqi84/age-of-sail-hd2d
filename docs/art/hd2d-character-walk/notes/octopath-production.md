# HD-2D 系列（歧路旅人等）场景行走精灵的制作规格与渲染处理

> 研究范围：Square Enix「HD-2D」系列（Octopath Traveler 2018、Octopath Traveler II 2023、Triangle Strategy、Live A Live 重制、Dragon Quest III HD-2D Remake）场景/大地图人物行走精灵的制作规格与渲染整合方式；并以 Sea of Stars、Eiyuden Chronicle 等非 HD-2D 像素游戏作对照。
> 资料标注：【开发者一手】= 开发者讲座、官方访谈；【粉丝/第三方】= 粉丝拆包、论坛分析、媒体转述。未找到可靠来源的数字一律写入「缺口」。

---

## 问题一：精灵制作规格（基础像素尺寸、方向数、帧数、帧时序、动画方式）

### 要点
Octopath Traveler 场景人物的基础像素尺寸是 **18×32**（儿童/成年男/壮汉各差几像素），动画外接矩形最大 **128×128**；原画只画**正面、背面、侧面三个方向**（侧面镜像推得四向），动画用 Photoshop Puppet Warp 批量变形再逐帧手修，运行时用 UE4 Paper Flipbook 播放。走/跑/待机的具体帧数与 fps 没有任何一手来源给出数字。

### 已引证的发现
- **基础尺寸 18×32**：CGWORLD 对《ゲームグラフィックス 2019》的摘录写明「キャラクターの基本サイズは18×32となっており」，儿童、成年男性、壮汉在宽高上各差几个像素；动画外接矩形「アニメーションの矩形範囲としては最大128×128」，打包进贴图时会裁掉透明边。【开发者一手（书籍摘录）】 — [CGWORLD: ゲームグラフィックス 2019 オクトパストラベラー](https://cgworld.jp/feature/201908-gg2019-oct.html)
- **对比 SFC～PS 时代常用 16×16 或 16×32**，文章指出现代高分辨率、无渗色的显示方式使同样的像素风格需要不同处理。 — [CGWORLD](https://cgworld.jp/feature/201908-gg2019-oct.html)
- **三方向基础姿势**：「各角色从三个方向的基础像素姿势出发」，Square Enix（角色设计 生島直樹）提供基础姿势像素图，Acquire 负责把姿势转成 Puppet Warp 数据。 — [CGWORLD](https://cgworld.jp/feature/201908-gg2019-oct.html)
- **动画制作流程**：基础姿势按主要关节拆成部件 → 用 Photoshop Puppet Warp 在基础素体上做动作姿势 → 把目标角色的部件图层替换上去，变形随之套用 → 结果粗糙，再逐张手修像素崩坏。 — [CGWORLD](https://cgworld.jp/feature/201908-gg2019-oct.html)；[Business 4Gamer UNREAL FEST EAST 2018 报道](https://business.4gamer.net/article/1810/18101801)
- **工作量**：Acquire 美术总监飯塚三華在 UFE2018 讲座称，由于 2D 精灵需要「角色模式数 × 所有方向数」的动画，正式版「モーションは1万点以上」。 — [Business 4Gamer](https://business.4gamer.net/article/1810/18101801)
- **每角色每职业约 365 张精灵，主角合计约 3.5 万张精灵**（主程序渡邊裕讲座）；AUTOMATON 报道口径为「每角色 350 张精灵 × 12 套职业」。 — [Business 4Gamer](https://business.4gamer.net/article/1810/18101801)；[AUTOMATON UFE2018 报道](https://automaton-media.com/devlog/report/20181023-78326)
- **否决骨骼动画**：早期考虑过 Spine 式「骨骼上贴精灵」的动画，因「画面印象像 PS1 初期」被否决，追求的是「SFC 后期」质感。 — [Business 4Gamer](https://business.4gamer.net/article/1810/18101801)
- **运行时格式**：UE4 4.18.1，角色用 Paper Flipbook；Flipbook 数据包含播放速率（fps）与每关键帧持续帧数（表明是**整帧保持的逐帧动画**，而非插值）；因 PaperSprite 大量加载造成内存碎片，团队把 Flipbook/Sprite 信息表化自管加载。 — [Docswell 讲座原稿](https://www.docswell.com/s/EpicGamesJapan/KXPWY5-UE4_UFE2018_ACQUIRE_OCTOPATHTRAVELER)（第 2、105–117 页）
- **Triangle Strategy 的方向数**：像素美术森本志津佳称，因镜头会旋转，一开始画了无服装素体的 **8 方向**并在 Photoshop 里转着检查；但因工期，**8 方向完整图只给了 Serenoa、Roland、Frederica、Benedict 四人**，其余角色方向更少。基础姿势先画一套，再给各角色「从上面画衣服」；大部分动画外包。 — [Nintendo DREAM WEB 森本访谈](https://www.ndw.jp/trianglestrategy_pixelart-interview)
- **Triangle Strategy 配色规则**：轮廓线最暗色不用纯黑而用 RGB(24,24,24)；暗部用近黑的灰；因 3D 光照会打在精灵上，白色要压灰以免过曝。原始像素图自身仍画好明暗。 — [NDW](https://www.ndw.jp/trianglestrategy_pixelart-interview)
- **Octopath II 把角色画得更高**（头身比更小），导演宮内継介：只提高背景分辨率会让角色显得怪，且需要表达剧情情绪；主要原因是战斗——前作复用动画，本作每个技能都有独立动画，于是整体拔高身高。 — [Nintendo Everything 转译 Famitsu 访谈](https://nintendoeverything.com/octopath-traveler-ii-devs-on-the-games-evolved-use-of-hd-2d-and-more/)；[Unreal Engine 开发者访谈 OT2](https://www.unrealengine.com/en-US/developer-interviews/octopath-traveler-ii-builds-a-bigger-bolder-world-in-its-stunning-hd-2d-style)
- **Dragon Quest III HD-2D**：粉丝观看先行试玩视频后指出，本作人物**只有 4 方向行走图，没有斜向行走图**（对比 PS 版 DQ7/DQ4、DS 天空系列主角有 8 方向）。【粉丝观察】 — [note: HD-2D版DQ3先行プレイ動画感想](https://note.com/komichi_akari/n/n8509f778d929)；另有攻略站称地图斜向变多、手柄可 360° 行走【第三方】 — [tech.naturalmindo](https://tech.naturalmindo.com/game_dq3_hd2d_sale)
- 制作人早坂将昭：各 HD-2D 作品「角色头身比、像素颗粒大小都不同」，DQ3 的像素颗粒大小曾与堀井雄二逐项商量。 — [PlayStation.Blog 早坂访谈](https://blog.ja.playstation.com/2024/11/08/20241108-dq3)
- **第三方拆包资料**：The Spriters Resource 收录 Octopath Traveler 241 份资产（八主角各 12 职业 + NPC/Boss），拆包者说明用 quickbms + UEViewer 从 .uasset 导出 PNG；Octopath Traveler II 收录 105 份。页面未列出单格尺寸。【粉丝】 — [TSR Octopath Traveler](https://www.spriters-resource.com/nintendo_switch/octopathtraveler/)；[TSR Octopath Traveler II](https://www.spriters-resource.com/nintendo_switch/octopathtravelerii)
- 网上流传「Octopath 用 32×48 精灵」的说法来自一个自动生成的问答页，与 CGWORLD 的 18×32 冲突，应视为不可靠。 — [facebook fb-answers（不可靠）](https://www.facebook.com/fb-answers/octopath-traveler-sprite-size)；相反证据 [CGWORLD](https://cgworld.jp/feature/201908-gg2019-oct.html)

### 推论
- 18×32 的「基础尺寸」应理解为站立正面姿势的身体占位；128×128 的动画矩形说明挥武器、披风等大幅动作会远超身体框，制作时应按「身体 ~18×32、动画画布 128×128」两级设定。
- 三方向原画 + 镜像侧面 = 4 向显示，是 OT1 场景行走的方向规格；OT 的脸部像素密度在 OT2 保持一致而身高增加，意味着 OT2 的身体像素高度应高于 32（具体数值未见来源）。
- Paper Flipbook 以「每关键帧持续 N 帧」描述时序，可推断 OT 的走路是整像素、整帧保持的逐帧动画（无亚像素插值、无骨骼），这正是「SFC 后期质感」的来源。
- 8 方向只给四名主角（Triangle Strategy）与 DQ3 仍用 4 方向，说明即便到 2024 年，HD-2D 系列也没有把 8 方向当作标准；在固定镜头的场景行走中 4 方向够用。

### 缺口
- 没有任何一手来源给出 OT/OT2/TS/LAL/DQ3 场景行走周期的帧数、fps 或每帧保持时长；要得到数字只能自行测量 Spriters Resource 的拆包表或抓帧。
- 没有来源说明走/跑/待机是否各有独立循环，或待机是否有呼吸、披风等次级动作。
- OT2 角色的具体像素高度未公开；《ゲームグラフィックス 2019》全书内容无法在线获取。
- Live A Live 重制的人物精灵尺寸/方向数未见公开数字。

---

## 问题二：在 Unreal Engine 中的渲染整合（放置方式、镜头、光照、阴影、后处理）

### 要点
HD-2D 的精灵是 UE4 Paper Flipbook 2D 精灵置于 3D 关卡中，**接受动态光照与投影**；镜头是**透视投影但视角收窄**、模拟移轴镜头的俯视；靠「点光源打出角色影子」、室外 DirectionalLight 投影、室内圆形贴花假影来制造接地感；后处理全部使用 UE4 PostProcessVolume 标配项目（色彩分级、Bloom、散景 DoF、镜头光晕、Ambient Cubemap、暗角、色散）。

### 已引证的发现
- **早期方针（Maya 原型阶段即定）**：「给像素贴图套用 Normal 与 Specular，做影子动态变化的丰富光照」+「用类似移轴镜头的视角与 DoF 等后处理做出微缩模型感」。 — [Business 4Gamer](https://business.4gamer.net/article/1810/18101801)；[Docswell 第 10 页](https://www.docswell.com/s/EpicGamesJapan/KXPWY5-UE4_UFE2018_ACQUIRE_OCTOPATHTRAVELER)
- **原型中的动态光**：角色持有动态光源，实时光照与投影，墙面像素贴图随光照变化。 — [Business 4Gamer](https://business.4gamer.net/article/1810/18101801)
- **镜头**：原型按普通 3D 游戏设置视角，对比无透视的 2D 游戏觉得「画角太宽」，于是**收窄 FOV、让透视更平缓**；为避免平坦地形只拍到天空，关卡做成**后高前低的阶梯状**。 — [Business 4Gamer](https://business.4gamer.net/article/1810/18101801)
- OT 系列行走时**镜头固定**（不随玩家旋转），设计目标是把想去的地方留在同一屏内。 — [Unreal Engine 开发者访谈 OT2](https://www.unrealengine.com/en-US/developer-interviews/octopath-traveler-ii-builds-a-bigger-bolder-world-in-its-stunning-hd-2d-style)
- **Live A Live 的镜头说明**：采用透视投影，广角会使两侧变形，所以用**视角很窄的望远设定**拍摄；向纵深移动的场景中，低机位会压扁纵深，需在「能看到远处」和「好移动」之间找角度。 — [GameMakers: ライブアライブ UNREAL FEST WEST ’22 讲座报道](https://gamemakers.jp/article/2023_02_21_30973)
- **战斗镜头**：OT1 战斗平时不是正对，而是略斜且持续轻微摇晃；Boost 时脚下灯光亮起，此时关闭地图的太阳光（也为减负），并在关卡放置**战斗专用点光源**以表现动态影子变化。 — [Docswell 第 71–72 页](https://www.docswell.com/s/EpicGamesJapan/KXPWY5-UE4_UFE2018_ACQUIRE_OCTOPATHTRAVELER)
- **点光源造影**：Acquire 美术总监 Mika Iizuka：战斗一开始只加普通特效「不够好」，于是「同时加入点光源……光能在环境上投出角色的影子」。 — [Unreal Engine Spotlight: Octopath Traveler](https://www.unrealengine.com/en-US/spotlights/octopath-traveler-s-hd-2d-art-style-and-story-make-for-a-jrpg-dream-come-true)
- **Live A Live 的阴影方案**：室外用 **DirectionalLight 让像素精灵投影**；室内没有 DirectionalLight 时精灵没影子，考虑负载后**用贴花（Decal）画圆形假影**来制造接地感，并做成每张地图可调浓淡。 — [GameMakers](https://gamemakers.jp/article/2023_02_21_30973)
- **Live A Live 战斗中怪物的影子**：实现方式是「在 Actor 内再放一张同样的像素图平躺在地上」，并把影子覆盖的格子也算作攻击有效范围。 — [GameMakers](https://gamemakers.jp/article/2023_02_21_30973)
- **精灵受光比例**：Live A Live 中像素精灵「受光照」是 HD-2D 的特征，但洞穴等暗图会让角色太暗；于是把**精灵的自发光（Emissive）与受光成分的比例**做成公共值，按地图调亮度。 — [GameMakers](https://gamemakers.jp/article/2023_02_21_30973)
- **Live A Live Boss 轮廓线**：在主像素图后面叠两张放大的像素图来做轮廓强调；Boss 光环用贴花补密度。 — [GameMakers](https://gamemakers.jp/article/2023_02_21_30973)
- **OT1 后处理清单**：全部用 UE4 PostProcessVolume：ColorGrading、Bloom、Depth of Field（Bokeh 玉ボケ）、Lens Flares、Ambient Cubemap、Vignette；部分参数可在游戏选项中调，部分按地图调。讲座展示「仅 BaseColor → +光照 → +后处理」对比，称「后处理是画面的关键」。 — [Docswell 第 45–52 页](https://www.docswell.com/s/EpicGamesJapan/KXPWY5-UE4_UFE2018_ACQUIRE_OCTOPATHTRAVELER)；[Business 4Gamer](https://business.4gamer.net/article/1810/18101801)
- 镜头光晕阈值设得极高，只在水面、夕阳等位置放强点光或高自发光材质来触发；战斗中 DoF 随镜头演出动态变化，BREAK 时加色散（Chromatic Aberration）。 — [Business 4Gamer](https://business.4gamer.net/article/1810/18101801)
- **原型到正式版的 DoF 取向转变**：原型「像素清晰可见、景深深、远近都清楚」，试玩者反馈「像上一代」；正式版改为强调空气感与纵深的 DoF、华丽特效，追求「被回忆美化过的次世代画面」。 — [Business 4Gamer](https://business.4gamer.net/article/1810/18101801)
- **遮挡处理**：角色前方的物体用 ScreenPosition 做圆形 Alpha 挖洞，并留 UV 偏移参数由程序跟随角色（镜头锁定在地图边缘时角色离开屏幕中心）。 — [Docswell 第 35–36 页](https://www.docswell.com/s/EpicGamesJapan/KXPWY5-UE4_UFE2018_ACQUIRE_OCTOPATHTRAVELER)；Live A Live 则试过圆形挖洞「与画风不合」，改为把遮挡背景整体淡出，用 UE Layers 管理分组。 — [GameMakers](https://gamemakers.jp/article/2023_02_21_30973)
- **像素贴图不随物体旋转**：「World UV」用 WorldPositionOffset 做 Z 向投影式 UV，防止像素斜置并弱化拼缝。 — [Docswell 第 32 页](https://www.docswell.com/s/EpicGamesJapan/KXPWY5-UE4_UFE2018_ACQUIRE_OCTOPATHTRAVELER)
- **Live A Live 渲染管线**：先用延迟渲染（G-Buffer 便于尝试表现），后期为优化切换到移动前向渲染并重做外观；关掉 FXAA 后背景质量不可接受故保留；Screen Percentage 降 7% 能省 5 ms 但像素画质下降明显，坚持 100%。 — [GameMakers](https://gamemakers.jp/article/2023_02_21_30973)
- **粉丝技术分析（非官方）**：Unity 论坛开发者指出，若把精灵绕 X 轴倾斜去 billboard 朝向镜头，投影角度会与 3D 物体不一致，而 Octopath 画面中没有这个问题；其后用自定义投影矩阵让所有竖直面正对镜头来绕过。 — [Unity Discussions](https://discussions.unity.com/t/how-do-games-like-octopath-traveler-handle-the-angle-of-shadows-and-is-this-even-possible-in-unity-urp/246459)；r/gamedev 评论把 HD-2D 概括为「3D 空间中朝向主镜头的精灵四边形」+ 把写实 3D 的 Bloom、DoF、光照套到 2D 上。 — [r/gamedev](https://www.reddit.com/r/gamedev/comments/11sd429/whats_the_science_behing_octopath_graphics_i)

### 推论
- 从「Live A Live 室外用 DirectionalLight 让精灵投影」「OT 战斗点光源让角色投影到环境」可推断：HD-2D 精灵是**可投影、可受光的四边形**，不是纯 Unlit 贴图；接地感来自真实投影 + 必要时的圆形贴花假影。
- 结合 Unity 论坛的观察（Octopath 阴影角度与 3D 物体一致）与 OT 行走镜头固定，可推断 OT 场景中的精灵更可能是**竖直放置的四边形**（固定俯仰角下无需逐帧 billboard），但没有官方证实。
- 「Normal/Specular 套到像素贴图」在讲座中针对的是环境像素贴图；精灵本身是否带法线贴图没有任何来源确认。
- 既然精灵会被场景光压暗，Live A Live 的「Emissive 与受光比例」就是让像素色彩不糊、同时又能接受色温与影子的关键开关，可直接套用。

### 缺口
- 没有任何官方数字说明镜头俯仰角、FOV 度数或与角色的距离；只有「比普通 3D 窄」「望远设定」等定性描述。
- 精灵是否带法线贴图、是否有边缘光/背光、OT2 的「角色光」实现细节均未找到来源。
- OT 场景（非战斗）中的角色影子具体用 DirectionalLight 还是其他方式，讲座未直接说明（仅 Live A Live 说明）。

---

## 问题三：开发者关于「不像纸片」与尺度/透视技巧的说法

### 要点
Acquire 直接承认 2D 像素角色「看起来像一张张平的纸」，与几乎全 3D 的背景「怎么看起来自然」是他们挣扎的核心；解决手段不是改精灵结构，而是**整体尺度（FF6 式两头身、房子缩小、室内 1/2 比例切换）、收窄视角、光照把戏、让角色投影到环境**。

### 已引证的发现
- Acquire（OT2 访谈）：「因为角色是 2D 像素画，它们像平的纸片（flat sheets of paper）。背景几乎全是 3D，我们苦于如何让两者在一起看起来自然。」并称本作重度使用 3D 镜头，难点是「镜头能转多少度而不损画面」——战斗特效中接近 **90°**，部分事件中 **180°**。 — [Unreal Engine 开发者访谈 OT2](https://www.unrealengine.com/en-US/developer-interviews/octopath-traveler-ii-builds-a-bigger-bolder-world-in-its-stunning-hd-2d-style)
- Acquire：「在原版 Octopath 中，我们有时不得不**在光照上做手脚**让角色和背景看起来协调，这需要同时考虑 2D 和 3D 的多种做法。」 — [同上](https://www.unrealengine.com/en-US/developer-interviews/octopath-traveler-ii-builds-a-bigger-bolder-world-in-its-stunning-hd-2d-style)
- **尺度三大修正**（飯塚三華）：① 视角太宽 → 收窄 FOV、透视放缓；② 与人物等比的房子「没有 2D 游戏味」→ 把房子缩小，沿用 **FF6 式两头身小人**比例；③ 高低差不足 → 地图阶梯状后高。此调整因人感受差异大，反复到开发后期。 — [Business 4Gamer](https://business.4gamer.net/article/1810/18101801)
- **室内 1/2 比例**：室外地图是 1/2 比例（人物相对建筑偏大），进门瞬间切回等身比例；门的触发同时切换光照、后处理、显隐物体、镜头距离与角色尺寸，使屏幕上角色大小不变。 — [Docswell 第 66–67 页](https://www.docswell.com/s/EpicGamesJapan/KXPWY5-UE4_UFE2018_ACQUIRE_OCTOPATHTRAVELER)；[AUTOMATON](https://automaton-media.com/devlog/report/20181023-78326)
- 参考对象是 **PS1 时代「2D 角色置于 3D/预渲染背景」**（Iizuka）；制作人高橋真志：担心 2D 像素被看成「只是旧」，于是用 UE4 的 3D 环境与 2D 像素融合。 — [Unreal Engine Spotlight](https://www.unrealengine.com/en-US/spotlights/octopath-traveler-s-hd-2d-art-style-and-story-make-for-a-jrpg-dream-come-true)
- 「被回忆美化的画面」：原型纯像素风被评「上一代」；宮内在 OT2 访谈重申，大家对旧像素画和前作都戴着「玫瑰色眼镜」，必须做出超过记忆的画面。 — [Business 4Gamer](https://business.4gamer.net/article/1810/18101801)；[Nintendo Everything](https://nintendoeverything.com/octopath-traveler-ii-devs-on-the-games-evolved-use-of-hd-2d-and-more/)
- Triangle Strategy 像素美术：Quarter view 下「差分角度不一致、身体歪斜最容易出违和感」，所以先画 8 向素体在 Photoshop 里旋转检查。 — [NDW](https://www.ndw.jp/trianglestrategy_pixelart-interview)
- 早坂将昭（DQ3）：HD-2D 各作唯一共同点是「3D 背景中放像素角色」；OT 背景也贴像素贴图，而 **DQ3 背景完全不用像素**；强 DoF 会增强微缩感，但 DQ3 尊重原版地图布局且堀井雄二认为「糊得像眼睛坏了」，故把景深模糊调淡。 — [PlayStation.Blog](https://blog.ja.playstation.com/2024/11/08/20241108-dq3)
- Live A Live：OT 的「强 DoF + 暗角 + 浅色调」表达「情绪」，不适合 LAL 的「热血」，于是弱化 DoF 与暗角，改用舞台式夸张光照（如紫色光）。 — [GameMakers](https://gamemakers.jp/article/2023_02_21_30973)

### 推论
- 「不像纸片」在 HD-2D 中主要靠**上下文**解决：角色投出与 3D 物体一致的影子、受同一组光照与色温、处于有纵深的阶梯地形与浅景深里；精灵本体仍是平面逐帧图。
- OT2 的 90°/180° 镜头旋转说明他们接受了「侧看精灵会露馅」的风险，用演出时机控制，而非增加方向数。
- 场景行走的尺度基准是：两头身小人、相对缩小的建筑、室外 1/2 比例；要照搬 HD-2D 观感，场景道具比例比精灵分辨率更要紧。

### 缺口
- 没有找到开发者说明精灵是否「略微后仰」或做过亚像素/非整数缩放；「像素贴图纹理密度与精灵一致」的说法也无一手来源。
- 浅野智也本人关于光影整合的直接发言未在本轮检索到（Wikipedia 有转述但未核对原始出处）。

---

## 问题四：后续作品相较 2018 年原作对精灵处理的变化

### 要点
后作的变化集中在：**像素密度与身高提高（OT2）**、**动态昼夜光照（OT2，用 Sequencer 实现）**、**可旋转镜头与 8 方向主角（Triangle Strategy）**、**弱 DoF + 舞台光 + 室内假影（Live A Live）**、**背景不用像素贴图、弱景深、可行走世界地图、仍为 4 方向（DQ3）**。

### 已引证的发现
- **OT2**：目标「密度与尺寸更高的像素画」，参照 Chrono Trigger 审判场面等 SNES 后期高精度像素；角色脸部像素密度与前作相当但头身比更小；地图分辨率提高；加入**动态昼夜光照**，昼夜循环用 UE Sequencer 实现，也影响 NPC 行为与路径行动。 — [Unreal Engine 开发者访谈 OT2](https://www.unrealengine.com/en-US/developer-interviews/octopath-traveler-ii-builds-a-bigger-bolder-world-in-its-stunning-hd-2d-style)；[Nintendo Everything](https://nintendoeverything.com/octopath-traveler-ii-devs-on-the-games-evolved-use-of-hd-2d-and-more/)
- **OT2 事件镜头**：前作只有俯视、用脚本事件；本作用 UE 的 3D 场景方式做事件镜头，战斗镜头也更多变。 — [Nintendo Everything](https://nintendoeverything.com/octopath-traveler-ii-devs-on-the-games-evolved-use-of-hd-2d-and-more/)
- **Triangle Strategy**：开发商 ARTDINK 负责背景与 HD-2D 效果，Square Enix 像素组负责全部角色；镜头可旋转一圈，4 名主角有 8 方向图；衣装升级只做了约 10 名角色。 — [NDW](https://www.ndw.jp/trianglestrategy_pixelart-interview)
- **Live A Live**：由 historia 开发；重新定义 HD-2D 为「像素画 + 现代实时 3DCG」；弱 DoF、几乎不用暗角、保留色散；室外 DirectionalLight 投影、室内贴花假影；按地图调精灵亮度；最终切到移动前向渲染。 — [GameMakers](https://gamemakers.jp/article/2023_02_21_30973)
- **DQ3 HD-2D**：背景不用像素贴图；景深模糊按堀井雄二意见调淡；地图缩尺是最大难点（预告片与成品缩尺完全不同）；首个有可行走世界地图的 HD-2D 作品；人物像素颗粒大小曾与堀井商定。 — [PlayStation.Blog](https://blog.ja.playstation.com/2024/11/08/20241108-dq3)；人物仅 4 方向行走图【粉丝观察】 — [note](https://note.com/komichi_akari/n/n8509f778d929)
- **OT1 原型 → 正式版**：从「像素清晰、景深深、暗处也看得见贴图、海与特效全像素」转为强 DoF、强特效、Bloom、镜头光晕的「次世代感」。 — [Business 4Gamer](https://business.4gamer.net/article/1810/18101801)

### 推论
- 系列演进的方向不是「更多帧/更多方向」，而是「更高像素密度 + 更强光照整合 + 更自由的镜头」；方向数只有需要旋转镜头的战棋作品才加到 8。
- DoF 强度随作品调性与地图尺度而变（OT 强、LAL/DQ3 弱），不是固定规格。

### 缺口
- OT2、TS、LAL、DQ3 的精灵像素尺寸、帧数均无公开数字。
- OT2 所谓「角色光（character light）」的具体实现未找到来源。

---

## 问题五：对照——非 HD-2D 像素 RPG 的行走动画做法

### 要点
Sea of Stars 的卖点是**像素精灵全动态光照含法线贴图**；Eiyuden Chronicle 是「手绘 2D 像素角色 + 3D 背景 + 景深」的 2.5D；两者的帧数与方向数本轮未找到可靠数字。

### 已引证的发现
- **Sea of Stars**（Sabotage Studio）Kickstarter 时期宣传「精灵全动态光照，含法线贴图（normal mapping）」。【媒体转述开发者宣传】 — [Niche Gamer](https://nichegamer.com/the-messenger-prequel-rpg-sea-of-stars-enters-kickstarter-launches-2020-for-pc)
- Game Developer 关于 2D 法线贴图生成器的研究文章把 Sea of Stars 列为近期用 2D 法线贴图实现光照交互的代表。 — [Game Developer](https://www.gamedeveloper.com/art/inefficient-or-unexplored-insights-from-a-year-long-study-on-2d-normal-map-generators)
- Sabotage 官方频道有「Sea of Stars Behind-The-Scenes」系列，涵盖角色设计、关卡美术、像素动画。 — [Sabotage Studio YouTube](https://www.youtube.com/channel/UCFqkoH39JOvUTmQch2yRFFQ)
- **Eiyuden Chronicle: Hundred Heroes**：官方宣传「精心制作的 2D 精灵 + 3D 背景」的 6 人战斗；评测称其为「HD-2.5D」，像素角色配 3D 背景。 — [505 Games 宣传](https://www.facebook.com/505Games/posts/eiyuden-chronicle-hundred-heroes-features-a-finely-crafted-6-character-battle-sy/727051909468362)；[Hardcore Gamer 评测](https://hardcoregamer.com/eiyuden-chronicle-hundred-heroes-review)；Noisy Pixel 称其 2.5D 像素角色「类似 Octopath Traveler」。 — [Noisy Pixel](https://noisypixel.net/eiyuden-chronicle-hundred-heroes-finishes-artwork)
- Triangle Strategy 像素美术预测：未来会更多用「3D 渲染后像素化」或工具自动生成，但手绘像素仍有独特质感。 — [NDW](https://www.ndw.jp/trianglestrategy_pixelart-interview)

### 推论
- HD-2D 用「场景光 + 投影 + 后处理」让平面精灵融入 3D；Sea of Stars 走的是另一条路——给精灵本身加法线贴图，让 2D 画面内部也随光源变化。两种方案可以叠加。

### 缺口
- Sea of Stars、Eiyuden Chronicle、Chained Echoes 的行走帧数、方向数（4/8）、是否手绘次级动作，本轮未找到任何可靠来源；Chained Echoes 完全没有检索到相关技术资料。

---

## 可直接采用的目标值速查（含出处性质）

| 项目 | 数值/做法 | 性质 |
|---|---|---|
| 场景人物基础尺寸 | 18×32 px（儿童/壮汉 ±几像素） | 开发者一手（OT1，CGWORLD） |
| 动画画布 | 最大 128×128 px | 开发者一手（OT1） |
| 原画方向 | 正/背/侧 3 向（侧向镜像） | 开发者一手（OT1）；8 向仅 TS 四主角 |
| 头身比 | FF6 式两头身；OT2 头身比更小 | 开发者一手 |
| 动画方式 | Paper Flipbook 逐帧整像素，每关键帧保持 N 帧 | 开发者一手（OT1 讲座） |
| 批量制作 | Photoshop Puppet Warp + 逐帧手修 | 开发者一手 |
| 镜头 | 透视、FOV 收窄、望远感、固定俯视；关卡后高 | 开发者一手（OT1/LAL），无角度数字 |
| 场景尺度 | 室外 1/2 比例，室内等身；房子相对缩小 | 开发者一手（OT1） |
| 光照 | 精灵受场景光；Emissive/受光比例按地图调 | 开发者一手（LAL） |
| 阴影 | 室外 DirectionalLight 真投影；室内圆形贴花；战斗点光源造影 | 开发者一手（LAL/OT1） |
| 后处理 | ColorGrading、Bloom、Bokeh DoF、Lens Flare、Ambient Cubemap、Vignette、色散 | 开发者一手（OT1） |
| 遮挡 | 圆形 Alpha 挖洞（OT）或背景整体淡出（LAL） | 开发者一手 |
| 像素配色 | 轮廓最暗 RGB 24；白色压灰 | 开发者一手（TS） |
| 走/跑/待机帧数与 fps | 未知 | 缺口 |
