class_name RewardPanel
extends Control

signal card_selected(card_key: String)
signal skipped

const CardDataRepoScript = preload("res://domain/data/card_data_repo.gd")
const RewardCardOfferServiceScript = preload("res://features/reward/reward_card_offer_service.gd")
const CardScene = preload("res://features/cards/card.tscn")
const SkillCardScene = preload("res://features/cards/skill_card.tscn")
const SLOT_CAPACITY := 20
const REWARD_OFFER_COUNT := 3
const REWARD_BASE_SCALE := Vector2(1.2, 1.2)
const REWARD_HOVER_SCALE := Vector2(1.68, 1.68)
const REWARD_HOVER_Z := 100
const REWARD_SLOT_FALLBACK_SIZE := Vector2(210, 270)
const SLOT_HINT_TEXT := "悬停卡牌查看槽位占用"
const PREVIEW_HOVER_ENABLED_META := "reward_preview_hover_enabled"
const REWARD_PANEL_Z := 4000

var card_repo: CardDataRepo = null
var reward_offer_service: RefCounted = null
var local_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var current_build: Array[String] = []
var offered_keys: Array[String] = []
var forced_offer_keys: Array[String] = []
var slot_cost_by_key: Dictionary = {}

@onready var overlay: Control = get_node_or_null("%Overlay") as Control
@onready var reward_shell: Panel = get_node_or_null("%RewardShell") as Panel
@onready var hint_label: Label = get_node_or_null("%HintLabel") as Label
@onready var card_row: HBoxContainer = get_node_or_null("%CardRow") as HBoxContainer
@onready var top_slot_label: Label = get_node_or_null("%TopSlotLabel") as Label
@onready var slot_progress: ProgressBar = get_node_or_null("%SlotProgress") as ProgressBar
@onready var bottom_slot_label: Label = get_node_or_null("%BottomSlotLabel") as Label
@onready var skip_button: Button = get_node_or_null("%SkipButton") as Button


func _ready() -> void:
	_resolve_ui_refs()
	_bootstrap_services()
	_bind_ui_sfx()
	z_index = REWARD_PANEL_Z
	if overlay != null:
		overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	close_panel()


func open_with_context(
	build_cards: Array[String],
	rng: RandomNumberGenerator = null,
	external_offer_keys: Array[String] = []
) -> void:
	_resolve_ui_refs()
	_bootstrap_services()
	current_build.clear()
	for card_key in build_cards:
		current_build.append(str(card_key))
	forced_offer_keys.clear()
	for card_key in external_offer_keys:
		forced_offer_keys.append(str(card_key))
	if rng != null:
		local_rng = rng
	else:
		local_rng.randomize()
	move_to_front()
	if overlay != null:
		overlay.move_to_front()
		overlay.mouse_filter = Control.MOUSE_FILTER_STOP
		overlay.visible = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_populate_reward_offer()
	_refresh_slot_usage_ui(-1)
	_arm_preview_cards_hover_state.call_deferred()


func close_panel() -> void:
	if overlay != null:
		overlay.visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	offered_keys.clear()
	forced_offer_keys.clear()
	slot_cost_by_key.clear()
	_clear_cards()
	_set_hint(false, "")


func _on_skip_button_pressed() -> void:
	skipped.emit()


func _populate_reward_offer() -> void:
	_clear_cards()
	slot_cost_by_key.clear()
	if card_row == null:
		_set_hint(true, "奖励界面加载失败，可点击“跳过”。")
		return
	if !forced_offer_keys.is_empty():
		offered_keys = forced_offer_keys.duplicate()
	else:
		var exclude_keys: Array[String] = []
		offered_keys = reward_offer_service.build_offer_from_repo(
			card_repo, REWARD_OFFER_COUNT, true, exclude_keys, local_rng
		)
	for key in offered_keys:
		var option := _create_reward_option(key)
		if option == null:
			continue
		card_row.add_child(option)
	if card_row.get_child_count() == 0:
		_set_hint(true, "暂无可用奖励，可点击“跳过”。")
		return
	_set_hint(false, "")


func get_offered_keys() -> Array[String]:
	var keys: Array[String] = []
	for key in offered_keys:
		keys.append(str(key))
	return keys


