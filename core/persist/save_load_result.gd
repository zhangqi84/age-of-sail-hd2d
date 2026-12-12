class_name SaveLoadResult
extends RefCounted
var error: Error = OK
var reason: StringName
var data: SaveData
var state: GameState
var details: Dictionary = {}


static func failure(code: Error, why: StringName, parameters: Dictionary = {}) -> SaveLoadResult:
	var result: SaveLoadResult = SaveLoadResult.new()
	result.error = code
	result.reason = why
	result.details = parameters.duplicate(true)
	return result
