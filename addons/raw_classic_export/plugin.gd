@tool
extends EditorPlugin
var exporter: EditorExportPlugin
var art_exporter: EditorExportPlugin


func _enter_tree() -> void:
	exporter = preload("res://addons/raw_classic_export/raw_export.gd").new()
	add_export_plugin(exporter)
	art_exporter = preload("res://addons/raw_classic_export/modern_art_export.gd").new()
	add_export_plugin(art_exporter)


func _exit_tree() -> void:
	remove_export_plugin(exporter)
	remove_export_plugin(art_exporter)
	exporter = null
	art_exporter = null
