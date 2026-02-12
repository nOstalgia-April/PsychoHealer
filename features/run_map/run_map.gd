extends Control

const RewardPanelScene = preload("res://features/reward/reward_panel.tscn")
const CardDataRepoScript = preload("res://domain/data/card_data_repo.gd")
const ChestTypeEnumScript = preload("res://Data/chests/chest_type_enum.gd")
const SLOT_CAPACITY := 20

var reward_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var card_repo: CardDataRepo = null
var resume_reward_offer: Array[String] = []

@onready var title_label: Label = get_node_or_null("%TitleLabel") as Label
@onready var node_list: VBoxContainer = get_node_or_null("%NodeList") as VBoxContainer
@onready var reward_panel: Control = get_node_or_null("%RewardPanel") as Control
@onready var campfire_shell: Panel = get_node_or_null("%CampfireShell") as Panel
@onready var campfire_hint: Label = get_node_or_null("%CampfireHint") as Label
@onready var deck_review_hud: DeckReviewHud = get_node_or_null("%DeckReviewHud") as DeckReviewHud
@onready var back_button: Button = get_node_or_null("%BackButton") as Button
@onready
var campfire_upgrade_button: Button = get_node_or_null("CampfireShell/UpgradeButton") as Button
@onready
var campfire_remove_button: Button = get_node_or_null("CampfireShell/RemoveButton") as Button
@onready var campfire_grow_button: Button = get_node_or_null("CampfireShell/GrowButton") as Button
@onready
var campfire_extend_button: Button = get_node_or_null("CampfireShell/ExtendButton") as Button
@onready var campfire_leave_button: Button = get_node_or_null("CampfireShell/LeaveButton") as Button


func _ready() -> void:
	_resolve_ui_refs()
	_bootstrap_services()
	_bind_static_button_sfx()
	_connect_reward_panel_signals()
	if RunManager.floor_data == null or RunManager.get_nodes().is_empty():
		RunManager.start_run()
	reward_rng.randomize()
	_consume_scene_payload()
	_refresh_nodes()
	_refresh_deck_hud()
	_open_pending_shell_if_needed()


func _refresh_nodes() -> void:
	if node_list == null:
		return
	for child in node_list.get_children():
		child.queue_free()
	for node in RunManager.get_nodes():
		var status := RunManager.get_node_status(node.node_id)
		var btn := Button.new()
		btn.text = (
			"%s · %s · Reward: %s · %s"
			% [
				node.node_id,
				_display_type(node.node_type),
				_format_expected_reward(int(node.expected_reward_type)),
				status,
			]
		)
		btn.disabled = status == "locked" or status == "completed"
		_bind_button_sfx(btn)
		btn.pressed.connect(func() -> void: _on_node_pressed(node.node_id))
		node_list.add_child(btn)
	if title_label == null:
		return
	if _is_floor_completed():
		title_label.text = "Floor 1 Complete"
	else:
		title_label.text = "Route Map - Floor 1"


func _on_node_pressed(node_id: String) -> void:
	var action := RunManager.enter_node(node_id)
	var kind := str(action.get("kind", "blocked"))
	if kind == "battle":
		BattleEventBus.go("run_battle")
		return
	if kind == "shell":
		_show_shell(str(action.get("shell", "")))
	_refresh_nodes()


func _open_pending_shell_if_needed() -> void:
	if RunManager.pending_shell == "":
		return
	_show_shell(RunManager.pending_shell)


func _show_shell(shell_type: String) -> void:
	if reward_panel != null:
		if shell_type == "reward":
			_reward_panel_open_with_context(
				RunManager.build_cards,
				reward_rng,
				_consume_resume_reward_offer(),
				RunManager.get_current_reward_context()
			)
		else:
			_reward_panel_close_panel()
	if campfire_shell != null:
		campfire_shell.visible = shell_type == "campfire"


func _on_reward_panel_card_selected(card_key: String) -> void:
	if card_key == "":
		return
	var needed_slots := _compute_needed_slots(card_key)
	if needed_slots <= 0:
		RunManager.build_cards.append(card_key)
		_reward_panel_mark_card_reward_claimed()
		_refresh_deck_hud()
		return
	var offer_keys: Array[String] = []
	if reward_panel != null:
		offer_keys = _reward_panel_get_offered_keys()
		_reward_panel_close_panel()
	(
		BattleEventBus
		. go(
			"sacrifice_exchange",
			{
				"incoming_card_key": card_key,
				"needed_slots": needed_slots,
				"slot_capacity": SLOT_CAPACITY,
				"offer_keys": offer_keys,
			}
		)
	)


