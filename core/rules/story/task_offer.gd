# 商会三行快照的临时查询结果，不是持久任务副本。
class_name TaskOffer
extends RefCounted
var row: int = 0
var mode: int = 0
var seed_snapshot: int = 0
var port_id: int = -1
## RC-116 现代化改动（DEC-MODERNIZE，用户 11-01 定）：同种类的第几项（按出现顺序从 1 起）；
## 该种类只出现一次时为 0。界面据此在名字后加“（一）（二）”。
var duplicate_index: int = 0
