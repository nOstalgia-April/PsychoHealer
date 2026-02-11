extends RevealTrigger
class_name OnPlaceEffectTrigger

const EffectRunnerScript = preload("res://domain/combat/effects/effect_runner.gd")


func _bind() -> void:
	pass


func on_placed(context: Dictionary = {}) -> void:
	if unit == null or !is_instance_valid(unit):
		return
	if unit.reveal_effect_script == null:
		return
	var follow_context: Dictionary = context.duplicate(true)
	follow_context["source_unit"] = unit
	follow_context["board"] = _find_board()
	await EffectRunnerScript.apply(unit.reveal_effect_script, follow_context)


func _find_board() -> Board:
	if unit == null or !is_instance_valid(unit):
		return null
	var tree: SceneTree = unit.get_tree()
	if tree == null:
		return null
	var boards: Array = tree.get_nodes_in_group("board")
	if boards.is_empty():
		return null
	return boards[0] as Board
