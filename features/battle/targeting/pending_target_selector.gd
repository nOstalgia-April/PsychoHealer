class_name PendingTargetSelector
extends CanvasLayer

signal request_resolved(result: Dictionary)

const PendingTargetOverlayScene := preload(
	"res://features/battle/targeting/pending_target_overlay.tscn"
)

@export var default_highlight_color: Color = Color(1.0, 1.0, 1.0, 1.0)
@export var selected_highlight_color: Color = Color(0.3, 1.0, 1.0, 1.0)

var _active: bool = false
var _allow_cancel: bool = true
var _source_unit: UnitCard = null
var _context_node: Node = null
var _default_candidate_tag: String = "ally"
var _highlight_color: Color = Color(1.0, 1.0, 1.0, 1.0)
var _candidates: Array[UnitCard] = []
var _candidate_cells: Dictionary = {}
var _selected: Array[UnitCard] = []
var _selected_by_tag: Dictionary = {}
var _quota_rules: Dictionary = {}
var _required_total: int = 0

var _overlay: PendingTargetOverlay = null
var _board: Board = null
var _all_cells: Array[Cell] = []
var _all_units: Array[UnitCard] = []
var _buttons: Array[BaseButton] = []
var _prev_cell_states: Dictionary = {}
var _prev_unit_mouse: Dictionary = {}
var _prev_unit_input: Dictionary = {}
var _prev_unit_modulate: Dictionary = {}
var _prev_button_states: Dictionary = {}
var _hand_view: HandView = null
var _prev_hand_mouse_filter: int = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process_input(false)
	_ensure_overlay()
	if _overlay != null:
		_overlay.visible = false


func request_unit_targets(request: Dictionary) -> Dictionary:
	if _active:
		return _make_cancel_result("selector_busy")
	var validation: Dictionary = _validate_request(request)
	var is_valid: bool = bool(validation.get("ok", false))
	if !is_valid:
		return _make_cancel_result(str(validation.get("reason", "invalid_request")))
	_begin_request(request)
	var result: Dictionary = await request_resolved
	return result


func _input(event: InputEvent) -> void:
	if !_active or !_allow_cancel:
		return
	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event as InputEventMouseButton
		if (
			mouse_event != null
			and mouse_event.pressed
			and mouse_event.button_index == MOUSE_BUTTON_RIGHT
		):
			_finish_request(_make_cancel_result("right_click_cancel"))
			get_viewport().set_input_as_handled()


func _begin_request(request: Dictionary) -> void:
	_active = true
	_allow_cancel = bool(request.get("allow_cancel", true))
	_source_unit = request.get("source_unit", null) as UnitCard
	_context_node = request.get("context_node", null) as Node
	_default_candidate_tag = str(request.get("default_candidate_tag", "ally"))
	if _default_candidate_tag == "":
		_default_candidate_tag = "ally"
	if _context_node == null and _source_unit != null:
		_context_node = _source_unit
	_highlight_color = default_highlight_color
	if request.has("highlight_color"):
		var custom_color: Variant = request.get("highlight_color")
		if custom_color is Color:
			_highlight_color = custom_color
	_quota_rules = _duplicate_quota_rules(request.get("quota_rules", {}))
	_required_total = _sum_minimum_required(_quota_rules)
	_candidates = _sanitize_candidates(request.get("candidates", []))
	_selected.clear()
	_selected_by_tag = _build_empty_selected_by_tag(_quota_rules)
	_cache_board_and_units()
	if _board == null or _candidates.is_empty():
		call_deferred("_finish_request", _make_cancel_result("invalid_request"))
		return
	_apply_candidate_cells()
	_lock_inputs()
	_apply_highlights()
	set_process_input(true)
	if _source_unit != null and !_source_unit.tree_exiting.is_connected(_on_source_exiting):
		_source_unit.tree_exiting.connect(_on_source_exiting)


func _finish_request(result: Dictionary) -> void:
	if !_active:
		return
	_active = false
	set_process_input(false)
	if _source_unit != null and _source_unit.tree_exiting.is_connected(_on_source_exiting):
		_source_unit.tree_exiting.disconnect(_on_source_exiting)
	_restore_inputs()
	_clear_highlights()
	_clear_runtime_state()
	request_resolved.emit(result)


func _clear_runtime_state() -> void:
	_allow_cancel = true
	_source_unit = null
	_context_node = null
	_default_candidate_tag = "ally"
	_highlight_color = default_highlight_color
	_candidates.clear()
	_candidate_cells.clear()
	_selected.clear()
	_selected_by_tag.clear()
	_quota_rules.clear()
	_required_total = 0
	_board = null
	_all_cells.clear()
	_all_units.clear()
	_buttons.clear()
	_prev_cell_states.clear()
	_prev_unit_mouse.clear()
	_prev_unit_input.clear()
	_prev_unit_modulate.clear()
	_prev_button_states.clear()
	_hand_view = null


