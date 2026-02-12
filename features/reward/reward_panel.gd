class_name RewardPanel
extends Control

signal card_selected(card_key: String)
signal skipped

enum ViewState {
	LIST,
	CARD_REWARD_VIEW,
	ROOM_REWARD_VIEW,
}

const CardDataRepoScript = preload("res://domain/data/card_data_repo.gd")
const RewardCardOfferServiceScript = preload("res://features/reward/reward_card_offer_service.gd")
const CardScene = preload("res://features/cards/card.tscn")
const SkillCardScene = preload("res://features/cards/skill_card.tscn")
const ChestTypeEnumScript = preload("res://Data/chests/chest_type_enum.gd")
const SLOT_CAPACITY := 20
const REWARD_OFFER_COUNT := 1
const REWARD_BASE_SCALE := Vector2(1.2, 1.2)
const REWARD_HOVER_SCALE := Vector2(1.48, 1.48)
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
var current_reward_context: Dictionary = {}
var dynamic_reward_types: Array[int] = []
var current_view_state: ViewState = ViewState.LIST
var card_reward_claimed: bool = false
var claimed_room_rewards: Dictionary = {}

@onready var overlay: Control = get_node_or_null("%Overlay") as Control
@onready var reward_shell: Panel = get_node_or_null("%RewardShell") as Panel
@onready var title_label: Label = get_node_or_null("%Title") as Label
@onready var hint_label: Label = get_node_or_null("%HintLabel") as Label
@onready var content_stack: Control = get_node_or_null("%ContentStack") as Control
@onready var list_view: VBoxContainer = get_node_or_null("%ListView") as VBoxContainer
@onready var card_reward_entry_button: Button = get_node_or_null("%CardRewardEntryButton") as Button
@onready var room_reward_entry_button: Button = get_node_or_null("%RoomRewardEntryButton") as Button
@onready var leave_button: Button = get_node_or_null("%LeaveButton") as Button
@onready var card_reward_view: Control = get_node_or_null("%CardRewardView") as Control
@onready var back_from_card_button: Button = get_node_or_null("%BackFromCardButton") as Button
@onready var card_row: HBoxContainer = get_node_or_null("%CardRow") as HBoxContainer
@onready var top_slot_label: Label = get_node_or_null("%TopSlotLabel") as Label
@onready var slot_progress: ProgressBar = get_node_or_null("%SlotProgress") as ProgressBar
@onready var bottom_slot_label: Label = get_node_or_null("%BottomSlotLabel") as Label
@onready var room_reward_view: Control = get_node_or_null("%RoomRewardView") as Control
@onready var back_from_room_button: Button = get_node_or_null("%BackFromRoomButton") as Button
@onready
var dynamic_reward_row: HBoxContainer = get_node_or_null("%DynamicRewardRow") as HBoxContainer
@onready var upgrade_reward_button: Button = get_node_or_null("%UpgradeRewardButton") as Button
@onready var grow_reward_button: Button = get_node_or_null("%GrowRewardButton") as Button
@onready var extent_reward_button: Button = get_node_or_null("%ExtentRewardButton") as Button


func _ready() -> void:
	_resolve_ui_refs()
	_bootstrap_services()
	_bind_ui_signals()
	_bind_ui_sfx()
	z_index = REWARD_PANEL_Z
	if overlay != null:
		overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	close_panel()


func open_with_context(
	build_cards: Array[String],
	rng: RandomNumberGenerator = null,
	external_offer_keys: Array[String] = [],
	reward_context: Dictionary = {}
) -> void:
	_resolve_ui_refs()
	_bootstrap_services()
	current_build.clear()
	for card_key in build_cards:
		current_build.append(str(card_key))
	forced_offer_keys.clear()
	for card_key in external_offer_keys:
		forced_offer_keys.append(str(card_key))
	current_reward_context = reward_context.duplicate(true)
	dynamic_reward_types = _read_dynamic_reward_types(current_reward_context)
	claimed_room_rewards.clear()
	card_reward_claimed = false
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
	_apply_dynamic_reward_buttons()
	_update_list_entry_states()
	_show_list_view()
	_arm_preview_cards_hover_state.call_deferred()