func _on_reward_panel_skipped() -> void:
	_finish_reward_shell()


func _finish_reward_shell() -> void:
	RunManager.go_to_next_node()
	if reward_panel != null:
		_reward_panel_close_panel()
	_refresh_nodes()
	_refresh_deck_hud()


func _on_campfire_upgrade_pressed() -> void:
	if campfire_hint != null:
		campfire_hint.text = "Upgrade placeholder (M1 shell)"


func _on_campfire_remove_pressed() -> void:
	if campfire_hint != null:
		campfire_hint.text = "Remove placeholder (M1 shell)"


func _on_campfire_grow_pressed() -> void:
	if campfire_hint != null:
		campfire_hint.text = "Grow placeholder (M1 shell)"


func _on_campfire_extend_pressed() -> void:
	if campfire_hint != null:
		campfire_hint.text = "Extend placeholder (M1 shell)"


func _on_campfire_leave_pressed() -> void:
	RunManager.go_to_next_node()
	if campfire_shell != null:
		campfire_shell.visible = false
	if campfire_hint != null:
		campfire_hint.text = "Campfire shell"
	_refresh_nodes()


func _on_back_pressed() -> void:
	BattleEventBus.go("main_menu")


func _display_type(node_type: String) -> String:
	var labels := {
		"battle": "Battle",
		"campfire": "Campfire",
	}
	return str(labels.get(node_type, node_type))


func _format_expected_reward(type_id: int) -> String:
	if !ChestTypeEnumScript.is_valid(type_id):
		return "None"
	return ChestTypeEnumScript.to_key(type_id)


func _is_floor_completed() -> bool:
	for node in RunManager.get_nodes():
		if RunManager.get_node_status(node.node_id) != "completed":
			return false
	return true


func _resolve_ui_refs() -> void:
	title_label = _resolve_cached_node(title_label, "%TitleLabel", "TitleLabel") as Label
	back_button = _resolve_cached_node(back_button, "%BackButton", "BackButton") as Button
	node_list = _resolve_cached_node(node_list, "%NodeList", "NodeList") as VBoxContainer
	campfire_shell = (
		_resolve_cached_node(campfire_shell, "%CampfireShell", "CampfireShell") as Panel
	)
	campfire_hint = (
		_resolve_cached_node(campfire_hint, "%CampfireHint", "CampfireShell/CampfireHint") as Label
	)
	campfire_upgrade_button = (
		_resolve_cached_node(
			campfire_upgrade_button, "%UpgradeButton", "CampfireShell/UpgradeButton"
		)
		as Button
	)
	campfire_remove_button = (
		_resolve_cached_node(campfire_remove_button, "%RemoveButton", "CampfireShell/RemoveButton")
		as Button
	)
	campfire_grow_button = (
		_resolve_cached_node(campfire_grow_button, "%GrowButton", "CampfireShell/GrowButton")
		as Button
	)
	campfire_extend_button = (
		_resolve_cached_node(campfire_extend_button, "%ExtendButton", "CampfireShell/ExtendButton")
		as Button
	)
	campfire_leave_button = (
		_resolve_cached_node(campfire_leave_button, "%LeaveButton", "CampfireShell/LeaveButton")
		as Button
	)
	deck_review_hud = (
		_resolve_cached_node(deck_review_hud, "%DeckReviewHud", "DeckReviewHud") as DeckReviewHud
	)
	reward_panel = (_resolve_cached_node(reward_panel, "%RewardPanel", "RewardPanel") as Control)
	if reward_panel == null:
		reward_panel = RewardPanelScene.instantiate() as Control
		if reward_panel == null:
			push_error("RunMap: failed to instantiate RewardPanelScene")
			return
		reward_panel.name = "RewardPanel"
		reward_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(reward_panel)
		move_child(reward_panel, 0)
	if reward_panel != null and !reward_panel.has_method("open_with_context"):
		push_warning("RunMap: RewardPanel node exists but reward_panel.gd API is missing.")


