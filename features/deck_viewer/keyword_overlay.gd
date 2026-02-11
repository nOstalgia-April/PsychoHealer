extends CanvasLayer

const KeywordRepoScript = preload("res://domain/data/keyword_repo.gd")
const KeywordPanelScene = preload("res://features/deck_viewer/keyword_panel.tscn")
const KeywordItemPanelScene = preload("res://features/deck_viewer/keyword_item_panel.tscn")
const SHOW_DELAY_SEC := 0.12
const HORIZONTAL_GAP := 12.0
const VERTICAL_OFFSET := 0.0
const PANEL_PADDING := Vector2(24.0, 24.0)

var _panel: Panel = null
var _keyword_list: VBoxContainer = null
var _active_card: Card = null
var _active_context: Dictionary = {}
var _hover_token: int = 0

@onready var overlay_root: Control = $OverlayRoot
@onready var panel_host: Control = $OverlayRoot/KeywordPanelHost


func _ready() -> void:
	if is_instance_valid(overlay_root):
		overlay_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_instance_valid(panel_host):
		panel_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ensure_panel()
	_hide_panel()
	_connect_bus()
	set_process(true)


func _exit_tree() -> void:
	_disconnect_bus()


func _process(_delta: float) -> void:
	if !_is_active_card_valid():
		_hide_panel()
		return
	if _is_card_dragging(_active_card):
		_hide_panel()
		return
	if _panel == null or !_panel.visible:
		return
	_update_panel_position()


func _connect_bus() -> void:
	if BattleEventBus == null:
		return
	var started_cb := Callable(self, "_on_card_hover_started")
	if !BattleEventBus.card_hover_started.is_connected(started_cb):
		BattleEventBus.card_hover_started.connect(started_cb)
	var ended_cb := Callable(self, "_on_card_hover_ended")
	if !BattleEventBus.card_hover_ended.is_connected(ended_cb):
		BattleEventBus.card_hover_ended.connect(ended_cb)


func _disconnect_bus() -> void:
	if BattleEventBus == null:
		return
	var started_cb := Callable(self, "_on_card_hover_started")
	if BattleEventBus.card_hover_started.is_connected(started_cb):
		BattleEventBus.card_hover_started.disconnect(started_cb)
	var ended_cb := Callable(self, "_on_card_hover_ended")
	if BattleEventBus.card_hover_ended.is_connected(ended_cb):
		BattleEventBus.card_hover_ended.disconnect(ended_cb)


func _on_card_hover_started(context: Dictionary) -> void:
	var card := context.get("card_node", null) as Card
	if card == null or !is_instance_valid(card):
		_hide_panel()
		return
	if _is_card_dragging(card):
		_hover_token += 1
		_active_card = null
		_active_context.clear()
		_hide_panel()
		return
	_hover_token += 1
	_active_card = card
	_active_context = context.duplicate(true)
	_hide_panel()
	_show_after_delay(_hover_token)


func _on_card_hover_ended(context: Dictionary) -> void:
	var ended_card := context.get("card_node", null) as Card
	if ended_card != null and _active_card != null and ended_card != _active_card:
		return
	_hover_token += 1
	_active_card = null
	_active_context.clear()
	_hide_panel()


func _show_after_delay(token: int) -> void:
	await get_tree().create_timer(SHOW_DELAY_SEC).timeout
	if token != _hover_token:
		return
	if !_is_active_card_valid():
		return
	if _is_card_dragging(_active_card):
		return
	_rebuild_keywords()
	if _keyword_list == null or _keyword_list.get_child_count() == 0:
		_hide_panel()
		return
	await get_tree().process_frame
	_refresh_panel_size()
	_update_panel_position()
	if _panel != null:
		_panel.visible = true


func _is_active_card_valid() -> bool:
	return _active_card != null and is_instance_valid(_active_card)


func _is_card_dragging(card: Card) -> bool:
	if card == null or !is_instance_valid(card):
		return false
	return int(card.cardCurrentState) == int(Card.cardState.dragging)


func _ensure_panel() -> void:
	if _panel != null and is_instance_valid(_panel):
		return
	if panel_host == null or !is_instance_valid(panel_host):
		return
	var panel_node := KeywordPanelScene.instantiate() as Panel
	if panel_node == null:
		return
	panel_host.add_child(panel_node)
	panel_node.set_anchors_preset(Control.PRESET_TOP_LEFT)
	panel_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel = panel_node
	_keyword_list = _panel.get_node_or_null("VBoxContainer") as VBoxContainer


func _hide_panel() -> void:
	if _panel != null and is_instance_valid(_panel):
		_panel.visible = false


func _rebuild_keywords() -> void:
	_ensure_panel()
	if _keyword_list == null:
		return
	for child in _keyword_list.get_children():
		child.free()
	var desc_text := str(_active_context.get("desc", ""))
	var defs: Array[Dictionary] = KeywordRepoScript.extract_from_text(desc_text)
	for def in defs:
		var item_panel := _build_keyword_item(def)
		if item_panel == null:
			continue
		_keyword_list.add_child(item_panel)


func _build_keyword_item(definition: Dictionary) -> Control:
	var item := KeywordItemPanelScene.instantiate() as Control
	if item == null:
		return null
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name_label := item.get_node_or_null("Margin/VBoxContainer/NameLabel") as Label
	var desc_label := item.get_node_or_null("Margin/VBoxContainer/DescLabel") as RichTextLabel
	if name_label != null:
		name_label.text = str(definition.get("name", "")).strip_edges()
	if desc_label != null:
		desc_label.text = str(definition.get("description", ""))
	return item


func _refresh_panel_size() -> void:
	if _panel == null or _keyword_list == null:
		return
	var content_size: Vector2 = _keyword_list.get_combined_minimum_size()
	_panel.size = content_size + PANEL_PADDING


func _update_panel_position() -> void:
	if _panel == null or !_panel.visible:
		return
	if !_is_active_card_valid():
		return
	var face_rect: Rect2 = _active_card.get_face_rect_global()
	var viewport := get_viewport()
	var viewport_rect: Rect2 = viewport.get_visible_rect() if viewport != null else Rect2()
	var viewport_center_x: float = viewport_rect.position.x + viewport_rect.size.x * 0.5
	var card_center_x: float = face_rect.position.x + face_rect.size.x * 0.5
	var place_left: bool = card_center_x > viewport_center_x
	var panel_x: float = (
		face_rect.position.x - _panel.size.x - HORIZONTAL_GAP
		if place_left
		else face_rect.position.x + face_rect.size.x + HORIZONTAL_GAP
	)
	_panel.global_position = Vector2(panel_x, face_rect.position.y + VERTICAL_OFFSET)
