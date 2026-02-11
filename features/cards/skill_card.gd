class_name SkillCard
extends Card

const EffectRunnerScript = preload("res://domain/combat/effects/effect_runner.gd")


func _ready() -> void:
	super()
	var dir_nums: Control = get_node_or_null("FaceRoot/DirNums") as Control
	if is_instance_valid(dir_nums):
		dir_nums.visible = false
	if is_instance_valid(desc_panel):
		desc_panel.visible = true


func set_card_data(display_name: String, _n: int, _e: int, _s: int, _w: int) -> void:
	super.set_card_data(display_name, _n, _e, _s, _w)


func _try_place_on_cell() -> bool:
	if _resolve_cast_type() != "placement":
		return false
	var mouse_pos: Vector2 = get_viewport().get_mouse_position()
	var cells: Array = get_tree().get_nodes_in_group("cells")
	for cell in cells:
		var cell_control: Cell = cell as Cell
		if cell_control == null or !cell_control.is_visible_in_tree():
			continue
		if cell_control.get_global_rect().has_point(mouse_pos):
			var placed: bool = cell_control.place_card(self, _build_place_context())
			if placed:
				_remove_from_hand()
				return true
	return false


func _can_release_outside_hand() -> bool:
	return _resolve_cast_type() != "placement"


func _on_release_outside_hand() -> bool:
	var cast_type := _resolve_cast_type()
	return await _execute_cast(cast_type)


func _build_place_context() -> Dictionary:
	if str(card_key).strip_edges().to_lower() == "bomb":
		return {"spawn_is_enemy": true}
	return {}


func set_hover_visuals(hovered: bool, visual_scale: Vector2 = Vector2.ZERO) -> void:
	super.set_hover_visuals(hovered, visual_scale)
	if is_instance_valid(desc_panel):
		desc_panel.visible = true


func _resolve_cast_type() -> String:
	var raw_type := str(card_cast_type).strip_edges().to_lower()
	if raw_type == "":
		return "release"
	return raw_type


func _execute_cast(cast_type: String) -> bool:
	if card_effect_script == null:
		_play_skill_error()
		return false
	var context: Dictionary = {
		"source_card": self,
		"source_unit": null,
		"board": _find_board(),
		"selector": _find_selector(),
		"hand_view": _get_hand_view(),
		"cast_type": cast_type,
		"consume": true,
	}
	await EffectRunnerScript.apply(card_effect_script, context)
	return bool(context.get("consume", true))


func _find_board() -> Board:
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	var boards: Array = tree.get_nodes_in_group("board")
	if boards.is_empty():
		return null
	return boards[0] as Board


func _find_selector() -> PendingTargetSelector:
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	var selectors: Array = tree.get_nodes_in_group("pending_target_selector")
	if selectors.is_empty():
		return null
	return selectors[0] as PendingTargetSelector


func _play_skill_error() -> void:
	SoundManager.play_sfx("HandviewNoCostError")
