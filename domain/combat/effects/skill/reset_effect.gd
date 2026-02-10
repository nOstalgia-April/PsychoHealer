class_name ResetEffect
extends CombatEffect


func apply(context: Dictionary) -> void:
	super.apply(context)
	context["consume"] = false
	var source_card: Card = context.get("source_card", null) as Card
	var board: Board = context.get("board", null) as Board
	var selector: PendingTargetSelector = context.get("selector", null) as PendingTargetSelector
	if board == null or selector == null:
		_play_error()
		return
	var candidates: Array[UnitCard] = _collect_reset_candidates(board)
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
		"quota_rules": {
			"ally": {"min": 1, "max": 1},
		},
	}
	var result: Dictionary = await selector.request_unit_targets(request)
	if !bool(result.get("confirmed", false)):
		return
	var target: UnitCard = _extract_selected_target(result)
	if target == null or !target.is_revealed():
		_play_error()
		return
	var card_key: String = ""
	if source_card != null:
		card_key = str(source_card.card_key)
	var conceal_ok: bool = await target.conceal({"source": "skill_reset", "card_key": card_key})
	if !conceal_ok:
		_play_error()
		return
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


func _collect_reset_candidates(board: Board) -> Array[UnitCard]:
	var units: Array[UnitCard] = board.find_units("ally")
	var candidates: Array[UnitCard] = []
	for unit_entry in units:
		if unit_entry == null or !is_instance_valid(unit_entry):
			continue
		if !unit_entry.is_revealed():
			continue
		candidates.append(unit_entry)
	return candidates


func _play_error() -> void:
	SoundManager.play_sfx("HandviewNoCostError")