func _create_reward_option(card_key: String) -> Button:
	var data: CardData = card_repo.get_card(card_key)
	if data == null:
		return null
	var card := _create_preview_card(data.card_kind)
	if card == null:
		return null
	_apply_card_data(card, data)
	_configure_preview_card(card)
	slot_cost_by_key[card_key] = max(0, int(data.slot_cost))
	var wrapper := Button.new()
	wrapper.custom_minimum_size = _compute_reward_slot_size(card)
	wrapper.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	wrapper.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wrapper.focus_mode = Control.FOCUS_NONE
	wrapper.mouse_filter = Control.MOUSE_FILTER_STOP
	wrapper.flat = true
	wrapper.text = ""
	wrapper.set_meta("reward_card_key", card_key)
	wrapper.set_meta("reward_card_node", card)
	# reward 里同样使用 meta 作为 slot 的轻量状态：
	# PREVIEW_HOVER_ENABLED_META=false 表示“先不响应 hover”，等下一帧统一打开。
	wrapper.set_meta(PREVIEW_HOVER_ENABLED_META, false)
	wrapper.pressed.connect(_on_reward_option_pressed.bind(card_key))
	wrapper.mouse_entered.connect(_on_reward_option_mouse_entered.bind(wrapper))
	wrapper.mouse_exited.connect(_on_reward_option_mouse_exited.bind(wrapper))
	wrapper.add_child(card)
	_place_card_at_option_bottom_center(card)
	return wrapper


func _compute_reward_slot_size(card: Card) -> Vector2:
	var base_size := card.custom_minimum_size
	if base_size.x <= 0.0 or base_size.y <= 0.0:
		base_size = REWARD_SLOT_FALLBACK_SIZE
	return Vector2(base_size.x * REWARD_BASE_SCALE.x, base_size.y * REWARD_BASE_SCALE.y)


func _place_card_at_option_bottom_center(card: Card) -> void:
	var base_size := card.custom_minimum_size
	if base_size.x <= 0.0 or base_size.y <= 0.0:
		base_size = REWARD_SLOT_FALLBACK_SIZE
	card.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	card.offset_left = -base_size.x * 0.5
	card.offset_top = -base_size.y
	card.offset_right = base_size.x * 0.5
	card.offset_bottom = 0.0


func _create_preview_card(card_kind: String) -> Card:
	var scene: PackedScene = CardScene
	if card_kind == "skill":
		scene = SkillCardScene
	return scene.instantiate() as Card


func _apply_card_data(card: Card, data: CardData) -> void:
	card.card_key = data.card_key
	card.card_id = data.index
	card.card_cast_type = data.cast_type
	card.card_effect_script = data.effect_script
	card.card_reveal_trigger_id = data.reveal_trigger_id
	card.set_card_data(data.display_name, data.n, data.e, data.s, data.w)
	card.set_desc_text(data.desc)
	card.set_art(data.card_art, data.card_art_revealed)


func _configure_preview_card(card: Card) -> void:
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.scale = REWARD_BASE_SCALE
	card.z_index = 0
	card.set_process(false)
	card.call_deferred("set_hover_visuals", false, REWARD_BASE_SCALE)
	var button: Button = card.get_node_or_null("Button") as Button
	if button == null:
		button = card.get_node_or_null("FaceRoot/Button") as Button
	if button != null:
		button.disabled = true
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _arm_preview_cards_hover_state() -> void:
	await get_tree().process_frame
	if card_row == null or overlay == null or !overlay.visible:
		return
	for child in card_row.get_children():
		var option := child as Button
		if option == null or !is_instance_valid(option):
			continue
		# “打开 meta”即把 hover 开关置为 true；之后 mouse_entered 才会真正触发放大。
		option.set_meta(PREVIEW_HOVER_ENABLED_META, true)
		var card: Card = option.get_meta("reward_card_node", null) as Card
		if card == null or !is_instance_valid(card):
			continue
		card.z_index = 0
		card.set_hover_visuals(false, REWARD_BASE_SCALE)


func _on_reward_option_pressed(card_key: String) -> void:
	SoundManager.play_sfx("CardAwaken")
	card_selected.emit(card_key)


