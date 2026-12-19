# 里斯本宫城与港区

RC-457、RC-409，沿用十六世纪港城街坊层。本次只替换里斯本。地图覆盖记录为 DEC-LISBON-ALCACOVA。

## 设计与依据

[圣若热城堡的王宫说明](https://castelodesaojorge.pt/en/castle/national-monument/the-royal-palace/)记载了旧王宫与中世纪城堡的连接。[里斯本市政资料](https://informacao.lisboa.pt/fileadmin/portal/temas/urbanismo/planos_pormenor/baixa_pombalina/pecas_escritas/relatorio_anexos/pp_baixa_pombalina_relatorio_2010.pdf#page=37)则记述了河岸宫和港区的发展。这两处建筑在历史上分属不同地点。为保留原游戏港口与王宫的相对位置，本图用北侧宫城概括王权所在，南侧直接接入河港。它是游戏化合成布局，未按 1522 年真实街道比例复原。

- 宫城以方塔、门洞和带垛口的外墙围合，石墙两端接侧墙直至河岸。瓦顶宫室退入内院，主门和门楼共用一根中轴。原横贯北区的水面改为通行广场，两片果园之间是主街。
- 街区按商街、教堂、东市、码头分置。地面为米制烘焙的石板、卵石、土路、树池与岸沿，保留港池水面。宫门前的罗盘纹为原创导向图案。[里斯本市档案馆的铺路研究](https://www.lisboa.pt/fileadmin/informacao/publicacoes/arquivo_municipal/Cadernos_Arquivo_Municipal_17.pdf#page=159)提到近代花式铺路的发展，未引入十九世纪的黑白波浪街面。
- 伞松、柏树和橙树分别建模，按每棵树、每个摊位和每座水池的网格边界记录遮挡。模型按整城原点输出，裁段另减原点。城外屋顶为远景。该图保留原设施、码头水线和 11 个有效入口。

## DOS 街区密度与府邸

用未叠加城市补丁的 `maps/city/000.json` 和对应 DOS 港口图块复核。按城墙以南连续屋顶计数，府邸的冠楼和基座合算一处，银行和交易所的长屋合算一处。除去王宫、城墙、泊位和园林，共 9 栋主体、2 座小棚。街头布篷是可单独淡出的摆设，不作街屋统计。设施入口另计，南城 10 个、王宫 1 个。

- 上一版在建模时分出了 36 个街屋单元。本图启用 `whole_plot` 并取消二次分户，保留 11 个地块。其他港口仍按各自的分户配置处理。
- 府邸原地块被拆为 5 栋，带门的一栋只占 6×9 格。新宅院占 21×16 格，门格仍为 (69, 49)。正厅、侧廊、前院和门楼共用一个模型。院落只作外观，沿用原来在街门进入设施的规则。从西、南两条街道接近时镜头拉远，门前取景区与普通街道取景区互不覆盖。
- 南街商馆的银行和交易所门格分别为 (31, 59)、(41, 59)。模型以西门为原点，`second_axis` 指明东门的局部横坐标。两门之间与外侧墙面分段适配，门前提示各自触发。

## 烘焙与验证

> **配套基线说明**：`content/hd2d/city_frontages.json`、里斯本定稿模型/贴图及 `test_lisbon_precinct.gd`、`test_hd2d_city_frontage.gd` 随本地定稿分支 `art/rc457-harbor-final`（`1a28ea3d8`）交付，须先在本地整合树合入配套内容基线再执行以下烘焙与测试命令。

在整合树根目录使用带 NumPy、Pillow 的 Python 3 运行以下命令。预热需要环境变量 NEWKOUKAI2_DATA 指向已构建数据。

```sh
python3 tools/hd2d/lisbon/build.py
python3 tools/hd2d/build_art_index.py
python3 tools/art/art_manifest.py
python3 tools/hd2d/build_desc_index.py
godot --headless --path . --script res://tools/hd2d/city_prewarm.gd
python3 tools/hd2d/build_desc_index.py
```

plan.py 管地块与实心格。estate.py、garden.py 和 palace.py 共用 mesh.py 的单材质网格、墙石和屋瓦。paving.py 为街区离线铺装。变更街坊时须同步核对场地边界、模型和地面。

tests/game/test_lisbon_precinct.gd 用 CityWalkRules 的落点和 CityMapRules 的双脚碰撞检查可达性，并检查分户数量、府邸尺度、双门、走近时的镜头、主街、树池、铺装与遮挡。test_hd2d_city_frontage.gd 核对门轴、立面和屋顶净空。test_rc409_worker_no_sync.gd 核对后台搭城。

实机演示在 Apple M4 上用 Godot 4.7.2 Metal 录制，视频无声。巡览用调试相机隐藏界面及雾，行走用测试夹具向城市视图输入按键，按游戏走格规则移动，镜头间重置起点。未验证全部室内流程或其他平台。
