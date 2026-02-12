class_name SacrificeExchangePanel
extends Control

signal exchange_completed(incoming_card_key: String, remove_indices: Array[int])
signal exchange_cancelled

const CardDataRepoScript = preload("res://domain/data/card_data_repo.gd")
const CardScene = preload("res://features/cards/card.tscn")
const SkillCardScene = preload("res://features/cards/skill_card.tscn")

const PANEL_Z := 4200
const PREVIEW_BASE_SCALE := Vector2(1.1, 1.1)
const PREVIEW_HOVER_SCALE := Vector2(1.35, 1.35)
const PREVIEW_HOVER_Z := 700
const PREVIEW_SLOT_FALLBACK_SIZE := Vector2(210, 270)
const PREVIEW_HOVER_ENABLED_META := "sacrifice_preview_hover_enabled"
const ENTRY_INDEX_META := "sacrifice_entry_index"

var card_repo: CardDataRepo = null
var incoming_card_key: String = ""
var build_snapshot: Array[String] = []
var needed_slots: int = 0
var slot_capacity: int = 20
var recovered_slots: int = 0
var _entry_states: Array[Dictionary] = []
var _is_committing: bool = false

@onready var overlay: Control = get_node_or_null("%Overlay") as Control
@onready var incoming_card_slot: Control = get_node_or_null("%IncomingCardSlot") as Control
@onready var incoming_info_label: Label = get_node_or_null("%IncomingInfoLabel") as Label
@onready var status_hint_label: Label = get_node_or_null("%StatusHintLabel") as Label
@onready var slot_progress: ProgressBar = get_node_or_null("%SlotProgress") as ProgressBar
@onready var slot_counter_label: Label = get_node_or_null("%SlotCounterLabel") as Label
@onready var deck_summary_label: Label = get_node_or_null("%DeckSummaryLabel") as Label
@onready var deck_scroll: ScrollContainer = get_node_or_null("%DeckScroll") as ScrollContainer
@onready var deck_grid: GridContainer = get_node_or_null("%DeckGrid") as GridContainer
@onready var exit_button: Button = get_node_or_null("%ExitButton") as Button


func _ready() -> void:
	_resolve_ui_refs()
	_bootstrap_services()
	_bind_ui_sfx()
	z_index = PANEL_Z
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if overlay != null:
		overlay.mouse_filter = Control.MOUSE_FILTER_STOP
		overlay.visible = false
	close_panel()


func open_with_context(
	selected_card_key: String,
	current_build_cards: Array[String],
	required_slots: int,
	capacity: int = 20
) -> void:
	_resolve_ui_refs()
	_bootstrap_services()
	incoming_card_key = str(selected_card_key)
	needed_slots = maxi(0, required_slots)
	slot_capacity = maxi(0, capacity)
	recovered_slots = 0
	_entry_states.clear()
	build_snapshot.clear()
	for card_key in current_build_cards:
		build_snapshot.append(str(card_key))
	move_to_front()
	if overlay != null:
		overlay.move_to_front()
		overlay.mouse_filter = Control.MOUSE_FILTER_STOP
		overlay.visible = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_incoming_preview()
	_rebuild_deck_entries()
	_refresh_progress_ui()
	_arm_preview_cards_hover_state.call_deferred()


func close_panel() -> void:
	if overlay != null:
		overlay.visible = false
	if BattleEventBus != null:
		BattleEventBus.emit_signal("card_hover_ended", {"card_key": ""})
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	incoming_card_key = ""
	needed_slots = 0
	slot_capacity = 20
	recovered_slots = 0
	_entry_states.clear()
	build_snapshot.clear()
	_clear_incoming_slot()
	_clear_deck_grid()
	_is_committing = false


func is_open() -> bool:
	return overlay != null and overlay.visible


