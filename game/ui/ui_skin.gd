# 界面皮肤（C1 起只剩高清皮肤）：按素材清单读取九宫格，所有图像都经过 ArtResolver。
# id 以 "hd2d." 开头，读 shared/ui_hd2d/manifest.json，按清单的 rendering.filter 与
# source_scale.pixels_per_unit 线性缩放；apply() 由 UiSkinHd 构建主题（docs/art/ui-hd2d.md）。
class_name UiSkin
extends RefCounted

# 16px箭头加4px框外空隙；相邻按钮再留4px，正文列不使用此间距。
const SELECTION_GUTTER: float = 20.0
const SELECTION_SPACING: float = 24.0
## HD 九宫格在边框宽度之外的统一内边距（设计像素）：文字、图标与边框、装饰角至少隔开这么多。
const HD_INNER_PAD: float = 8.0
## 大文字框（对话框、说明栏）四边留白：半行字高（用户 10-29 定，约 14–16 设计像素）。
const HD_TEXT_PAD: float = 15.0
const SOURCE_TEXTURE_META: StringName = &"ui_skin_source_texture"
const SOURCE_MARGINS_META: StringName = &"ui_skin_source_margins"
const SOURCE_BASIS_META: StringName = &"ui_skin_source_basis"
const SOURCE_LINEAR_META: StringName = &"ui_skin_source_linear"
const HD_PREFIX: String = "hd2d."
const HD_MANIFEST: String = "shared/ui_hd2d/manifest.json"

static var _facility_theme_key: String = ""
static var _facility_cached_themes: Dictionary[bool, Theme] = {}
static var _facility_base: Theme
static var _facility_font: Font
static var _texture_factor: float = -1.0
static var _scaled_textures: Dictionary[String, Texture2D] = {}
## 缓存项的源贴图（弱引用，键同 _scaled_textures）：源贴图释放后清掉对应项。键用源的实例号，
## 换会话会换新的 ArtResolver，同一张图每次都是新实例；不清理时每局多存一份（M7-6 长跑每圈 +2 个对象）。
static var _scaled_sources: Dictionary[String, WeakRef] = {}
## 导出特性查询；测试可替换以模拟 art_release，不在正式代码里改（同 ViewSet.feature_probe）。
static var feature_probe: Callable = OS.has_feature


## 命令行界面参数。--ui-skin= 已随像素皮肤退役（C1 第二步）：hd 是唯一的皮肤，照旧接受；
## 别的取值（如旧的 b）忽略，记一条诊断。
static func configure_from_args(args: PackedStringArray) -> void:
	for argument: String in args:
		if argument.begins_with("--ui-skin="):
			var value: String = argument.trim_prefix("--ui-skin=")
			if value != "hd":
				Diagnostics.warn(&"ui.skin_option_retired", {"value": value})
		elif argument.begins_with("--button-tier="):
			var tier: StringName = StringName(argument.trim_prefix("--button-tier="))
			if UiSkinHd.BUTTON_TIERS.has(tier):
				UiSkinHd.button_tier = tier


## 禁用行的字色：ui-hd2d.md §2 的禁用灰（UI-6，V2 提亮）。
static func disabled_ink() -> Color:
	return UiSkinHd.DISABLED


## 界面正文字体：统一用平滑黑体（ui-hd2d.md §3）。参数是旧调用传入的像素字，已不用。
static func body_font(_pixel: Font) -> Font:
	return UiSkinHd.font()


## 界面默认字号（设计单位）：菜单项 18。
static func body_size() -> float:
	return UiSkinHd.MENU_SIZE


## 界面按线性过滤绘制。只设在界面根节点，不影响场景。
static func prepare_root(control: Control) -> void:
	control.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


## 取贴图与清单行：读高清清单，并把清单级的过滤方式与源倍率并入行。像素皮肤的清单已删（C1），
## 不带 "hd2d." 前缀的 id 记错误、返回空图。
static func _select(art: ArtResolver, id: StringName) -> Array:
	var key: String = String(id)
	if not key.begins_with(HD_PREFIX):
		Diagnostics.error(&"ui.skin_id_retired", {"id": id})
		return [null, {}]
	# RC-411：清单经 ArtResolver 按完整路径缓存；原先每取一张切图都重读重解析（打开菜单单帧 20 多毫秒）。
	var path: String = art.art_directory.path_join(HD_MANIFEST)
	var manifest: Dictionary = art.document(path)
	var row: Dictionary = {}
	var wanted: String = key.trim_prefix(HD_PREFIX)
	var rows: Dictionary = art.document_rows(path)
	if rows.has(wanted):
		var found: Dictionary = rows[wanted]
		row = found.duplicate(true)
	if not row.is_empty():
		var rendering: Dictionary = manifest.get("rendering", {})
		var scale: Dictionary = manifest.get("source_scale", {})
		row["filter"] = rendering.get("filter", "linear")
		row["basis"] = scale.get("pixels_per_unit", 2)
	var texture: Texture2D = art.resolve(StringName("ui:" + key), &"shared") as Texture2D
	return [texture, row]


