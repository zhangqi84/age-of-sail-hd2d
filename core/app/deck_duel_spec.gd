# 单挑甲板读招（docs/design/duel-deck.md §1、§9）的一次询问，沿用 duel_input 接口。
# 回答 DuelCommand.action = play（value 为 actions 的下标）或 skill（用主动特技，流程补上看破/推演结果后再问一次）。
# 终局时再问一次（finished 不为 2）：界面显示胜负结果，玩家点继续（任何非取消回答）后流程才收尾。
# cancelled 视为没作答，再问一次。界面只排版：牌面数据由 core 按主角、名器修正好放进 cards。
class_name DeckDuelSpec
extends DuelInputSpec

const ID: StringName = &"duel.deck"
const PLAY: StringName = &"play"
const SKILL: StringName = &"skill"

var catalog: DeckDuelCatalog
## 这一手能选的行动：去重的手牌键，再加进步、退步（能退时）、绝招（气势够时）。
var actions: Array[StringName] = []
## 自己的手牌（含重复），按内容表 hand_order 排好。
var hand: Array[StringName] = []
## 行动键与手牌键 → 修正后的牌面（名称、速度、射程、推动与特性；被名器、特技改过的带 boosted）。
var cards: Dictionary = {}
## 发牌后额外加进来的牌（等级牌、专属牌、名器多给的牌），对手也看得见。
var extras: Array[StringName] = []
var enemy_extras: Array[StringName] = []
## 双方已打出的牌（显示名，按出牌顺序）。
var player_used: Array[String] = []
var enemy_used: Array[String] = []
## 每次交锋双方亮出的牌（DeckDuelMatch.history 的副本）：{player, enemy}，各为 {key, name, art}。
var history: Array[Dictionary] = []
## 双方的专属牌与奥义（不计入整副 20 张）：{side（0 你 1 对手）, key, name, art, used}。
var specials: Array[Dictionary] = []
var enemy_hand_count: int = 0
## 余额按玩家视角（推向 max_balance 是玩家占优）。
var balance: int = 100
var max_balance: int = 200
var rail_zone: int = 40
var distance: int = 3
var exchange: int = 0
var max_exchanges: int = 30
## [玩家, 对手]。
var momentum: Array[int] = [0, 0]
var ultimate_need: Array[int] = [3, 3]
var advantage: Array[bool] = [false, false]
## 对手这一手的起手动作类别（attack、guard、move），七成准。
var tell: StringName = &""
## 主动特技：reveal（看破）、narrow（推演）；没有为空。
var skill_active: StringName = &""
var skill_name: String = ""
var skill_uses: int = 0
## 用过主动特技后的结果：对手这一手可能的行动键（看破 1 个，推演 2 个，真招必在其中）。
var revealed: Array[StringName] = []
var revealed_names: Array[String] = []
## 终局确认：1 玩家胜、-1 负、0 平；2 表示这是出牌询问。
var finished: int = 2
## 终局原因：rail（逼下船舷）、cards（双方牌打完按站位判）、limit（交锋满上限按站位判）。
var end_reason: StringName = &""
## 新手引导（DeckDuelTutorial）这一步：空字典表示正式单挑。字段见 DeckDuelTutorial.step_info。
var tutorial: Dictionary = {}


func _init() -> void:
	id = ID
