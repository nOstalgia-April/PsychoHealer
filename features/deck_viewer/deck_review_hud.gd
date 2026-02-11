class_name DeckReviewHud
extends Control

const CardDataRepoScript = preload("res://domain/data/card_data_repo.gd")
const CardScene = preload("res://features/cards/card.tscn")
const SkillCardScene = preload("res://features/cards/skill_card.tscn")
const VIEW_KIND_BUILD := "build"
const VIEW_KIND_DRAW := "draw"
const VIEW_KIND_DISCARD := "discard"
const VIEW_KIND_CUSTOM := "custom"
const PREVIEW_BASE_SCALE := Vector2(1.15, 1.15)
const PREVIEW_HOVER_SCALE := Vector2(1.4, 1.4)
const PREVIEW_HOVER_Z := 500
const PREVIEW_SLOT_FALLBACK_SIZE := Vector2(210, 270)
const PREVIEW_HOVER_ENABLED_META := "deck_preview_hover_enabled"
const PREVIEW_CARD_NODE_META := "deck_preview_card_node"
const DECK_BUTTON_DEFAULT_WIDTH := 200.0
const DECK_BUTTON_DEFAULT_HEIGHT := 60.0

@export var top_margin_px: float = 24.0
@export var right_margin_px: float = 40.0
@export var right_reserved_px: float = 0.0

var card_repo: CardDataRepo = null
var current_build: Array[String] = []
var current_cards: Array[String] = []
var current_title: String = "牌组审阅"
var current_summary_prefix: String = "当前牌组"
# HUD 自身记录“当前正在显示哪一类视图”（build/draw/discard/custom）。
# 这和外部控制器里的 active_pile_kind 配合使用，避免外部刷新误覆盖当前页面。
var current_view_kind: String = VIEW_KIND_BUILD

@onready var deck_button: Button = get_node_or_null("%DeckButton") as Button
@onready var overlay: Control = get_node_or_null("%Overlay") as Control
@onready var viewer_panel: Panel = get_node_or_null("%ViewerPanel") as Panel
@onready var viewer_scroll: ScrollContainer = get_node_or_null("%ViewerScroll") as ScrollContainer
@onready var viewer_grid: GridContainer = get_node_or_null("%ViewerGrid") as GridContainer
@onready var empty_hint: Label = get_node_or_null("%EmptyHint") as Label
@onready var summary_label: Label = get_node_or_null("%SummaryLabel") as Label
@onready var close_button: Button = get_node_or_null("%CloseButton") as Button


func _ready() -> void:
	_resolve_ui_refs()
	_ensure_core_connections()
	if card_repo == null:
		card_repo = CardDataRepoScript.new()
	_apply_deck_button_layout()
	call_deferred("_apply_deck_button_layout")
	_update_deck_button_label()
	_bind_ui_sfx()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 4000
	if overlay != null:
		overlay.mouse_filter = Control.MOUSE_FILTER_STOP
		overlay.visible = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_apply_deck_button_layout()


func open_with_build(card_keys: Array[String]) -> void:
	_bind_build(card_keys)
	open_with_cards("牌组审阅", current_build, "当前牌组")


func refresh_with_build(card_keys: Array[String]) -> void:
	_resolve_ui_refs()
	_bind_build(card_keys)
	# 这里是“只更新牌组绑定数据 + 条件刷新显示”：
	# 1) 永远更新 current_build（保证 DeckButton 数字和数据源同步）
	# 2) 只有当前面板正在显示 build 时，才重建网格
	#    否则用户正在看 draw/discard，不应该被 build 刷新打断。
	if current_view_kind != VIEW_KIND_BUILD:
		return
	refresh_with_cards("牌组审阅", current_build, "当前牌组")


func open_with_cards(title: String, card_keys: Array[String], summary_prefix: String) -> void:
	_resolve_ui_refs()
	_bind_cards(title, card_keys, summary_prefix)
	move_to_front()
	if overlay != null:
		overlay.move_to_front()
		overlay.mouse_filter = Control.MOUSE_FILTER_STOP
		overlay.visible = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rebuild_grid()
	_arm_preview_cards_hover_state.call_deferred()


func refresh_with_cards(title: String, card_keys: Array[String], summary_prefix: String) -> void:
	_bind_cards(title, card_keys, summary_prefix)
	if overlay != null and overlay.visible:
		_rebuild_grid()


