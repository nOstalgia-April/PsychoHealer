extends CanvasLayer

const CardScene = preload("res://features/cards/card.tscn")
const KeywordRepoScript = preload("res://domain/data/keyword_repo.gd")
const KeywordPanelScene = preload("res://features/deck_viewer/keyword_panel.tscn")
const KeywordItemPanelScene = preload("res://features/deck_viewer/keyword_item_panel.tscn")
const CARD_FALLBACK_SIZE := Vector2(210.0, 270.0)
const KEYWORD_PANEL_PADDING := Vector2(24.0, 24.0)

@export var hover_delay_sec: float = 0.18
@export var popup_cooldown_sec: float = 0.30
@export var card_gap_px: float = 100.0
@export var cluster_y_offset_px: float = 0.0
@export var keyword_gap_px: float = 12.0
@export var align_ratio: float = 0.5
@export var show_max_mouse_speed_px_s: float = 700.0
@export var hide_mouse_speed_px_s: float = 1100.0
@export var hide_speed_grace_sec: float = 0.10
@export var mouse_speed_stale_ms: int = 120
@export var card_shadow_outward_px: float = 3.0
@export var card_shadow_down_px: float = 2.0

var _active_unit: UnitCard = null
var _last_signature: String = ""
var _mouse_speed_px_s: float = 0.0
var _last_mouse_motion_ms: int = -1
var _cooldown_until_by_unit: Dictionary = {}
var _pending_show_token: int = 0
var _has_pending_show: bool = false
var _popup_visible_since_ms: int = -1

var _preview_card: Card = null
var _keyword_panel: Panel = null
var _keyword_list: VBoxContainer = null
var _preview_face_panel_style: StyleBoxFlat = null

@onready var _overlay_root: Control = $OverlayRoot
@onready var _preview_cluster: Control = $OverlayRoot/PreviewCluster
@onready var _left_status_dock: Control = $OverlayRoot/PreviewCluster/LeftStatusDock
@onready var _card_dock: Control = $OverlayRoot/PreviewCluster/CardDock
@onready var _right_status_dock: Control = $OverlayRoot/PreviewCluster/RightStatusDock
@onready var _keyword_dock: Control = $OverlayRoot/PreviewCluster/KeywordDock


func _ready() -> void:
	if is_instance_valid(_overlay_root):
		_overlay_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_instance_valid(_preview_cluster):
		_preview_cluster.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_instance_valid(_left_status_dock):
		_left_status_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_instance_valid(_card_dock):
		_card_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_instance_valid(_right_status_dock):
		_right_status_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_instance_valid(_keyword_dock):
		_keyword_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ensure_preview_nodes()
	_hide_cluster()
	_connect_bus()
	set_process(true)
	set_process_input(true)


func _exit_tree() -> void:
	_disconnect_bus()


func _process(_delta: float) -> void:
	if _active_unit == null:
		_hide_cluster()
		return
	if !_is_active_unit_valid():
		_clear_active()
		return

	if _preview_cluster != null and _preview_cluster.visible:
		if !_is_in_hide_speed_grace() and _current_mouse_speed_px_s() > hide_mouse_speed_px_s:
			_enter_cooldown_for(_active_unit)
			return
		_refresh_preview_if_needed(false)
		_layout_preview_cluster()
		return

	_try_schedule_popup(_active_unit)


func _input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion == null:
		return
	_mouse_speed_px_s = motion.velocity.length()
	_last_mouse_motion_ms = Time.get_ticks_msec()


func _connect_bus() -> void:
	if BattleEventBus == null:
		return
	var hover_started_cb := Callable(self, "_on_unit_hover_started")
	if !BattleEventBus.unit_hover_started.is_connected(hover_started_cb):
		BattleEventBus.unit_hover_started.connect(hover_started_cb)
	var hover_ended_cb := Callable(self, "_on_unit_hover_ended")
	if !BattleEventBus.unit_hover_ended.is_connected(hover_ended_cb):
		BattleEventBus.unit_hover_ended.connect(hover_ended_cb)
	var selection_started_cb := Callable(self, "_on_unit_selection_started")
	if !BattleEventBus.unit_selection_started.is_connected(selection_started_cb):
		BattleEventBus.unit_selection_started.connect(selection_started_cb)


func _disconnect_bus() -> void:
	if BattleEventBus == null:
		return
	var hover_started_cb := Callable(self, "_on_unit_hover_started")
	if BattleEventBus.unit_hover_started.is_connected(hover_started_cb):
		BattleEventBus.unit_hover_started.disconnect(hover_started_cb)
	var hover_ended_cb := Callable(self, "_on_unit_hover_ended")
	if BattleEventBus.unit_hover_ended.is_connected(hover_ended_cb):
		BattleEventBus.unit_hover_ended.disconnect(hover_ended_cb)
	var selection_started_cb := Callable(self, "_on_unit_selection_started")
	if BattleEventBus.unit_selection_started.is_connected(selection_started_cb):
		BattleEventBus.unit_selection_started.disconnect(selection_started_cb)