func close_panel() -> void:
	if overlay != null:
		overlay.visible = false
	if BattleEventBus != null:
		BattleEventBus.emit_signal("card_hover_ended", {"card_key": ""})
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	offered_keys.clear()
	forced_offer_keys.clear()
	slot_cost_by_key.clear()
	current_reward_context.clear()
	dynamic_reward_types.clear()
	claimed_room_rewards.clear()
	card_reward_claimed = false
	current_view_state = ViewState.LIST
	_clear_cards()
	_apply_dynamic_reward_buttons()
	_update_list_entry_states()
	_set_hint(false, "")


func get_offered_keys() -> Array[String]:
	var keys: Array[String] = []
	for key in offered_keys:
		keys.append(str(key))
	return keys


func mark_card_reward_claimed() -> void:
	if card_reward_claimed:
		return
	card_reward_claimed = true
	for child in card_row.get_children():
		var option: Button = child as Button
		if option != null:
			option.disabled = true
	_update_list_entry_states()
	_back_to_list()


func _show_list_view() -> void:
	current_view_state = ViewState.LIST
	if title_label != null:
		title_label.text = "选择奖励"
	_set_hint(false, "")
	_set_view_visibility(true, false, false)


func _open_card_reward_view() -> void:
	current_view_state = ViewState.CARD_REWARD_VIEW
	if title_label != null:
		title_label.text = "卡牌奖励"
	_refresh_slot_usage_ui(-1)
	_set_view_visibility(false, true, false)


func _open_room_reward_view() -> void:
	current_view_state = ViewState.ROOM_REWARD_VIEW
	if title_label != null:
		title_label.text = "本关奖励"
	_set_hint(false, "")
	_set_view_visibility(false, false, true)


func _back_to_list() -> void:
	_show_list_view()


func _set_view_visibility(show_list: bool, show_card: bool, show_room: bool) -> void:
	if list_view != null:
		list_view.visible = show_list
	if card_reward_view != null:
		card_reward_view.visible = show_card
	if room_reward_view != null:
		room_reward_view.visible = show_room


func _on_card_reward_entry_button_pressed() -> void:
	if card_reward_claimed:
		return
	_open_card_reward_view()


func _on_room_reward_entry_button_pressed() -> void:
	if !_has_room_reward_entry():
		return
	if _are_all_room_rewards_claimed():
		return
	_open_room_reward_view()


func _on_leave_button_pressed() -> void:
	skipped.emit()


func _on_back_from_card_button_pressed() -> void:
	_back_to_list()


func _on_back_from_room_button_pressed() -> void:
	_back_to_list()


func _populate_reward_offer() -> void:
	_clear_cards()
	slot_cost_by_key.clear()
	offered_keys = []
	if !_is_fixed_card_enabled():
		return
	offered_keys = _resolve_offered_keys()
	for key in offered_keys:
		var option: Button = _create_reward_option(key)
		if option != null:
			card_row.add_child(option)


func _resolve_offered_keys() -> Array[String]:
	if !forced_offer_keys.is_empty():
		return forced_offer_keys.duplicate()
	var exclude_keys: Array[String] = []
	return reward_offer_service.build_offer_from_repo(
		card_repo, REWARD_OFFER_COUNT, true, exclude_keys, local_rng
	)


func _is_fixed_card_enabled() -> bool:
	return bool(current_reward_context.get("fixed_card_enabled", true))


func _read_dynamic_reward_types(reward_context: Dictionary) -> Array[int]:
	var result: Array[int] = []
	var dedup: Dictionary = {}
	var raw_types: Variant = reward_context.get("dynamic_reward_types", [])
	if raw_types is Array:
		for reward_type_variant in raw_types as Array:
			var reward_type: int = int(reward_type_variant)
			if !ChestTypeEnumScript.is_valid(reward_type):
				continue
			if dedup.has(reward_type):
				continue
			dedup[reward_type] = true
			result.append(reward_type)
	return result