static func box(art: ArtResolver, id: StringName) -> StyleBoxTexture:
	var result: StyleBoxTexture = StyleBoxTexture.new()
	var selected: Array = _select(art, id)
	var original: Texture2D = selected[0]
	var row: Dictionary = selected[1]
	var linear: bool = str(row.get("filter", "nearest")) == "linear"
	var basis: float = row.get("basis", 1.0)
	if str(row.get("filter", "nearest")) not in ["nearest", "linear"] or basis <= 0.0:
		Diagnostics.error(&"ui.skin_row_invalid", {"id": id})
		return result
	var ratio: float = UiScale.factor / basis
	result.texture = _scaled_texture(original, ratio, linear)
	# 随StyleBox复制保留原图与原始切片，设施专用采样不能反推已取整的像素。
	result.set_meta(SOURCE_TEXTURE_META, original)
	result.set_meta(SOURCE_BASIS_META, basis)
	result.set_meta(SOURCE_LINEAR_META, linear)
	var original_margins: PackedFloat64Array = PackedFloat64Array([0, 0, 0, 0])
	# #265复审：边与中心按皮肤规格平铺，不放大窗口中心的单像素装饰。
	result.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	result.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	if not row.is_empty():
		var horizontal: String = str(row.get("axis_stretch_horizontal", "tile"))
		var vertical: String = str(row.get("axis_stretch_vertical", "tile"))
		for value: String in [horizontal, vertical]:
			if value not in ["tile", "stretch", "tile_fit"]:
				Diagnostics.error(&"ui.skin_axis_invalid", {"id": id, "value": value})
				result.texture = null
				return result
		result.axis_stretch_horizontal = _axis_mode(horizontal)
		result.axis_stretch_vertical = _axis_mode(vertical)
		var margins: Array = row.get("margins", [0, 0, 0, 0])
		for side: int in 4:
			var margin: float = margins[side]
			original_margins[side] = margin
			# 与重采样纹理尺寸采用同一整数取整，避免切片跨在半个像素上。
			result.set_texture_margin(side, roundi(margin * ratio))
			# 在边框宽度外再统一留 HD_INNER_PAD，文字、图标不贴边框和装饰角
			# （用户 10-28：“没有留空，和边框贴在一起”）。
			result.set_content_margin(
				side, roundi(margin * ratio) + roundi(UiScale.px(HD_INNER_PAD))
			)
		# 切图四周带投影时控件矩形外扩这么多，按钮本体才和设计尺寸一样大（#1042 shadow_pad）。
		var shadow: float = row.get("shadow_pad", 0)
		result.set_expand_margin_all(roundi(shadow * ratio))
	result.set_meta(SOURCE_MARGINS_META, original_margins)
	return result


## 窗口等比缩放同时作用于九宫格像素和边界，避免只放大文字而边框停在原尺寸。
## 只保留当前倍率缓存；缩放不改正式文件，按像素最近邻重采样。
static func _scaled_texture(source: Texture2D, ratio: float, linear: bool = false) -> Texture2D:
	if source == null or is_equal_approx(ratio, 1.0):
		return source
	if not is_equal_approx(_texture_factor, UiScale.factor):
		_texture_factor = UiScale.factor
		_scaled_textures.clear()
		_scaled_sources.clear()
	var key: String = "%d:%s:%s" % [source.get_instance_id(), ratio, linear]
	if _scaled_textures.has(key):
		return _scaled_textures[key]
	var pixels: Image = source.get_image()
	if pixels == null or pixels.is_empty():
		return source
	pixels = pixels.duplicate() as Image
	pixels.resize(
		maxi(1, roundi(pixels.get_width() * ratio)),
		maxi(1, roundi(pixels.get_height() * ratio)),
		Image.INTERPOLATE_LANCZOS if linear else Image.INTERPOLATE_NEAREST
	)
	var scaled: ImageTexture = ImageTexture.create_from_image(pixels)
	_prune_scaled()
	_scaled_textures[key] = scaled
	_scaled_sources[key] = weakref(source)
	return scaled


## 丢掉源贴图已释放的缩放缓存项。
static func _prune_scaled() -> void:
	for key: String in _scaled_sources.keys():
		if _scaled_sources[key].get_ref() == null:
			_scaled_sources.erase(key)
			_scaled_textures.erase(key)


## 当前缩放缓存的项数（测试用）。
static func scaled_cache_size() -> int:
	return _scaled_textures.size()


## 素材逐轴声明九宫格重复方式；旧清单缺省仍按原有TILE解释。
static func _axis_mode(value: String) -> StyleBoxTexture.AxisStretchMode:
	match value:
		"stretch":
			return StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		"tile_fit":
			return StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
		"tile":
			return StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	Diagnostics.error(&"ui.skin_axis_invalid", {"value": value})
	return StyleBoxTexture.AXIS_STRETCH_MODE_TILE


