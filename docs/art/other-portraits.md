# 其他人物立绘需求清单（ART-11 / M7-13）

> 状态：主导 2026-10-22 已答复第 9 节全部各条。出图排在设施背景、海战 B1、单挑推广之后。
> 对应审计：ART-11 / M7-13 / HD2D-34。起草日期：2026-10-22。

## 1. 来源

| 资料 | 用到的内容 |
|---|---|
| `origin/main:docs/art/characters.md` 第 2、3 节 | 立绘规格；其余人物范围（114 persons + 20 notables + 30 港口 NPC = 164 张主设计卡）、key/slug 规则、画风、原版辨识特征、额度与验收 |
| `origin/main:docs/art/story.md` 第 5 节 | 剧情 KAO 立绘 38 个成员（另立项，本清单只做复用对照） |
| `origin/main:docs/art/facilities.md` 第 2、4 节 | 图块组 0–6 的地域划分；店员与酒馆女侍 `modern:clerk:*` 另立项 |
| `<local-play-dir> | `persons`（120 条，排除 0–5 六主角）、`notables`（20）、`pub_npcs`（30）、`fleets`、`port_locations` |
| `.../data/tables/persons.json`、`tables/ports.json` | 实体 key；港口 `tileset_id`（图块组） |
| `.../data/text/zh_hans.json` | 姓名、港名、国名文本（`MAIN.EXE:byte:0003D58D` 起：葡萄牙、西班牙、奥斯曼帝国、英国、意大利、荷兰、海盗） |
| `.../data/events/snr*.json` | `CC` 指令的 KAO 成员号与紧随对白里的〔姓名〕，用于核对复用 |
| `.../data/images/index.json` | 原版 `KAO.LZW` 共 256 个成员（M000–M255） |
| `core/model/person.gd`、`notable.gd`、`pub_npc.gd`、`docs/architecture/data-fields.md` | 字段含义（`post`、`fleet_link`、`portrait_selector` 0x1A、`Notable.portrait_id` 0x12 等） |
| `core/flows/world/nation_personnel.gd`、`npc_auto_battle.gd`、`world_weather_flow.gd` | `portrait_selector & 0xC000` 的含义（见第 2 节） |
| `game/ui/portrait/portrait_slot.gd`、`game/views/common/story_overlay.gd`、`game/ui/game_ui_coordinator.gd` | 现有立绘查找方式 |
| PR #69（已关闭未合并，头 107feef）的 `art_source/characters/20261017_other_characters_intake/` 与 `..._batch01/` | 首批 persons 010–021 样本、分层范围（164 主卡 + 12 补充外观卡 + 33 族文本标签）、小传卡结构 |

PR #69 引用的研究源（`npc_research/人物语境/refined-v3-final/all_profiles.json`、`原貌视觉锁定/full164/identity_locks.json`、`additional12_profiles.json`、`text_identity_families.json` 等）在本机 `NewKoukai2-research`、`NewKoukai2-art-archive`、`nk2-art`、`nk2-data` 下都没找到，见第 9 节。

## 2. 关键事实

1. **`portrait_selector` 就是 KAO 成员号**。六主角为 0–5；persons 69–78 的值 26、31–36、38–40 正好是 story.md 里的吉尔巴特、洛克、恩里克、多明戈、桑多、纪德、马休、凯麦隆、斯塔特、萨达姆，姓名一一对上。`Notable.portrait_id` 同样是 KAO 成员号（6 执事麦克 = story 的“管家麦克”，15 梅尔卡特，20/24/27/28/29/37 六位君主与总督，30 劳拉，127 萨莎）。
2. **`portrait_selector` 高两位（`& 0xC000`）非零表示“随机通用头像”**。`nation_personnel.gd` 补员时写 `rng.roll(0x3fff) | 0xC000`，同时换新姓名、年龄和属性；`world_weather_flow.gd` 用这个位区分“具名”与“非具名”船长。初始数据里 114 人中有 **54 人**是这种头像（值 49305–65526），其余 60 人是固定 KAO 号（26–91，无重复）。
3. **person 的 id 是可复用的槽位**：提督战死或退场后，同一个 `original:person:<id>` 会被补成另一个名字、另一张随机头像的人。所以“按 person id 绑一张图”对随机头像槽是错的，对固定头像槽也只在原人物还在时成立。
4. **港口 NPC 30 人全部是各港酒馆的女侍/女性**（年龄 16–38），模型里没有头像字段。0 卡蕾珞娃、1 路琪亚、2 蒂迪亚正好是 story 的 KAO 97、98、99，**KAO = 97 + pub_npc id**（97–126），127 是萨莎。这条已在原版里查实（2026-10-22）：
   - **代码依据。** 中文版 MAIN.EXE 里，“除以 19 再加 0x61”这组指令只出现 4 次（文件偏移 0x2BC94 故事、0x2BD07 送礼、0x2C63B 子菜单会话、0x2C840 特殊主角路径），都在女侍流程里。每处都把（当前女侍指针 − 第 0 条记录地址）÷ 19 + 0x61，放进 ax 后调用画头像与名字的例程 `0:7EAC`。第 0 条记录地址是 0x2BDE，与 `tools/schema/model_contract.py` 里 `pub_npcs = (0x2BDE, 30, 19)` 一致，所以 id 就是原表序号。英文版研究文档 `mod04-return-field-closure.md` 也写“序号 + 0x61”。
   - **没有核的：** 没有逐张对照 KAO M097–M126 的图像；卡蕾珞娃以店主身份出现时走哪条代码，没有单独查。`PubNpc.role` 是好感阈值标志位，不是职业（`docs/research/codex-r6-waitress-gossip.md`）。
5. 剧情里有原版借脸：KAO 83“被俘海员”、87“刺客”分别是荷兰提督 51 雨果·奥尔扎克、葡萄牙提督 60 安东尼奥·卡恩的固定头像；KAO 45、53 是塞维尔酒馆的两个水手，对应 94 迪艾哥·百兰斯（塞维尔）、101 阿洛基·约翰尼（塞维尔）。
6. 现有代码：`story_overlay.gd` 与 `game_ui_coordinator.gd` 已经按 `original:portrait:<KAO 号>`（及 `:face` 后缀）取图；`release_inventory.json` 的 `story_portrait` 组与 `hero_portrait_alias` 组也用这个 ID；`PortraitSlot.show_entity(entity_key, portrait_record, kao_id)` 已写好“实体 key → `original:portrait:<记录号>` → classic KAO”三级回退，但 `game/` 里**还没有调用者**。

## 3. 稳定 ID 方案（主导 2026-10-22 已采用）

**立绘一律按 KAO 号存，实体 key 只做别名。** 随机头像走通用池，每国 6 张，共 42 张。

| 头像类型 | 立绘 ID | 目录 slug | 适用 |
|---|---|---|---|
| 固定 KAO 头像 | `original:portrait:<KAO>`（导出另有 `:bust`、`:face`） | `portrait_<KAO>` | persons 固定头像 60 人、notables 20、pub_npcs 30（97–126） |
| 随机通用头像 | `modern:portrait:generic:<国籍>:<n>`，`n = (selector & 0x3FFF) % 池大小` | `generic_<国籍>_<n两位>` | 54 名初始随机头像人物，以及运行中补员产生的所有新人物 |
| 六主角 | 保持现状：`original:portrait:0..5` 别名到 `joao` 等既有 slug | 不变 | — |

理由：

- 和剧情立绘、主角小头像、`release_inventory.json` 已用的 ID 同一套，一张图同时服务剧情、酒馆、海上遭遇、设施对话，不会出现“剧情里的洛克”和“persons 69 号洛克”画成两张。
- KAO 号随 `portrait_selector` 存档，补员换人时自动换脸，不会出现新名字配旧人物脸。
- classic 模式回退原版 KAO 用的是同一个号，两种画面模式一一对应。
- 原版没有给 pub_npcs 存头像号，而是在代码里按 97 + id 计算（已查实，见第 2 节第 4 条）；`original:pub_npc:<id>` 只作别名。

对代码与文档的影响：

- `characters.md` 第 3 节的 slug 规则要改：固定身份人物不再用 `person_<id 三位数>`、`notable_<id>`、`pub_npc_<id>` 作目录，改用 `portrait_<KAO>`；`original:person:<id>`、`original:notable:<id>`、`original:pub_npc:<id>` 只作为索引数据里的别名（同 `hero_portrait_alias` 的做法）。`story.md` 第 7 节第 4 条（KAO 槽是否改具名 key）随之有答案。
- 需要一个小函数按人物求立绘 ID（建议放 `game/ui/portrait/`）：固定头像返回 `original:portrait:<selector>`，随机头像返回通用池 key。之后 `PortraitSlot.show_entity` 的调用方对 persons 传空 `entity_key`、`portrait_record = selector`；notables 传 `portrait_id`；pub_npcs 传 97 + id（或别名）。`story_overlay.gd` 不用改。
- `release_inventory.json`：`pending.other_portraits` 换成两组——`other_portrait`（`original:portrait:{key}`，列出本清单 83 个新号）与 `generic_portrait`（通用池）；和 `story_portrait` 组共用同一目录规则。
- 存档格式不变（`portrait_selector` 已在存档里）；规则层不变。
- 通用池的大小、是否按国籍分池要裁定（第 9 节）。

## 4. 统计

| 集合 | 总数 | 与剧情 KAO 共用（story 立项交付） | 本清单新画（固定 KAO） | 随机头像（走通用池） |
|---|---:|---:|---:|---:|
| persons（不含六主角） | 114 | 14 | 46 | 54 |
| notables | 20 | 10 | 10 | 0 |
| 港口 NPC（pub_npcs） | 30 | 3 | 27 | 0 |
| **合计** | **164** | **27** | **83** | **54 人 → 池** |

- 原计划“164 张主设计卡”实际只需 **83 张新的固定立绘 + 一个通用池**；另 27 人用 story 第 5 节的立绘。
- story 第 5 节 38 个 KAO 里，27 个对应本清单的实体，其余 11 个（18、19、21、22、23、25、59、93、94、95、96）只在剧情出现。
- PR #69 首批 persons 010–021 中，010、013、015、018、019、020 是固定头像（归 P3 批）；011、014、016、017、021 是随机头像，按本方案进通用池，不再单独画。

## 5. 总表

字段说明：“身份”由 `post` / `fleet_link` 推出——`admiral` 为舰队提督（母港取其舰队 `home_port_id`）；`reserved_fe` 为剧情预留、加入后当航海士；其余 `unemployed` 且有 `port_id` 的是酒馆待雇航海士。“图块组”取母港或所在港的 `tileset_id`（facilities.md 第 2 节），供服装地域参考；海盗/其他（国籍 6）按母港文化区画。年龄是初始年龄。

### 5.1 persons（114 人）

| id | key | 中文名 | 国籍 | 身份 | 母港 / 所在酒馆 | 图块组 | 年龄 | portrait_selector | 头像类型 | 提议立绘 ID | 复用 / 备注 | 批次 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 6 | `original:person:6` | 西蒙·斯卡隆 | 葡萄牙 | 舰队提督 | 里斯本 | 0 南欧 | 24 | 61 | 固定 | `original:portrait:61` |  | P3 |
| 7 | `original:person:7` | 路易·科斯塔 | 葡萄牙 | 舰队提督 | 里斯本 | 0 南欧 | 32 | 62 | 固定 | `original:portrait:62` |  | P3 |
| 8 | `original:person:8` | 劳伦索·皮特 | 葡萄牙 | 舰队提督 | 里斯本 | 0 南欧 | 33 | 51236（0xC824） | 随机 | 通用池 |  | G |
| 9 | `original:person:9` | 洛波·菲雷拉 | 葡萄牙 | 舰队提督 | 里斯本 | 0 南欧 | 20 | 55486（0xD8BE） | 随机 | 通用池 |  | G |
| 10 | `original:person:10` | 莱佛尔·塞尔朗 | 葡萄牙 | 舰队提督 | 里斯本 | 0 南欧 | 36 | 63 | 固定 | `original:portrait:63` | #69 首批样本（未验收） | P3 |
| 11 | `original:person:11` | 迪艾哥·索萨 | 葡萄牙 | 舰队提督 | 里斯本 | 0 南欧 | 36 | 59269（0xE785） | 随机 | 通用池 | #69 首批样本（未验收） | G |
| 12 | `original:person:12` | 阿方索·安德拉德 | 葡萄牙 | 舰队提督 | 里斯本 | 0 南欧 | 31 | 51938（0xCAE2） | 随机 | 通用池 | #69 首批样本（未验收） | G |
| 13 | `original:person:13` | 卡洛西亚·阿尔瓦雷斯 | 葡萄牙 | 舰队提督 | 里斯本 | 0 南欧 | 28 | 64 | 固定 | `original:portrait:64` | #69 首批样本（未验收） | P3 |
| 14 | `original:person:14` | 冈萨罗·西尔维拉 | 葡萄牙 | 舰队提督 | 里斯本 | 0 南欧 | 30 | 64876（0xFD6C） | 随机 | 通用池 | #69 首批样本（未验收） | G |
| 15 | `original:person:15` | 艾斯图帕·阿尔特加 | 西班牙 | 舰队提督 | 塞维尔 | 0 南欧 | 23 | 65 | 固定 | `original:portrait:65` | #69 首批样本（未验收） | P3 |
| 16 | `original:person:16` | 斯蒂凡·佩龙 | 西班牙 | 舰队提督 | 塞维尔 | 0 南欧 | 37 | 60630（0xECD6） | 随机 | 通用池 | #69 首批样本（未验收） | G |
| 17 | `original:person:17` | 佩拉罗松·阿基雷 | 西班牙 | 舰队提督 | 塞维尔 | 0 南欧 | 25 | 62127（0xF2AF） | 随机 | 通用池 | #69 首批样本（未验收） | G |
| 18 | `original:person:18` | 巴尔伯·奥利德 | 西班牙 | 舰队提督 | 塞维尔 | 0 南欧 | 29 | 66 | 固定 | `original:portrait:66` | #69 首批样本（未验收） | P3 |
| 19 | `original:person:19` | 雅各布·波通温 | 西班牙 | 舰队提督 | 塞维尔 | 0 南欧 | 32 | 67 | 固定 | `original:portrait:67` | #69 首批样本（未验收） | P3 |
| 20 | `original:person:20` | 乌果·蒙塔古 | 西班牙 | 舰队提督 | 塞维尔 | 0 南欧 | 29 | 68 | 固定 | `original:portrait:68` | #69 首批样本（未验收） | P3 |
| 21 | `original:person:21` | 皮耶德·耐普尔 | 西班牙 | 舰队提督 | 塞维尔 | 0 南欧 | 41 | 59731（0xE953） | 随机 | 通用池 | #69 首批样本（未验收） | G |
| 22 | `original:person:22` | 布律内尔·罗耀拉 | 西班牙 | 舰队提督 | 塞维尔 | 0 南欧 | 19 | 57233（0xDF91） | 随机 | 通用池 |  | G |
| 23 | `original:person:23` | 埃鲁南·贝利欧 | 西班牙 | 舰队提督 | 塞维尔 | 0 南欧 | 29 | 69 | 固定 | `original:portrait:69` |  | P3 |
| 24 | `original:person:24` | 乌宗·卡夫 | 奥斯曼 | 舰队提督 | 伊斯坦堡 | 2 伊斯兰 | 27 | 54857（0xD649） | 随机 | 通用池 |  | G |
| 25 | `original:person:25` | 伊萨克尔·雅萨尔 | 奥斯曼 | 舰队提督 | 伊斯坦堡 | 2 伊斯兰 | 25 | 60914（0xEDF2） | 随机 | 通用池 |  | G |
| 26 | `original:person:26` | 卡拉·罗姆 | 奥斯曼 | 舰队提督 | 伊斯坦堡 | 2 伊斯兰 | 27 | 70 | 固定 | `original:portrait:70` |  | P4 |
| 27 | `original:person:27` | 杜雷·希恩 | 奥斯曼 | 舰队提督 | 伊斯坦堡 | 2 伊斯兰 | 17 | 71 | 固定 | `original:portrait:71` |  | P4 |
| 28 | `original:person:28` | 塞南·帕夏 | 奥斯曼 | 舰队提督 | 伊斯坦堡 | 2 伊斯兰 | 28 | 72 | 固定 | `original:portrait:72` |  | P4 |
| 29 | `original:person:29` | 盖茨·凯莫尔 | 奥斯曼 | 舰队提督 | 伊斯坦堡 | 2 伊斯兰 | 36 | 73 | 固定 | `original:portrait:73` |  | P4 |
| 30 | `original:person:30` | 阿弗梅特·穆西丁 | 奥斯曼 | 舰队提督 | 伊斯坦堡 | 2 伊斯兰 | 32 | 56050（0xDAF2） | 随机 | 通用池 |  | G |
| 31 | `original:person:31` | 萨利姆·哥宾德 | 奥斯曼 | 舰队提督 | 伊斯坦堡 | 2 伊斯兰 | 42 | 49596（0xC1BC） | 随机 | 通用池 |  | G |
| 32 | `original:person:32` | 丹尼尔·米罗莎 | 奥斯曼 | 舰队提督 | 伊斯坦堡 | 2 伊斯兰 | 20 | 74 | 固定 | `original:portrait:74` |  | P4 |
| 33 | `original:person:33` | 约瑟夫·伊斯特曼 | 英国 | 舰队提督 | 伦敦 | 1 北欧 | 35 | 75 | 固定 | `original:portrait:75` |  | P5 |
| 34 | `original:person:34` | 托马斯·格拉姆 | 英国 | 舰队提督 | 伦敦 | 1 北欧 | 39 | 59113（0xE6E9） | 随机 | 通用池 |  | G |
| 35 | `original:person:35` | 阿尔弗来德·罗 | 英国 | 舰队提督 | 伦敦 | 1 北欧 | 18 | 76 | 固定 | `original:portrait:76` |  | P5 |
| 36 | `original:person:36` | 埃德蒙·哈维 | 英国 | 舰队提督 | 伦敦 | 1 北欧 | 36 | 49643（0xC1EB） | 随机 | 通用池 |  | G |
| 37 | `original:person:37` | 罗伯特·怀尔德 | 英国 | 舰队提督 | 伦敦 | 1 北欧 | 26 | 77 | 固定 | `original:portrait:77` |  | P5 |
| 38 | `original:person:38` | 文克特·拉塞尔 | 英国 | 舰队提督 | 伦敦 | 1 北欧 | 42 | 78 | 固定 | `original:portrait:78` |  | P5 |
| 39 | `original:person:39` | 威廉·克来伯 | 英国 | 舰队提督 | 伦敦 | 1 北欧 | 38 | 52147（0xCBB3） | 随机 | 通用池 |  | G |
| 40 | `original:person:40` | 沃尔塔·劳伦斯 | 英国 | 舰队提督 | 伦敦 | 1 北欧 | 35 | 61094（0xEEA6） | 随机 | 通用池 |  | G |
| 41 | `original:person:41` | 查理·格拉夫登 | 英国 | 舰队提督 | 伦敦 | 1 北欧 | 32 | 53979（0xD2DB） | 随机 | 通用池 |  | G |
| 42 | `original:person:42` | 格廷·本森 | 意大利 | 舰队提督 | 热那亚 | 0 南欧 | 28 | 79 | 固定 | `original:portrait:79` |  | P4 |
| 43 | `original:person:43` | 约瑟夫·罗德维 | 意大利 | 舰队提督 | 热那亚 | 0 南欧 | 26 | 54588（0xD53C） | 随机 | 通用池 |  | G |
| 44 | `original:person:44` | 卡米勒·萨伯罗拉 | 意大利 | 舰队提督 | 热那亚 | 0 南欧 | 45 | 65160（0xFE88） | 随机 | 通用池 |  | G |
| 45 | `original:person:45` | 约翰尼·维萨里 | 意大利 | 舰队提督 | 热那亚 | 0 南欧 | 21 | 80 | 固定 | `original:portrait:80` |  | P4 |
| 46 | `original:person:46` | 安德鲁·纪尧姆 | 意大利 | 舰队提督 | 热那亚 | 0 南欧 | 21 | 81 | 固定 | `original:portrait:81` |  | P4 |
| 47 | `original:person:47` | 卡比尔·卡鲁其 | 意大利 | 舰队提督 | 热那亚 | 0 南欧 | 26 | 63756（0xF90C） | 随机 | 通用池 |  | G |
| 48 | `original:person:48` | 奥克斯·巴里巴格 | 意大利 | 舰队提督 | 热那亚 | 0 南欧 | 28 | 53054（0xCF3E） | 随机 | 通用池 |  | G |
| 49 | `original:person:49` | 安德鲁·多利亚 | 意大利 | 舰队提督 | 热那亚 | 0 南欧 | 28 | 82 | 固定 | `original:portrait:82` |  | P4 |
| 50 | `original:person:50` | 胡安·巴斯克塞 | 意大利 | 舰队提督 | 热那亚 | 0 南欧 | 45 | 49305（0xC099） | 随机 | 通用池 |  | G |
| 51 | `original:person:51` | 雨果·奥尔扎克 | 荷兰 | 舰队提督 | 阿母斯特丹 | 1 北欧 | 31 | 83 | 剧情复用 | `original:portrait:83` | = story KAO 83 被俘海员（剧情借用此脸，不是本人） | story |
| 52 | `original:person:52` | 克里斯蒂·格罗提兹 | 荷兰 | 舰队提督 | 阿母斯特丹 | 1 北欧 | 29 | 49444（0xC124） | 随机 | 通用池 |  | G |
| 53 | `original:person:53` | 乌泽·休根 | 荷兰 | 舰队提督 | 阿母斯特丹 | 1 北欧 | 44 | 61534（0xF05E） | 随机 | 通用池 |  | G |
| 54 | `original:person:54` | 莫里斯·里迪尔 | 荷兰 | 舰队提督 | 阿母斯特丹 | 1 北欧 | 35 | 50190（0xC40E） | 随机 | 通用池 |  | G |
| 55 | `original:person:55` | 皮耶德·威尔斯 | 荷兰 | 舰队提督 | 阿母斯特丹 | 1 北欧 | 43 | 51485（0xC91D） | 随机 | 通用池 |  | G |
| 56 | `original:person:56` | 威廉姆·海因 | 荷兰 | 舰队提督 | 阿母斯特丹 | 1 北欧 | 30 | 84 | 固定 | `original:portrait:84` |  | P5 |
| 57 | `original:person:57` | 朱里安·费卢米 | 荷兰 | 舰队提督 | 阿母斯特丹 | 1 北欧 | 21 | 85 | 固定 | `original:portrait:85` |  | P5 |
| 58 | `original:person:58` | 康耐尔斯·亨德里克 | 荷兰 | 舰队提督 | 阿母斯特丹 | 1 北欧 | 33 | 52487（0xCD07） | 随机 | 通用池 |  | G |
| 59 | `original:person:59` | 杰克逊·勃卢姆 | 荷兰 | 舰队提督 | 阿母斯特丹 | 1 北欧 | 26 | 86 | 固定 | `original:portrait:86` |  | P5 |
| 60 | `original:person:60` | 安东尼奥·卡恩 | 葡萄牙 | 舰队提督 | 加拉卡斯 | 3 殖民地 | 44 | 87 | 剧情复用 | `original:portrait:87` | = story KAO 87 刺客（剧情借用此脸，不是本人） | story |
| 61 | `original:person:61` | 皮埃尔·卢格兰 | 海盗/其他 | 舰队提督 | 喀他基那 | 3 殖民地 | 37 | 52664（0xCDB8） | 随机 | 通用池 |  | G |
| 62 | `original:person:62` | 路易斯·斯科特 | 海盗/其他 | 舰队提督 | 哈瓦那 | 3 殖民地 | 20 | 54599（0xD547） | 随机 | 通用池 |  | G |
| 63 | `original:person:63` | 约翰·戴维斯 | 海盗/其他 | 舰队提督 | 马加里塔 | 3 殖民地 | 42 | 54495（0xD4DF） | 随机 | 通用池 |  | G |
| 64 | `original:person:64` | 希尔顿·雷斯 | 海盗/其他 | 舰队提督 | 阿尔及耳 | 2 伊斯兰 | 36 | 88 | 固定 | `original:portrait:88` |  | P2 |
| 65 | `original:person:65` | 艾登·雷斯 | 海盗/其他 | 舰队提督 | 阿尔及耳 | 2 伊斯兰 | 32 | 89 | 固定 | `original:portrait:89` |  | P2 |
| 66 | `original:person:66` | 穆罕默德·夏洛克 | 海盗/其他 | 舰队提督 | 突尼斯 | 2 伊斯兰 | 28 | 90 | 固定 | `original:portrait:90` |  | P2 |
| 67 | `original:person:67` | 沃尔格·阿里 | 海盗/其他 | 舰队提督 | 突尼斯 | 2 伊斯兰 | 35 | 91 | 固定 | `original:portrait:91` |  | P2 |
| 68 | `original:person:68` | 杰克·拉康姆 | 海盗/其他 | 舰队提督 | 突尼斯 | 2 伊斯兰 | 24 | 63923（0xF9B3） | 随机 | 通用池 |  | G |
| 69 | `original:person:69` | 洛克·阿尔姆克 | 葡萄牙 | 剧情预留航海士 | — | — | 65 | 31 | 剧情复用 | `original:portrait:31` | = story KAO 31 洛克 | story |
| 70 | `original:person:70` | 恩里克·马洛尼 | 葡萄牙 | 剧情预留航海士 | — | — | 24 | 32 | 剧情复用 | `original:portrait:32` | = story KAO 32 恩里克 | story |
| 71 | `original:person:71` | 多明戈·玛尼亚 | 葡萄牙 | 剧情预留航海士 | — | — | 17 | 33 | 剧情复用 | `original:portrait:33` | = story KAO 33 多明戈 | story |
| 72 | `original:person:72` | 弗兰克·桑多 | 西班牙 | 剧情预留航海士 | — | — | 20 | 34 | 剧情复用 | `original:portrait:34` | = story KAO 34 桑多 | story |
| 73 | `original:person:73` | 安德鲁·纪德 | 西班牙 | 剧情预留航海士 | — | — | 26 | 35 | 剧情复用 | `original:portrait:35` | = story KAO 35 安德鲁·纪德 | story |
| 74 | `original:person:74` | 艾德蒙·吉尔巴特 | 英国 | 剧情预留航海士 | — | — | 30 | 26 | 剧情复用 | `original:portrait:26` | = story KAO 26 吉尔巴特 | story |
| 75 | `original:person:75` | 马休·路易 | 英国 | 剧情预留航海士 | — | — | 27 | 36 | 剧情复用 | `original:portrait:36` | = story KAO 36 马休·路易 | story |
| 76 | `original:person:76` | 凯麦隆·斯蒂芬 | 意大利 | 剧情预留航海士 | — | — | 31 | 38 | 剧情复用 | `original:portrait:38` | = story KAO 38 凯麦隆 | story |
| 77 | `original:person:77` | 路德·斯塔特 | 荷兰 | 剧情预留航海士 | — | — | 37 | 39 | 剧情复用 | `original:portrait:39` | = story KAO 39 斯塔特 | story |
| 78 | `original:person:78` | 加汉·萨达姆 | 奥斯曼 | 剧情预留航海士 | — | — | 19 | 40 | 剧情复用 | `original:portrait:40` | = story KAO 40 萨达姆 | story |
| 79 | `original:person:79` | 彼利·雷斯 | 奥斯曼 | 酒馆待雇航海士 | 伊斯坦堡 | 2 伊斯兰 | 37 | 41 | 固定 | `original:portrait:41` |  | P1 |
| 80 | `original:person:80` | 阿弗梅特·古拉尼 | 奥斯曼 | 酒馆待雇航海士 | 亚力山卓 | 2 伊斯兰 | 27 | 48 | 固定 | `original:portrait:48` |  | P1 |
| 81 | `original:person:81` | 阿兰·法西 | 奥斯曼 | 酒馆待雇航海士 | 的黎波里 | 2 伊斯兰 | 19 | 60690（0xED12） | 随机 | 通用池 |  | G |
| 82 | `original:person:82` | 萨加诺斯·白 | 奥斯曼 | 酒馆待雇航海士 | 开罗 | 2 伊斯兰 | 35 | 49 | 固定 | `original:portrait:49` |  | P1 |
| 83 | `original:person:83` | 法鲁南·品特 | 葡萄牙 | 酒馆待雇航海士 | 威尼斯 | 0 南欧 | 19 | 42 | 固定 | `original:portrait:42` |  | P1 |
| 84 | `original:person:84` | 约翰·卡斯特罗 | 葡萄牙 | 酒馆待雇航海士 | 热那亚 | 0 南欧 | 22 | 51021（0xC74D） | 随机 | 通用池 |  | G |
| 85 | `original:person:85` | 米开罗·莱尔 | 葡萄牙 | 酒馆待雇航海士 | 里斯本 | 0 南欧 | 34 | 44 | 固定 | `original:portrait:44` |  | P1 |
| 86 | `original:person:86` | 迪戈·法格迪斯 | 葡萄牙 | 酒馆待雇航海士 | 瓦伦西亚 | 0 南欧 | 20 | 52681（0xCDC9） | 随机 | 通用池 |  | G |
| 87 | `original:person:87` | 格尔蒂·佩雷拉 | 葡萄牙 | 酒馆待雇航海士 | 那不勒斯 | 0 南欧 | 39 | 43 | 固定 | `original:portrait:43` |  | P1 |
| 88 | `original:person:88` | 马诺尔·佩斯特罗 | 葡萄牙 | 酒馆待雇航海士 | 科泽科德 | 6 印度 | 20 | 58436（0xE444） | 随机 | 通用池 |  | G |
| 89 | `original:person:89` | 弗朗西斯科·阿尔瓦莱斯 | 葡萄牙 | 酒馆待雇航海士 | 伯南布哥 | 3 殖民地 | 41 | 59068（0xE6BC） | 随机 | 通用池 |  | G |
| 90 | `original:person:90` | 路易·法雷 | 葡萄牙 | 酒馆待雇航海士 | 斯德哥尔摩 | 1 北欧 | 22 | 49804（0xC28C） | 随机 | 通用池 |  | G |
| 91 | `original:person:91` | 凡·克萨 | 西班牙 | 酒馆待雇航海士 | 巴塞隆纳 | 0 南欧 | 36 | 46 | 固定 | `original:portrait:46` |  | P1 |
| 92 | `original:person:92` | 马陆汀·帕尔博 | 西班牙 | 酒馆待雇航海士 | 麦加 | 2 伊斯兰 | 30 | 59046（0xE6A6） | 随机 | 通用池 |  | G |
| 93 | `original:person:93` | 贝尔南特·戈麦斯 | 西班牙 | 酒馆待雇航海士 | 亚力山卓 | 2 伊斯兰 | 25 | 47 | 固定 | `original:portrait:47` |  | P1 |
| 94 | `original:person:94` | 迪艾哥·百兰斯 | 西班牙 | 酒馆待雇航海士 | 塞维尔 | 0 南欧 | 33 | 45 | 剧情复用 | `original:portrait:45` | = story KAO 45 塞维尔酒馆水手甲（同在塞维尔，可能就是本人） | story |
| 95 | `original:person:95` | 潘佛·奥力德 | 西班牙 | 酒馆待雇航海士 | 加拉卡斯 | 3 殖民地 | 35 | 61472（0xF020） | 随机 | 通用池 |  | G |
| 96 | `original:person:96` | 阿伦索·门特萨 | 西班牙 | 酒馆待雇航海士 | 里斯本 | 0 南欧 | 24 | 56580（0xDD04） | 随机 | 通用池 |  | G |
| 97 | `original:person:97` | 安冬尼·金索 | 英国 | 酒馆待雇航海士 | 雅典 | 0 南欧 | 19 | 51 | 固定 | `original:portrait:51` |  | P1 |
| 98 | `original:person:98` | 劳伦斯·艾德瓦斯 | 英国 | 酒馆待雇航海士 | 伦敦 | 1 北欧 | 31 | 50 | 固定 | `original:portrait:50` |  | P2 |
| 99 | `original:person:99` | 劳尔·费奇 | 英国 | 酒馆待雇航海士 | 伦敦 | 1 北欧 | 23 | 52 | 固定 | `original:portrait:52` |  | P2 |
| 100 | `original:person:100` | 安冬尼·夏利 | 英国 | 酒馆待雇航海士 | 布里斯托尔 | 1 北欧 | 21 | 64091（0xFA5B） | 随机 | 通用池 |  | G |
| 101 | `original:person:101` | 阿洛基·约翰尼 | 意大利 | 酒馆待雇航海士 | 塞维尔 | 0 南欧 | 17 | 53 | 剧情复用 | `original:portrait:53` | = story KAO 53 塞维尔酒馆水手乙（同在塞维尔，可能就是本人） | story |
| 102 | `original:person:102` | 张·郎姆 | 意大利 | 酒馆待雇航海士 | 比萨 | 0 南欧 | 37 | 54 | 固定 | `original:portrait:54` |  | P1 |
| 103 | `original:person:103` | 尼克·斯蒂芬 | 意大利 | 酒馆待雇航海士 | 热那亚 | 0 南欧 | 41 | 55 | 固定 | `original:portrait:55` |  | P1 |
| 104 | `original:person:104` | 阿尔桑德·班卓 | 意大利 | 酒馆待雇航海士 | 特拉比松 | 2 伊斯兰 | 18 | 63102（0xF67E） | 随机 | 通用池 |  | G |
| 105 | `original:person:105` | 阿尔白·斯基拉奇 | 意大利 | 酒馆待雇航海士 | 伊斯坦堡 | 2 伊斯兰 | 35 | 50442（0xC50A） | 随机 | 通用池 |  | G |
| 106 | `original:person:106` | 克耐斯·肖特 | 荷兰 | 酒馆待雇航海士 | 阿母斯特丹 | 1 北欧 | 31 | 53816（0xD238） | 随机 | 通用池 |  | G |
| 107 | `original:person:107` | 安普洛斯·艾因卡 | 荷兰 | 酒馆待雇航海士 | 锡兰 | 6 印度 | 22 | 64293（0xFB25） | 随机 | 通用池 |  | G |
| 108 | `original:person:108` | 盖勒克·修帕 | 荷兰 | 酒馆待雇航海士 | 果阿 | 6 印度 | 26 | 56 | 固定 | `original:portrait:56` |  | P2 |
| 109 | `original:person:109` | 汉斯·休塔特 | 荷兰 | 酒馆待雇航海士 | 阿母斯特丹 | 1 北欧 | 38 | 57 | 固定 | `original:portrait:57` |  | P2 |
| 110 | `original:person:110` | 雅各布·威尔维克 | 荷兰 | 酒馆待雇航海士 | 波尔多 | 1 北欧 | 18 | 58 | 固定 | `original:portrait:58` |  | P2 |
| 111 | `original:person:111` | 张·阿尔冯斯 | 海盗/其他 | 酒馆待雇航海士 | 圣多明尼各 | 3 殖民地 | 24 | 56863（0xDE1F） | 随机 | 通用池 |  | G |
| 112 | `original:person:112` | 安冬尼奥·品塔特 | 海盗/其他 | 酒馆待雇航海士 | 圣约鲁吉 | 3 殖民地 | 21 | 61022（0xEE5E） | 随机 | 通用池 |  | G |
| 113 | `original:person:113` | 卡扎莱·费德理 | 海盗/其他 | 酒馆待雇航海士 | 马赛 | 0 南欧 | 21 | 56020（0xDAD4） | 随机 | 通用池 |  | G |
| 114 | `original:person:114` | 弗兰克·罗罗诺阿 | 海盗/其他 | 舰队提督（post=unemployed，待核） | 加拉卡斯 | 3 殖民地 | 22 | 58316（0xE3CC） | 随机 | 通用池 |  | G |
| 115 | `original:person:115` | 亨利·蒙斯法尔 | 海盗/其他 | 酒馆待雇航海士 | 蒙巴萨 | 3 殖民地 | 20 | 60413（0xEBFD） | 随机 | 通用池 |  | G |
| 116 | `original:person:116` | 加里·费夏 | 海盗/其他 | 酒馆待雇航海士 | 汉堡 | 1 北欧 | 29 | 64739（0xFCE3） | 随机 | 通用池 |  | G |
| 117 | `original:person:117` | 艾德瓦·但比 | 海盗/其他 | 酒馆待雇航海士 | 长崎 | 5 日本 | 27 | 65431（0xFF97） | 随机 | 通用池 |  | G |
| 118 | `original:person:118` | 洛帕特·罗 | 海盗/其他 | 酒馆待雇航海士 | 索法拉 | 3 殖民地 | 26 | 60 | 固定 | `original:portrait:60` |  | P2 |
| 119 | `original:person:119` | 理查德·哈克斯 | 海盗/其他 | 酒馆待雇航海士 | 牙买加 | 3 殖民地 | 22 | 65526（0xFFF6） | 随机 | 通用池 |  | G |

注：114 弗兰克·罗罗诺阿 的 `post` 是 `unemployed`，但 `fleet_link=fleet`，是舰队 61（母港加拉卡斯）的提督，待核。66 穆罕默德·夏洛克（海盗提督）与 story 的 KAO 93“夏洛克行长”（银行家）不是同一人，别混用。

### 5.2 notables（20 人）

category：0 收藏家、1 制图学者（`collector_flow.gd`、`cartographer_flow.gd`），2/3 为教学学者（`scholar-teaching.md`），255 是不在设施出现的君主与剧情人物（`port_id` 记为 0，不是实际驻地）。

| id | key | 中文名 | category | 所在港（图块组） | portrait_id（KAO） | 提议立绘 ID | 复用 | 批次 |
|---|---|---|---|---|---|---|---|---|
| 0 | `original:notable:0` | 执事麦克 | 0 收藏家 | 里斯本（0 南欧） | 6 | `original:portrait:6` | = story KAO 6 管家麦克 | story |
| 1 | `original:notable:1` | 摩力斯伯爵 | 0 收藏家 | 哥本哈根（1 北欧） | 7 | `original:portrait:7` |  | N1 |
| 2 | `original:notable:2` | 拉纳•吉姆 | 0 收藏家 | 亚力山卓（2 伊斯兰） | 8 | `original:portrait:8` |  | N1 |
| 3 | `original:notable:3` | 摩狄纳公爵 | 0 收藏家 | 比萨（0 南欧） | 9 | `original:portrait:9` |  | N1 |
| 4 | `original:notable:4` | 摩尔迪斯教授 | 0 收藏家 | 波尔多（1 北欧） | 10 | `original:portrait:10` |  | N1 |
| 5 | `original:notable:5` | 维拉夏诺 | 1 制图学者 | 威尼斯（0 南欧） | 11 | `original:portrait:11` |  | N1 |
| 6 | `original:notable:6` | 贝拉尔德•约蒂 | 1 制图学者 | 安特卫普（1 北欧） | 12 | `original:portrait:12` |  | N1 |
| 7 | `original:notable:7` | 里白罗 | 1 制图学者 | 巴塞隆纳（0 南欧） | 13 | `original:portrait:13` |  | N1 |
| 8 | `original:notable:8` | 奥立维斯 | 1 制图学者 | 帕尔巴（0 南欧） | 14 | `original:portrait:14` |  | N1 |
| 9 | `original:notable:9` | 梅尔卡特 | 1 制图学者 | 阿母斯特丹（1 北欧） | 15 | `original:portrait:15` | = story KAO 15 梅尔卡特 | story |
| 10 | `original:notable:10` | 玛努埃尔１世 | 255 非设施人物（王宫/剧情） | —（记录为 0，非实际驻地） | 20 | `original:portrait:20` | = story KAO 20 葡萄牙国王 | story |
| 11 | `original:notable:11` | 卡洛斯１世 | 255 非设施人物（王宫/剧情） | —（记录为 0，非实际驻地） | 24 | `original:portrait:24` | = story KAO 24 西班牙国王（story 标待核，本表已对上） | story |
| 12 | `original:notable:12` | 苏莱曼大帝 | 255 非设施人物（王宫/剧情） | —（记录为 0，非实际驻地） | 29 | `original:portrait:29` | = story KAO 29 苏莱曼大帝 | story |
| 13 | `original:notable:13` | 亨利８世 | 255 非设施人物（王宫/剧情） | —（记录为 0，非实际驻地） | 27 | `original:portrait:27` | = story KAO 27 亨利 8 世 | story |
| 14 | `original:notable:14` | 佩特斯总督 | 255 非设施人物（王宫/剧情） | —（记录为 0，非实际驻地） | 37 | `original:portrait:37` | = story KAO 37 意大利总督（story 标待核，本表已对上） | story |
| 15 | `original:notable:15` | 耐普尔总督 | 255 非设施人物（王宫/剧情） | —（记录为 0，非实际驻地） | 28 | `original:portrait:28` | = story KAO 28 荷兰总督（story 标待核，本表已对上） | story |
| 16 | `original:notable:16` | 劳拉 | 255 非设施人物（王宫/剧情） | —（记录为 0，非实际驻地） | 30 | `original:portrait:30` | = story KAO 30 劳拉 | story |
| 17 | `original:notable:17` | 萨莎 | 255 非设施人物（王宫/剧情） | —（记录为 0，非实际驻地） | 127 | `original:portrait:127` | = story KAO 127 萨莎 | story |
| 18 | `original:notable:18` | 朱亚诺教授 | 2 学者（教学） | 那不勒斯（0 南欧） | 16 | `original:portrait:16` |  | N1 |
| 19 | `original:notable:19` | 沃尔夫博士 | 3 学者（教学） | 汉堡（1 北欧） | 17 | `original:portrait:17` |  | N1 |

### 5.3 港口 NPC（pub_npcs，30 人）

全部是酒馆里的女性（女侍、女老板、歌女、出纳）。KAO = 97 + id（已查实，第 2 节第 4 条）。

| id | key | 中文名 | 所在港 | 图块组 | 年龄 | KAO | 提议立绘 ID | 复用 | 批次 |
|---|---|---|---|---|---|---|---|---|---|
| 0 | `original:pub_npc:0` | 卡蕾珞娃 | 里斯本 | 0 南欧 | 38 | 97 | `original:portrait:97` | = story KAO 97 卡蕾珞娃（红鲸亭女老板） | story |
| 1 | `original:pub_npc:1` | 路琪亚 | 里斯本 | 0 南欧 | 16 | 98 | `original:portrait:98` | = story KAO 98 路琪亚（歌女） | story |
| 2 | `original:pub_npc:2` | 蒂迪亚 | 伊斯坦堡 | 2 伊斯兰 | 19 | 99 | `original:portrait:99` | = story KAO 99 蒂迪亚（酒馆出纳） | story |
| 3 | `original:pub_npc:3` | 罗拉 | 巴塞隆纳 | 0 南欧 | 20 | 100 | `original:portrait:100` |  | W1 |
| 4 | `original:pub_npc:4` | 特莱萨 | 马赛 | 0 南欧 | 17 | 101 | `original:portrait:101` |  | W1 |
| 5 | `original:pub_npc:5` | 玛琪露塔 | 热那亚 | 0 南欧 | 22 | 102 | `original:portrait:102` |  | W1 |
| 6 | `original:pub_npc:6` | 佳娜 | 威尼斯 | 0 南欧 | 17 | 103 | `original:portrait:103` |  | W1 |
| 7 | `original:pub_npc:7` | 密丽娜 | 雅典 | 0 南欧 | 21 | 104 | `original:portrait:104` |  | W1 |
| 8 | `original:pub_npc:8` | 乃丽 | 亚力山卓 | 2 伊斯兰 | 19 | 105 | `original:portrait:105` |  | W2 |
| 9 | `original:pub_npc:9` | 安娜 | 休达 | 0 南欧 | 20 | 106 | `original:portrait:106` |  | W1 |
| 10 | `original:pub_npc:10` | 艾莱奴 | 波尔多 | 1 北欧 | 23 | 107 | `original:portrait:107` |  | W1 |
| 11 | `original:pub_npc:11` | 莉莉安 | 伦敦 | 1 北欧 | 22 | 108 | `original:portrait:108` |  | W1 |
| 12 | `original:pub_npc:12` | 万塔 | 安特卫普 | 1 北欧 | 21 | 109 | `original:portrait:109` |  | W1 |
| 13 | `original:pub_npc:13` | 丽尔 | 阿母斯特丹 | 1 北欧 | 20 | 110 | `original:portrait:110` |  | W1 |
| 14 | `original:pub_npc:14` | 克拉蒂亚 | 汉堡 | 1 北欧 | 19 | 111 | `original:portrait:111` |  | W1 |
| 15 | `original:pub_npc:15` | 安娜 | 斯德哥尔摩 | 1 北欧 | 20 | 112 | `original:portrait:112` |  | W1 |
| 16 | `original:pub_npc:16` | 娜塔莉 | 里加 | 1 北欧 | 21 | 113 | `original:portrait:113` |  | W2 |
| 17 | `original:pub_npc:17` | 伊莎贝尔 | 哈瓦那 | 3 殖民地 | 24 | 114 | `original:portrait:114` |  | W2 |
| 18 | `original:pub_npc:18` | 阿美莉娅 | 马加里塔 | 3 殖民地 | 18 | 115 | `original:portrait:115` |  | W2 |
| 19 | `original:pub_npc:19` | 西尔必亚 | 里约热内卢 | 3 殖民地 | 18 | 116 | `original:portrait:116` |  | W2 |
| 20 | `original:pub_npc:20` | 维丽莎 | 圣约鲁吉 | 3 殖民地 | 19 | 117 | `original:portrait:117` |  | W2 |
| 21 | `original:pub_npc:21` | 伊尔玛 | 阿尔金岛 | 3 殖民地 | 21 | 118 | `original:portrait:118` |  | W2 |
| 22 | `original:pub_npc:22` | 哈拉 | 索法拉 | 3 殖民地 | 20 | 119 | `original:portrait:119` |  | W2 |
| 23 | `original:pub_npc:23` | 哈蒂 | 开罗 | 2 伊斯兰 | 22 | 120 | `original:portrait:120` |  | W2 |
| 24 | `original:pub_npc:24` | 萨莱 | 麦加 | 2 伊斯兰 | 20 | 121 | `original:portrait:121` |  | W2 |
| 25 | `original:pub_npc:25` | 康迪 | 果阿 | 6 印度 | 19 | 122 | `original:portrait:122` |  | W3 |
| 26 | `original:pub_npc:26` | 路基娅 | 麻六甲 | 3 殖民地 | 21 | 123 | `original:portrait:123` |  | W2 |
| 27 | `original:pub_npc:27` | 蒂蒂丝 | 班达 | 3 殖民地 | 18 | 124 | `original:portrait:124` |  | W2 |
| 28 | `original:pub_npc:28` | 美华 | 长安 | 4 中国 | 19 | 125 | `original:portrait:125` |  | W3 |
| 29 | `original:pub_npc:29` | 阿夏 | 长崎 | 5 日本 | 17 | 126 | `original:portrait:126` |  | W3 |

## 6. 复用说明

- **persons 69–78（剧情预留航海士）**：洛克、恩里克、多明戈、桑多、纪德、吉尔巴特、马休、凯麦隆、斯塔特、萨达姆就是 story 第 5 节的同名人物，直接用 story 的立绘。多明戈（KAO 33）在 story 里是阿尔伯特（KAO 21）的平民装差分，剧本中以〔搭船者〕出场。
- **persons 94、101（塞维尔酒馆）**：KAO 45、53 在剧情里是“塞维尔酒馆的水手甲/乙”，与这两名驻塞维尔的待雇航海士同脸，story 的优先级 3 条目就按这两人画。
- **persons 51、60**：KAO 83、87 剧情里借作“被俘海员”“刺客”。立绘按提督本人设计（荷兰提督、葡萄牙提督），剧情借用时显示同一张；若觉得不妥，可给剧情另做 `:story` 差分，由主导定。
- **notables**：0 执事麦克（= 管家麦克）、9 梅尔卡特、10–17 六位君主与总督及劳拉、萨莎，全部用 story 立绘。这顺便核实了 story 第 5 节三个“待核”：KAO 24 = 卡洛斯 1 世，28 = 耐普尔总督（荷兰），37 = 佩特斯总督（意大利）。另 facilities.md 第 4 节“君主”复用的 KAO 也由此对上。
- **pub_npcs 0–2**：卡蕾珞娃、路琪亚、蒂迪亚 = story KAO 97–99。
- **与店员立项的关系**：facilities.md 第 4 节的 `modern:clerk:barmaid:<图块组>` 是按文化区通用的女侍；本清单 27 名具名女侍是另一套（`original:portrait:100..126`）。哪个场景显示哪一套见第 9 节。
- PR #69 文本标签里“未绑定”的 5 族，本次能对上 3 个：搭船者 = KAO 33，麦克白 = KAO 95，夏洛克行长 = KAO 93（都在 story）；菲利普主教、出纳拉迪楠仍未找到。

## 7. 规格（引用 characters.md 第 2、3 节）

- 源图 896×1152（3:4）透明 PNG，腰上近景、大腿中部出画，头约占画高 1/4（主导 2026-10-26 选 B；第一版 1024² 四分之三身全画成了全身）；配色与六主角一致。
- 导出 `bust_512.png`（modern 版式半身）、`face_156.png`（classic 立绘框，内框 78 美术像素 × 2，四边至少留 4 输出像素 / 2 美术像素）和 `manifest.json`（实体 key 与别名、尺寸、锚点、视线朝向、能否左右翻转、来源 SHA）。目录按第 3 节方案为 `content/art/shared/portraits/portrait_<KAO>/`。
- 画风统一到若昂立绘的半写实动画画法（细线、三层柔和明暗、衣料与金属轻微质感）；服装按职业、地域、年代区分：提督按国籍海军/私掠船长，酒馆航海士按所在港文化区，海盗按母港（如 64、65 雷斯兄弟按阿尔及耳伊斯兰海盗）。
- 原版辨识特征：肤色、发色、发型外轮廓、脸型与原版 KAO 大致相似，逐人记录相似点、偏差、无法判断项。原版头像可以作生成参考，上色后的派生图可以入库（DEC-ORIGINAL-ASSETS；用户 2026-10-26 彻底取消“不许用原版图做参考”），做法见第 11 节。
- 画面中高清立绘按最终分辨率平滑缩放，不降到美术像素网格。
- 额度：本地生成不需逐次授权，同一作业不自动重试；外部付费调用需用户在设计师聊天里亲自授权。
- 通用池图片规格相同，但不要求原版相似度；同一国籍的池内要在年龄、脸型、发色、胡须上拉开差别。

## 8. 分批（主导 2026-10-22 定序）

整体排在设施背景、海战 B1、单挑推广之后。每批不超过 12 人，先交 1–2 人样本确认方向（沿用 #69 的约定）。

| 顺序 | 批次 | 内容 | 人数 |
|---:|---|---|---:|
| 1 | S | 剧情和结局要用的人：story 第 5 节的 KAO（如 30 劳拉、38 凯麦隆），按 story.md 分批交付，本清单中 27 个实体随之加别名 | 按 story |
| 2 | W1 | 南欧、北欧酒馆女侍：pub_npc 3–7、9–15 | 12 |
| 3 | W2 | 伊斯兰、殖民地、北欧余下女侍：pub_npc 8、16–24、26、27 | 12 |
| 4 | W3 | 印度、中国、日本女侍：pub_npc 25、28、29 | 3 |
| 5 | N1 | notables 新画：1–8、18、19（收藏家、制图学者、教学学者） | 10 |
| 6 | P1 | 地中海酒馆待雇航海士（固定头像）：85、83、87、91、97、102、103、79、80、82、93 | 11 |
| 7 | P2 | 北欧与远洋待雇航海士 98、99、109、110、108、118；伊斯兰海盗提督 64–67 | 10 |
| 8 | P3 | 葡萄牙、西班牙提督：6、7、10、13、15、18、19、20、23 | 9 |
| 9 | P4 | 奥斯曼、意大利提督：26–29、32、42、45、46、49 | 9 |
| 10 | P5 | 英国、荷兰提督：33、35、37、38、56、57、59 | 7 |
| 11 | G | 通用池 `modern:portrait:generic:<国籍>:<n>`，7 国 × 6 张 | 42 |

酒馆女侍共 30 人，各画各的；0–2 号复用剧情立绘（KAO 97–99），所以新画 27 人。

## 9. 主导答复（2026-10-22）

1. **ID 方案**：采用第 3 节，立绘按 KAO 号存，实体 key 只作别名。characters.md 第 3 节的 slug 规则已同步修改。“按人物求立绘 ID”的小函数和 `PortraitSlot.show_entity` 的调用方交线 4 做。
2. **随机头像**：走通用池 `modern:portrait:generic:<国籍>:<n>`，每国 6 张，共 42 张。
3. **pub_npc 的 KAO 号**：已查实，KAO = 97 + id（0–29 → 97–126），直接用 `original:portrait:<97+id>`。证据见第 2 节第 4 条。
4. **酒馆女侍**：用户定为照原版，30 位各画各的，其中 0–2 号复用剧情立绘，新画 27 人。设施组按文化区画的通用女侍（`modern:clerk:barmaid:<组>`）只在查不到人物立绘时兜底。
5. **借脸人物**：KAO 83、87 照原版共用提督 51、60 的立绘，不另画剧情差分。
6. **npc_research 文件**：找不到就不用，以本清单为准。12 张补充外观卡与 33 族文本标签不再单独立项；菲利普主教、出纳拉迪楠如果以后在剧情数据里出现，再补进来。

7. **#69 首批样本**：固定头像的 6 人按新规格重画（P3）。随机头像 5 人的小传留作通用池的参考。
8. **114 弗兰克·罗罗诺阿**：`post=unemployed`，却任舰队 61 的提督，可能是数据导入问题。这不影响立绘，只影响“身份”一栏，主导已转线 2 核查。

## 10. 对话接入（ART-12，契约 29）

非剧情对话经 `UiPort.show_portrait(kind, id, slot)` 指明说话人，表现层用 `PortraitIds.dialog` 按第 3 节的稳定 ID 现算立绘，画在右下框（对白框内右上角，正文让出同宽）或左上框（顶栏之下，垫与对白框同样式的底板）；设施名签跟着说话人显示名字，两处可同时显示，HD 皮肤套 `portrait.slot` 头像框。随机脸走第 3 节通用池（按所在港口归属国）；地区图暂用 `original:region:<序号>`，缺图不显示；国王窗暂画在右下框，名字与独立版式待补需求。

## 11. 对照原版头像重出（2026-10-26，88、89 首用）

用户要求“让玩过原版的人一眼认出”的人物，按下面的流程以原版 KAO 头像为参考重出。目前只有 88 希尔顿·雷斯（红胡子海雷丁）、89 艾登·雷斯这样做了；其余固定头像暂不重出（用户 2026-10-26），以后要用时照做。

1. **上色**：原版 KAO 是 64×80 索引图（`data/images/unbound/mod01_dos-ch_kao_lzw_m<NNN>_shader.idx.png`，R 通道是 0–7 的调色板序号），按忠实 2D 对话窗口的默认调色板 `MAIN.EXE:PALETTE:DS8C36-init`（`game/text/classic_palette.gd`）上色。**不拿灰度图当参考**，会把成品带灰（用户 2026-10-24）。
2. **做参考图**：上色图在原尺寸做 3×3 均值，把 PC-98 网点抖动揉成连续色，再双三次放大 8 倍、高斯模糊 3 像素，免得模型把网点画成纹理。脚本 `art_source/characters/20261026_other/make_kao_refs.py <数据目录> <KAO…>`，输出 `kao_refs/kao_<NNN>_colour.png`（原尺寸，供对照）与 `kao_<NNN>_ref.png`（参考图），都入库走 LFS。
3. **逐项写辨识特征**：本机放大看上色图，写脸型、发际线与发型、头发和胡须的形状与颜色、眼睛颜色、头巾或帽子、衣服颜色与样式、表情、脸的朝向，写进描述，**以原版为准**。例：88 原版没戴头巾，是高额秃顶、红发披肩、红色长须、蓝绿眼、青绿衣服斜挎皮带，不照“红胡子”的通行形象画红头巾深红袍。
4. **出图**：参考图接 `TextEncodeQwenImage21` 的 `image_1`（作业里写 `refs`），用文生图 `qwen21_t2i`，不做图生图（图生图会把网点和原版构图带进成品）。描述前加一句“以图 1 为身份参考，保持脸型、发际线、发须形状与颜色、眼色、表情、头部角度，按本系列画风重画，不要像素画，忽略蓝底”。取景同第 7 节，画风串删去 “cinematic wide 16:9 composition”。每人 4 个种子。作业写在 `make_jobs.py` 的 `REDO` 表里（`88k`、`89k`）。
5. **对比图**：每人一行，最左是上色原版放大（最近邻），右边 4 张新图，交用户挑。
6. **导出注意**：参考原版画出来的多是胸像特写，头约占画高 1/3；头像 face_156 按第 13 节的关键点规则取框，不用另调。

## 12. 交付（2026-10-26）

- 83 人全部入库：`content/art/shared/portraits/portrait_<KAO>/`，键 `original:portrait:<KAO>`（另有 `:bust`、`:face`），需求清单 `other_portrait` 三组，原 `pending.other_portraits` 删除。导出脚本 `art_source/characters/20261026_other/export.py`。
- 挑选：主导转达用户，由美术按规则代选（取景完整、脸清楚、动作自然，两张差不多取 ①），用户看总览图抽查。改取 ② 的 16 人（50、56、63、73、75、76、79、84、91、100、101、103、109、110、118、124）都是 ① 画到膝盖、靴子或长袜，人在画里偏小。88、89 用户亲选对照原版重出的 ②。
- 抽查要换人时，改 `export.py` 的 `PICK` 重新导出即可。

## 13. 头像 face_156 统一取框（2026-10-26）

用户指出不同头像覆盖的人物区域差得太多：原先按半身高度的固定比例取框，头小的人框进半个身子，头大的只框到脸。改为按人脸关键点取框，固定 KAO 头像、通用池与剧情立绘共 163 张一起重出：

- **检测**：`tools/art/face_landmarks.py --model <YuNet onnx>` 用 OpenCV 官方 YuNet（`face_detection_yunet_2023mar.onnx`，本机，不入库；依赖 `opencv-python-headless`，不在仓库依赖里）检测每张源图的双眼、鼻尖、两嘴角与人脸框，并按剪影量头顶（含头饰）和整个头的左右范围，写 `art_source/characters/face_landmarks.json`。163 张里 162 张检出；109 万塔仰头大笑 YuNet 未检出，用 MediaPipe BlazeFace 的结果人工补（脚本 `MANUAL`）。检测结果逐张叠图核对过。
- **取框**：`tools/art/face_crop.py`（用户 10-26 看对比图后定：收紧、按整个头居中）：
  - 尺子 F = √(眼嘴距 ÷ 0.36 × YuNet 人脸框高)，两种量的比值在 163 张里只差约 5%，取几何平均，减轻张嘴、胡子盖住嘴角、仰头的影响；
  - 一般情况：边长 1.7·F（头顶到下巴在框内，再留一点肩），鼻尖高度固定在框高 60% 处；
  - 高头饰（帽子、头巾、王冠、羽饰）按“头饰顶”和“下巴”两点定框：边长至少装下头饰顶（上留 4%）到下巴以下 0.22·F，框顶不低于头饰顶，此时鼻尖略低；
  - 横向：按整个头的左右范围居中（头顶到嘴之间剪影的最左、最右，含头发、头饰到另一侧脸颊或耳朵；用户 10-26 定），侧脸也不偏到一边；
  - 框超出源图时补透明，不把框推回画内；缩到 148 见方，四边留 4 像素。
  - 作废的两版：边长 4.6×眼嘴距（张嘴、大胡子的人忽大忽小）；2.2 倍脸高、只按鼻尖居中（留白太多，侧脸偏到一边）；鼻尖与头部中点平均居中（过渡版）。
- **贴边微调**（用户认可规则后，主导要求）：`tools/art/fit_face_edges.py` 扫每张，头顶到嘴之间的剪影（含蓬发、宽檐帽、头巾尾）若碰到左右框边（左右各留 3.5%），就按单张平移；放不下再放大边长。结果写进 `face_landmarks.json` 的 `adjust`（`dx`、`scale`），重新检测时保留，refit 可复现。2026-10-26 共调 70 张，其中 35 张放大（最大 1.35 倍，池6_00 的头巾尾）；调后扫描无贴边。
- **重出**：`tools/art/refit_faces.py` 只改 face_156.png 与 manifest 的 `assets.face`（新增 `eyes_px`、`mouth_px`、`nose_px`，删去按旧框算的 `face_center_px` 等）；`--check` 核对现有文件与规则一致。各导出脚本跑完后都要再跑一次 refit。
- 六主角的头像不在本次范围。
- **设施店员补头像**（RC-165，2026-11-02）：对话框说话人像章（docs/art/ui-hd2d.md §6.1.1）要用店员头像，96 个 `clerk_*` 目录原来都没有 face_156。`face_landmarks.py` 与 `fit_face_edges.py` 加了 `--only <前缀>`，只重算这些条目、其余原样保留（免得换 OpenCV 版本挪动已定稿的 163 张）；店员清单的源图路径按仓库根写（`path_basis: repository_root`），脚本已按它解析。96 张全部由 YuNet 检出（OpenCV 5.0），47 张按贴边规则微调（补给港守备兵戴头盔，放大 1.4 倍）。总览 nk2-docs-validation/rc165/clerk_faces.jpg。
