# K04：显示文字与控制事件分离，规则层不依赖此类型。
class_name FormattedText
extends RefCounted

var text: String = ""
var controls: Array[TextControl] = []
