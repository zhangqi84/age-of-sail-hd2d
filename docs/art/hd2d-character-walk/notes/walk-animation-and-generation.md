# HD-2D 人物行走精灵：行走动画原理与 AI 生成工作流（2025–2026）

> 调研范围：(1) 让像素行走循环“有重量、活着”而不是“滑动的纸片”的手艺规则与数字；(2) 用本地 ComfyUI（Qwen-Image 2.1 t2i/edit）+ 本地 MiniMax Hailuo 视频模型 + 24 fps 索引色帧流程，生产一致的多方向像素行走帧的工作流对比。
> 目标尺度：约 32–48 px 高的精灵，3/4 俯视镜头。
> 日期：2026-10-24。凡未查到一手来源的，全部列入“缺口”，未补数字。

---

## 问题 1：像素行走循环基础——关键姿势、帧数、节奏、起伏、手臂、次级运动、脚步接触、3/4 视角假深度、4 向 vs 8 向

### 结论
行走循环的骨架是 Richard Williams 的四个关键姿势 **contact → down → passing → up**（每步 4 个，一个完整循环 8 个），像素艺术把它压到 4/6/8 帧并用**非均匀**节奏和 1–2 px 的躯干起伏表现重量；6 帧是 3/4 俯视 RPG 精灵“经济与流畅的平衡点”，起伏模式为“降 1 px、降 1 px、升 2 px”，上升快于下降；侧面与斜向可镜像，所以 8 向只需画 5 个朝向，但发型/武器等不对称部件要 8 向各画。脚不滑的条件是“每帧位移 = 步幅 ÷ 每步帧数”。

### 引用到的发现

