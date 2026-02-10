extends Control

const SLOT_CAPACITY := 20

var incoming_card_key: String = ""
var needed_slots: int = 0
var slot_capacity: int = SLOT_CAPACITY
var offer_keys: Array[String] = []
var _is_exiting: bool = false

@onready var sacrifice_panel: SacrificeExchangePanel = (
	get_node_or_null("%SacrificeExchangePanel") as SacrificeExchangePanel
)


func _ready() -> void:
	_resolve_ui_refs()
	_connect_panel_signals()
	var payload := _consume_scene_payload()
	if !_apply_payload(payload):
		BattleEventBus.go("run_map")
		return
	if sacrifice_panel == null:
		BattleEventBus.go("run_map")
		return
	sacrifice_panel.open_with_context(
		incoming_card_key, RunManager.build_cards, needed_slots, slot_capacity
	)


func _consume_scene_payload() -> Dictionary:
	if SceneManager == null or !SceneManager.has_method("consume_scene_payload"):
		return {}
	return SceneManager.consume_scene_payload("sacrifice_exchange")


func _apply_payload(payload: Dictionary) -> bool:
	offer_keys.clear()
	incoming_card_key = str(payload.get("incoming_card_key", ""))
	needed_slots = int(payload.get("needed_slots", -1))
	slot_capacity = maxi(1, int(payload.get("slot_capacity", SLOT_CAPACITY)))
	var raw_offer: Variant = payload.get("offer_keys", [])
	if raw_offer is Array:
		var raw_offer_array: Array = raw_offer as Array
		for card_key in raw_offer_array:
			offer_keys.append(str(card_key))
	return incoming_card_key != "" and needed_slots > 0


func _on_exchange_completed(new_card_key: String, remove_indices: Array[int]) -> void:
	if _is_exiting or new_card_key == "":
		return
	_is_exiting = true
	_remove_build_cards_by_indices(remove_indices)
	RunManager.build_cards.append(new_card_key)
	RunManager.go_to_next_node()
	BattleEventBus.go("run_map")


func _on_exchange_cancelled() -> void:
	if _is_exiting:
		return
	_is_exiting = true
	BattleEventBus.go("run_map", {"resume_reward_offer": offer_keys.duplicate()})


func _remove_build_cards_by_indices(indices: Array[int]) -> void:
	if indices.is_empty():
		return
	var sorted_indices: Array[int] = []
	for idx in indices:
		sorted_indices.append(int(idx))
	sorted_indices.sort()
	for i in range(sorted_indices.size() - 1, -1, -1):
		var target_idx := sorted_indices[i]
		if target_idx < 0 or target_idx >= RunManager.build_cards.size():
			continue
		RunManager.build_cards.remove_at(target_idx)


func _resolve_ui_refs() -> void:
	sacrifice_panel = (
		_resolve_cached_node(sacrifice_panel, "%SacrificeExchangePanel", "SacrificeExchangePanel")
		as SacrificeExchangePanel
	)


func _resolve_cached_node(current: Node, unique_path: String, fallback_path: String) -> Node:
	if current != null:
		return current
	var node := get_node_or_null(unique_path)
	if node == null:
		node = get_node_or_null(fallback_path)
	return node


func _connect_panel_signals() -> void:
	if sacrifice_panel == null:
		return
	if (
		sacrifice_panel.has_signal("exchange_completed")
		and !sacrifice_panel.is_connected("exchange_completed", _on_exchange_completed)
	):
		sacrifice_panel.connect("exchange_completed", _on_exchange_completed)
	if (
		sacrifice_panel.has_signal("exchange_cancelled")
		and !sacrifice_panel.is_connected("exchange_cancelled", _on_exchange_cancelled)
	):
		sacrifice_panel.connect("exchange_cancelled", _on_exchange_cancelled)
