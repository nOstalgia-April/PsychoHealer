class_name DeployEffect
extends CombatEffect

const CardDataRepoScript = preload("res://domain/data/card_data_repo.gd")


func apply(context: Dictionary) -> void:
	super.apply(context)
	context["consume"] = false
	var source_card: Card = context.get("source_card", null) as Card
	var board: Board = context.get("board", null) as Board
	var selector: PendingTargetSelector = context.get("selector", null) as PendingTargetSelector
	if board == null or selector == null:
		_play_error()
		return
	var candidates: Array[UnitCard] = _collect_deploy_candidates(board)
	if candidates.is_empty():
		_play_error()
		return
	var request: Dictionary = {
		"context_node": source_card,
		"source_unit": null,
		"default_candidate_tag": "ally",
		"candidates": candidates,
		"allow_cancel": true,
		"highlight_color": Color(1.0, 1.0, 1.0, 1.0),
		"quota_rules":
		{
			"ally": {"min": 1, "max": 1},
		},
	}
	var result: Dictionary = await selector.request_unit_targets(request)
	if !bool(result.get("confirmed", false)):
		return
	var target: UnitCard = _extract_selected_target(result)
	if target == null:
		_play_error()
		return
	if _recover_unit_to_hand(target, board):
		context["consume"] = true


func _extract_selected_target(result: Dictionary) -> UnitCard:
	var selected_targets: Variant = result.get("targets", [])
	if !(selected_targets is Array):
		return null
	var targets: Array = selected_targets
	if targets.is_empty():
		return null
	var target: UnitCard = targets[0] as UnitCard
	if target == null or !is_instance_valid(target):
		return null
	return target


func _recover_unit_to_hand(target: UnitCard, board: Board) -> bool:
	var source_key: String = ""
	if target.has_meta("source_card_key"):
		source_key = str(target.get_meta("source_card_key"))
	if source_key == "":
		_play_error()
		return false
	var parent_cell: Cell = board.get_parent_cell_of_unit(target)
	if parent_cell == null:
		_play_error()
		return false
	parent_cell.remove_unit()
	target.queue_free()
	board.update_visibility()
	if DeckManager == null or !DeckManager.add_card_to_hand(source_key):
		_play_error()
		return false
	_spawn_recovered_card(source_key, board)
	return true


func _spawn_recovered_card(card_key_to_add: String, board: Board) -> void:
	var hand_view: HandView = _find_hand_view(board)
	if hand_view == null:
		return
	var repo: CardDataRepo = CardDataRepoScript.new()
	var data: CardData = repo.get_card(card_key_to_add)
	if data == null:
		return
	var card: Card = hand_view.add_card_by_kind(data.card_kind)
	card.card_key = data.card_key
	card.card_id = data.index
	card.card_cast_type = data.cast_type
	card.card_effect_script = data.effect_script
	card.card_reveal_trigger_id = data.reveal_trigger_id
	card.set_card_data(data.display_name, data.n, data.e, data.s, data.w)
	card.set_desc_text(data.desc)
	card.set_art(data.card_art, data.card_art_revealed)


func _collect_deploy_candidates(board: Board) -> Array[UnitCard]:
	var allies: Array[UnitCard] = board.find_units("ally")
	var candidates: Array[UnitCard] = []
	for unit_entry in allies:
		if unit_entry == null or !is_instance_valid(unit_entry):
			continue
		if !unit_entry.has_meta("source_card_key"):
			continue
		var source_key: String = str(unit_entry.get_meta("source_card_key"))
		if source_key == "":
			continue
		candidates.append(unit_entry)
	return candidates


func _find_hand_view(board: Board) -> HandView:
	if board == null:
		return null
	var tree: SceneTree = board.get_tree()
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


func _play_error() -> void:
	SoundManager.play_sfx("HandviewNoCostError")
