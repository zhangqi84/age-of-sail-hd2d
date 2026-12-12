# K04：表现层消费的控制；原始字节仅用于追溯未知控制。
class_name TextControl
extends RefCounted

enum Kind { WAIT, COLOR, NEWLINE, CLEAR, POSITION, OTHER }

var kind: Kind = Kind.OTHER
var at: int = 0
var value: int = 0
var metadata: Dictionary = {}