func _build_incoming_preview() -> void:
	_clear_incoming_slot()
	if incoming_card_slot == null:
		return
	var card := _create_preview_card(incoming_card_key)
	if card == null:
		_set_status_hint("目标卡牌数据缺失，可点击退出返回奖励页。")
		return
	_configure_preview_card(card)
	card.scale = Vector2(1.2, 1.2)
	incoming_card_slot.add_child(card)
	_place_card_at_slot_bottom_center(card)
	var incoming_slot_cost := _get_slot_cost(incoming_card_key)
	if incoming_info_label != null:
		incoming_info_label.text = "目标卡：%s（%d 槽位）" % [incoming_card_key, incoming_slot_cost]


func _rebuild_deck_entries() -> void:
	_clear_deck_grid()
	if deck_grid == null:
		_set_status_hint("牌库列表加载失败，可点击退出返回奖励页。")
		return
	for i in range(build_snapshot.size()):
		var card_key := str(build_snapshot[i])
		var slot_cost := _get_slot_cost(card_key)
		var option := _create_deck_option(i, card_key, slot_cost)
		if option == null:
			continue
		deck_grid.add_child(option)
	var total_recoverable := _compute_total_recoverable_slots()
	if deck_summary_label != null:
		deck_summary_label.text = (
			"当前牌库 %d 张（上限 %d，可回收 %d 槽位）" % [build_snapshot.size(), slot_capacity, total_recoverable]
		)
	if build_snapshot.is_empty():
		_set_status_hint("当前牌库为空，无法献祭，可点击退出返回奖励页。")
		return
	if total_recoverable < needed_slots:
		_set_status_hint("本次最多回收 %d 槽位，不足 %d。你可以退出返回奖励页。" % [total_recoverable, needed_slots])
		return
	_set_status_hint("左键点击右侧卡牌可标记献祭，再次点击可取消。")


func _create_deck_option(build_index: int, card_key: String, slot_cost: int) -> Button:
	var card := _create_preview_card(card_key)
	if card == null:
		return null
	_configure_preview_card(card)
	var wrapper := Button.new()
	wrapper.custom_minimum_size = _compute_preview_slot_size(card)
	wrapper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrapper.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	wrapper.focus_mode = Control.FOCUS_NONE
	wrapper.mouse_filter = Control.MOUSE_FILTER_STOP
	wrapper.flat = true
	wrapper.text = ""
	wrapper.modulate = Color(1.0, 1.0, 1.0, 1.0)
	wrapper.set_meta(PREVIEW_HOVER_ENABLED_META, false)
	wrapper.pressed.connect(_on_deck_option_pressed.bind(wrapper))
	wrapper.mouse_entered.connect(_on_deck_option_mouse_entered.bind(wrapper))
	wrapper.mouse_exited.connect(_on_deck_option_mouse_exited.bind(wrapper))
	wrapper.add_child(card)
	_place_card_at_slot_bottom_center(card)
	var badge := Label.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.set_anchors_preset(Control.PRESET_TOP_LEFT)
	badge.offset_left = 10.0
	badge.offset_top = 8.0
	badge.offset_right = 190.0
	badge.offset_bottom = 36.0
	badge.add_theme_font_size_override("font_size", 16)
	badge.text = "%d 槽位" % slot_cost
	wrapper.add_child(badge)
	var entry := {
		"build_index": build_index,
		"card_key": card_key,
		"slot_cost": slot_cost,
		"selected": false,
		"button": wrapper,
		"badge": badge,
		"card": card,
	}
	var entry_index := _entry_states.size()
	_entry_states.append(entry)
	wrapper.set_meta(ENTRY_INDEX_META, entry_index)
	return wrapper


func _on_deck_option_pressed(wrapper: Button) -> void:
	if wrapper == null or !is_instance_valid(wrapper):
		return
	var entry_index := int(wrapper.get_meta(ENTRY_INDEX_META, -1))
	if entry_index < 0 or entry_index >= _entry_states.size():
		return
	var state := _entry_states[entry_index]
	state["selected"] = !bool(state.get("selected", false))
	_entry_states[entry_index] = state
	_apply_entry_visual(entry_index)
	_recompute_recovered_slots()
	_refresh_progress_ui()
	if needed_slots > 0 and recovered_slots >= needed_slots:
		_complete_exchange()


