# 需求：HD-2D 海战海面与岸图（docs/art/hd2d-battle-coast-paintings.md §5）   验收：无（RC-419 第三轮回归）
# 出处：RC22 实机里斯本西南东岸黄昏第 5 回合：林地一直画到水边、没有沙滩礁石、青色浅水只剩一线、碎浪成等宽点带。
# 原因：岸图只按开战视窗一条岸线 coast_line 刚性平移，视窗跟船挪开后，这段直岸的规则岸线比 coast_line 更靠海
# （gap > 0.8），落进错开分支的 behind：只留约 0.2 格细沙边，岸图的浅水、浪、沙、礁石整段被内陆林地顶掉。
# 修法：与挑中岸线同向的这类直岸，按规则岸线距离取完整过渡带；侧岸、拐角照 RC-424 只留细沙边。
extends GutTest


## 同向、规则岸线更靠海：过渡带保留到规则岸线内约 0.6 格，1.2 格起才完全是内陆图。
func test_same_facing_behind_shore_keeps_full_band() -> void:
	var keep: float = BattleCoastPaint.behind_keep(-1.0, 0.0, 1.0)
	assert_almost_eq(keep, 1.0, 0.0001, "gap 1.5 格、同向：全量保留过渡带")
	assert_almost_eq(BattleCoastPaint.shore_rim(0.5, keep), 0.0, 0.0001, "规则岸线内 0.5 格仍是岸图过渡带")
	assert_almost_eq(BattleCoastPaint.shore_rim(0.6, keep), 0.0, 0.0001, "0.6 格起才开始回内陆")
	assert_almost_eq(BattleCoastPaint.shore_rim(1.2, keep), 1.0, 0.0001, "1.2 格回到内陆图")


## 侧岸、拐角（same 为 0）与挑中岸线相符处（gap 小）照旧：只留细沙边，RC-424 认可的北岸与弯角不变。
func test_side_and_matching_shores_unchanged() -> void:
	assert_almost_eq(BattleCoastPaint.behind_keep(-1.0, 0.0, 0.0), 0.0, 0.0001, "侧岸不保留过渡带")
	assert_almost_eq(BattleCoastPaint.behind_keep(0.3, 0.0, 1.0), 0.0, 0.0001, "gap 0.2 格：不算错开")
	assert_almost_eq(BattleCoastPaint.behind_keep(1.5, 0.0, 1.0), 0.0, 0.0001, "规则岸线更靠内陆：不动")
	for d: float in [-0.15, 0.05, 0.3]:
		assert_almost_eq(
			BattleCoastPaint.shore_rim(d, 0.0),
			BattleCoastPaint.side_rim(d),
			0.0001,
			"keep 0 同 side_rim"
		)


## 沿岸 gap 从相符到错开连续变化，过渡带没有跳变。
func test_keep_is_continuous_along_shore() -> void:
	var last: float = BattleCoastPaint.behind_keep(0.5, 0.0, 1.0)
	for step: int in range(1, 41):
		var a: float = 0.5 - step * 0.03
		var now: float = BattleCoastPaint.behind_keep(a, 0.0, 1.0)
		assert_lt(absf(now - last), 0.12, "a=%.2f 相邻差 %.3f" % [a, absf(now - last)])
		last = now


## 着色器与 gd 同一算法；取图离岸有上限（不取到房屋）。
func test_shader_matches() -> void:
	var code: String = BattleCoastPaint.SHADER.code
	assert_string_contains(code, "float keep = same * smoothstep(0.4, 0.8, gap);")
	assert_string_contains(
		code, "rim = mix(rim, smoothstep(1.1, 1.7, d + coast_shift + side_bend * 0.3), keep);"
	)
	assert_string_contains(code, "edge = mix(edge, beach_far, keep);")
	assert_lt(code.find("float rim = "), code.find("float keep = "), "keep 在原 rim 之后混入")
	# 取图离岸上限 1.25 格：各图房屋在约 1.5 格以外。
	assert_string_contains(code, "min(coast_shift - 0.4 + (d - fade_to), 1.25)")
