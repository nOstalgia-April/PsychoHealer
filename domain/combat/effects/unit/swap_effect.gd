class_name SwapEffect
extends CombatEffect


func apply(context: Dictionary) -> void:
	super.apply(context)
	var is_valid_unit: bool = unit != null and is_instance_valid(unit)
	if !is_valid_unit:
		return
	var board: Board = _find_board()
	var selector: PendingTargetSelector = _find_selector(unit)
	var can_select: bool = board != null and selector != null
	if !can_select:
		return
	var candidates: Array[UnitCard] = _collect_candidates(board)
	var can_request: bool = !candidates.is_empty()
	if !can_request:
		return
	var request: Dictionary = {
		"source_unit": unit,
		"candidates": candidates,
		"allow_cancel": true,
		"highlight_color": Color(1.0, 1.0, 1.0, 1.0),
		"quota_rules":
		{
			"ally": {"min": 0, "max": 1},
			"enemy": {"min": 1, "max": 1},
		},
	}
	var result: Dictionary = await selector.request_unit_targets(request)
	var target_unit: UnitCard = _extract_first_target(result)
	if target_unit == null:
		return
	var target_cell: Cell = board.get_parent_cell_of_unit(target_unit)
	if target_cell == null:
		return
	unit.swap_ready = true
	var accepted: bool = board.try_unit_action(unit, target_cell, false)
	if !accepted:
		unit.swap_ready = false


func _extract_first_target(result: Dictionary) -> UnitCard:
	var confirmed: bool = bool(result.get("confirmed", false))
	if !confirmed:
		return null
	var selected_targets: Variant = result.get("targets", [])
	if !(selected_targets is Array):
		return null
	var targets: Array = selected_targets
	if targets.is_empty():
		return null
	var target_unit: UnitCard = targets[0] as UnitCard
	var valid_target: bool = (
		target_unit != null and target_unit != unit and is_instance_valid(target_unit)
	)
	return target_unit if valid_target else null


func _find_board() -> Board:
	if unit == null:
		return null
	var boards: Array = unit.get_tree().get_nodes_in_group("board")
	if boards.is_empty():
		return null
	return boards[0] as Board


func _find_selector(source_unit: UnitCard) -> PendingTargetSelector:
	if source_unit == null:
		return null
	var selectors: Array = source_unit.get_tree().get_nodes_in_group("pending_target_selector")
	if selectors.is_empty():
		return null
	return selectors[0] as PendingTargetSelector


func _collect_candidates(board: Board) -> Array[UnitCard]:
	var all_units: Array[UnitCard] = board.find_units()
	var candidates: Array[UnitCard] = []
	for entry in all_units:
		if entry == null or !is_instance_valid(entry):
			continue
		if entry == unit:
			continue
		candidates.append(entry)
	return candidates