func _on_source_exiting() -> void:
	_finish_request(_make_cancel_result("source_gone"))


func _on_cell_pressed(cell: Cell, _context: Dictionary) -> void:
	if !_active:
		return
	if cell == null:
		return
	var candidate_unit: UnitCard = _candidate_cells.get(cell, null) as UnitCard
	if candidate_unit == null:
		return
	if !_is_unit_valid(candidate_unit):
		return
	_toggle_selection(candidate_unit)


func _toggle_selection(target: UnitCard) -> void:
	var existing_index: int = _selected.find(target)
	if existing_index >= 0:
		_unselect_target(target)
		_apply_highlights()
		return
	var tag: String = _tag_for_target(target)
	if !_can_add_tag(tag):
		SoundManager.play_sfx("HandviewNoCostError")
		return
	_selected.append(target)
	var bucket: Array[UnitCard] = _get_tag_bucket(tag)
	bucket.append(target)
	_selected_by_tag[tag] = bucket
	_apply_highlights()
	if _is_request_complete():
		_finish_request(_build_confirm_result())


func _unselect_target(target: UnitCard) -> void:
	var existing_index: int = _selected.find(target)
	if existing_index >= 0:
		_selected.remove_at(existing_index)
	var tag: String = _tag_for_target(target)
	var bucket: Array[UnitCard] = _get_tag_bucket(tag)
	var bucket_index: int = bucket.find(target)
	if bucket_index >= 0:
		bucket.remove_at(bucket_index)
	_selected_by_tag[tag] = bucket


func _is_request_complete() -> bool:
	if _required_total <= 0:
		return false
	if _selected.size() != _required_total:
		return false
	for tag_name in _quota_rules.keys():
		var rule_data: Dictionary = _quota_rules.get(tag_name, {})
		var min_value: int = int(rule_data.get("min", 0))
		var selected_count: int = _get_selected_count_for_tag(str(tag_name))
		if selected_count < min_value:
			return false
	return true


func _can_add_tag(tag: String) -> bool:
	var rule_data: Dictionary = _quota_rules.get(tag, {})
	if rule_data.is_empty():
		return false
	var max_value: int = int(rule_data.get("max", 0))
	var selected_count: int = _get_selected_count_for_tag(tag)
	return selected_count < max_value


func _get_selected_count_for_tag(tag: String) -> int:
	var bucket: Array[UnitCard] = _get_tag_bucket(tag)
	return bucket.size()


func _tag_for_target(target: UnitCard) -> String:
	if target == null:
		return ""
	if _source_unit == null:
		return _default_candidate_tag
	return "ally" if target.is_enemy == _source_unit.is_enemy else "enemy"


func _build_confirm_result() -> Dictionary:
	var grouped: Dictionary = {}
	for tag_name in _quota_rules.keys():
		var tag_key: String = str(tag_name)
		var bucket: Array[UnitCard] = _get_tag_bucket(tag_key)
		grouped[tag_key] = bucket.duplicate()
	return {
		"confirmed": true,
		"targets": _selected.duplicate(),
		"targets_by_tag": grouped,
		"cancel_reason": "",
	}


func _make_cancel_result(reason: String) -> Dictionary:
	return {
		"confirmed": false,
		"targets": [],
		"targets_by_tag": {},
		"cancel_reason": reason,
	}


func _validate_request(request: Dictionary) -> Dictionary:
	var reason: String = ""
	var source: UnitCard = request.get("source_unit", null) as UnitCard
	var default_tag: String = str(request.get("default_candidate_tag", ""))
	var candidates_variant: Variant = request.get("candidates")
	if !(candidates_variant is Array):
		reason = "invalid_request"
	var rules_variant: Variant = request.get("quota_rules", {})
	if reason == "" and !(rules_variant is Dictionary):
		reason = "invalid_request"
	var parsed: Dictionary = {}
	if reason == "":
		parsed = _duplicate_quota_rules(rules_variant)
		if parsed.is_empty():
			reason = "invalid_request"
	if reason == "":
		if source == null and default_tag == "":
			reason = "invalid_request"
		elif source == null and !parsed.has(default_tag):
			reason = "invalid_request"
	if reason == "":
		var has_positive_min: bool = false
		for tag_name in parsed.keys():
			var data: Dictionary = parsed.get(tag_name, {})
			var min_value: int = int(data.get("min", 0))
			var max_value: int = int(data.get("max", 0))
			if min_value < 0 or max_value < min_value:
				reason = "invalid_request"
				break
			if min_value > 0:
				has_positive_min = true
		if !has_positive_min:
			reason = "invalid_request"
	return {"ok": reason == "", "reason": reason}