## 设施确认稿边框按原素材两倍像素绘制；不改通用皮肤与源纹理。
static func facility_frame(source: StyleBoxTexture, scale: float) -> StyleBoxTexture:
	var result: StyleBoxTexture = source.duplicate() as StyleBoxTexture
	var original: Texture2D = source.get_meta(SOURCE_TEXTURE_META, source.texture)
	var margins: PackedFloat64Array = source.get_meta(
		SOURCE_MARGINS_META,
		PackedFloat64Array(
			[
				source.get_texture_margin(SIDE_LEFT),
				source.get_texture_margin(SIDE_TOP),
				source.get_texture_margin(SIDE_RIGHT),
				source.get_texture_margin(SIDE_BOTTOM)
			]
		)
	)
	var basis: float = source.get_meta(SOURCE_BASIS_META, 1.0)
	var linear: bool = source.get_meta(SOURCE_LINEAR_META, false)
	# 原图已按 basis 倍绘制，只按倍率缩放。
	var ratio: float = scale / basis
	if original != null:
		var image: Image = original.get_image()
		if image != null and not image.is_empty():
			image = image.duplicate() as Image
			image.resize(
				maxi(1, roundi(image.get_width() * ratio)),
				maxi(1, roundi(image.get_height() * ratio)),
				Image.INTERPOLATE_LANCZOS if linear else Image.INTERPOLATE_NEAREST
			)
			result.texture = ImageTexture.create_from_image(image)
	for side: int in 4:
		result.set_texture_margin(side, roundi(margins[side] * ratio))
	return result


## 设施菜单主题：沿用通用行样式（选中条、右侧箭头），只按设施版式倍率定字号。
## 当前基础主题和倍率下，两种版式各缓存一份；交替打开不重复复制。compact 已无版式差别，保留参数供旧调用。
static func facility_theme(base: Theme, scale: float = -1.0, compact: bool = false) -> Theme:
	if scale <= 0.0:
		scale = UiScale.factor
	var font_id: int = base.default_font.get_instance_id() if base.default_font != null else 0
	_watch_facility_base(base)
	var key: String = (
		"%s:%s:%s:%s:%s"
		% [base.get_instance_id(), scale, UiScale.factor, UiScale.device_factor, font_id]
	)
	if key != _facility_theme_key:
		_facility_cached_themes.clear()
		_facility_theme_key = key
	if _facility_cached_themes.has(compact):
		return _facility_cached_themes[compact]
	var hd: Theme = base.duplicate() as Theme
	hd.default_font_size = ceili(maxf(UiSkinHd.MENU_SIZE * scale, 12 * UiScale.device_factor))
	_facility_cached_themes[compact] = hd
	return hd


## 仅监听输入主题和输入字体，不监听派生主题，避免构建缓存时自触发失效。
static func _watch_facility_base(base: Theme) -> void:
	if _facility_base != base:
		if _facility_base != null:
			_facility_base.changed.disconnect(_invalidate_facility_themes)
		_facility_base = base
		_facility_base.changed.connect(_invalidate_facility_themes)
	if _facility_font != base.default_font:
		if _facility_font != null:
			_facility_font.changed.disconnect(_invalidate_facility_themes)
		_facility_font = base.default_font
		if _facility_font != null:
			_facility_font.changed.connect(_invalidate_facility_themes)


static func _invalidate_facility_themes() -> void:
	_facility_theme_key = ""
	_facility_cached_themes.clear()


## #292：无ScrollContainer的横排/继续行也留出框外箭头，正文不跟着缩进。
static func selection_row(content: Control) -> MarginContainer:
	var margin: MarginContainer = MarginContainer.new()
	UiScale.control_constant(margin, &"margin_left", SELECTION_GUTTER)
	margin.add_child(content)
	return margin


static func apply(theme: Theme, art: ArtResolver) -> void:
	UiSkinHd.apply(theme, art)


## 6250250982：滚动轨道、滑块和上下提示由后续审定贴图替换；空参数保持引擎现状。
## 这里只提供皮肤部件接口，不创作新的滚动提示样式，也不参与滚动/输入规则。
static func apply_scroll_parts(
	theme: Theme,
	track: StyleBox = null,
	grabber: StyleBox = null,
	up: Texture2D = null,
	down: Texture2D = null
) -> void:
	if track != null:
		theme.set_stylebox("scroll", "VScrollBar", track)
	if grabber != null:
		for state: StringName in [&"grabber", &"grabber_highlight", &"grabber_pressed"]:
			theme.set_stylebox(state, "VScrollBar", grabber)
	for row: Array in [[&"decrement", up], [&"increment", down]]:
		var icon: Texture2D = row[1]
		if icon == null:
			continue
		var name: StringName = row[0]
		for suffix: String in ["", "_highlight", "_pressed"]:
			theme.set_icon(StringName(String(name) + suffix), "VScrollBar", icon)