func _on_deck_option_mouse_entered(wrapper: Button) -> void:
	if wrapper == null or !is_instance_valid(wrapper):
		return
	if !bool(wrapper.get_meta(PREVIEW_HOVER_ENABLED_META, false)):
		return
	var entry_index := int(wrapper.get_meta(ENTRY_INDEX_META, -1))
	if entry_index < 0 or entry_index >= _entry_states.size():
		return
	var state := _entry_states[entry_index]
	var card: Card = state.get("card", null) as Card
	if card == null or !is_instance_valid(card):
		return
	card.z_index = PREVIEW_HOVER_Z
	card.set_hover_visuals(true, PREVIEW_HOVER_SCALE)
	card.emit_preview_hover_started()
	SoundManager.play_sfx("CardHover")


func _on_deck_option_mouse_exited(wrapper: Button) -> void:
	if wrapper == null or !is_instance_valid(wrapper):
		return
	if !bool(wrapper.get_meta(PREVIEW_HOVER_ENABLED_META, false)):
		return
	var entry_index := int(wrapper.get_meta(ENTRY_INDEX_META, -1))
	if entry_index < 0 or entry_index >= _entry_states.size():
		return
	var state := _entry_states[entry_index]
	var card: Card = state.get("card", null) as Card
	if card == null or !is_instance_valid(card):
		return
	card.z_index = 0
	card.set_hover_visuals(card is SkillCard, PREVIEW_BASE_SCALE)
	card.emit_preview_hover_ended()


func _apply_entry_visual(entry_index: int) -> void:
	if entry_index < 0 or entry_index >= _entry_states.size():
		return
	var state := _entry_states[entry_index]
	var selected := bool(state.get("selected", false))
	var slot_cost := int(state.get("slot_cost", 0))
	var wrapper: Button = state.get("button", null) as Button
	var badge: Label = state.get("badge", null) as Label
	if wrapper != null:
		wrapper.modulate = (Color(1.0, 0.78, 0.78, 1.0) if selected else Color(1.0, 1.0, 1.0, 1.0))
	if badge != null:
		badge.text = ("已标记献祭 (+%d 槽位)" % slot_cost if selected else "%d 槽位" % slot_cost)
		badge.modulate = (Color(1.0, 0.42, 0.42, 1.0) if selected else Color(0.92, 0.92, 0.92, 1.0))


func _recompute_recovered_slots() -> void:
	recovered_slots = 0
	for i in range(_entry_states.size()):
		var state := _entry_states[i]
		if !bool(state.get("selected", false)):
			continue
		recovered_slots += maxi(0, int(state.get("slot_cost", 0)))


func _refresh_progress_ui() -> void:
	if slot_progress != null:
		slot_progress.min_value = 0.0
		slot_progress.max_value = maxf(1.0, float(needed_slots))
		slot_progress.value = minf(float(recovered_slots), slot_progress.max_value)
	if slot_counter_label != null:
		slot_counter_label.text = "%d / %d" % [recovered_slots, needed_slots]


func _complete_exchange() -> void:
	if _is_committing:
		return
	_is_committing = true
	var remove_indices := _collect_selected_indices_desc()
	exchange_completed.emit(incoming_card_key, remove_indices)
	close_panel()


func _collect_selected_indices_desc() -> Array[int]:
	var indices: Array[int] = []
	for state in _entry_states:
		if !bool(state.get("selected", false)):
			continue
		indices.append(int(state.get("build_index", -1)))
	indices.sort()
	var descending: Array[int] = []
	for i in range(indices.size() - 1, -1, -1):
		descending.append(indices[i])
	return descending


