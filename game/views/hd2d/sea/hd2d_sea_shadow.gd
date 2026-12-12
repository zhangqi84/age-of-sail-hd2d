# 海上视图的阳光阴影配置（从 Hd2dSeaView 拆出，给 1000 行上限留余量）。
class_name Hd2dSeaShadow
extends RefCounted


## 阳光阴影：两层、范围盖住画面（镜头距离 + 画面宽 × extra_cells），与 demo 相同。
static func configure(stage: Hd2dStage, shadow: Dictionary, view_cells: float) -> void:
	var sun: DirectionalLight3D = stage.sun
	var splits: int = int(Hd2dSceneDesc.number(shadow, "splits", 2))
	sun.directional_shadow_mode = (
		DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		if splits <= 2
		else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	)
	sun.directional_shadow_split_1 = Hd2dSceneDesc.number(shadow, "split_1", 0.86)
	sun.directional_shadow_max_distance = (
		stage.rig.distance + view_cells * Hd2dSceneDesc.number(shadow, "extra_cells", 1.1)
	)
	sun.directional_shadow_fade_start = Hd2dSceneDesc.number(shadow, "fade_start", 0.95)
	sun.shadow_blur = Hd2dSceneDesc.number(shadow, "blur", 1.5)