**关键姿势与节奏（传统动画基准）**
- Williams 的“contact 法”用四个基本姿势：contact、down、passing、up；每一步从 contact 开始到 contact 结束，一个循环共 8 个姿势；这些姿势只是“重量与运动弧线的大致指南”，中间帧决定走法风格 — [Monmouth 动画教程（整理自 The Animator's Survival Kit）](https://animation.monmouth.edu/instruct/?p=351)
- 24 fps、原地循环的帧位：contact 在第 1、13、25 帧（1 与 25 相同，三帧躯干位置相同）；passing 在两个 contact 正中间（约第 7、19 帧），“身体稍微抬起”；down 在第 4、16 帧；push-off（up）在第 10、22 帧；第 13 帧手脚与第 1 帧完全相反；预览只播 1–24 帧，否则循环会卡一下 — [Monmouth](https://animation.monmouth.edu/instruct/?p=351)
- Williams 节奏表（24 fps，每步帧数 → 观感）：4 帧/步 = 极快奔跑或极快走；6 帧/步 = 慢跑或卡通走；**12 帧/步 = 利落、公事式的“自然”走（3 步/秒）**；16 帧/步 = 悠闲漫步；20 帧/步 = 老人或疲惫；24 帧/步 = 慢步；32 帧/步 = 极慢 — [Monmouth](https://animation.monmouth.edu/instruct/?p=351)
- 另一教程把 passing 放在第 7 帧、push-off 放在第 10 帧，并称 push-off 是行走的最高点 — [IdeaRocket](https://idearocketanimation.com/?p=27285)

**像素艺术的帧数与姿势压缩**
- 4 帧行走的四个关键帧：① contact（前脚落地、后脚蹬出）② down/passing（重心最低、双腿交错）③ 镜像 contact ④ up/passing（身体最高）；“哪怕 2 px 的竖直起伏就能让静止的 idle 活起来，完全不动的角色会被读成坏了” — [Wayline 精灵动画课 3](https://www.wayline.io/learn/sprite-animation/2)
- PixelJoint 讨论：“3 帧太少、通常难看，4 帧大概是最低限”，“这个尺寸 6 帧是好数字”（单个用户观点） — [PixelJoint 论坛](https://pixeljoint.com/forum/printer_friendly_posts.asp?TID=25611)
- 4 帧模板常用播放顺序 1,2,3,4,3,2（两帧复用，实际 6 格节拍） — [OpenGameArt 行走模板](https://opengameart.org/content/walk-animation-template)
- 俯视 RPG 商用素材常见配置：idle 2–4 帧、walk 4–8 帧；例：“Walk 8 帧 / Idle 4 帧”“Idle 2 帧 / Walk 4 帧”；精灵尺寸 16×32、30×48 等 — [itch 素材 1](https://schwarnhild.itch.io/free-top-down-npc-01-walking-animation-in-4-directions)、[itch 素材 2](https://agusstt.itch.io/top-down-rpg-character-sprite-walk-idle-animation)
- Cornell CS5152 二维动画课件的检索摘要给出“Walk cycle = 8/12 frames”并建议把着地脚当接触点、测量每帧位移并保持恒定（PDF 本体因证书问题未能抓取，仅凭检索摘要） — [Cornell CS5152 Lecture 7](https://www.cs.cornell.edu/courses/cs5152/2026sp/lectures/lecture7/slides-07.pdf)

**3/4 俯视 RPG 精灵的具体数字（最贴近本项目尺度的一手来源）**
- Raymond Schlitter（Slynyrd）2025-03 “Top Down Character Animation”：示例人形 26×32 px（约 1×2 个 16 px 格）；“经济与流畅的完美平衡可以在 **6 帧**里完成”；一个步幅的躯干起伏为“**降 1 px、降 1 px、升 2 px**”，另一步幅重复；**上升比下降快**，表现在双腿在躯干下交汇的 pass 帧；“头部起伏是运动的核心”，要用“会弹的变速运动而不是等速正弦” — [Slynyrd Pixelblog 55](https://www.slynyrd.com/blog/2025/3/24/pixelblog-55-top-down-character-animation)
- 同文：要盯住“肩部枢轴和四肢摆动极限”这两个关键区域（未给具体像素值）；四肢粗细、长度在所有帧必须一致，“这个尺寸下一个像素就天差地别” — [Slynyrd Pixelblog 55](https://www.slynyrd.com/blog/2025/3/24/pixelblog-55-top-down-character-animation)
- 同文：**次级运动**——“头发只在第 2 帧和第 4 帧变化，其余帧相同”；高光以“一致的节律”小幅移动，避免静止或噪点；斗篷与装备放独立图层，与基础服装分开动 — [Slynyrd Pixelblog 55](https://www.slynyrd.com/blog/2025/3/24/pixelblog-55-top-down-character-animation)
- 同文：idle 用**偏置节奏**——极限姿势停留更久、中间帧更短，“任何速率的均匀播放都显得机械” — [Slynyrd Pixelblog 55](https://www.slynyrd.com/blog/2025/3/24/pixelblog-55-top-down-character-animation)
- 同文：**方向**——4 向“设计更简单但朝向受限”，8 向更费工；侧面与斜向可翻转，所以“只需 5 个朝向就能画完一圈”；但头发、装备等不对称部件需要 8 向各画独立帧；先画正面，再画背面和侧面，斜向最后；站立转身时把剑和盾换手“肯定很怪” — [Slynyrd Pixelblog 55](https://www.slynyrd.com/blog/2025/3/24/pixelblog-55-top-down-character-animation)
- 一个 10 帧（作者自称，步骤实际合计 9）侧视行走教程：第 1 帧抬脚 **1 px**、另一脚后送、手与同侧脚反向；随后 2 帧抬脚前移落地、另一脚后摆离地；再 2 帧反向；再 3 帧后脚大幅前移；最后加一帧近似起始姿势让循环更顺 — [JIK-A-4 行走教程](https://itch.io/blog/526535/pixel-art-walk-cycle-animation)
- 该教程评论区建议“哪条腿伸直时把整个人向上推一格”更有动感；另有人引用 Saint11 的跑步教程做法“把后腿画得更暗” — [itch 评论](https://itch.io/t/2915781/pixel-art-walk-cycle-animation-tutorial?before=4)、[Flowlab 论坛](https://community.flowlab.io/t/i-can-not-make-good-leg-movement-for-my-walk-cycle/41890)

**脚步接触与不滑步（公式依据）**
- Leadwerks 的做法：逐帧播放行走动画，累加脚骨在前进方向的位移得到 `total`，`perFrame = total / frameCount`，再按角色实际速度决定播放多少帧；文中还给出 `maxSpeed = perFrame / 1.8`、`minSpeed = perFrame / 3.6` 的经验界限（未解释系数） — [Leadwerks 博客](https://www.leadwerks.com/community/blogs/entry/43-moving-without-foot-sliding)
- 3ds Max Biped 的定义：Speed = 每帧移动单位数；Stride Length 默认为腿长的 0.75；Time per cycle = 从脚触地到下次触地前一帧的帧数 — [Autodesk 3ds Max 帮助](https://help.autodesk.com/cloudhelp/2017/ENU/3DSMax/files/GUID-3563402C-AB4D-4CF8-A142-FC96638129F6.htm)
- Spine 论坛做法：把 ghosting（洋葱皮）偏移设为角色每帧像素位移，再调动画长度直到脚不滑 — [Esoteric Software 论坛](https://de.esotericsoftware.com/forum/d/6777)
- 《波斯王子》初代靠“只在循环结束时才允许切换动画”获得流畅感（Stack Exchange 答案镜像，原页返回 410） — [gamedev.stackexchange 镜像](https://backiee.wasmer.app/http_gamedev_stackexchange_com/a/200442)

**3/4 视角假深度**
- 3/4 俯视精灵的深度来自“眼睛比鼻子更低”的夸张高度错位（Insaniquarium/IoG 风格评论）；要显得壮实就“把远侧肩膀压低”而不是加宽 — [AGS 论坛](https://www.adventuregamestudio.co.uk/forums/index.php?msg=525564)
- 双足角色原点通常放在站立时最低重心处；带透视的精灵要手工定原点；朝上的帧常和其他动作对不齐，有作者把朝上帧整体下移 1 px 对齐 — [ChronoCrash 论坛](https://chronocrash.com/forum/threads/is-there-anyone-know-good-tips-of-setting-offset.6620/)、[LPC 评论](https://lpc.opengameart.org/user/36429/comments?page=2)
- 等角视角下镜像效果更差；若镜像左右（8 向再镜像斜向）约省 37%（评论者估算）；6 套动作 × 5 帧 × 8 向、128×128 无镜像约 15 MB — [GameDev.net 论坛](https://gamedev.net/forums/topic/632342-direction-in-isometric-games/4987130/)

### 推论
- **本项目可直接采用的数字（32–48 px、3/4 俯视）**：行走 6 帧（或 8 帧，若要多一个 passing 过渡）；躯干起伏 2 px（32 px 高）到 3 px（48 px 高）量级，按 Slynyrd 的“降 1、降 1、升 2”非对称分配，上升段只占 1 帧；idle 2–4 帧且极限帧停留 2 倍时长。
- **无滑步公式（由 Leadwerks/Autodesk 定义推导，非原文）**：设步幅 `S`（px，一只脚从落地到下次落地相对地面的前进距离 = 一步的距离），每步精灵帧数 `n`，每帧停留的游戏 tick 数 `k`，则角色每 tick 位移 `v = S / (n·k)`；等价地，在接触相位里着地脚相对精灵原点应**每帧后退 `S/n` px**。例：步幅 8 px、6 帧循环（每步 3 帧）、每帧停 6 tick（60 Hz ≈ 10 fps）→ `v = 8/(3·6) ≈ 0.44 px/tick ≈ 26.7 px/s`。反过来定速度：若格子 32 px、过格 0.5 s，则每循环（两步）位移 32 px → 一步 16 px → 6 帧循环每帧 5.33 px；按 Williams 表 12 帧/步属“自然走”，10 fps 下每步 3 帧≈快步，更接近 RPG 常见的轻快感。
- 24 fps 的 Williams 帧位（contact 1 / down 4 / passing 7 / up 10 / contact 13）按比例压到 6 帧循环就是：帧 1 contact、帧 2 down、帧 3 passing(up)、帧 4 镜像 contact、帧 5 down、帧 6 passing(up)——这正好解释 Slynyrd 的“降 1、降 1、升 2”：帧 1→2 降、帧 2→3 再降、帧 3→4 一帧升回。
- 8 向镜像策略：左右侧视和两对斜向镜像，只画 S、SE、E、NE、N 五个朝向；本项目航海角色多持剑/罗盘，不对称部件按 Slynyrd 的做法要么 8 向各画，要么设计时把道具放到镜像不显眼的位置（如背后）。
- 后腿调暗一色阶（Saint11 跑步教程做法）是在 3/4 俯视里区分前后腿、消除“纸片”感的低成本手段。

### 缺口
- Saint11（Pedro Medeiros）的“Walk Cycle / TopDownWalkCycle / Subpixel / Easings / Fabric”教程正文全部是图片，站点索引页只有 GIF 文件名，Lospec 条目只给到 2017 年推文链接，未能抓到任何可引用的文字与数字 — [saint11.art 教程索引](https://saint11.art/blog/pixel-art-tutorials/)、[Lospec 条目](https://lospec.com/pixel-art-tutorials/walk-cycle)。
- 《Pixel Logic》（Michael Azzi）第 8 章 Sub-Pixeling、第 9 章 Animation 的具体规则未能获取（Scrapbox 笔记抓取失败，只拿到目录） — [Cosmigo 社区](https://community.cosmigo.com/t/ebook-pixel-logic/319)。
- Celeste/Dead Cells/Eastward/Sea of Stars 的 GDC 级“行走帧数”一手数据没有找到：Sea of Stars 的文章只说“每个动画像手工逐帧”；Eastward 相关文章不涉及帧数，官方画集《Eastward: Design Works》可能有 — [Game Developer 采访](https://www.gamedeveloper.com/business/road-to-the-igf-pixpil-s-i-eastward-i-)、[Retro Dodo 画集报道](https://retrododo.com/lost-in-cult-and-pixpil-announce-eastward-design-works-artbook-and-more/)。
- Octopath Traveler 角色精灵的实际行走帧数与像素高度没有可靠来源（搜索结果只有 AI 生成的“Octopath 风格”素材页）。
- 肩部重叠量、前后脚 y 偏移的具体像素值没有找到成文教程，只有论坛经验（远肩压低、朝上帧下移 1 px）。

---

## 问题 2：idle 与行走切换、转身帧、停在 contact 姿势、方向切换的衔接

### 结论
查到的像素 RPG 实践很少成文：有据可查的是“只在循环结束时切换动画”（波斯王子）、idle 用极限帧长停留的偏置节奏、以及商业素材把 idle 做成 2–4 帧独立循环；“停在 contact 姿势”“专门转身帧”这两点未找到一手像素教程，只能从传统动画的 contact 定义推导。

### 引用到的发现
- 《波斯王子》初代“只允许在动画循环结束时切换”，被引为流畅过渡的来源 — [gamedev.stackexchange 镜像](https://backiee.wasmer.app/http_gamedev_stackexchange_com/a/200442)
- idle 用偏置节奏：极限姿势停留更久，中间帧短；均匀播放“机械” — [Slynyrd Pixelblog 55](https://www.slynyrd.com/blog/2025/3/24/pixelblog-55-top-down-character-animation)
- Williams 体系里 contact 是每步的起止姿势，三个 contact 帧躯干位置相同 — [Monmouth](https://animation.monmouth.edu/instruct/?p=351)
- 站立转一圈时剑盾换手“肯定很怪”，所以不对称部件各向独立 — [Slynyrd Pixelblog 55](https://www.slynyrd.com/blog/2025/3/24/pixelblog-55-top-down-character-animation)
- RPG Maker 加入斜向移动后，事件可能在斜向接近时不触发；斜向精灵需要专门的表格布局 — [HimeWorks 斜向移动](https://himeworks.com/?p=3676)、[HimeWorks 斜向交互](https://himeworks.com/?p=3698)
- 4 帧 + 1,2,3,4,3,2 的播放法：首帧即站立姿势，停下时回到第 1 帧自然成为 idle — [OpenGameArt 行走模板](https://opengameart.org/content/walk-animation-template)

### 推论
- 让 idle 帧 = 行走的 contact 帧（双脚着地、躯干在基准高度）是把“停在 contact”做成零成本过渡的办法：行走循环的第 1 帧与第 4 帧（6 帧制）都是 contact，停止输入时只需播完到最近的 contact 帧再切 idle，视觉上不会跳。这和 Williams“contact 帧躯干同高”一致，但“像素 RPG 普遍这样做”只是推论。
- 方向切换：若 8 向只画 5 个朝向并镜像，左右切换时帧索引保持不变、只翻 flip_h，相位就连续；不对称部件独立帧时同理按相位索引切换，不重置到第 1 帧。
- 转身帧：没有找到像素 RPG 必须加转身中间帧的证据；按 4/8 向切换一般直接换朝向。若要做，Slynyrd 的“先正面、再背面侧面、斜向最后”顺序意味着斜向帧天然就是正面↔侧面的转身中间帧，可复用。

### 缺口
- 没有找到任何像素 RPG（Sea of Stars、Eastward、Octopath、CrossCode 等）关于“停步姿势/转身帧/方向切换是否保留相位”的开发者说明。
- 没有找到 Aseprite 官方文档关于 ping-pong tag 方向的页面正文（只拿到第三方镜像与社区帖） — [Aseprite 官方动画文档](https://aseprite.org/docs/animation/)、[mintlify 镜像](https://mintlify.com/aseprite/aseprite/concepts/animation)。

---

## 问题 3：“纸片感”的动画侧成因与修法

### 结论
有据可查的成因是：帧太少且等速播放、无头部/躯干起伏、四肢粗细长度不一致、头发高光乱跳或完全不动、脚与位移不匹配而滑步；修法分别是非均匀节奏（极限帧长停、上升快于下降）、2 px 级起伏、独立图层做次级运动、按步幅公式锁速度。“统一外轮廓”“精灵内无投影”这两点未找到成文来源，只能作为推论。

### 引用到的发现
- 完全不动的角色“读作坏了”；2 px 起伏就能救活 — [Wayline](https://www.wayline.io/learn/sprite-animation/2)
- “均匀播放在任何速率下都显得机械”；头部起伏是运动核心，要“弹”而不是正弦 — [Slynyrd Pixelblog 55](https://www.slynyrd.com/blog/2025/3/24/pixelblog-55-top-down-character-animation)
- 四肢粗细/长度不一致、相近颜色挤在小区域造成噪点、头发高光乱跳，都是该文列出的错误；“烂设计动起来还是烂”，先简后繁 — [Slynyrd Pixelblog 55](https://www.slynyrd.com/blog/2025/3/24/pixelblog-55-top-down-character-animation)
- 滑步成因：精灵帧率固定而位移速度不同，看起来像“滑冰”；只改播放速率只在有限范围内有效 — [gamedev.stackexchange 镜像](https://backiee.wasmer.app/http_gamedev_stackexchange_com/a/200442)
- Unity 论坛做法：用 blend tree 让播放速度跟随移动速度；加中间帧可平滑 — [Unity 讨论](https://discussions.unity.com/t/tips-and-strategies-for-designing-a-2d-character-controller-for-frame-sprite-animation/626998)
- 后腿调暗（Saint11 跑步教程做法的转述） — [Flowlab 论坛](https://community.flowlab.io/t/i-can-not-make-good-leg-movement-for-my-walk-cycle/41890)
- Dead Cells 用 3D 渲染 + 每帧法线图 + 卡通着色器，法线贴图被称为“精灵/像素打光最高效的技巧之一” — [80.lv 案例](https://80.lv/articles/case-study-dead-cells-character-art-pipeline/)、[wnhub 摘要](https://wnhub.io/news/art/item-13775)

### 推论
- 对照清单（成因 → 修法）：
  1. 4 帧等速 → 6 帧 + 极限帧停留 1.5–2×、passing 帧短。
  2. 无起伏 → 头/躯干按“降 1、降 1、升 2”起伏，48 px 高时放大到 3 px。
  3. 躯干僵直 → 肩线随步幅 ±1 px 倾斜/摆动，手臂与同侧腿反向。
  4. 脚滑 → `v = S/(n·k)` 锁速度，或反过来按速度定步幅；接触相位脚相对原点每帧后退 `S/n`。
  5. 前后腿不分 → 后腿暗一色阶、远肩压低 1 px。
  6. 头发/衣物死板 → 单独图层，只在第 2、4 帧变化（6 帧制），高光按固定节律挪 1 px。
  7. 精灵内无投影 → 没有查到成文来源；HD-2D 项目通常由引擎投影承担，精灵内只需脚底 1 px 暗色接触阴影（推论）。
  8. 轮廓一律同粗同色 → 没有查到成文来源；可借 Dead Cells 的法线图思路让受光面轮廓变色（推论）。

### 缺口
- “统一外轮廓导致纸片感”“精灵自带投影”没有找到一手来源。
- 没有找到任何量化“帧数 vs 感知流畅度”的用户研究。

---

## 问题 4：2025–2026 的 AI 像素精灵表生成工作流、一致性问题与修法；哪条路线清理量最小；已发布案例

### 结论
目前只有 **3D 渲染→像素化**（Dead Cells）是有一手记录的、在已发布商业游戏里跑通的“非手绘”路线。AI 路线里，**PixelLab 的骨架驱动 + 8 向旋转**是唯一把角色当可摆姿骨架、并给出 16–256 px 画布与 4/8 向工具的产品；**Retro Diffusion rd-animation** 用“每种动画风格固定版式、低帧数”换一致性（48×48 四向行走）；t2i 直接出精灵表（Qwen/Flux LoRA）在背面行、发饰截断上反复失败；I2V（Wan/Seedance/Kling/Hailuo）会把像素“糊化/变形”，必须从单张透明背景精灵起、提示小幅循环动作，再重新像素化。没有找到任何 Steam 已发布游戏公开承认用这些 AI 工具生产角色行走精灵的案例研究。

### 引用到的发现

**A. 文生图直接出精灵表（t2i grid prompt + LoRA）**
- Qwen-Image 像素 LoRA（PIXELART-REDMOND-QWENIMAGE，Apache 2.0，触发词 `Pixel Art, PixArFK`）存在，面向 8/16 bit 风格资产 — [Hugging Face](https://huggingface.co/artificialguybr/PIXELART-REDMOND-QWENIMAGE/blob/main/README.md)
- 2026 初博客称“LoRA 在 Qwen Image 2.0 上不工作，要用原版 Qwen-Image”（非像素主题的一般报告） — [BudgetPixel](https://budgetpixel.com/blog/qwen-with-4-loras-experiment)
- 一个 FLUX.2-klein-base-4B 的 4 向行走精灵表 LoRA（svntax-dev）：训练目标 32×32 小角色，表 512×512、4×4 格：第 1 行 3 帧朝下行走 + 1 帧举双手，第 2 行 3 帧朝左 + 1 帧跳，第 3 行 3 帧朝右 + 1 帧跳，第 4 行 3 帧背面 + 1 帧倒地；提示以“A pixel art spritesheet of…”开头并逐行描述；蒸馏版“会毁掉像素质量和一致性”；后处理用 **k-centroid 缩放 4 倍（512→128）**回到真实像素格；已知失败：头发/头饰被截断、非人形解剖错误、**背面行不一致**（狼人背面丢了红围巾） — [Hugging Face README](https://huggingface.co/svntax-dev/pixel_spritesheet_4walk_small_lora_v1/blob/main/README.md)
- 2024-12 论文 Sprite Sheet Diffusion（基于 Animate Anyone：ReferenceNet + Pose Guider + Motion Module 两阶段训练）：数据集 152 个动作序列/916 帧序列，每个动作典型 3–8 帧；微调后 SSIM≈0.66、LPIPS≈0.13；作者承认“仍在主体一致性与细节上挣扎”（道具消失、第 2 阶段过拟合）；姿势检测器在夸张/非人形精灵上表现差 — [arXiv 2412.03685](https://arxiv.org/html/2412.03685v2)
- 一般经验：扩散模型在 32×32 上表现差，应在舒适分辩率生成再降到真实格，批量生成后挑选 — [Hugging Face README](https://huggingface.co/svntax-dev/pixel_spritesheet_4walk_small_lora_v1/blob/main/README.md)
- ComfyUI 官方“Sprite Sheet Generator”模板：单张精灵→idle/attack/walk/jump 帧，用 GeminiImage2Node（Nano Banana Pro），用 PrimitiveInt 切格，SaveImage/SaveVideo 输出；页面未谈一致性，不是像素专用 — [comfy.org 模板](https://comfy.org/workflows/templates-sprite_sheet-fe5600667e2c/)

**B. 专用像素生成器（PixelLab、Retro Diffusion）**
- PixelLab “Animate with skeleton”：画布 256/128/64/32/16 px；两种建骨架法——模板骨架（参考图自动估计骨架→选视角与方向→选动画模板→插入）和“动画到动画”（从参考动画复制骨架）；生成模式“冻结 1 帧生成 2 帧”（首选）、“冻结 2 帧生成 1 帧”（补帧）、自定义冻结+inpaint；迭代法：粗改→当 init image 重生成→逐步提高 init 强度；一致性技巧：头部设“always fixed”把参考头复制进模板、guidance weight、camera view、seed；需 Tier 1 — [PixelLab 文档](https://www.pixellab.ai/docs/tools/animate-with-skeleton)
- PixelLab “Create 8-directional sprite (Pro)”：一次生成 8 向排成 3×3 网格；三种方式（文字+风格、概念图+风格、从单向参考旋转）；视角 low top-down / high top-down / side；单帧最大 168×168；参考图 ≤1024 自动缩放；1–85 px 输出耗 10 次生成额度 — [PixelLab 文档](https://www.pixellab.ai/docs/tools/create-8-rotations-pro)
- PixelLab “Animation with text”：固定 64×64 画布，输出 4 帧；三种条件：1 张 idle→3 帧、3 帧→补 1 帧、首尾帧→插 2 帧；官方建议角色动画改用骨架工具 — [PixelLab 文档](https://www.pixellab.ai/docs/tools/animation)
- 旧版 Rotate 工具画布 128/64/32/16 — [PixelLab Rotate](https://pixellab.ai/docs/tools/rotate)
- 2026 对比文章称 PixelLab 是“唯一把精灵当作可摆姿骨架旋转的工具”，有 Aseprite 插件与 API，免费试用 40 次 — [Cinevva 指南](https://app.cinevva.com/guides/ai-pixel-art-generators)
- Retro Diffusion rd-animation：“每种动画风格有自己的版式，所以输出位置与动作在多次生成间稳定”；参考图“只指导姿势/设计，不作为起始帧”；可传调色板强制限色；不同风格只支持特定尺寸；示例 `style=four_angle_walking`、48×48、`return_spritesheet=True`，提示“small pirate character with parrot, walking animation” — [Replicate README](https://replicate.com/retro-diffusion/rd-animation/readme)、[Replicate 博客](https://replicate.com/blog/retro-diffusions-pixel-art-models-are-now-on-replicate)
- Retro Diffusion Aseprite 扩展为一次性买断（全版 65 美元/Lite 20 美元）、本地生成不计额度（法文对比页转述） — [Cinevva FR](https://app.cinevva.com/fr/guides/ai-pixel-art-generators)
- pixie.haus 平台把 RD Animation 分为“Walk & Idle”与“4 Angle（N/S/E/W 一次生成）”两类，RD 不接参考图 — [pixie.haus](https://pixie.haus/resources/creating-movement-engineering-pixel-art-animation-ai)
- 第三方 2026 指南承认“目前没有工具能从零可靠生成一致的多帧动画”，建议用底帧做 image-to-image 参考限制漂移 — [Sorceress 博客](https://sorceress.games/blog/ai-sprite-generator-pixel-walk-cycles-idles-and-vfx)

**C. 图生视频（Hailuo/Kling/Wan/Seedance）→ 抽帧 → 像素化**
- Kling 官方：没有像素专用模式，就是普通 I2V；从干净像素图起、提示“小而可循环的环境动作”，“动作要慢要细，像素锐边才保得住；大动作或快动作会把样子糊掉”；提示里写明“everything stays in crisp clean pixel-art style”；循环靠剪辑/交叉淡化 — [Kling 教程页](https://kling.ai/topics/animate-pixel-art-ai)
- pixie.haus：标准视频模型产生“morphing”——像素偏移、颜色混合、刚性结构溶解；流程：选**透明背景**单张精灵（避免模型去动空背景）→ Seedance-1-Pro-Fast 或 Wan 2.2 I2V Fast（以精灵为第一帧）→ 提示只写动作动词（“walking cycle”“idle breathing loop with moving cape”），加 “seamless loop” 让末帧回到起始姿势，加 “static camera / fixed perspective” 防止离格 — [pixie.haus](https://pixie.haus/resources/creating-movement-engineering-pixel-art-animation-ai)
- Wan 2.2 I2V-A14B 的像素风近战攻击 LoRA（Civitai 2085866）：约 30 段 512×512、28 帧的近战精灵动画训练，高噪/低噪 LoRA 成对；输入建议把 ~64×64 像素角色放大到 512×512；只覆盖近战，未必迁移到行走 — [Civitai](https://civitai.com/models/2085866)（页面 403，细节来自检索摘要）
- Reddit 用户报告：Wan 仅靠首帧时“脸漂移得很厉害”，超过 30 帧 LoRA 强度明显衰减（单条经验） — [Reddit 快照](https://reddit.sentinel-team.org/posts/1t7g4nh/snapshots/2026-05-08T22%3A27%3A28.91308Z)
- Wan 2.2 的 LoRA 可分别加载到 high-noise/low-noise 两个 transformer 或同时加载 — [RunComfy 文档](https://www.runcomfy.com/models/wan-ai/wan-2-2/lora/image-to-video)
- Hailuo 02 与 Kling 2.1 Master 均能出 16 bit JRPG 点阵风格角色（厂商对比页，无独立结论） — [Sousaku 对比](https://sousaku.ai/en/models/compare/MiniMax-Hailuo-02-vs-kling-video-v2-1-master)
- MP4toSprite（Windows）：作者“先用 AI 生成短视频再抽帧，避开直接生成精灵表的动作不一致”；对棋盘格背景优化的智能抠背 + Ctrl 点击修补；中值滤波 + “clean quantization” 出像素风，保留半透明；网格吸附与自动图集；可导 Godot 4 SpriteFrames .tres；试用限 8 帧/64×64，付费（≥5 美元）限 240 帧/768×768 — [MP4toSprite](https://yewlark.itch.io/mp4tosprite)
- AnimSprite Pixelizer（4.99 美元起，Windows）：只收图片帧不收视频，像素尺寸 1–30 px，设置可存 JSON 跨帧/跨团队复用，轮廓三档，5 列固定表最多 20 帧 — [AnimSprite Pixelizer](https://uhiyama-lab.itch.io/animsprite-pixelizer)

**D. ComfyUI 内的像素化/限色节点**
- ComfyUI-PixelArt-Detector（v1.7.3，基于 Astropulse pixeldetector）：PIL quantize（MEDIANCUT/MAXCOVERAGE/FASTOCTREE，“MAXCOVERAGE 似乎出更干净的像素”）、OpenCV k-means（可调初始化/迭代）、pyclustering k-means/k-medians；调色板转换、Lospec 调色板预设与 1 px 自定义调色板；稀有色清理阈值；resize 模式 contain/fit/stretch；未记录批量/视频支持与网格对齐 — [GitHub](https://github.com/dimtoneff/ComfyUI-PixelArt-Detector)
- ComfyUI-Pixelate：2–256 色、可从参考图抽调色板、Floyd-Steinberg 或无抖动 — [comfyonline](https://www.comfyonline.app/comfyui-nodes/ComfyUI-Pixelate)
- PixelArt Processing Nodes：量化节点同时输出像素图与调色板，缩放节点 nearest/bicubic，MIT — [comfydeploy](https://comfydeploy.com/comfy-node/GrenKain/PixelArt-Processing-Nodes-for-ComfyUI)
- PixydustQuantizer：K-Means/MedianCut，面向 90 年代 16 色 PC 风格 — [comfydeploy](https://comfydeploy.com/comfy-node/sousakujikken/ComfyUI-PixydustQuantizer)

**E. 3D 模型→像素（渲染后像素化）**
- Dead Cells（已发布商业游戏）：Thomas Vasseur 在 3ds Max 建模与骨架、导 FBX；自写工具把网格“以非常低的尺寸、不做平滑渲染”得到像素感；关键帧动画，每帧存 PNG 并同时存法线图，交给卡通着色器；动机是预算小且作者像素经验只有约两年；好处是“改动画/风格不用重画整段”；内部转换工具从未公开 — [wnhub 摘要](https://wnhub.io/news/art/item-13775)、[Houdini 复刻工具页](https://fatalexit.itch.io/pixelart-renderer-for-sidefx-houdini)、[80.lv](https://80.lv/articles/case-study-dead-cells-character-art-pipeline/)
- Blender 8 向渲染工具：AUTeddy 的 8 Directions Render Plugin（Blender 3.6+，Windows，€10，带表单脚本）；Foozle 的免费 4/8 向 Python 脚本（Mixamo 模型示范）；Pixel Kit（Blender 4.3+ 合成器像素化，付费） — [AUTeddy](https://auteddy.itch.io/8-directions-render-plugin-for-blender)、[Foozle](https://foozlecc.itch.io/render-4-or-8-direction-sprites-from-blender)、[Pixel Kit](https://www.artstation.com/marketplace/p/bDM5d/pixel-kit-one-click-pixel-art-renderer)
- PixelOver（Godot 制作，Win/Mac，Steam/itch）：0.8 加 3D 渲染、0.9 加“动画 3D 模型→动画精灵”，有骨骼与关键帧系统；用户称可按方向/动画导出表单与 JSON（官网 401 未能核实） — [GameFromScratch](https://gamefromscratch.com/pixelover-godot-powered-pixel-art-power-tool/)
- 其他：3DPixels（Windows，调色板像素化、可调光、自定相机角）、SpritePress（早期免费，GLB/GLTF/FBX/OBJ→PNG 表单/GIF）、Spritfy（网页，含视频像素化与 3D→像素节点管线，付费档 ₩12,000/月起） — [3DPixels](https://funkychickencape.itch.io/3dpixels)、[SpritePress](https://thespritewizard.itch.io/sprite-press)、[Spritfy 列表页](https://www.stork.ai/en/spritfy)

### 推论
- **成熟度标注**：
  - 已在发布游戏验证：手绘（Celeste/Sea of Stars/Eastward 等，不赘述）；**3D 渲染→像素化**（Dead Cells，一手记录）。
  - 商业产品、有用户但无公开发布案例：PixelLab 骨架/8 向、Retro Diffusion rd-animation。
  - 实验性：t2i grid 精灵表 LoRA（背面行失败率高）、I2V→抽帧→像素化（糊化/漂移）、学术 Sprite Sheet Diffusion。
- **对本团队（本地 Qwen-Image 2.1 + Hailuo + 24 fps 索引帧管线）的路线比较**：
  1. *Qwen-Image t2i 直接出 4×4 表*：零新工具；但按 FLUX LoRA 的经验，背面行与头饰最先崩，Qwen 侧没有任何一致性基准；适合出**设计稿/首帧**，不适合直接出帧。
  2. *Qwen-Image edit 逐帧改姿势*：相当于 PixelLab 的“冻结帧 + inpaint”手工版——对单帧改腿位、保持头部区域不变；清理量中等，需要人工对格。
  3. *Hailuo I2V*：现成管线已能转 24 fps 索引帧（单挑动画路线）；行走要用 Kling/pixie.haus 的约束——透明/纯色背景、单角色、固定镜头、小幅循环动作、“seamless loop”；24 fps→8–12 fps 必须按姿势挑帧（见问题 5）；最大风险是 3/4 俯视的透视在视频里会被模型“扶正”成侧视或正面。
  4. *3D 低模→Blender 8 向渲染→像素化*：Dead Cells 已验证、方向一致性最好、清理量最小（只需调色板与轮廓），但需要绑骨与行走动作；本项目已有 Blender（见记忆 blender-location）和“精灵+投影低模”方向，复用成本最低。
  5. *PixelLab 云服务*：若允许外部服务，是最快拿到 8 向 32–64 px 行走的方式；受订阅与 168 px 上限约束。
- 像素格对齐：所有 AI 路线共同的收尾是“在舒适分辨率生成 → 按整数因子（如 4×、8×）k-centroid/nearest 降采样 → 同一调色板限色 → 稀有色清理”；PixelArt-Detector 与 svntax 的 k-centroid 建议一致。生成尺寸应设为目标像素尺寸的整数倍（如 48 px 精灵 → 384 或 512 画布），否则降采样落不到格上（推论）。

### 缺口
- **没有找到任何 Steam/主机已发布游戏公开说明用 PixelLab、Retro Diffusion 或 I2V 生产角色行走精灵的案例研究**；所有“成功”说法来自厂商博客 — [Sorceress](https://sorceress.games/blog/cast-an-ai-game-sprite-generator-walk-cycle-2026)、[Cinevva](https://app.cinevva.com/guides/ai-pixel-art-generators)。
- Hailuo/MiniMax 针对像素精灵的社区实测没有找到；Wan 相关只有一条 Reddit 经验与一个攻击 LoRA。
- Qwen-Image 2.1 出精灵表的一致性没有任何基准或报告；仅有 LoRA 存在与“2.0 不吃 LoRA”的间接信息。
- Retro Diffusion 各风格支持的尺寸表、帧数未在公开页面列出。
- PixelLab 文档没有写明“骨架动画 + 8 向”如何一步联动；第三方 MCP 列表显示 API 的 animate 调用可按方向传帧数，但未在官方页核实 — [glama MCP 列表](https://glama.ai/mcp/servers/rabbitcannon/pixellab-forge-mcp/tools/animate_object)。
- Dead Cells 原文（Game Developer）403，渲染分辩率与人工修补量未知。

---

## 问题 5：把视频帧变成正式行走循环——选循环点、24 fps 降到 8–12 fps 的姿势挑帧、位置稳定防脚漂

### 结论
公开资料对这一步只有零散经验：Kling 建议靠剪辑/交叉淡化闭环，pixie.haus 建议在提示里要求末帧回到起始姿势，Sorceress 提醒检查“末格回到首格时有没有跳”；MP4toSprite 只做帧数设定与网格吸附，没有稳定化。按姿势挑帧和脚位稳定的具体算法没有一手来源，下面是基于 Williams 帧位和步幅公式的推导方案。

### 引用到的发现
- 24 fps 下 contact/down/passing/up 的帧位 1/4/7/10（每步 12 帧）；循环时去掉重复的末帧 — [Monmouth](https://animation.monmouth.edu/instruct/?p=351)
- 提示加 “seamless loop” 让末帧回到起始姿势；加 “static camera/fixed perspective” 保持精灵在格上 — [pixie.haus](https://pixie.haus/resources/creating-movement-engineering-pixel-art-animation-ai)
- Kling：无缝循环靠在剪辑软件里修剪或交叉淡化首尾 — [Kling](https://kling.ai/topics/animate-pixel-art-ai)
- “检查最后一格回到第一格时循环接缝不会跳” — [Sorceress 2026 指南](https://sorceress.games/blog/how-to-make-a-sprite-sheet-in-2-minutes-with-ai-in-2026)
- Leadwerks：逐帧累加脚骨位移得到每帧平均位移，再据此匹配速度 — [Leadwerks](https://www.leadwerks.com/community/blogs/entry/43-moving-without-foot-sliding)
- Spine 的 ghosting 偏移设成每帧位移来目测脚是否滑 — [Esoteric 论坛](https://de.esotericsoftware.com/forum/d/6777)
- MP4toSprite 提供帧数设定、抠背、网格吸附与自动图集，但没有稳定化功能 — [MP4toSprite](https://yewlark.itch.io/mp4tosprite)
- 4 帧 1,2,3,4,3,2 播放法在不增帧的情况下得到 6 格节拍 — [OpenGameArt](https://opengameart.org/content/walk-animation-template)

### 推论（方案，非引用）
- **选循环点**：在 24 fps 视频里找两次“同侧脚 contact”（前脚落地、双脚最分开、躯干最低前一帧），它们之间就是一个完整循环（两步）；按 Williams 比例，自然走一个循环约 24 帧（1 s），视频若只有 4–6 s 就能取 3–5 个候选循环，挑躯干高度曲线最接近“降 1、降 1、升 2”形状的那个。
- **按姿势挑帧而非均匀抽样**：目标 6 帧循环时，从每步 12 帧里取 contact（第 1）、down（第 4）、passing/up（第 7–10 之间躯干最高的一帧），两步共 6 帧；目标 8 帧则每步再加一帧 up（第 10）。判据可自动化：用脚底最低点 y 判 contact、用头顶 y 的极小/极大判 down/up，而不是取 1/6、2/6… 等距帧。
- **位置稳定**：视频里的角色通常会前进或漂移。做法是对每帧算质心或骨盆/头顶 x，把所有帧按该点对齐到同一列；再按 `S/n` 校验——接触相位着地脚应每帧后退同一像素数，不相等就说明挑帧不均或需要手动挪脚 1 px。脚部最终位置建议在像素格上手工锁死，因为 AI 帧的脚底会在 ±1 px 抖动。
- **24 fps→8–12 fps 的时长分配**：挑出的帧不等长播放——contact 停 2 单位、down 1 单位、up 1 单位（对应 Slynyrd“上升快于下降”与 idle 的偏置节奏）；在 60 Hz 下就是 contact 12 tick、其余 6 tick，一循环 ≈ 0.6 s（≈ 快步）。
- **像素化前先对齐再限色**：对齐与挑帧在高分辩率视频帧上做（亚像素精度），然后整数因子降采样 + 全循环共用一张调色板（PixelArt-Detector 的 palette swap 或 AnimSprite 的 JSON 设置复用），否则逐帧独立量化会让颜色在帧间闪烁。
- **3/4 俯视特有风险**：I2V 模型倾向把俯视角色“扶正”，可在提示里写明 “3/4 top-down view, camera does not move” 并把参考帧裁到只含角色；仍漂移则改走 3D 低模路线。

### 缺口
- 没有找到任何工具或文章记录“从 AI 视频按姿势挑帧 + 脚位稳定”的现成算法；MP4toSprite、AnimSprite Pixelizer 都没有稳定化。
- 没有找到 Hailuo 在固定镜头、透明背景、小幅循环提示下保持 3/4 俯视透视的实测。
- Aseprite 官方文档关于“循环 tag + ping-pong”与帧时长的正文未能抓取（只有第三方镜像），无法给出官方操作步骤。