func is_open() -> bool:
	return overlay != null and overlay.visible


func get_current_view_kind() -> String:
	return current_view_kind


func close_hud() -> void:
	if overlay != null:
		overlay.visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if BattleEventBus != null:
		BattleEventBus.emit_signal("card_hover_ended", {"card_key": ""})


func _on_deck_button_pressed() -> void:
	open_with_cards("牌组审阅", current_build, "当前牌组")


func _on_close_button_pressed() -> void:
	close_hud()


func _on_overlay_gui_input(event: InputEvent) -> void:
	if overlay == null or !overlay.visible:
		return
	if event is InputEventMouse:
		get_viewport().set_input_as_handled()
	if !_is_left_click(event):
		return
	var mouse_button := event as InputEventMouseButton
	if (
		viewer_panel != null
		and viewer_panel.get_global_rect().has_point(mouse_button.global_position)
	):
		return
	close_hud()
	get_viewport().set_input_as_handled()


func _on_viewer_scroll_gui_input(event: InputEvent) -> void:
	if viewer_scroll == null or overlay == null or !overlay.visible:
		return
	var step := _get_wheel_scroll_step(event)
	if step == 0:
		return
	viewer_scroll.scroll_vertical = max(0, viewer_scroll.scroll_vertical + step)
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if viewer_scroll == null or viewer_panel == null or overlay == null or !overlay.visible:
		return
	var step := _get_wheel_scroll_step(event)
	if step == 0:
		return
	var mouse_button := event as InputEventMouseButton
	if !viewer_panel.get_global_rect().has_point(mouse_button.global_position):
		return
	viewer_scroll.scroll_vertical = max(0, viewer_scroll.scroll_vertical + step)
	get_viewport().set_input_as_handled()


func _rebuild_grid() -> void:
	if viewer_grid == null:
		return
	var title_label := viewer_panel.get_node_or_null("HeaderRow/Title") as Label
	if title_label != null:
		title_label.text = current_title
	_clear_viewer_grid_children()
	var expected_count := current_cards.size()
	_add_preview_cards_to_grid()
	if empty_hint != null:
		empty_hint.visible = expected_count == 0
	if summary_label != null:
		var prefix := current_summary_prefix if current_summary_prefix != "" else "当前卡组"
		summary_label.text = "%s：%d 张" % [prefix, expected_count]


func _clear_viewer_grid_children() -> void:
	for child in viewer_grid.get_children():
		child.queue_free()


func _add_preview_cards_to_grid() -> void:
	for card_key in current_cards:
		var slot := _create_preview_slot(card_key)
		if slot == null:
			continue
		viewer_grid.add_child(slot)


func _create_preview_slot(card_key: String) -> Control:
	var card := _create_preview_card(card_key)
	if card == null:
		return null
	var slot := Control.new()
	slot.custom_minimum_size = _compute_preview_slot_size(card)
	slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slot.mouse_filter = Control.MOUSE_FILTER_STOP
	slot.focus_mode = Control.FOCUS_NONE
	slot.z_index = 0
	# 这里的 meta 是“挂在节点上的轻量状态”：
	# - PREVIEW_HOVER_ENABLED_META：延迟到下一帧才允许 hover，避免界面刚打开时误触发放大
	# - PREVIEW_CARD_NODE_META：保存 slot 里的 card 引用，hover 回调里可直接取回
	slot.set_meta(PREVIEW_HOVER_ENABLED_META, false)
	slot.set_meta(PREVIEW_CARD_NODE_META, card)
	slot.mouse_entered.connect(_on_preview_slot_mouse_entered.bind(slot))
	slot.mouse_exited.connect(_on_preview_slot_mouse_exited.bind(slot))
	slot.add_child(card)
	_place_card_at_slot_bottom_center(card)
	return slot


func _compute_preview_slot_size(card: Card) -> Vector2:
	var base_size := card.get_face_size()
	if base_size.x <= 0.0 or base_size.y <= 0.0:
		base_size = PREVIEW_SLOT_FALLBACK_SIZE
	return Vector2(base_size.x * PREVIEW_HOVER_SCALE.x, base_size.y * PREVIEW_HOVER_SCALE.y)


