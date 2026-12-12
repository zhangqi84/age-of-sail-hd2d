# 需求：HD-2D 海战海面与岸图（docs/art/hd2d-battle-coast-paintings.md §5）   验收：无（RC-450 回归）
# 出处：RC-425 实拍。北欧西岸 west_v2 礁石外侧一条平色深蓝，与海面浅水在规则岸线上接成笔直竖线。原因是这类图
# 海水为平色、对齐线外没画浅水渐变，淡入段取到的全是平色深海。修法：tools/hd2d/coast_shore_start.py 量出岸边特征
# 起点写进 manifest，运行时只把海侧透明度淡入往陆侧加宽 clamp(起点 − 0.1, 0, 0.6) 格，淡入不越过礁石、崖脚起点；
# 取图坐标一概不动。起点在对齐线上的图（北欧 north_v2 等）加宽为 0，画面不变（统一加宽曾把崖脚淡成半透明）。
extends GutTest


func _art() -> ArtResolver:
	return ArtResolver.new("res://data", "res://content/art")


## 运行时从与图同目录的 manifest 读到起点；没有记录的图为 -INF。
func test_start_read_from_manifest() -> void:
	var art: ArtResolver = _art()
	assert_almost_eq(
		BattleCoastPaint.shore_start_of(art, &"hd2d:battle:coast:nordic:west:v2"), 1.5, 0.0001
	)
	assert_almost_eq(
		BattleCoastPaint.shore_start_of(art, &"hd2d:battle:coast:nordic:north:v2"), 0.0, 0.0001
	)
	assert_true(
		is_inf(BattleCoastPaint.shore_start_of(art, &"hd2d:battle:coast:mediterranean:east:v1")),
		"地中海符合版式，不记"
	)
	assert_true(is_inf(BattleCoastPaint.shore_start_of(null, &"x")))


## 加宽量：淡入不吃特征（起点以内不淡），上限 0.6；没记录、起点在对齐线上的图为 0。
func test_fade_never_reaches_features() -> void:
	assert_almost_eq(BattleCoastPaint.shore_fade(-INF), 0.0, 0.0001)
	assert_almost_eq(BattleCoastPaint.shore_fade(0.0), 0.0, 0.0001, "north_v2：崖脚从对齐线开始，不加宽")
	assert_almost_eq(BattleCoastPaint.shore_fade(0.125), 0.025, 0.0001)
	assert_almost_eq(BattleCoastPaint.shore_fade(0.5), 0.4, 0.0001)
	assert_almost_eq(BattleCoastPaint.shore_fade(1.5), 0.6, 0.0001, "west_v2：上限 0.6")
	for start: float in [0.125, 0.25, 0.5, 1.0, 2.25]:
		var end: float = BattleCoastPaint.EDGE_FADE + BattleCoastPaint.shore_fade(start)
		# 淡入段之后取图 rule = d − 0.2：起点落在规则距离 start + 0.2，淡入终点至多到这里。
		assert_true(end <= start + 0.2 + 0.0001, "start=%.3f 淡入终点不越过起点" % start)


## 只动透明度淡入终点：取图坐标不含 shore_fade；淡入起点不动（规则海格仍完全透明，sea_leaks 照旧）；
## 噪声只往回收，不越过起点。
func test_shader_only_widens_alpha() -> void:
	var code: String = BattleCoastPaint.SHADER.code
	assert_string_contains(code, "uniform float shore_fade = 0.0;")
	assert_string_contains(
		code, "+ shore_fade * same * (0.9 + 0.1 * edge_bend(p + vec2(7.1, 23.3))),"
	)
	assert_eq(code.count("shore_fade *"), 1, "只用在透明度淡入终点")
	assert_lt(
		BattleCoastPaint.EDGE_FADE + BattleCoastPaint.SHORE_FADE_MAX,
		BattleTerrainFields.PAINT_GROUND_SHELF,
		"加宽后的淡入终点仍在地面压在水下的那段内（底下是浅水，不露地面）"
	)