func _on_unit_hover_started(context: Dictionary) -> void:
	var hovered_unit := context.get("unit_node", null) as UnitCard
	if hovered_unit == null or !is_instance_valid(hovered_unit):
		_clear_active()
		return
	if _active_unit == hovered_unit and is_instance_valid(_active_unit):
		_try_schedule_popup(_active_unit)
		return
	_active_unit = hovered_unit
	_last_signature = ""
	_invalidate_pending_show()
	_hide_cluster()
	_try_schedule_popup(_active_unit)


func _on_unit_hover_ended() -> void:
	if _is_active_unit_valid():
		_enter_cooldown_for(_active_unit)
	_clear_active()


func _on_unit_selection_started(unit: Node, _context: Dictionary) -> void:
	var selected_unit := unit as UnitCard
	if selected_unit != null and is_instance_valid(selected_unit):
		_enter_cooldown_for(selected_unit)
	elif _is_active_unit_valid():
		_enter_cooldown_for(_active_unit)
	_clear_active()


func _try_schedule_popup(unit: UnitCard) -> void:
	if _has_pending_show:
		return
	if !_can_show_popup_for_unit(unit):
		return
	_pending_show_token += 1
	_has_pending_show = true
	var token := _pending_show_token
	_show_after_delay(token, unit.get_instance_id())


func _show_after_delay(token: int, unit_id: int) -> void:
	await get_tree().create_timer(maxf(0.0, hover_delay_sec)).timeout
	if !_has_pending_show or token != _pending_show_token:
		return
	_has_pending_show = false
	if !_is_active_unit_valid() or _active_unit.get_instance_id() != unit_id:
		return
	if !_can_show_popup_for_unit(_active_unit):
		return
	_refresh_preview_if_needed(true)
	await get_tree().process_frame
	_layout_preview_cluster()
	if _preview_cluster != null:
		_preview_cluster.visible = true
		_popup_visible_since_ms = Time.get_ticks_msec()


func _is_active_unit_valid() -> bool:
	return _active_unit != null and is_instance_valid(_active_unit)


func _clear_active() -> void:
	_invalidate_pending_show()
	_active_unit = null
	_last_signature = ""
	_hide_cluster()


func _invalidate_pending_show() -> void:
	_pending_show_token += 1
	_has_pending_show = false


func _enter_cooldown_for(unit: UnitCard) -> void:
	if unit == null or !is_instance_valid(unit):
		_hide_cluster()
		_invalidate_pending_show()
		return
	var cooldown_until := Time.get_ticks_msec() + int(round(popup_cooldown_sec * 1000.0))
	_cooldown_until_by_unit[unit.get_instance_id()] = cooldown_until
	_hide_cluster()
	_invalidate_pending_show()


func _can_show_popup_for_unit(unit: UnitCard) -> bool:
	if unit == null or !is_instance_valid(unit):
		return false
	if _active_unit != unit:
		return false
	if _is_unit_in_cooldown(unit):
		return false
	if !_is_mouse_over_unit(unit):
		return false
	return _current_mouse_speed_px_s() <= show_max_mouse_speed_px_s


func _is_unit_in_cooldown(unit: UnitCard) -> bool:
	if unit == null or !is_instance_valid(unit):
		return false
	var unit_id := unit.get_instance_id()
	if !_cooldown_until_by_unit.has(unit_id):
		return false
	var cooldown_until := int(_cooldown_until_by_unit[unit_id])
	if Time.get_ticks_msec() >= cooldown_until:
		_cooldown_until_by_unit.erase(unit_id)
		return false
	return true


func _is_mouse_over_unit(unit: UnitCard) -> bool:
	if unit == null or !is_instance_valid(unit):
		return false
	var viewport := get_viewport()
	if viewport == null:
		return false
	var mouse_position := viewport.get_mouse_position()
	return unit.get_global_rect().has_point(mouse_position)


func _ensure_preview_nodes() -> void:
	if _preview_card == null or !is_instance_valid(_preview_card):
		var preview_card := CardScene.instantiate() as Card
		if preview_card != null and _card_dock != null:
			_card_dock.add_child(preview_card)
			_configure_preview_card(preview_card)
			_preview_card = preview_card
	if _keyword_panel == null or !is_instance_valid(_keyword_panel):
		var keyword_panel := KeywordPanelScene.instantiate() as Panel
		if keyword_panel != null and _keyword_dock != null:
			_keyword_dock.add_child(keyword_panel)
			keyword_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
			keyword_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_keyword_panel = keyword_panel
			_keyword_list = keyword_panel.get_node_or_null("VBoxContainer") as VBoxContainer