func _place_card_at_slot_bottom_center(card: Card) -> void:
	var base_size := card.get_face_size()
	if base_size.x <= 0.0 or base_size.y <= 0.0:
		base_size = PREVIEW_SLOT_FALLBACK_SIZE
	card.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	card.offset_left = -base_size.x * 0.5
	card.offset_top = -base_size.y
	card.offset_right = base_size.x * 0.5
	card.offset_bottom = 0.0


func _create_preview_card(card_key: String) -> Card:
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
		_configure_preview_card(fallback)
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
	_configure_preview_card(card)
	return card


func _configure_preview_card(card: Card) -> void:
	card.set_scale_from_center(true)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.scale = PREVIEW_BASE_SCALE
	card.z_index = 0
	card.set_process(false)
	card.call_deferred("set_hover_visuals", false, PREVIEW_BASE_SCALE)
	var button: Button = card.get_node_or_null("Button") as Button
	if button == null:
		button = card.get_node_or_null("FaceRoot/Button") as Button
	if button == null:
		return
	button.disabled = true
	button.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _on_preview_slot_mouse_entered(slot: Control) -> void:
	if slot == null or !is_instance_valid(slot):
		return
	# 未“开闸”前直接忽略 hover。
	# 这就是你问的“打开 meta”：本质是把这个布尔开关从 false 切到 true。
	if !bool(slot.get_meta(PREVIEW_HOVER_ENABLED_META, false)):
		return
	var card: Card = slot.get_meta(PREVIEW_CARD_NODE_META, null) as Card
	if card == null or !is_instance_valid(card):
		return
	SoundManager.play_sfx("CardHover")
	slot.z_index = PREVIEW_HOVER_Z
	card.z_index = PREVIEW_HOVER_Z
	card.set_hover_visuals(true, PREVIEW_HOVER_SCALE)
	if BattleEventBus != null:
		(
			BattleEventBus
			. emit_signal(
				"card_hover_started",
				{
					"global_rect": card.get_face_rect_global(),
					"display_name": card.card_display_name,
					"desc": card.card_desc_text,
					"card_key": card.card_key,
					"card_node": card,
				}
			)
		)


func _on_preview_slot_mouse_exited(slot: Control) -> void:
	if slot == null or !is_instance_valid(slot):
		return
	if !bool(slot.get_meta(PREVIEW_HOVER_ENABLED_META, false)):
		return
	var card: Card = slot.get_meta(PREVIEW_CARD_NODE_META, null) as Card
	if card == null or !is_instance_valid(card):
		return
	slot.z_index = 0
	card.z_index = 0
	card.set_hover_visuals(false, PREVIEW_BASE_SCALE)
	if BattleEventBus != null:
		(
			BattleEventBus
			. emit_signal(
				"card_hover_ended",
				{
					"global_rect": card.get_face_rect_global(),
					"display_name": card.card_display_name,
					"desc": card.card_desc_text,
					"card_key": card.card_key,
					"card_node": card,
				}
			)
		)


func _arm_preview_cards_hover_state() -> void:
	await get_tree().process_frame
	if viewer_grid == null or overlay == null or !overlay.visible:
		return
	for child in viewer_grid.get_children():
		var slot := child as Control
		if slot == null or !is_instance_valid(slot):
			continue
		# 下一帧统一把 hover 开关打开，避免卡牌创建当帧就被判定为 hovered。
		slot.set_meta(PREVIEW_HOVER_ENABLED_META, true)
		slot.z_index = 0
		var card: Card = slot.get_meta(PREVIEW_CARD_NODE_META, null) as Card
		if card == null or !is_instance_valid(card):
			continue
		card.z_index = 0
		card.set_hover_visuals(false, PREVIEW_BASE_SCALE)


