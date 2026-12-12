extends Node


func _ready() -> void:
	var data: GameData = GameData.load_from("res://data")
	if data == null:
		print(JSON.stringify(Diagnostics.history()))
		get_tree().quit(1)
		return
	var resolver: ArtResolver = ArtResolver.new()
	var index: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/images/index.json")
	)
	var loaded: int = 0
	for row: Dictionary in index.assets:
		var id: String = row.id
		var texture: Texture2D = resolver.resolve(StringName(id)) as Texture2D
		if texture == null or texture.get_width() <= 0:
			push_error("EXPORT_ART_FAILED " + id)
			get_tree().quit(1)
			return
		loaded += 1
	var manifest: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/manifest.json")
	)
	var tilesets: int = 0
	var png_count: int = 0
	for row: Dictionary in manifest.files:
		var path: String = row.path
		if path.begins_with("maps/tilesets/") and path.ends_with(".png"):
			var tile_texture: Texture2D = resolver.resolve_file(path)
			if tile_texture == null or tile_texture.get_width() <= 0:
				get_tree().quit(3)
				return
			tilesets += 1
		if path.ends_with(".png"):
			var image: Image = Image.new()
			if (
				image.load_png_from_buffer(FileAccess.get_file_as_bytes("res://data/" + path)) != OK
				or image.get_width() <= 0
			):
				get_tree().quit(2)
				return
			png_count += 1
	print("EXPORT_TILESETS_OK count=%d" % tilesets)
	print("EXPORT_RAW_PNG_OK count=%d" % png_count)
	print("EXPORT_ART_OK count=%d data_version=%s" % [loaded, data.data_version()])
	get_tree().quit(0)