func _duplicate_quota_rules(raw_rules: Variant) -> Dictionary:
	var normalized: Dictionary = {}
	if !(raw_rules is Dictionary):
		return normalized
	var rules: Dictionary = raw_rules
	for tag_name in rules.keys():
		var key: String = str(tag_name)
		var value_variant: Variant = rules.get(tag_name, {})
		if !(value_variant is Dictionary):
			continue
		var value_dict: Dictionary = value_variant
		normalized[key] = {
			"min": int(value_dict.get("min", 0)),
			"max": int(value_dict.get("max", 0)),
		}
	return normalized


func _sum_minimum_required(rules: Dictionary) -> int:
	var total: int = 0
	for tag_name in rules.keys():
		var data: Dictionary = rules.get(tag_name, {})
		total += int(data.get("min", 0))
	return total


func _build_empty_selected_by_tag(rules: Dictionary) -> Dictionary:
	var grouped: Dictionary = {}
	for tag_name in rules.keys():
		grouped[str(tag_name)] = []
	return grouped


func _sanitize_candidates(raw_candidates: Variant) -> Array[UnitCard]:
	var results: Array[UnitCard] = []
	var seen: Dictionary = {}
	if !(raw_candidates is Array):
		return results
	var candidates: Array = raw_candidates
	for item in candidates:
		var unit_candidate: UnitCard = item as UnitCard
		if !_is_unit_valid(unit_candidate):
			continue
		if unit_candidate == _source_unit:
			continue
		var tag: String = _tag_for_target(unit_candidate)
		if !_quota_rules.has(tag):
			continue
		if seen.has(unit_candidate):
			continue
		seen[unit_candidate] = true
		results.append(unit_candidate)
	return results


func _cache_board_and_units() -> void:
	_board = _find_board()
	_all_cells.clear()
	_all_units.clear()
	var tree: SceneTree = _resolve_scene_tree()
	if _board == null or tree == null:
		return
	var cells: Array = tree.get_nodes_in_group("cells")
	for node in cells:
		var cell: Cell = node as Cell
		if cell != null:
			_all_cells.append(cell)
	var units: Array[UnitCard] = _board.find_units()
	for unit_entry in units:
		if unit_entry != null:
			_all_units.append(unit_entry)


func _find_board() -> Board:
	var tree: SceneTree = _resolve_scene_tree()
	if tree == null:
		return null
	var nodes: Array = tree.get_nodes_in_group("board")
	if nodes.is_empty():
		return null
	return nodes[0] as Board


func _apply_candidate_cells() -> void:
	_candidate_cells.clear()
	if _board == null:
		return
	for candidate in _candidates:
		if !_is_unit_valid(candidate):
			continue
		var cell: Cell = _board.get_parent_cell_of_unit(candidate)
		if cell == null:
			continue
		_candidate_cells[cell] = candidate


func _lock_inputs() -> void:
	_prev_cell_states.clear()
	_prev_unit_mouse.clear()
	_prev_unit_input.clear()
	_prev_unit_modulate.clear()
	_prev_button_states.clear()
	_buttons.clear()

	if _overlay != null:
		_overlay.visible = false

	_hand_view = _resolve_hand_view()
	if _hand_view != null:
		_prev_hand_mouse_filter = _hand_view.mouse_filter
		_hand_view.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var cell_inputs: Dictionary = {}
	for cell in _all_cells:
		if cell == null:
			continue
		_prev_cell_states[cell] = {
			"disabled": cell.input_button.disabled,
			"mouse_filter": cell.input_button.mouse_filter,
			"state": cell.state,
		}
		cell_inputs[cell.input_button] = true
		cell.set_clickable(false)
		cell.set_state(Cell.CellState.HIDDEN)

	var tree: SceneTree = _resolve_scene_tree()
	if tree == null:
		return
	_collect_buttons(tree.get_root(), _buttons)
	for button in _buttons:
		if cell_inputs.has(button):
			continue
		_prev_button_states[button] = {
			"disabled": button.disabled,
			"mouse_filter": button.mouse_filter,
		}
		button.disabled = true
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE

	for cell_key in _candidate_cells.keys():
		var cell: Cell = cell_key as Cell
		if cell != null:
			cell.set_clickable(true)

	for unit_entry in _all_units:
		if !_is_unit_valid(unit_entry):
			continue
		_prev_unit_mouse[unit_entry] = unit_entry.mouse_filter
		_prev_unit_input[unit_entry] = unit_entry.is_processing_input()
		_prev_unit_modulate[unit_entry] = unit_entry.modulate
		if _candidates.has(unit_entry):
			unit_entry.modulate = Color(1, 1, 1, 1)
		else:
			unit_entry.modulate = Color(0.45, 0.45, 0.45, 1)
		unit_entry.mouse_filter = Control.MOUSE_FILTER_IGNORE
		unit_entry.set_process_input(false)

	if !BattleEventBus.cell_pressed.is_connected(_on_cell_pressed):
		BattleEventBus.cell_pressed.connect(_on_cell_pressed)