func _on_reward_option_mouse_entered(option: Button) -> void:
	if option == null or !is_instance_valid(option):
		return
	if !bool(option.get_meta(PREVIEW_HOVER_ENABLED_META, false)):
		return
	var card: Card = option.get_meta("reward_card_node", null) as Card
	if card == null or !is_instance_valid(card):
		return
	card.z_index = REWARD_HOVER_Z
	card.set_hover_visuals(true, REWARD_HOVER_SCALE)
	var card_key := str(option.get_meta("reward_card_key", ""))
	var slot_cost := int(slot_cost_by_key.get(card_key, 0))
	_refresh_slot_usage_ui(max(0, slot_cost))


func _on_reward_option_mouse_exited(option: Button) -> void:
	if option == null or !is_instance_valid(option):
		return
	if !bool(option.get_meta(PREVIEW_HOVER_ENABLED_META, false)):
		return
	var card: Card = option.get_meta("reward_card_node", null) as Card
	if card == null or !is_instance_valid(card):
		return
	card.z_index = 0
	card.set_hover_visuals(false, REWARD_BASE_SCALE)
	_refresh_slot_usage_ui(-1)


func _refresh_slot_usage_ui(hovered_slot_cost: int) -> void:
	if top_slot_label != null:
		if hovered_slot_cost >= 0:
			top_slot_label.text = "这张卡占用 %d 个槽位" % hovered_slot_cost
		else:
			top_slot_label.text = SLOT_HINT_TEXT
	var used_slots: int = _compute_build_slot_usage()
	if bottom_slot_label != null:
		bottom_slot_label.text = "卡槽（%d / %d）" % [used_slots, SLOT_CAPACITY]
	if slot_progress != null:
		slot_progress.min_value = 0
		slot_progress.max_value = SLOT_CAPACITY
		slot_progress.value = min(used_slots, SLOT_CAPACITY)


func _compute_build_slot_usage() -> int:
	_bootstrap_services()
	var used_slots := 0
	for card_key in current_build:
		var data: CardData = card_repo.get_card(str(card_key))
		if data == null:
			continue
		used_slots += max(0, int(data.slot_cost))
	return used_slots


func _clear_cards() -> void:
	if card_row == null:
		return
	for child in card_row.get_children():
		card_row.remove_child(child)
		child.queue_free()


func _set_hint(show_hint: bool, text: String) -> void:
	if hint_label == null:
		return
	hint_label.visible = show_hint
	hint_label.text = text


func _bootstrap_services() -> void:
	if card_repo == null:
		card_repo = CardDataRepoScript.new()
	if reward_offer_service == null:
		reward_offer_service = RewardCardOfferServiceScript.new()


func _resolve_ui_refs() -> void:
	overlay = _resolve_cached_node(overlay, "%Overlay", "Overlay") as Control
	reward_shell = (
		_resolve_cached_node(reward_shell, "%RewardShell", "Overlay/RewardShell") as Panel
	)
	hint_label = (
		_resolve_cached_node(hint_label, "%HintLabel", "Overlay/RewardShell/HintLabel") as Label
	)
	card_row = (
		_resolve_cached_node(card_row, "%CardRow", "Overlay/RewardShell/CardRow") as HBoxContainer
	)
	top_slot_label = (
		_resolve_cached_node(top_slot_label, "%TopSlotLabel", "Overlay/RewardShell/TopSlotLabel")
		as Label
	)
	slot_progress = (
		_resolve_cached_node(slot_progress, "%SlotProgress", "Overlay/RewardShell/SlotProgress")
		as ProgressBar
	)
	bottom_slot_label = (
		_resolve_cached_node(
			bottom_slot_label, "%BottomSlotLabel", "Overlay/RewardShell/BottomSlotLabel"
		)
		as Label
	)
	skip_button = (
		_resolve_cached_node(skip_button, "%SkipButton", "Overlay/RewardShell/SkipButton") as Button
	)


func _resolve_cached_node(current: Node, unique_path: String, fallback_path: String) -> Node:
	if current != null:
		return current
	var node := get_node_or_null(unique_path)
	if node == null:
		node = get_node_or_null(fallback_path)
	return node


func _bind_ui_sfx() -> void:
	_bind_button_sfx(skip_button)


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
