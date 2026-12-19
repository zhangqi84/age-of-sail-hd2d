# 设施底部对话框留着的最后一句台词：正文框在本设施出现过才留字（#416），换设施或持有金钱变化清掉
# （RC-070）；台词说完后出现的第一个界面之后，换到别的菜单、数量面板或确认框也清掉（RC-070 补，RC2）。
class_name FacilityLineMemory
extends RefCounted

var _place: String = ""
var _seen: bool = false
var _view: String = ""
var _speaker: String = ""


func reset() -> void:
	_seen = false
	_view = ""
	_speaker = ""


## 每帧更新，返回是否还留着台词。place 含设施与持有金钱；view 为当前界面（菜单 id 与类型），
## 界面不在时传空串。
## speaker 为名牌上的名字：RC-070 台词跟着说它的人，换了人（说完退回店员、大副接话）就清，不错署。
func update(place: String, speaking: bool, view: String, speaker: String = "") -> bool:
	if place != _place:
		_place = place
		_seen = false
	_seen = _seen or speaking
	if speaking:
		_view = ""
		_speaker = speaker
	elif _seen and not _speaker.is_empty() and speaker != _speaker:
		_seen = false
	elif _seen and not view.is_empty():
		if _view.is_empty():
			_view = view
		elif view != _view:
			_seen = false
	return _seen