func _apply_dynamic_reward_buttons() -> void:
	var has_upgrade: bool = dynamic_reward_types.has(ChestTypeEnumScript.Type.UPGRADE)
	var has_grow: bool = dynamic_reward_types.has(ChestTypeEnumScript.Type.GROW)
	var has_extent: bool = dynamic_reward_types.has(ChestTypeEnumScript.Type.EXTENT)
	var claimed_upgrade: bool = bool(
		claimed_room_rewards.get(ChestTypeEnumScript.Type.UPGRADE, false)
	)
	var claimed_grow: bool = bool(claimed_room_rewards.get(ChestTypeEnumScript.Type.GROW, false))
	var claimed_extent: bool = bool(
		claimed_room_rewards.get(ChestTypeEnumScript.Type.EXTENT, false)
	)
	if upgrade_reward_button != null:
		upgrade_reward_button.visible = has_upgrade
		upgrade_reward_button.disabled = claimed_upgrade
		upgrade_reward_button.text = "Upgrade（已领取）" if claimed_upgrade else "Upgrade"
	if grow_reward_button != null:
		grow_reward_button.visible = has_grow
		grow_reward_button.disabled = claimed_grow
		grow_reward_button.text = "Grow（已领取）" if claimed_grow else "Grow"
	if extent_reward_button != null:
		extent_reward_button.visible = has_extent
		extent_reward_button.disabled = claimed_extent
		extent_reward_button.text = "Extent（已领取）" if claimed_extent else "Extent"
	if dynamic_reward_row != null:
		dynamic_reward_row.visible = has_upgrade or has_grow or has_extent


func _update_list_entry_states() -> void:
	if card_reward_entry_button != null:
		var has_card_reward: bool = _is_fixed_card_enabled() and !offered_keys.is_empty()
		card_reward_entry_button.disabled = card_reward_claimed or !has_card_reward
		if card_reward_claimed:
			card_reward_entry_button.text = "卡牌奖励（已领取）"
		elif has_card_reward:
			card_reward_entry_button.text = "卡牌奖励"
		else:
			card_reward_entry_button.text = "卡牌奖励（无可选项）"
	if room_reward_entry_button != null:
		var show_room_entry: bool = _has_room_reward_entry()
		room_reward_entry_button.visible = show_room_entry
		room_reward_entry_button.disabled = _are_all_room_rewards_claimed()
		room_reward_entry_button.text = ("本关奖励（已领取）" if _are_all_room_rewards_claimed() else "本关奖励")
	if leave_button != null:
		leave_button.text = "离开"


func _has_room_reward_entry() -> bool:
	return !dynamic_reward_types.is_empty()


func _are_all_room_rewards_claimed() -> bool:
	if dynamic_reward_types.is_empty():
		return false
	for reward_type in dynamic_reward_types:
		if !bool(claimed_room_rewards.get(reward_type, false)):
			return false
	return true


func _on_upgrade_reward_button_pressed() -> void:
	_on_dynamic_reward_button_pressed(ChestTypeEnumScript.Type.UPGRADE)


func _on_grow_reward_button_pressed() -> void:
	_on_dynamic_reward_button_pressed(ChestTypeEnumScript.Type.GROW)


func _on_extent_reward_button_pressed() -> void:
	_on_dynamic_reward_button_pressed(ChestTypeEnumScript.Type.EXTENT)


func _on_dynamic_reward_button_pressed(reward_type: int) -> void:
	if !dynamic_reward_types.has(reward_type):
		return
	if bool(claimed_room_rewards.get(reward_type, false)):
		return
	var reward_key: String = ChestTypeEnumScript.to_key(reward_type)
	claimed_room_rewards[reward_type] = true
	_apply_dynamic_reward_buttons()
	_update_list_entry_states()
	_set_hint(true, "已获得奖励：%s（占位实现）" % reward_key)
	_back_to_list()


func _create_reward_option(card_key: String) -> Button:
	var data: CardData = card_repo.get_card(card_key)
	if data == null:
		return null
	var card: Card = _create_preview_card(data.card_kind)
	if card == null:
		return null
	_apply_card_data(card, data)
	_configure_preview_card(card)
	slot_cost_by_key[card_key] = maxi(0, int(data.slot_cost))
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
	wrapper.set_meta(PREVIEW_HOVER_ENABLED_META, false)
	wrapper.pressed.connect(_on_reward_option_pressed.bind(card_key))
	wrapper.mouse_entered.connect(_on_reward_option_mouse_entered.bind(wrapper))
	wrapper.mouse_exited.connect(_on_reward_option_mouse_exited.bind(wrapper))
	wrapper.add_child(card)
	_place_card_at_option_bottom_center(card)
	return wrapper


func _compute_reward_slot_size(card: Card) -> Vector2:
	var base_size: Vector2 = card.get_face_size()
	if base_size.x <= 0.0 or base_size.y <= 0.0:
		base_size = REWARD_SLOT_FALLBACK_SIZE
	return Vector2(base_size.x * REWARD_BASE_SCALE.x, base_size.y * REWARD_BASE_SCALE.y)