func _compute_total_recoverable_slots() -> int:
	var total := 0
	for card_key in build_snapshot:
		total += _get_slot_cost(card_key)
	return total


func _get_slot_cost(card_key: String) -> int:
	if card_repo == null:
		card_repo = CardDataRepoScript.new()
	var data: CardData = card_repo.get_card(str(card_key))
	if data == null:
		return 0
	return maxi(0, int(data.slot_cost))


func _create_preview_card(card_key: String) -> Card:
	if card_repo == null:
		card_repo = CardDataRepoScript.new()
	var data: CardData = card_repo.get_card(card_key)
	if data == null:
		var fallback := CardScene.instantiate() as Card
		if fallback == null:
			return null
		fallback.card_key = card_key
		fallback.card_id = -1
		fallback.card_cast_type = ""
		fallback.card_effect_script = null
		fallback.card_reveal_trigger_id = ""
		fallback.set_card_data(card_key, 0, 0, 0, 0)
		fallback.set_desc_text("缺失卡数据")
		fallback.set_art(null, null)
		return fallback
	var scene: PackedScene = CardScene
	if data.card_kind == "skill":
		scene = SkillCardScene
	var card := scene.instantiate() as Card
	card.card_key = data.card_key
	card.card_id = data.index
	card.card_cast_type = data.cast_type
	card.card_effect_script = data.effect_script
	card.card_reveal_trigger_id = data.reveal_trigger_id
	card.set_card_data(data.display_name, data.n, data.e, data.s, data.w)
	card.set_desc_text(data.desc)
	card.set_art(data.card_art, data.card_art_revealed)
	return card


func _configure_preview_card(card: Card) -> void:
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.scale = PREVIEW_BASE_SCALE
	card.z_index = 0
	card.set_process(false)
	card.set_scale_from_center(true)
	card.call_deferred("set_hover_visuals", card is SkillCard, PREVIEW_BASE_SCALE)
	var button: Button = card.get_node_or_null("Button") as Button
	if button == null:
		button = card.get_node_or_null("FaceRoot/Button") as Button
	if button != null:
		button.disabled = true
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _compute_preview_slot_size(card: Card) -> Vector2:
	var base_size := card.custom_minimum_size
	if base_size.x <= 0.0 or base_size.y <= 0.0:
		base_size = PREVIEW_SLOT_FALLBACK_SIZE
	return Vector2(base_size.x * PREVIEW_BASE_SCALE.x, base_size.y * PREVIEW_BASE_SCALE.y)


func _place_card_at_slot_bottom_center(card: Card) -> void:
	var base_size := card.custom_minimum_size
	if base_size.x <= 0.0 or base_size.y <= 0.0:
		base_size = PREVIEW_SLOT_FALLBACK_SIZE
	card.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	card.offset_left = -base_size.x * 0.5
	card.offset_top = -base_size.y
	card.offset_right = base_size.x * 0.5
	card.offset_bottom = 0.0


func _arm_preview_cards_hover_state() -> void:
	await get_tree().process_frame
	if !is_open():
		return
	for i in range(_entry_states.size()):
		var state := _entry_states[i]
		var wrapper: Button = state.get("button", null) as Button
		if wrapper == null or !is_instance_valid(wrapper):
			continue
		wrapper.set_meta(PREVIEW_HOVER_ENABLED_META, true)
		var card: Card = state.get("card", null) as Card
		if card == null or !is_instance_valid(card):
			continue
		card.z_index = 0
		card.set_hover_visuals(card is SkillCard, PREVIEW_BASE_SCALE)


func _on_exit_button_pressed() -> void:
	exchange_cancelled.emit()
	close_panel()