func _configure_preview_card(card: Card) -> void:
	card.name = "UnitHoverPreviewCard"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.set_anchors_preset(Control.PRESET_TOP_LEFT)
	card.set_scale_from_center(true)
	card.set_process(false)
	card.set_physics_process(false)
	var face_panel := card.get_node_or_null("FaceRoot/Control") as Panel
	if face_panel != null:
		var panel_style := StyleBoxFlat.new()
		panel_style.bg_color = Color(0, 0, 0, 0.0)
		panel_style.shadow_color = Color(0, 0, 0, 0.16)
		panel_style.shadow_size = 10
		panel_style.shadow_offset = Vector2(card_shadow_outward_px, card_shadow_down_px)
		face_panel.add_theme_stylebox_override("panel", panel_style)
		_preview_face_panel_style = panel_style
	var button := card.get_node_or_null("FaceRoot/Button") as Button
	if button != null:
		button.disabled = true
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _hide_cluster() -> void:
	_popup_visible_since_ms = -1
	if _preview_cluster != null:
		_preview_cluster.visible = false
	if _keyword_dock != null:
		_keyword_dock.visible = false


func _is_in_hide_speed_grace() -> bool:
	if _popup_visible_since_ms < 0:
		return false
	var grace_ms := int(round(maxf(0.0, hide_speed_grace_sec) * 1000.0))
	if grace_ms <= 0:
		return false
	return Time.get_ticks_msec() - _popup_visible_since_ms < grace_ms


func _refresh_preview_if_needed(force: bool) -> void:
	if !_is_active_unit_valid():
		return
	_ensure_preview_nodes()
	if _preview_card == null or _keyword_list == null:
		return
	var signature := _build_unit_signature(_active_unit)
	if !force and signature == _last_signature:
		return
	_last_signature = signature
	_apply_unit_to_preview_card(_active_unit)
	_rebuild_keywords_from_text(str(_active_unit.description))
	_refresh_keyword_panel_size()


func _build_unit_signature(unit: UnitCard) -> String:
	var texture := _resolve_unit_art_texture(unit)
	var texture_key := ""
	if texture != null:
		texture_key = str(texture.get_rid())
	return (
		"%s|%s|%d|%d|%d|%d|%s"
		% [
			str(unit.display_name),
			str(unit.description),
			int(unit.get_dir_value(UnitCard.Dir.N)),
			int(unit.get_dir_value(UnitCard.Dir.E)),
			int(unit.get_dir_value(UnitCard.Dir.S)),
			int(unit.get_dir_value(UnitCard.Dir.W)),
			texture_key,
		]
	)


func _apply_unit_to_preview_card(unit: UnitCard) -> void:
	if _preview_card == null:
		return
	var n_value := unit.get_dir_value(UnitCard.Dir.N)
	var e_value := unit.get_dir_value(UnitCard.Dir.E)
	var s_value := unit.get_dir_value(UnitCard.Dir.S)
	var w_value := unit.get_dir_value(UnitCard.Dir.W)
	_preview_card.set_card_data(str(unit.display_name), n_value, e_value, s_value, w_value)
	_preview_card.set_desc_text(str(unit.description))
	_preview_card.set_art(_resolve_unit_art_texture(unit), null)
	_preview_card.set_hover_visuals(true, Vector2.ONE)
	_apply_preview_direction_visibility(n_value, e_value, s_value, w_value)


func _apply_preview_direction_visibility(
	n_value: int, e_value: int, s_value: int, w_value: int
) -> void:
	if _preview_card == null:
		return
	var n_node := _preview_card.get_node_or_null("FaceRoot/DirNums/N") as Control
	var e_node := _preview_card.get_node_or_null("FaceRoot/DirNums/E") as Control
	var s_node := _preview_card.get_node_or_null("FaceRoot/DirNums/S") as Control
	var w_node := _preview_card.get_node_or_null("FaceRoot/DirNums/W") as Control
	if n_node != null:
		n_node.visible = n_value != 0
	if e_node != null:
		e_node.visible = e_value != 0
	if s_node != null:
		s_node.visible = s_value != 0
	if w_node != null:
		w_node.visible = w_value != 0


func _resolve_unit_art_texture(unit: UnitCard) -> Texture2D:
	if unit == null:
		return null
	if !is_instance_valid(unit.art):
		return null
	return unit.art.texture


