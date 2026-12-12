# 中文MAIN SHA5854c3fc…499bc，文件1E95A..1E9B3；MZ映像起点5200h。
# 1E97B港口FF才读CB3低四位；C2D6非零先选A50C并反相。
class_name ScenePaletteRules
extends RefCounted

const CLOCK_PERIODS: Array[int] = [0, 1, 2, 2, 3, 0]  # DS:A4A4；每12 tick一段。
const DAY: int = 2
const NIGHT: int = 0
const MORNING: int = 1
const EVENING: int = 3
const FOG: int = 4


static func select(clock: int, at_sea: bool, weather: int, invert: bool = false) -> Vector2i:
	if invert:
		return Vector2i(DAY, 1)
	if at_sea:
		var kind: int = weather & 0x0f
		if kind == 1:
			return Vector2i(NIGHT, 0)
		if kind == 3:
			return Vector2i(FOG, 0)
	return Vector2i(CLOCK_PERIODS[clampi(clock / 12, 0, CLOCK_PERIODS.size() - 1)], 0)
