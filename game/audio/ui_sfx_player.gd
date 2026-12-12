# #160/6230592924：项目自有现代UI声音；不消费原版bit08或9个音色。
class_name UiSfxPlayer
extends Node
signal played(kind: StringName)

const FILES: Dictionary = {
	&"cursor": "res://game/audio/ui_sfx/cursor.wav",
	&"confirm": "res://game/audio/ui_sfx/confirm.wav",
	&"cancel": "res://game/audio/ui_sfx/cancel.wav",
	&"reject": "res://game/audio/ui_sfx/reject.wav",
}
var _voices: Array[AudioStreamPlayer] = []
var _sounds: Dictionary[StringName, AudioStream] = {}
var _next: int = 0


func _ready() -> void:
	MusicPlayer.ensure_buses()
	for index: int in 2:
		var voice: AudioStreamPlayer = AudioStreamPlayer.new()
		voice.bus = &"Sfx"
		add_child(voice)
		_voices.append(voice)
	for kind: StringName in FILES:
		var path: String = FILES[kind]
		_sounds[kind] = load(path) as AudioStream


func play(kind: StringName) -> void:
	if not _sounds.has(kind) or _sounds[kind] == null or _voices.is_empty():
		return
	var voice: AudioStreamPlayer = _voices[_next]
	_next = (_next + 1) % _voices.size()
	voice.stream = _sounds[kind]
	voice.play()
	played.emit(kind)


func stop() -> void:
	for voice: AudioStreamPlayer in _voices:
		voice.stop()