func _connect_reward_panel_signals() -> void:
	if reward_panel == null:
		return
	if (
		reward_panel.has_signal("card_selected")
		and !reward_panel.is_connected("card_selected", _on_reward_panel_card_selected)
	):
		reward_panel.connect("card_selected", _on_reward_panel_card_selected)
	if (
		reward_panel.has_signal("skipped")
		and !reward_panel.is_connected("skipped", _on_reward_panel_skipped)
	):
		reward_panel.connect("skipped", _on_reward_panel_skipped)


func _reward_panel_open_with_context(
	build_cards: Array[String],
	rng: RandomNumberGenerator,
	external_offer_keys: Array[String],
	reward_context: Dictionary
) -> void:
	if reward_panel != null and reward_panel.has_method("open_with_context"):
		reward_panel.call(
			"open_with_context", build_cards, rng, external_offer_keys, reward_context
		)


func _reward_panel_close_panel() -> void:
	if reward_panel != null and reward_panel.has_method("close_panel"):
		reward_panel.call("close_panel")


func _reward_panel_get_offered_keys() -> Array[String]:
	if reward_panel != null and reward_panel.has_method("get_offered_keys"):
		var raw_keys: Variant = reward_panel.call("get_offered_keys")
		if raw_keys is Array:
			var keys: Array[String] = []
			var raw_array: Array = raw_keys
			for key in raw_array:
				keys.append(str(key))
			return keys
	return []


func _reward_panel_mark_card_reward_claimed() -> void:
	if reward_panel != null and reward_panel.has_method("mark_card_reward_claimed"):
		reward_panel.call("mark_card_reward_claimed")


func _refresh_deck_hud() -> void:
	if deck_review_hud == null:
		return
	deck_review_hud.refresh_with_build(RunManager.build_cards)


func _compute_needed_slots(card_key: String) -> int:
	var used_slots := _compute_build_slot_usage(RunManager.build_cards)
	var incoming_slots := _get_card_slot_cost(card_key)
	return maxi(0, used_slots + incoming_slots - SLOT_CAPACITY)


func _compute_build_slot_usage(cards: Array[String]) -> int:
	_bootstrap_services()
	var used_slots := 0
	for current_key in cards:
		used_slots += _get_card_slot_cost(current_key)
	return used_slots


func _get_card_slot_cost(card_key: String) -> int:
	_bootstrap_services()
	var data: CardData = card_repo.get_card(str(card_key))
	if data == null:
		return 0
	return maxi(0, int(data.slot_cost))


func _bootstrap_services() -> void:
	if card_repo == null:
		card_repo = CardDataRepoScript.new()


func _consume_scene_payload() -> void:
	resume_reward_offer.clear()
	if SceneManager == null or !SceneManager.has_method("consume_scene_payload"):
		return
	var payload: Dictionary = SceneManager.consume_scene_payload("run_map")
	var raw_offer: Variant = payload.get("resume_reward_offer", [])
	if raw_offer is Array:
		var raw_offer_array: Array = raw_offer as Array
		for card_key in raw_offer_array:
			resume_reward_offer.append(str(card_key))
	if RunManager.pending_shell != "reward":
		resume_reward_offer.clear()


func _consume_resume_reward_offer() -> Array[String]:
	var offer: Array[String] = []
	for card_key in resume_reward_offer:
		offer.append(str(card_key))
	resume_reward_offer.clear()
	return offer


func _resolve_cached_node(current: Node, unique_path: String, fallback_path: String) -> Node:
	if current != null:
		return current
	var node := get_node_or_null(unique_path)
	if node == null:
		node = get_node_or_null(fallback_path)
	return node


func _bind_static_button_sfx() -> void:
	_bind_button_sfx(back_button)
	_bind_button_sfx(campfire_upgrade_button)
	_bind_button_sfx(campfire_remove_button)
	_bind_button_sfx(campfire_grow_button)
	_bind_button_sfx(campfire_extend_button)
	_bind_button_sfx(campfire_leave_button)


func _bind_button_sfx(button: Button) -> void:
	if button == null:
		return
	var hover_cb := Callable(self, "_play_wood_hover")
	if !button.mouse_entered.is_connected(hover_cb):
		button.mouse_entered.connect(hover_cb)
	var click_cb := Callable(self, "_play_wood_click")
	if !button.pressed.is_connected(click_cb):
		button.pressed.connect(click_cb)


func _play_wood_hover() -> void:
	SoundManager.play_sfx("UiWoodHover")


func _play_wood_click() -> void:
	SoundManager.play_sfx("UiWoodClick")
