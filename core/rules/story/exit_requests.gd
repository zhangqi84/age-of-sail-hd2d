# MOD09:R04 / EN38EBF..38FF4：延后请求，先节后章；F8不终止解释。
class_name ExitRequests
extends RefCounted
var next_section: bool = false
var next_chapter: bool = false
var normal_return: bool = true


func apply(story: StoryState, scope: String) -> void:
	var phase: int = story.public_phase if scope == "public" else story.personal_phase
	var bank: StoryVars = StoryVars.new(story, scope)
	if scope.contains(":"):
		phase = bank.read("__phase")
	var chapter: int = phase & 255
	var section: int = phase >> 8
	if next_section:
		section = IntOps.u8(section + 1)
	if next_chapter:
		chapter = IntOps.u8(chapter + 1)
		section = 0
		StoryVars.new(story, scope).clear_chapter_flags()
		if scope == "public":
			chapter = 0
	phase = chapter | (section << 8)
	if scope.contains(":"):
		bank.write("__phase", phase)
	elif scope == "public":
		story.public_phase = phase
	else:
		story.personal_phase = phase
