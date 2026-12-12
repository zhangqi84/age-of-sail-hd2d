# K01 F-2：基础契约 §2；调用方按生命周期合同显式装配两个源。
class_name RngSet
extends RefCounted

var main: GameRng
var story: GameRng
var ext: GameRng = GameRng.create_ext(0)
var persist_ext: bool = false
var initial_ext: int = 0
