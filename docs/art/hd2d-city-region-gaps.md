# 城市按区美术：各区缺图表（RC-131，线 1，2026-10-30）

城市构件贴图按文化区取 `hd2d:city:{区}:{种类}:{键}`。RC-131 起，本区没登记的图不再走 `ArtResolver.resolve`（发布包严格模式会把它记成缺图，北欧单挑侧视取景每次都报 ART_STRICT_MISSING），改由 `Hd2dCityArt.texture` 只取已登记的图，没有就按下表的退路处理，缺的 id 记在 `Hd2dCityGeometry.art_gaps`。

缺图时的退路（不改变现有画面，只是不再报错）：

| 种类 | 用在 | 缺图时 |
|---|---|---|
| mat 墙、屋面（wall_*、roof_*、plaster_a） | 分户房屋 | 先按 `*_materials_fallback`（wall_a、roof_a/b），再缺用类别底色 |
| mat shutter_plank | 外推窗扇 | 纯色木板（`SHUTTER_COLOR`） |
| mat prop_* | 道具低模 | 退回南欧同名图，再缺用底色 |
| mat ground_*、quay 等图块材质 | 地面、图块模型 | 退回南欧同名图，再缺用部件颜色 |
| decal | 立面贴花 | 不贴（窗洞底换别的已有贴花或暗色） |
| flora | 植被 | 保留盒体或低模树 |
| prop | 图块道具 | 回退南欧版（摆法写 `region_fallback: false` 的不回退），再缺保留盒体 |

## 请美术补的图（按优先级）

1. **shutter_plank**：north_europe、islamic。北欧、伊斯兰区的分户房屋都会请求，现在是纯色木板（RC-131 现场）。
2. **prop_clay、prop_cloth、prop_iron、prop_leaf、prop_plaster、prop_rope、prop_stone、prop_wood**：north_europe（已有道具低模，现在借南欧的图）；伊斯兰区按需补。另有 **prop_bark、prop_leaf_dark**（低模树干、深色树叶）九区都没有，现在用底色。
3. **plaster_a**：north_europe、islamic 目前由各区 `wall_materials` 覆盖，不请求；其余区若以后启用分户房屋，连同 roof_slope_a/b、window_plank、window_lattice、shutter_plank 一起补。
4. **cross**（图块道具十字）只有南欧，其余区借南欧版。

## 全表

✓ 为已登记，**缺** 为该区没有（由 `content/art/hd2d/index.json` 统计）。

| 种类 | 键 | south_europe | north_europe | islamic | americas | africa | southeast_asia | china | japan | india |
|---|---|---|---|---|---|---|---|---|---|---|
| decal | arch | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| decal | arch_blind | **缺** | **缺** | ✓ | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** |
| decal | awning | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| decal | balcony | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| decal | door_gate | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| decal | door_house | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| decal | eave_row | ✓ | ✓ | ✓ | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** |
| decal | ornament | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| decal | window_large | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| decal | window_lattice | ✓ | ✓ | ✓ | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** |
| decal | window_plank | ✓ | ✓ | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** |
| decal | window_small | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| decal | window_upper | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| flora | date_palm | **缺** | **缺** | ✓ | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** |
| flora | shrub | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| flora | tree_a | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| flora | tree_b | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| mat | ashlar | **缺** | **缺** | ✓ | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** |
| mat | ashlar_ochre | **缺** | **缺** | ✓ | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** |
| mat | chimney | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| mat | chimney_cap | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| mat | grave_cross | ✓ | ✓ | **缺** | ✓ | ✓ | ✓ | **缺** | **缺** | **缺** |
| mat | grave_ground | ✓ | ✓ | **缺** | ✓ | ✓ | ✓ | **缺** | **缺** | **缺** |
| mat | ground_ashlar | ✓ | ✓ | ✓ | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** |
| mat | ground_dirt | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| mat | ground_earth | ✓ | ✓ | ✓ | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** |
| mat | ground_grass | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| mat | ground_paving | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| mat | ground_plaza | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| mat | ground_square | ✓ | ✓ | ✓ | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** |
| mat | ground_street | ✓ | ✓ | ✓ | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** |
| mat | pier | **缺** | **缺** | ✓ | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** |
| mat | plaster_a | ✓ | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** |
| mat | prop_brass | **缺** | **缺** | ✓ | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** |
| mat | prop_clay | ✓ | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** |
| mat | prop_cloth | ✓ | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** |
| mat | prop_iron | ✓ | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** |
| mat | prop_leaf | ✓ | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** |
| mat | prop_plaster | ✓ | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** |
| mat | prop_rope | ✓ | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** |
| mat | prop_rug | **缺** | **缺** | ✓ | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** |
| mat | prop_stone | ✓ | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** |
| mat | prop_wood | ✓ | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** |
| mat | quay | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| mat | roof_a | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| mat | roof_b | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| mat | roof_slope_a | ✓ | ✓ | ✓ | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** |
| mat | roof_slope_b | ✓ | ✓ | ✓ | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** |
| mat | seawall | **缺** | **缺** | ✓ | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** |
| mat | shutter_plank | ✓ | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** |
| mat | timber | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| mat | wall_a | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| mat | wall_b | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| prop | cross | ✓ | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** | **缺** |
| prop | grave_cross | **缺** | **缺** | **缺** | ✓ | ✓ | ✓ | **缺** | **缺** | **缺** |
| prop | local_1 | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| prop | local_2 | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| prop | local_3 | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| prop | local_4 | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| prop | slipway | ✓ | **缺** | ✓ | ✓ | ✓ | ✓ | **缺** | **缺** | **缺** |
| prop | slipway_long | **缺** | **缺** | **缺** | ✓ | ✓ | ✓ | **缺** | **缺** | **缺** |

## 房屋与地面按现行规则会请求、但本区没有的键

- south_europe：无
- north_europe mat:shutter_plank
- islamic mat:shutter_plank
- americas decal:window_lattice, decal:window_plank, mat:plaster_a, mat:roof_slope_a, mat:roof_slope_b, mat:shutter_plank
- africa decal:window_lattice, decal:window_plank, mat:plaster_a, mat:roof_slope_a, mat:roof_slope_b, mat:shutter_plank
- southeast_asia decal:window_lattice, decal:window_plank, mat:plaster_a, mat:roof_slope_a, mat:roof_slope_b, mat:shutter_plank
- china decal:window_lattice, decal:window_plank, mat:plaster_a, mat:roof_slope_a, mat:roof_slope_b, mat:shutter_plank
- japan decal:window_lattice, decal:window_plank, mat:plaster_a, mat:roof_slope_a, mat:roof_slope_b, mat:shutter_plank
- india decal:window_lattice, decal:window_plank, mat:plaster_a, mat:roof_slope_a, mat:roof_slope_b, mat:shutter_plank