func _rebuild_keywords_from_text(desc_text: String) -> void:
	if _keyword_list == null:
		return
	for child in _keyword_list.get_children():
		child.free()
	var defs: Array[Dictionary] = KeywordRepoScript.extract_from_text(desc_text)
	for def in defs:
		var item := _build_keyword_item(def)
		if item == null:
			continue
		_keyword_list.add_child(item)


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


func _refresh_keyword_panel_size() -> void:
	if _keyword_panel == null or _keyword_list == null:
		return
	var content_size: Vector2 = _keyword_list.get_combined_minimum_size()
	_keyword_panel.size = content_size + KEYWORD_PANEL_PADDING
	_keyword_panel.position = Vector2.ZERO


func _layout_preview_cluster() -> void:
	if !_is_active_unit_valid():
		return
	if _preview_card == null or _preview_cluster == null or _card_dock == null:
		return
	var unit_rect: Rect2 = _active_unit.get_global_rect()
	var card_size: Vector2 = _resolve_card_size()
	var keyword_visible: bool = _keyword_list != null and _keyword_list.get_child_count() > 0
	var keyword_size: Vector2 = Vector2.ZERO
	if keyword_visible and _keyword_panel != null:
		keyword_size = _keyword_panel.size

	var place_card_left: bool = _should_place_card_left(unit_rect)
	_update_preview_card_shadow_offset(place_card_left)
	var unit_center_y: float = unit_rect.position.y + unit_rect.size.y * align_ratio
	var card_x: float = unit_rect.position.x + unit_rect.size.x + card_gap_px
	if place_card_left:
		card_x = unit_rect.position.x - card_gap_px - card_size.x
	var card_y: float = unit_center_y - card_size.y * align_ratio + cluster_y_offset_px
	var keyword_x: float = 0.0
	var keyword_y: float = card_y
	if keyword_visible:
		if place_card_left:
			keyword_x = card_x + card_size.x + keyword_gap_px
		else:
			keyword_x = card_x - keyword_gap_px - keyword_size.x

	var min_x: float = card_x
	var min_y: float = card_y
	var max_x: float = card_x + card_size.x
	var max_y: float = card_y + card_size.y
	if keyword_visible:
		min_x = minf(min_x, keyword_x)
		min_y = minf(min_y, keyword_y)
		max_x = maxf(max_x, keyword_x + keyword_size.x)
		max_y = maxf(max_y, keyword_y + keyword_size.y)

	_preview_cluster.global_position = Vector2(min_x, min_y)
	_preview_cluster.size = Vector2(max_x - min_x, max_y - min_y)
	_card_dock.position = Vector2(card_x - min_x, card_y - min_y)
	_card_dock.size = card_size
	_preview_card.position = Vector2.ZERO
	_preview_card.size = card_size

	if _left_status_dock != null:
		_left_status_dock.position = Vector2(
			_card_dock.position.x - _left_status_dock.size.x, _card_dock.position.y
		)
	if _right_status_dock != null:
		_right_status_dock.position = Vector2(
			_card_dock.position.x + card_size.x, _card_dock.position.y
		)

	if _keyword_dock != null:
		_keyword_dock.visible = keyword_visible
		if keyword_visible:
			_keyword_dock.position = Vector2(keyword_x - min_x, keyword_y - min_y)
			_keyword_dock.size = keyword_size
			if _keyword_panel != null:
				_keyword_panel.position = Vector2.ZERO


func _resolve_card_size() -> Vector2:
	if _preview_card == null:
		return CARD_FALLBACK_SIZE
	var size := _preview_card.get_face_size()
	if size.x <= 0.0 or size.y <= 0.0:
		return CARD_FALLBACK_SIZE
	return size


func _update_preview_card_shadow_offset(place_card_left: bool) -> void:
	if _preview_face_panel_style == null:
		return
	var outward_x := absf(card_shadow_outward_px)
	if place_card_left:
		outward_x = -outward_x
	_preview_face_panel_style.shadow_offset = Vector2(outward_x, maxf(0.0, card_shadow_down_px))


func _should_place_card_left(unit_rect: Rect2) -> bool:
	var viewport := get_viewport()
	if viewport == null:
		return false
	var viewport_rect: Rect2 = viewport.get_visible_rect()
	var viewport_center_x: float = viewport_rect.position.x + viewport_rect.size.x * 0.5
	var unit_center_x: float = unit_rect.position.x + unit_rect.size.x * 0.5
	return unit_center_x >= viewport_center_x


func _current_mouse_speed_px_s() -> float:
	if _last_mouse_motion_ms < 0:
		return 0.0
	var age_ms := Time.get_ticks_msec() - _last_mouse_motion_ms
	if age_ms > mouse_speed_stale_ms:
		return 0.0
	return _mouse_speed_px_s