func _place_card_at_option_bottom_center(card: Card) -> void:
	var base_size: Vector2 = card.get_face_size()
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
	card.set_scale_from_center(true)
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
		var option: Button = child as Button
		if option == null or !is_instance_valid(option):
			continue
		option.set_meta(PREVIEW_HOVER_ENABLED_META, true)
		var card: Card = option.get_meta("reward_card_node", null) as Card
		if card == null or !is_instance_valid(card):
			continue
		card.z_index = 0
		card.set_hover_visuals(false, REWARD_BASE_SCALE)


func _on_reward_option_pressed(card_key: String) -> void:
	if card_reward_claimed:
		return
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
	card.emit_preview_hover_started()
	var card_key: String = str(option.get_meta("reward_card_key", ""))
	var slot_cost: int = int(slot_cost_by_key.get(card_key, 0))
	_refresh_slot_usage_ui(maxi(0, slot_cost))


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
	card.emit_preview_hover_ended()
	_refresh_slot_usage_ui(-1)


func _refresh_slot_usage_ui(hovered_slot_cost: int) -> void:
	if top_slot_label != null:
		top_slot_label.text = (
			"这张卡占用 %d 个槽位" % hovered_slot_cost if hovered_slot_cost >= 0 else SLOT_HINT_TEXT
		)
	var used_slots: int = _compute_build_slot_usage()
	if bottom_slot_label != null:
		bottom_slot_label.text = "卡槽（%d / %d）" % [used_slots, SLOT_CAPACITY]
	if slot_progress != null:
		slot_progress.min_value = 0
		slot_progress.max_value = SLOT_CAPACITY
		slot_progress.value = mini(used_slots, SLOT_CAPACITY)


func _compute_build_slot_usage() -> int:
	_bootstrap_services()
	var used_slots: int = 0
	for card_key in current_build:
		var data: CardData = card_repo.get_card(str(card_key))
		if data == null:
			continue
		used_slots += maxi(0, int(data.slot_cost))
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
	title_label = _resolve_cached_node(title_label, "%Title", "Overlay/RewardShell/Title") as Label
	hint_label = (
		_resolve_cached_node(hint_label, "%HintLabel", "Overlay/RewardShell/HintLabel") as Label
	)
	content_stack = (
		_resolve_cached_node(content_stack, "%ContentStack", "Overlay/RewardShell/ContentStack")
		as Control
	)
	list_view = (
		_resolve_cached_node(list_view, "%ListView", "Overlay/RewardShell/ContentStack/ListView")
		as VBoxContainer
	)
	card_reward_entry_button = (
		_resolve_cached_node(
			card_reward_entry_button,
			"%CardRewardEntryButton",
			"Overlay/RewardShell/ContentStack/ListView/CardRewardEntryButton"
		)
		as Button
	)
	room_reward_entry_button = (
		_resolve_cached_node(
			room_reward_entry_button,
			"%RoomRewardEntryButton",
			"Overlay/RewardShell/ContentStack/ListView/RoomRewardEntryButton"
		)
		as Button
	)
	leave_button = (
		_resolve_cached_node(
			leave_button, "%LeaveButton", "Overlay/RewardShell/ContentStack/ListView/LeaveButton"
		)
		as Button
	)
	card_reward_view = (
		_resolve_cached_node(
			card_reward_view, "%CardRewardView", "Overlay/RewardShell/ContentStack/CardRewardView"
		)
		as Control
	)
	back_from_card_button = (
		_resolve_cached_node(
			back_from_card_button,
			"%BackFromCardButton",
			"Overlay/RewardShell/ContentStack/CardRewardView/BackFromCardButton"
		)
		as Button
	)
	card_row = (
		_resolve_cached_node(
			card_row, "%CardRow", "Overlay/RewardShell/ContentStack/CardRewardView/CardRow"
		)
		as HBoxContainer
	)
	top_slot_label = (
		_resolve_cached_node(
			top_slot_label,
			"%TopSlotLabel",
			"Overlay/RewardShell/ContentStack/CardRewardView/TopSlotLabel"
		)
		as Label
	)
	slot_progress = (
		_resolve_cached_node(
			slot_progress,
			"%SlotProgress",
			"Overlay/RewardShell/ContentStack/CardRewardView/SlotProgress"
		)
		as ProgressBar
	)
	bottom_slot_label = (
		_resolve_cached_node(
			bottom_slot_label,
			"%BottomSlotLabel",
			"Overlay/RewardShell/ContentStack/CardRewardView/BottomSlotLabel"
		)
		as Label
	)
	room_reward_view = (
		_resolve_cached_node(
			room_reward_view, "%RoomRewardView", "Overlay/RewardShell/ContentStack/RoomRewardView"
		)
		as Control
	)
	back_from_room_button = (
		_resolve_cached_node(
			back_from_room_button,
			"%BackFromRoomButton",
			"Overlay/RewardShell/ContentStack/RoomRewardView/BackFromRoomButton"
		)
		as Button
	)
	dynamic_reward_row = (
		_resolve_cached_node(
			dynamic_reward_row,
			"%DynamicRewardRow",
			"Overlay/RewardShell/ContentStack/RoomRewardView/DynamicRewardRow"
		)
		as HBoxContainer
	)
	upgrade_reward_button = (
		_resolve_cached_node(
			upgrade_reward_button,
			"%UpgradeRewardButton",
			"Overlay/RewardShell/ContentStack/RoomRewardView/DynamicRewardRow/UpgradeRewardButton"
		)
		as Button
	)
	grow_reward_button = (
		_resolve_cached_node(
			grow_reward_button,
			"%GrowRewardButton",
			"Overlay/RewardShell/ContentStack/RoomRewardView/DynamicRewardRow/GrowRewardButton"
		)
		as Button
	)
	extent_reward_button = (
		_resolve_cached_node(
			extent_reward_button,
			"%ExtentRewardButton",
			"Overlay/RewardShell/ContentStack/RoomRewardView/DynamicRewardRow/ExtentRewardButton"
		)
		as Button
	)


