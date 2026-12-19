# 十六世纪港城首轮实景审查

## 交付边界

沿用 RC-457 的宫堡与取景逻辑，按 RC-409 重新生成后台搭城预热数据。街屋、门楼与屋顶由 Sculta 建模，Blender 生成纹理、分面投影、合并后输出 GLB。运行时依旧由 Godot 搭城。

- 欧洲、黑海与东地中海共 35 港，666 个街屋地块和六座宫门，329 个有效入口。英国、低地国家、汉萨城市、北欧木港、伊比利亚、意大利沿岸和奥斯曼港口分配不同的屋型组合。原有的城墙侧翼、部分院落、宗教建筑、码头及附属物仍参与组景。
- 另有 42 个常规港口，包括北非、撒哈拉以南非洲、新大陆、南亚及大西洋岛屿。19 个补给港共用底图并按文化区选屋。共登记 50 件 GLB，当前地图预热实际列出 49 件，sahel_hall 作为备用。
- 130 份港口数据中有 96 份使用新街屋，合计 1,255 个街屋地块。19 张底图中把 23 处没有功能入口的房屋改成街道或小广场，新增 795 个可达站位。其余主要调整分户、门前退距和街道轮廓。港岸、城墙、街道走向及各区路网仍有沿用底图之处。后续逐城改路网时优先处理过大的空地、直角岸线和重复的远景。
- 中日和东南亚现有模型及街区配置保留。抽查泉州、澳门、河内、长安、堺、长崎、马六甲和巴赛。堺和长崎的前排屋顶在淡出时仍会叠在人物下半身，优先调前排退距及淡出触发范围。中式街区可细化门前铺装与土路的接缝。马六甲的砌体立面建议另核年代。西亚保留既有方案，伊斯坦布尔和特拉布宗列入本轮。

## 年代与形制

游戏开局为 1522 年。这版依据十六世纪可见的形制做设计，含当时仍在使用的更早建筑。图中城堡承担游戏的王宫功能，位置、构图与比例经过压缩。没有做逐年复原或逐栋断代。

| 港口或地区 | 设计依据和取舍 |
|---|---|
| 伦敦 | 都铎木构与白塔分层。按[英国皇家宫殿管理机构的记录](https://www.hrp.org.uk/tower-of-london/history-and-stories/50-facts-about-the-tower-of-london/)，白塔四角小穹顶增于 1533 年，比开局晚 11 年。 |
| 阿姆斯特丹 | 参照[荷兰国立博物馆藏 1544 年鸟瞰图](https://www.rijksmuseum.nl/nl/collectie/object/Plattegrond-van-Amsterdam-1544--4e60d0bab076766b1d7a6a564c1b9c42)的窄面街屋和密集屋脊。砖砌水堡借鉴[穆伊登城堡](https://muiderslot.nl/en/discover-the-muiderslot/)，借用其体量，未将现存修复外观当作当年市中心王宫。 |
| 里斯本 | [里斯本市政历史资料](https://geo.lisboa.pt/fileadmin/geo/difusao/Publicacoes/historiadelisboatemposforteslivro.pdf#page=45)记载河岸宫塔楼自 1580 年起改造。去掉试制版晚期穹顶，用瓦坡顶、檐廊和白墙。未采用地震后重建的广场立面。 |
| 塞维利亚 | 参考[王宫资料中的佩德罗一世宫殿](https://alcazarsevilla.org/wp-content/uploads/2024/11/reales_alcazares_cuaderno_12-16-compressed.pdf#page=19)，简化 1364 至 1366 年建造的门面，保留彩饰门框与内院，不使用外露金色大穹顶。 |
| 热那亚 | 参考[总督宫沿革](https://palazzoducale.genova.it/en/il-palazzo/la-storia/)，取早期塔楼、拱廊和分段体量，舍去后世统一改造的大立面。 |
| 伊斯坦布尔 | 以[托普卡帕宫第二庭院的迎礼门](https://topkapipalacemuseum.org/en/second-courtyard)为参考，保留双塔夹门的轮廓。门扇有 1524 至 1525 年的记录。 |
| 非洲 | [廷巴克图](https://whc.unesco.org/en/list/119/)用土墙、扶壁和木构件。东非沿岸参照[拉穆](https://whc.unesco.org/en/list/1055)的珊瑚石和木构传统，与北非平屋顶、西非草顶聚落分开。 |
| 新大陆 | 参考[佛罗里达自然历史博物馆的加勒比考古资料](https://www.floridamuseum.ufl.edu/caribarch/education/tc-peoples/)，圆屋、长屋和早期商站并置。泰诺形制只提供加勒比参考，南美沿岸仍需补当地材料与聚落证据。 |
| 南亚 | [喀拉拉传统建筑](https://www.keralatourism.org/faq/what-makes-keralas-traditional-architecture-unique)用于坡屋面、深檐与木构选择。[果阿建筑群](https://whc.unesco.org/en/list/234/)跨多个时期，未将整组现存教堂照搬进早期葡萄牙商站。 |

## 地图和入口

1. 底图补丁在 content/maps/city_patches.json，按原门位和图块组匹配。门格、设施编号和原剧情判定保持不变。采用同一份 CityMapPatches 构建游戏、测试与预热地图。
2. content/hd2d/city_frontages.json 按文化区与地图号覆盖分户。缺模型时保留 city_props.json 底层规则。宽地块先围绕两格入口分户，再把门轴放到格中，保留门框尺度。逐栋复制顶点，避免共用模型被反复拉伸。
3. 从真实门面向南按 44° 做保守净空检查，南侧建筑先退台再限高。六处宫门独立对正，向北增加仅供取景的街景，玩家边界保持不变。
4. 从各港码头南侧按静态碰撞可达性检查，排除空门占位和越界记录，入口作为终点。695 个入口可达，其中 657 个用街屋门轴检查，6 个宫门单独校验，32 个不对应街屋的场地入口保留。静态检查不包含动态行人、任务条件或逐个进入室内的测试。
5. 实录通过测试场景定位，按方向键驱动，逐帧采集 Metal 游戏视口。并非连续存档航行，也不用于推断实时帧率。只在 Apple M4 的 macOS 上实录。

## 复现

- 安装 Sculta CLI 与 Blender，设置 BLENDER 指向可执行文件，运行 `bash tools/hd2d/harbor16/bake.sh`。默认输出到已被 `.gitignore` 忽略且带 `.gdignore` 的 `build/bake16`（也可通过环境变量 `BAKE16_DIR` 指向仓库外目录），含实验屋型。按 `content/art/hd2d/city/manifest.json` 选取正式模型，更新哈希与美术索引。美术源目录不会被脚本覆盖。
- 配套的 `content/hd2d/city_frontages.json`、`test_hd2d_city_frontage.gd` 与 324 份港城定稿资产随本地定稿分支 `art/rc457-harbor-final`（`1a28ea3d8`）交付；在整合树合入定稿内容后再运行 `python3 tools/hd2d/build_desc_index.py`、设置 `NEWKOUKAI2_DATA` 运行 `godot --headless --path . --script res://tools/hd2d/city_prewarm.gd`，完成后再次生成描述索引。
- 验证 tests/data/test_city_map_patches.gd、tests/game/test_hd2d_city_frontage.gd、test_hd2d_city_camera_zoom.gd、test_city_prewarm_bake.gd 和 test_rc409_worker_no_sync.gd。地图数据缺失时应视为未验。
