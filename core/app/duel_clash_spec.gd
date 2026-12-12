# DEC-DUEL-CARDS 重做稿 §1、§9：暗牌交锋的一次询问，沿用 duel_input 接口。
# asking = card：扣牌。回答 DuelCommand.action = play（value 为手牌下标）或 pass（不出）。
# asking = predict：恩斯特“推演”四选一。回答 action = predict，value 为 PREDICT_KINDS 的下标。
# cancelled 视为没作答：扣牌询问再问一次；推演询问退回扣牌询问。
class_name DuelClashSpec
extends DuelInputSpec

const ID: StringName = &"duel.clash"
const PLAY: StringName = &"play"
const PASS: StringName = &"pass"
const PREDICT: StringName = &"predict"
const ASK_CARD: StringName = &"card"
const ASK_PREDICT: StringName = &"predict"
## 推演可猜的四类（§11.3 Q17 A）：攻、守、技、不出。
const PREDICT_KINDS: Array[StringName] = [
	DuelClashCatalog.ATTACK, DuelClashCatalog.GUARD, DuelClashCatalog.SKILL, DuelClashCatalog.PASS
]

var asking: StringName = ASK_CARD
var round_number: int = 1
var max_rounds: int = 20
## 本回合第几次交锋（0 起）与每回合交锋数。
var clash: int = 0
var clashes: int = 3
var player_side: int = 0
## 先手在玩家手里。
var player_priority: bool = false
var hand: Array[StringName] = []
var playable: Array[bool] = []
## 与 hand 平行的卡面数据（core 按规格算好，界面只排版）：类别、费用、
## 第一段与其余各段的实际伤害（已含力量、武器、同系、虚弱、对方破绽；无伤害为 0）、段数、格挡。
var kinds: Array[StringName] = []
var costs: Array[int] = []
var damage_first: Array[int] = []
var damage_rest: Array[int] = []
var hits: Array[int] = []
var blocks: Array[int] = []
## 与 hand 平行：奥义卡（每局一次，卡面画角标）。
var ults: Array[bool] = []
var draw_count: int = 0
var discard_count: int = 0
var energy: int = 0
var max_hp: int = 200
var player_hp: int = 200
var opponent_hp: int = 200
## 换算后的原版余额（剧情、海战读的那个值）。
var balance: int = 100
var player_block: int = 0
var player_clash_block: int = 0
var player_strength: int = 0
var player_weak: int = 0
var player_vulnerable: int = 0
var opponent_block: int = 0
var opponent_strength: int = 0
var opponent_weak: int = 0
var opponent_vulnerable: int = 0
## 对手手牌张数（背面朝上）、抽牌堆与弃牌堆张数。
var opponent_hand_count: int = 0
var opponent_draw_count: int = 0
var opponent_discard_count: int = 0
## 对手本次的起手动作类别（§12）。只给表现层播动作用，界面不得画成任何提示。
## 对手还没扣牌（玩家有“先看后出”之外的对手先看时）为空。
var tell: StringName = &""
## 皮耶特“先看后出”：对手本次扣下的牌（只给玩家看）；revealed 为假时无意义。
var revealed: bool = false
var revealed_card: StringName = &""
## 推演询问时：玩家正在打出的那张牌。
var predict_card: StringName = &""


func _init() -> void:
	id = ID