func _on_deck_scroll_gui_input(event: InputEvent) -> void:
	if deck_scroll == null or !is_open():
		return
	var step := _get_wheel_scroll_step(event)
	if step == 0:
		return
	deck_scroll.scroll_vertical = max(0, deck_scroll.scroll_vertical + step)
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if deck_scroll == null or !is_open():
		return
	var step := _get_wheel_scroll_step(event)
	if step == 0:
		return
	var mouse_button := event as InputEventMouseButton
	if mouse_button == null:
		return
	var global_rect := deck_scroll.get_global_rect()
	if !global_rect.has_point(mouse_button.global_position):
		return
	deck_scroll.scroll_vertical = max(0, deck_scroll.scroll_vertical + step)
	get_viewport().set_input_as_handled()


func _get_wheel_scroll_step(event: InputEvent) -> int:
	var mouse_button := event as InputEventMouseButton
	if mouse_button == null or !mouse_button.pressed:
		return 0
	if mouse_button.button_index == MOUSE_BUTTON_WHEEL_UP:
		return -80
	if mouse_button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		return 80
	return 0


func _set_status_hint(text: String) -> void:
	if status_hint_label == null:
		return
	status_hint_label.text = text


func _clear_incoming_slot() -> void:
	if incoming_card_slot == null:
		return
	for child in incoming_card_slot.get_children():
		child.queue_free()


func _clear_deck_grid() -> void:
	if deck_grid == null:
		return
	for child in deck_grid.get_children():
		child.queue_free()


func _bootstrap_services() -> void:
	if card_repo == null:
		card_repo = CardDataRepoScript.new()


func _resolve_ui_refs() -> void:
	overlay = _resolve_cached_node(overlay, "%Overlay", "Overlay") as Control
	incoming_card_slot = (
		_resolve_cached_node(
			incoming_card_slot,
			"%IncomingCardSlot",
			"Overlay/Shell/MainRow/LeftCluster/IncomingPane/IncomingCardSlot"
		)
		as Control
	)
	incoming_info_label = (
		_resolve_cached_node(
			incoming_info_label,
			"%IncomingInfoLabel",
			"Overlay/Shell/MainRow/LeftCluster/IncomingPane/IncomingInfoLabel"
		)
		as Label
	)
	status_hint_label = (
		_resolve_cached_node(
			status_hint_label,
			"%StatusHintLabel",
			"Overlay/Shell/MainRow/LeftCluster/IncomingPane/StatusHintLabel"
		)
		as Label
	)
	slot_progress = (
		_resolve_cached_node(
			slot_progress,
			"%SlotProgress",
			"Overlay/Shell/MainRow/LeftCluster/GaugePane/SlotProgress"
		)
		as ProgressBar
	)
	slot_counter_label = (
		_resolve_cached_node(
			slot_counter_label,
			"%SlotCounterLabel",
			"Overlay/Shell/MainRow/LeftCluster/GaugePane/SlotCounterLabel"
		)
		as Label
	)
	deck_summary_label = (
		_resolve_cached_node(
			deck_summary_label,
			"%DeckSummaryLabel",
			"Overlay/Shell/MainRow/DeckPane/HeaderRow/DeckSummaryLabel"
		)
		as Label
	)
	deck_scroll = (
		_resolve_cached_node(
			deck_scroll, "%DeckScroll", "Overlay/Shell/MainRow/DeckPane/DeckScroll"
		)
		as ScrollContainer
	)
	deck_grid = (
		_resolve_cached_node(
			deck_grid, "%DeckGrid", "Overlay/Shell/MainRow/DeckPane/DeckScroll/DeckGrid"
		)
		as GridContainer
	)
	exit_button = (
		_resolve_cached_node(
			exit_button, "%ExitButton", "Overlay/Shell/MainRow/DeckPane/HeaderRow/ExitButton"
		)
		as Button
	)


func _resolve_cached_node(current: Node, unique_path: String, fallback_path: String) -> Node:
	if current != null:
		return current
	var node := get_node_or_null(unique_path)
	if node == null:
		node = get_node_or_null(fallback_path)
	return node


func _bind_ui_sfx() -> void:
	_bind_button_sfx(exit_button)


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
