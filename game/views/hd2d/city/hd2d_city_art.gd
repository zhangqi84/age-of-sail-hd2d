class_name Hd2dCityArt
extends RefCounted
## 城市按区取图：只取已登记的图（RC-131）。
##
## 各文化区素材不齐，城市构件的调用方都有底色或不画的退路；本区没有的图不走 ArtResolver.resolve，
## 否则发布包严格模式会把它记成缺图（RC-131 排查时北欧单挑侧视取景报出的 shutter_plank）。没登记的 id 记在 geometry.art_gaps，
## 各区缺图清单见 docs/art/hd2d-city-region-gaps.md。


## 已登记时解析贴图；没登记返回 null 并记入 geometry.art_gaps，不记严格缺图。
static func texture(geometry: Hd2dCityGeometry, id: StringName) -> Texture2D:
	if geometry.art == null or geometry.art.asset_path(id, &"hd2d").is_empty():
		geometry.art_gaps[id] = true
		return null
	if keeps_pixels(id):
		return geometry.art.resolve_keeping_pixels(id, &"hd2d") as Texture2D
	return geometry.art.resolve(id, &"hd2d") as Texture2D


## RC-409：搭建线程要读像素的城市贴图（材质与植被：地面贴图数组、墙面斜视平均色与 mipmap 副本、植被不透明高宽）
## 解析时留一份解码后的 Image（WorkerSyncGuard.PIXELS），线程里不调 get_image。
static func keeps_pixels(id: StringName) -> bool:
	var text: String = String(id)
	return text.contains(":mat:") or text.contains(":flora:")