func _resolve_ui_refs() -> void:
	deck_button = _resolve_cached_node(deck_button, "%DeckButton", "DeckButton") as Button
	overlay = _resolve_cached_node(overlay, "%Overlay", "Overlay") as Control
	viewer_panel = (
		_resolve_cached_node(viewer_panel, "%ViewerPanel", "Overlay/ViewerPanel") as Panel
	)
	viewer_scroll = (
		_resolve_cached_node(viewer_scroll, "%ViewerScroll", "Overlay/ViewerPanel/ViewerScroll")
		as ScrollContainer
	)
	viewer_grid = (
		_resolve_cached_node(
			viewer_grid, "%ViewerGrid", "Overlay/ViewerPanel/ViewerScroll/ViewerContent/ViewerGrid"
		)
		as GridContainer
	)
	empty_hint = (
		_resolve_cached_node(empty_hint, "%EmptyHint", "Overlay/ViewerPanel/EmptyHint") as Label
	)
	summary_label = (
		_resolve_cached_node(
			summary_label, "%SummaryLabel", "Overlay/ViewerPanel/HeaderRow/SummaryLabel"
		)
		as Label
	)
	close_button = (
		_resolve_cached_node(
			close_button, "%CloseButton", "Overlay/ViewerPanel/HeaderRow/CloseButton"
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


func _ensure_core_connections() -> void:
	if deck_button != null and !deck_button.pressed.is_connected(_on_deck_button_pressed):
		deck_button.pressed.connect(_on_deck_button_pressed)
	if close_button != null and !close_button.pressed.is_connected(_on_close_button_pressed):
		close_button.pressed.connect(_on_close_button_pressed)
	if overlay != null and !overlay.gui_input.is_connected(_on_overlay_gui_input):
		overlay.gui_input.connect(_on_overlay_gui_input)
	if viewer_scroll != null and !viewer_scroll.gui_input.is_connected(_on_viewer_scroll_gui_input):
		viewer_scroll.gui_input.connect(_on_viewer_scroll_gui_input)


func _apply_deck_button_layout() -> void:
	if deck_button == null:
		return
	var button_width: float = maxf(
		DECK_BUTTON_DEFAULT_WIDTH, maxf(0.0, float(deck_button.custom_minimum_size.x))
	)
	var button_height: float = maxf(
		DECK_BUTTON_DEFAULT_HEIGHT, maxf(0.0, float(deck_button.custom_minimum_size.y))
	)
	deck_button.layout_mode = 1
	deck_button.anchor_left = 1.0
	deck_button.anchor_top = 0.0
	deck_button.anchor_right = 1.0
	deck_button.anchor_bottom = 0.0
	deck_button.offset_left = -right_reserved_px - right_margin_px - button_width
	deck_button.offset_top = top_margin_px
	deck_button.offset_right = -right_reserved_px - right_margin_px
	deck_button.offset_bottom = top_margin_px + button_height


func _bind_build(card_keys: Array[String]) -> void:
	current_build.clear()
	for card_key in card_keys:
		current_build.append(str(card_key))
	_update_deck_button_label()


func _update_deck_button_label() -> void:
	if deck_button == null:
		return
	deck_button.text = "牌组(%d)" % current_build.size()


func _bind_cards(title: String, card_keys: Array[String], summary_prefix: String) -> void:
	current_title = title
	current_summary_prefix = summary_prefix
	current_cards.clear()
	for card_key in card_keys:
		current_cards.append(str(card_key))
	current_view_kind = _infer_view_kind(title, summary_prefix)


func _infer_view_kind(title: String, summary_prefix: String) -> String:
	var title_text := title.to_lower()
	var summary_text := summary_prefix.to_lower()
	if title_text.contains("抽牌") or summary_text.contains("抽牌"):
		return VIEW_KIND_DRAW
	if title_text.contains("弃牌") or summary_text.contains("弃牌"):
		return VIEW_KIND_DISCARD
	if title_text.contains("牌组") or summary_text.contains("牌组"):
		return VIEW_KIND_BUILD
	return VIEW_KIND_CUSTOM


func _is_left_click(event: InputEvent) -> bool:
	var mouse_button := event as InputEventMouseButton
	if mouse_button == null:
		return false
	return mouse_button.pressed and mouse_button.button_index == MOUSE_BUTTON_LEFT


func _get_wheel_scroll_step(event: InputEvent) -> int:
	var mouse_button := event as InputEventMouseButton
	if mouse_button == null or !mouse_button.pressed:
		return 0
	if mouse_button.button_index == MOUSE_BUTTON_WHEEL_UP:
		return -80
	if mouse_button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		return 80
	return 0


func _bind_ui_sfx() -> void:
	_bind_button_sfx(deck_button)
	_bind_button_sfx(close_button)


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
