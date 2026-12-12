# 资源打包设计 §5.3（docs/architecture/asset-packaging.md）：发布版把美术、音频拆成独立 PCK，
# 启动时按“基础 → 美术 → 音频 → 扩展 → 补丁”的顺序载入；后载入的同路径文件覆盖先载入的。
# 基础包由引擎自己载入，这里在 autoload 的 _init() 里载其余各包，早于主场景和 GameData。
# 扩展包 ext_*.pck、补丁包 patch_*.pck 须带同名 .sig，经 PackSignature 验签通过才载入；
# 同一类按文件名排序，补丁版本号要补零。编辑器、无头测试和没开分包的导出不走这里。
class_name PackMount
extends Node

## 导出预设的自定义特性：带上它的导出把美术、音频拆成独立包（导出插件与 tools/pack 同用）。
const FEATURE: String = "split_packs"
const REQUIRED: Array[String] = ["art.pck", "audio.pck"]
const SIGNED_PREFIXES: Array[String] = ["ext_", "patch_"]

## 本次启动已载入和被拒的包（文件名，按载入顺序），供日志和冒烟核对。
static var mounted: Array[String] = []
static var rejected: Array[String] = []


func _init() -> void:
	if OS.has_feature("template") and OS.has_feature(FEATURE):
		mount_all(pack_dir())


## 各包所在目录：Windows 在 exe 旁边；macOS 在 .app 的 Contents/Resources（与基础包同处）。
static func pack_dir() -> String:
	var base: String = OS.get_executable_path().get_base_dir()
	if OS.has_feature("macos"):
		return base.path_join("../Resources").simplify_path()
	return base


static func mount_all(directory: String, key_pem: String = PackSignature.PUBLIC_KEY) -> void:
	mounted.clear()
	rejected.clear()
	for name: String in REQUIRED:
		_mount(directory, name, "")
	for prefix: String in SIGNED_PREFIXES:
		for name: String in packs_with_prefix(directory, prefix):
			_mount(directory, name, key_pem)


static func packs_with_prefix(directory: String, prefix: String) -> Array[String]:
	var names: Array[String] = []
	for file: String in DirAccess.get_files_at(directory):
		if file.begins_with(prefix) and file.ends_with(".pck"):
			names.append(file)
	names.sort()
	return names


## key_pem 非空时先验签。缺包、验签不过或引擎拒载都记进 rejected 并报错，不中断启动。
static func _mount(directory: String, name: String, key_pem: String) -> bool:
	var path: String = directory.path_join(name)
	var problem: String = ""
	if not FileAccess.file_exists(path):
		problem = "缺少资源包"
	elif not key_pem.is_empty() and not PackSignature.verify_file(path, key_pem):
		problem = "资源包签名无效，拒绝载入"
	elif not ProjectSettings.load_resource_pack(path, true):
		problem = "资源包无法载入"
	if not problem.is_empty():
		rejected.append(name)
		push_error("%s：%s" % [problem, path])
		return false
	mounted.append(name)
	return true