func _bind_ui_signals() -> void:
	if (
		card_reward_entry_button != null
		and !card_reward_entry_button.pressed.is_connected(_on_card_reward_entry_button_pressed)
	):
		card_reward_entry_button.pressed.connect(_on_card_reward_entry_button_pressed)
	if (
		room_reward_entry_button != null
		and !room_reward_entry_button.pressed.is_connected(_on_room_reward_entry_button_pressed)
	):
		room_reward_entry_button.pressed.connect(_on_room_reward_entry_button_pressed)
	if leave_button != null and !leave_button.pressed.is_connected(_on_leave_button_pressed):
		leave_button.pressed.connect(_on_leave_button_pressed)
	if (
		back_from_card_button != null
		and !back_from_card_button.pressed.is_connected(_on_back_from_card_button_pressed)
	):
		back_from_card_button.pressed.connect(_on_back_from_card_button_pressed)
	if (
		back_from_room_button != null
		and !back_from_room_button.pressed.is_connected(_on_back_from_room_button_pressed)
	):
		back_from_room_button.pressed.connect(_on_back_from_room_button_pressed)
	if (
		upgrade_reward_button != null
		and !upgrade_reward_button.pressed.is_connected(_on_upgrade_reward_button_pressed)
	):
		upgrade_reward_button.pressed.connect(_on_upgrade_reward_button_pressed)
	if (
		grow_reward_button != null
		and !grow_reward_button.pressed.is_connected(_on_grow_reward_button_pressed)
	):
		grow_reward_button.pressed.connect(_on_grow_reward_button_pressed)
	if (
		extent_reward_button != null
		and !extent_reward_button.pressed.is_connected(_on_extent_reward_button_pressed)
	):
		extent_reward_button.pressed.connect(_on_extent_reward_button_pressed)


func _resolve_cached_node(current: Node, unique_path: String, fallback_path: String) -> Node:
	if current != null:
		return current
	var node: Node = get_node_or_null(unique_path)
	if node == null:
		node = get_node_or_null(fallback_path)
	return node


func _bind_ui_sfx() -> void:
	_bind_button_sfx(card_reward_entry_button)
	_bind_button_sfx(room_reward_entry_button)
	_bind_button_sfx(leave_button)
	_bind_button_sfx(back_from_card_button)
	_bind_button_sfx(back_from_room_button)
	_bind_button_sfx(upgrade_reward_button)
	_bind_button_sfx(grow_reward_button)
	_bind_button_sfx(extent_reward_button)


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