func _restore_inputs() -> void:
	if BattleEventBus.cell_pressed.is_connected(_on_cell_pressed):
		BattleEventBus.cell_pressed.disconnect(_on_cell_pressed)

	if _overlay != null:
		_overlay.visible = false

	for button in _buttons:
		if button == null or !is_instance_valid(button):
			continue
		var previous_state: Dictionary = _prev_button_states.get(button, {})
		button.disabled = bool(previous_state.get("disabled", false))
		button.mouse_filter = int(previous_state.get("mouse_filter", Control.MOUSE_FILTER_STOP))

	for cell in _all_cells:
		if cell == null or !is_instance_valid(cell):
			continue
		var state: Dictionary = _prev_cell_states.get(cell, {})
		var prev_state: int = int(state.get("state", Cell.CellState.AVAILABLE))
		cell.set_state(prev_state)
		cell.input_button.disabled = bool(state.get("disabled", false))
		cell.input_button.mouse_filter = int(state.get("mouse_filter", Control.MOUSE_FILTER_IGNORE))

	for unit_entry in _all_units:
		if !_is_unit_valid(unit_entry):
			continue
		if _prev_unit_modulate.has(unit_entry):
			unit_entry.modulate = _prev_unit_modulate.get(unit_entry, Color(1, 1, 1, 1))
		unit_entry.mouse_filter = int(_prev_unit_mouse.get(unit_entry, Control.MOUSE_FILTER_STOP))
		var process_value: bool = bool(_prev_unit_input.get(unit_entry, true))
		unit_entry.set_process_input(process_value)

	if _hand_view != null and is_instance_valid(_hand_view):
		_hand_view.mouse_filter = _prev_hand_mouse_filter


func _apply_highlights() -> void:
	for unit_entry in _all_units:
		if !_is_unit_valid(unit_entry):
			continue
		if !_candidates.has(unit_entry):
			unit_entry.set_target_highlight(false)
			continue
		var selected: bool = _selected.has(unit_entry)
		if selected:
			unit_entry.set_target_highlight(true, selected_highlight_color)
		else:
			unit_entry.set_target_highlight(true, _highlight_color)


func _clear_highlights() -> void:
	for unit_entry in _all_units:
		if !_is_unit_valid(unit_entry):
			continue
		unit_entry.set_target_highlight(false)


func _collect_buttons(node: Node, out: Array[BaseButton]) -> void:
	if node is BaseButton:
		out.append(node as BaseButton)
	for child in node.get_children():
		_collect_buttons(child, out)


func _ensure_overlay() -> void:
	if _overlay != null and is_instance_valid(_overlay):
		return
	var existing: PendingTargetOverlay = (
		get_node_or_null("PendingTargetOverlay") as PendingTargetOverlay
	)
	if existing != null:
		_overlay = existing
		return
	var overlay_instance: Node = PendingTargetOverlayScene.instantiate()
	_overlay = overlay_instance as PendingTargetOverlay
	if _overlay == null:
		return
	add_child(_overlay)
	_overlay.name = "PendingTargetOverlay"


func _resolve_hand_view() -> HandView:
	var tree: SceneTree = _resolve_scene_tree()
	if tree == null:
		return null
	var grouped: Node = tree.get_first_node_in_group("hand_view")
	if grouped is HandView:
		return grouped as HandView
	var run_battle: Node = tree.get_first_node_in_group("run_battle")
	if run_battle == null:
		run_battle = tree.current_scene
	if run_battle != null:
		var unique_hand: HandView = run_battle.get_node_or_null("%HandView") as HandView
		if unique_hand != null:
			return unique_hand
		var named_hand: HandView = run_battle.get_node_or_null("HandView") as HandView
		if named_hand != null:
			return named_hand
	return null


func _resolve_scene_tree() -> SceneTree:
	if _context_node != null and is_instance_valid(_context_node):
		return _context_node.get_tree()
	if _source_unit != null and is_instance_valid(_source_unit):
		return _source_unit.get_tree()
	return get_tree()


func _is_unit_valid(unit_candidate: UnitCard) -> bool:
	return unit_candidate != null and is_instance_valid(unit_candidate)


func _get_tag_bucket(tag: String) -> Array[UnitCard]:
	var bucket: Array[UnitCard] = []
	var raw_bucket: Variant = _selected_by_tag.get(tag, [])
	if raw_bucket is Array:
		var raw_array: Array = raw_bucket
		for item in raw_array:
			var unit_item: UnitCard = item as UnitCard
			if unit_item != null and is_instance_valid(unit_item):
				bucket.append(unit_item)
	return bucket
