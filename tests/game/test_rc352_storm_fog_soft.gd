# 验收：无（RC-352，线 6 11-22 登记：海上暴风雨时雾层冒出硬边平涂团块；画面在“修前｜修后”同机位实拍里核）
# 雾噪声贴图是分档的平涂色块，雾层着色器取样时做 3×3 加权平均把硬边抹成渐变。这里守两点：
# 着色器带 blur 参数且默认大于 0；按同一核在贴图上算，相邻像素的最大跳变明显小于直接取样。
extends GutTest

const NOISE: String = "res://content/art/hd2d/fx/fog_noise.png"


func test_fog_shader_samples_with_blur() -> void:
	var shader: Shader = Hd2dSeaWeatherFx.FOG_SHADER
	var found: bool = false
	for entry: Dictionary in shader.get_shader_uniform_list():
		var name: String = entry.get("name", "")
		if name == "blur":
			found = true
	assert_true(found, "雾层着色器有 blur 参数")
	var blur: float = _blur()
	assert_gt(blur, 0.0, "默认做模糊取样")


func test_blur_kernel_softens_hard_edges() -> void:
	if not ResourceLoader.exists(NOISE):
		pending("雾噪声贴图不在（美术未入库口径）")
		return
	var texture: Texture2D = load(NOISE)
	var image: Image = texture.get_image()
	if image.is_compressed():
		image.decompress()
	var blur: float = _blur()
	var step: int = maxi(1, roundi(blur * image.get_width()))
	var raw: float = 0.0
	var soft: float = 0.0
	var y: int = image.get_height() / 2
	var previous: float = _soft(image, 0, y, step)
	for x: int in range(1, image.get_width()):
		raw = maxf(raw, absf(_at(image, x, y) - _at(image, x - 1, y)))
		var current: float = _soft(image, x, y, step)
		soft = maxf(soft, absf(current - previous))
		previous = current
	assert_gt(raw, 0.1, "贴图本身有硬边（前提）")
	assert_lt(soft, raw * 0.5, "加权平均后相邻跳变不到原来一半")


## 着色器源码里 blur 的默认值（Shader 不提供读默认值的接口）
func _blur() -> float:
	var pattern: RegEx = RegEx.create_from_string("uniform\\s+float\\s+blur\\s*=\\s*([0-9.]+)")
	var hit: RegExMatch = pattern.search(Hd2dSeaWeatherFx.FOG_SHADER.code)
	return hit.get_string(1).to_float() if hit != null else 0.0


func _at(image: Image, x: int, y: int) -> float:
	var w: int = image.get_width()
	var h: int = image.get_height()
	return image.get_pixel(posmod(x, w), posmod(y, h)).r


## 与 hd2d_sea_fog_layer.gdshader 的 SOFT_NOISE 同一核（中心 4、上下左右 2、四角 1，除以 16）。
func _soft(image: Image, x: int, y: int, d: int) -> float:
	var sum: float = _at(image, x, y) * 4.0
	sum += (
		(_at(image, x + d, y) + _at(image, x - d, y) + _at(image, x, y + d) + _at(image, x, y - d))
		* 2.0
	)
	sum += (
		_at(image, x + d, y + d)
		+ _at(image, x - d, y + d)
		+ _at(image, x + d, y - d)
		+ _at(image, x - d, y - d)
	)
	return sum / 16.0
