extends Control
class_name Card

enum cardState { following, dragging }
const DEFAULT_CARD_ART: Texture2D = preload("res://assets/cards/players/4b1.png")
const KeywordRepoScript = preload("res://domain/data/keyword_repo.gd")
const KEYWORD_OUTLINE_COLOR := "#FFFFFF"
const KEYWORD_OUTLINE_SIZE := 3

@export var face_root: Control

var velocity: Vector2 = Vector2.ZERO
var damping: float = 0.45
var stiffness: float = 500.0

@export_group("Drag")
@export var dir_move_duration: float = 0.1
@export var drag_follow_speed: float = 100
@export_group("")
@export var dir_edge_outward_px: float = 2.0

var cardCurrentState: cardState = cardState.following
var follow_target: CanvasItem = null

@onready var desc_panel: CenterContainer = $FaceRoot/DescPanel
@onready var desc_label: RichTextLabel = $FaceRoot/DescPanel/DescLabel
@onready var name_label: Label = $FaceRoot/Control/name
@onready var item_img: TextureRect = $FaceRoot/Control/itemImg
@onready var dir_n: Control = $FaceRoot/DirNums/N
@onready var dir_e: Control = $FaceRoot/DirNums/E
@onready var dir_s: Control = $FaceRoot/DirNums/S
@onready var dir_w: Control = $FaceRoot/DirNums/W

var _face_base_width: float = 0.0
var _hovered_visual: bool = false
var _scale_from_center: bool = false
var _dir_layouts: Dictionary = {}
var _layout_tweens: Dictionary = {}
var card_key: String = ""
var card_display_name: String = ""
var card_numbers: DirectionNumbers = DirectionNumbers.new()
var card_id: int = -1
var card_cast_type: String = ""
var card_effect_script: Script = null
var card_reveal_trigger_id: String = "input"
var card_desc_text: String = ""
var card_art: Texture2D = null
var card_art_revealed: Texture2D = null
var _drag_prev_z: int = 0
var _ui_ready: bool = false


func _ready() -> void:
	if face_root == null:
		face_root = get_node_or_null("FaceRoot") as Control
	_store_dir_layouts()
	if is_instance_valid(desc_panel):
		desc_panel.visible = false
	if is_instance_valid(name_label):
		name_label.visible = true
	_sync_layout()
	_ui_ready = true
	_apply_card_data_to_ui()
	var btn: Button = get_node_or_null("FaceRoot/Button") as Button
	if btn != null:
		btn.mouse_entered.connect(_on_button_mouse_entered)
		btn.mouse_exited.connect(_on_button_mouse_exited)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	match cardCurrentState:
		cardState.dragging:
			var global_rect: Rect2 = get_face_rect_global()
			var center: Vector2 = global_rect.position + global_rect.size * 0.5
			var offset: Vector2 = center - global_position
			var target_position: Vector2 = get_global_mouse_position() - offset
			var t: float = 1.0 - pow(0.001, delta * drag_follow_speed)
			global_position = global_position.lerp(target_position, t)
		cardState.following:
			if follow_target != null and is_instance_valid(follow_target):
				var target_position: Vector2 = follow_target.global_position
				var displacement: Vector2 = target_position - global_position
				var force: Vector2 = displacement * stiffness
				velocity += force * delta
				velocity *= (1.0 - damping)
				global_position += velocity * delta
	if cardCurrentState == cardState.following and follow_target != null:
		var target_position = follow_target.global_position
		var displacement = target_position - global_position
		var force = displacement * stiffness
		velocity += force * delta
		velocity *= (1.0 - damping)
		global_position += velocity * delta


func set_card_data(display_name: String, n: int, e: int, s: int, w: int) -> void:
	card_display_name = display_name
	card_numbers.set_value("n", n)
	card_numbers.set_value("e", e)
	card_numbers.set_value("s", s)
	card_numbers.set_value("w", w)
	if _ui_ready:
		_apply_card_data_to_ui()


func set_direction_numbers(numbers: DirectionNumbers) -> void:
	card_numbers = numbers.clone()
	if _ui_ready:
		_apply_card_data_to_ui()


func get_direction_numbers() -> DirectionNumbers:
	return card_numbers.clone()


func get_card_data() -> Dictionary:
	return {
		"card_key": card_key,
		"card_id": card_id,
		"display_name": card_display_name,
		"n": card_numbers.get_value("n"),
		"e": card_numbers.get_value("e"),
		"s": card_numbers.get_value("s"),
		"w": card_numbers.get_value("w"),
		"numbers": card_numbers.to_dict(),
		"cast_type": card_cast_type,
		"effect_script": card_effect_script,
		"reveal_trigger_id": card_reveal_trigger_id,
		"desc": card_desc_text,
	}


func set_desc_text(text: String) -> void:
	card_desc_text = text
	if _ui_ready:
		desc_label.text = _format_desc_bbcode(text)


func set_art(texture: Texture2D, revealed: Texture2D = null) -> void:
	card_art = texture
	card_art_revealed = revealed
	_apply_art_for_hover()


func get_card_art() -> Texture2D:
	return card_art


func get_card_art_revealed() -> Texture2D:
	return card_art_revealed


func _apply_card_data_to_ui() -> void:
	name_label.text = card_display_name
	_set_dir_value(dir_n, card_numbers.get_value("n"))
	_set_dir_value(dir_e, card_numbers.get_value("e"))
	_set_dir_value(dir_s, card_numbers.get_value("s"))
	_set_dir_value(dir_w, card_numbers.get_value("w"))
	desc_label.text = _format_desc_bbcode(card_desc_text)


func rotate_direction_numbers(is_clockwise: bool, times: int = 1) -> void:
	var steps: int = times % 4
	if steps < 0:
		steps += 4
	if steps == 0:
		return
	for _i in range(steps):
		var old_n: int = card_numbers.get_value("n")
		var old_e: int = card_numbers.get_value("e")
		var old_s: int = card_numbers.get_value("s")
		var old_w: int = card_numbers.get_value("w")
		if is_clockwise:
			card_numbers.set_value("n", old_w)
			card_numbers.set_value("e", old_n)
			card_numbers.set_value("s", old_e)
			card_numbers.set_value("w", old_s)
		else:
			card_numbers.set_value("n", old_e)
			card_numbers.set_value("e", old_s)
			card_numbers.set_value("s", old_w)
			card_numbers.set_value("w", old_n)
	_set_dir_value(dir_n, card_numbers.get_value("n"))
	_set_dir_value(dir_e, card_numbers.get_value("e"))
	_set_dir_value(dir_s, card_numbers.get_value("s"))
	_set_dir_value(dir_w, card_numbers.get_value("w"))


func _set_dir_value(node: Control, value: int) -> void:
	var label: Label = node.get_node_or_null("Value") as Label
	label.text = str(value)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_sync_layout()
		if _hovered_visual:
			_apply_hover_dir_layouts(false)


func _sync_layout() -> void:
	var face_size: Vector2 = get_face_size()
	if _face_base_width <= 0.0 and face_size.x > 0.0:
		_face_base_width = face_size.x
	var width: float = _face_base_width if _face_base_width > 0.0 else face_size.x
	var height: float = face_size.y
	if width <= 0.0 or height <= 0.0:
		return
	pivot_offset = get_face_pivot()


func set_scale_from_center(enabled: bool) -> void:
	_scale_from_center = enabled
	_sync_layout()


func set_hover_visuals(hovered: bool, visual_scale: Vector2 = Vector2.ZERO) -> void:
	if visual_scale != Vector2.ZERO:
		scale = visual_scale
	_hovered_visual = hovered
	if is_instance_valid(desc_panel):
		desc_panel.visible = hovered
	if hovered:
		_apply_hover_dir_layouts(true)
	else:
		_restore_dir_layouts(true)
	_apply_art_for_hover()


func _apply_art_for_hover() -> void:
	if !is_instance_valid(item_img):
		return
	if _hovered_visual and card_art_revealed != null:
		item_img.texture = card_art_revealed
	elif card_art != null:
		item_img.texture = card_art
	else:
		item_img.texture = DEFAULT_CARD_ART


func _on_button_mouse_entered() -> void:
	set_hover_visuals(true)
	SoundManager.play_sfx("CardHover")
	_emit_card_hover_started()


func _on_button_mouse_exited() -> void:
	if cardCurrentState != cardState.dragging:
		set_hover_visuals(false)
	_emit_card_hover_ended()


func _exit_tree() -> void:
	if _hovered_visual:
		_emit_card_hover_ended()


func _emit_card_hover_started() -> void:
	if BattleEventBus == null:
		return
	BattleEventBus.emit_signal("card_hover_started", _build_hover_context())


func _emit_card_hover_ended() -> void:
	if BattleEventBus == null:
		return
	BattleEventBus.emit_signal("card_hover_ended", _build_hover_context())


func _build_hover_context() -> Dictionary:
	return {
		"global_rect": get_face_rect_global(),
		"display_name": card_display_name,
		"desc": card_desc_text,
		"card_key": card_key,
		"card_node": self,
	}


func emit_preview_hover_started() -> void:
	_emit_card_hover_started()


func emit_preview_hover_ended() -> void:
	_emit_card_hover_ended()


func get_face_rect_global() -> Rect2:
	if face_root == null or !is_instance_valid(face_root):
		return get_global_rect()
	return face_root.get_global_rect()


func get_face_size() -> Vector2:
	if face_root == null or !is_instance_valid(face_root):
		return size
	return face_root.size


func get_face_pivot() -> Vector2:
	var s: Vector2 = get_face_size()
	if _scale_from_center:
		return Vector2(s.x * 0.5, s.y * 0.5)
	return Vector2(s.x * 0.5, s.y)


func _format_desc_bbcode(raw: String) -> String:
	var output: String = _escape_bbcode(str(raw))
	var defs: Array[Dictionary] = KeywordRepoScript.extract_from_text(str(raw))
	for def in defs:
		var name: String = str(def.get("name", "")).strip_edges()
		if name == "":
			continue
		var escaped_name: String = _escape_bbcode(name)
		var highlighted: String = (
			"[outline_size=%d][outline_color=%s]%s[/outline_color][/outline_size]"
			% [KEYWORD_OUTLINE_SIZE, KEYWORD_OUTLINE_COLOR, escaped_name]
		)
		output = output.replace(escaped_name, highlighted)
	return "[center]%s[/center]" % output


func _escape_bbcode(text: String) -> String:
	var out: String = str(text)
	out = out.replace("[", "[lb]")
	out = out.replace("]", "[rb]")
	return out


func _store_dir_layouts() -> void:
	_dir_layouts.clear()
	_dir_layouts["N"] = _capture_layout(dir_n)
	_dir_layouts["E"] = _capture_layout(dir_e)
	_dir_layouts["S"] = _capture_layout(dir_s)
	_dir_layouts["W"] = _capture_layout(dir_w)


func _capture_layout(node: Control) -> Dictionary:
	return {
		"anchor_left": node.anchor_left,
		"anchor_top": node.anchor_top,
		"anchor_right": node.anchor_right,
		"anchor_bottom": node.anchor_bottom,
		"offset_left": node.offset_left,
		"offset_top": node.offset_top,
		"offset_right": node.offset_right,
		"offset_bottom": node.offset_bottom,
		"grow_horizontal": node.grow_horizontal,
		"grow_vertical": node.grow_vertical,
	}


func _restore_dir_layouts(tween: bool) -> void:
	_apply_layout(dir_n, _dir_layouts.get("N", {}), tween)
	_apply_layout(dir_e, _dir_layouts.get("E", {}), tween)
	_apply_layout(dir_s, _dir_layouts.get("S", {}), tween)
	_apply_layout(dir_w, _dir_layouts.get("W", {}), tween)


func _apply_layout(node: Control, data: Dictionary, tween: bool) -> void:
	if data.is_empty():
		return
	if tween:
		_tween_layout(node, data)
	else:
		node.anchor_left = float(data.get("anchor_left", node.anchor_left))
		node.anchor_top = float(data.get("anchor_top", node.anchor_top))
		node.anchor_right = float(data.get("anchor_right", node.anchor_right))
		node.anchor_bottom = float(data.get("anchor_bottom", node.anchor_bottom))
		node.offset_left = float(data.get("offset_left", node.offset_left))
		node.offset_top = float(data.get("offset_top", node.offset_top))
		node.offset_right = float(data.get("offset_right", node.offset_right))
		node.offset_bottom = float(data.get("offset_bottom", node.offset_bottom))
		node.grow_horizontal = int(data.get("grow_horizontal", node.grow_horizontal))
		node.grow_vertical = int(data.get("grow_vertical", node.grow_vertical))


func _apply_hover_dir_layouts(tween: bool) -> void:
	_apply_layout(dir_n, _edge_layout(dir_n, 0), tween)  # top
	_apply_layout(dir_e, _edge_layout(dir_e, 1), tween)  # right
	_apply_layout(dir_s, _edge_layout(dir_s, 2), tween)  # bottom
	_apply_layout(dir_w, _edge_layout(dir_w, 3), tween)  # left


func _get_node_size(node: Control) -> Vector2:
	var size_vec: Vector2 = node.size
	if size_vec.x <= 0.0 or size_vec.y <= 0.0:
		size_vec = node.custom_minimum_size
	return size_vec


func _edge_layout(node: Control, edge: int) -> Dictionary:
	var sz: Vector2 = _get_node_size(node)
	var outward: float = dir_edge_outward_px
	var data: Dictionary = {
		"grow_horizontal": node.grow_horizontal,
		"grow_vertical": node.grow_vertical,
	}
	match edge:
		0:  # top center
			data["anchor_left"] = 0.5
			data["anchor_right"] = 0.5
			data["anchor_top"] = 0.0
			data["anchor_bottom"] = 0.0
			data["offset_left"] = -sz.x * 0.5
			data["offset_right"] = sz.x * 0.5
			data["offset_top"] = -sz.y * 0.5 - outward
			data["offset_bottom"] = sz.y * 0.5 - outward
		1:  # right center
			data["anchor_left"] = 1.0
			data["anchor_right"] = 1.0
			data["anchor_top"] = 0.5
			data["anchor_bottom"] = 0.5
			data["offset_left"] = -sz.x * 0.5 + outward
			data["offset_right"] = sz.x * 0.5 + outward
			data["offset_top"] = -sz.y * 0.5
			data["offset_bottom"] = sz.y * 0.5
		2:  # bottom center
			data["anchor_left"] = 0.5
			data["anchor_right"] = 0.5
			data["anchor_top"] = 1.0
			data["anchor_bottom"] = 1.0
			data["offset_left"] = -sz.x * 0.5
			data["offset_right"] = sz.x * 0.5
			data["offset_top"] = -sz.y * 0.5 + outward
			data["offset_bottom"] = sz.y * 0.5 + outward
		3:  # left center
			data["anchor_left"] = 0.0
			data["anchor_right"] = 0.0
			data["anchor_top"] = 0.5
			data["anchor_bottom"] = 0.5
			data["offset_left"] = -sz.x * 0.5 - outward
			data["offset_right"] = sz.x * 0.5 - outward
			data["offset_top"] = -sz.y * 0.5
			data["offset_bottom"] = sz.y * 0.5
	return data


func _tween_layout(node: Control, data: Dictionary) -> void:
	var existing: Tween = _layout_tweens.get(node, null) as Tween
	if existing != null:
		existing.kill()
	node.grow_horizontal = int(data.get("grow_horizontal", node.grow_horizontal))
	node.grow_vertical = int(data.get("grow_vertical", node.grow_vertical))
	var tween: Tween = create_tween()
	tween.set_trans(Tween.TRANS_QUAD)
	tween.set_ease(Tween.EASE_OUT)
	tween.set_parallel()
	_layout_tweens[node] = tween
	var duration: float = dir_move_duration
	tween.tween_property(
		node, "anchor_left", float(data.get("anchor_left", node.anchor_left)), duration
	)
	tween.tween_property(
		node, "anchor_top", float(data.get("anchor_top", node.anchor_top)), duration
	)
	tween.tween_property(
		node, "anchor_right", float(data.get("anchor_right", node.anchor_right)), duration
	)
	tween.tween_property(
		node, "anchor_bottom", float(data.get("anchor_bottom", node.anchor_bottom)), duration
	)
	tween.tween_property(
		node, "offset_left", float(data.get("offset_left", node.offset_left)), duration
	)
	tween.tween_property(
		node, "offset_top", float(data.get("offset_top", node.offset_top)), duration
	)
	tween.tween_property(
		node, "offset_right", float(data.get("offset_right", node.offset_right)), duration
	)
	tween.tween_property(
		node, "offset_bottom", float(data.get("offset_bottom", node.offset_bottom)), duration
	)


func _on_button_button_down() -> void:
	cardCurrentState = cardState.dragging
	velocity = Vector2.ZERO
	_drag_prev_z = z_index
	z_index = 1000
	_set_other_cards_mouse_filter(true)
	var hand: HandView = _get_hand_view()
	if hand != null:
		hand.begin_drag(self)
	pass  # Replace with function body.


func _on_button_button_up() -> void:
	if cardCurrentState == cardState.dragging:
		var hand: HandView = _get_hand_view()
		var released_outside_hand: bool = hand != null and !hand.is_mouse_inside_hand()
		if hand != null:
			hand.end_drag(self)
		_set_other_cards_mouse_filter(false)
		z_index = _drag_prev_z
		if _try_place_on_cell():
			return
		if released_outside_hand and _can_release_outside_hand():
			cardCurrentState = cardState.following
			var previous_visible: bool = visible
			visible = false
			var consume_outside_release: bool = await _on_release_outside_hand()
			if consume_outside_release:
				_remove_from_hand()
				return
			visible = previous_visible
	cardCurrentState = cardState.following
	pass  # Replace with function body.


func _try_place_on_cell() -> bool:
	var mouse_pos: Vector2 = get_viewport().get_mouse_position()
	var cells: Array = get_tree().get_nodes_in_group("cells")
	for cell in cells:
		var cell_control: Cell = cell as Cell
		if cell_control == null or !cell_control.is_visible_in_tree():
			continue
		if cell_control.get_global_rect().has_point(mouse_pos):
			var placed: bool = cell_control.place_card(self, _build_place_context())
			if placed:
				_remove_from_hand()
				return true
	return false


func _build_place_context() -> Dictionary:
	return {}


func _get_hand_view() -> HandView:
	var node: Node = get_parent()
	while node != null:
		if node is HandView:
			return node as HandView
		node = node.get_parent()
	return null


func _can_release_outside_hand() -> bool:
	return false


func _on_release_outside_hand() -> bool:
	return true


func _set_other_cards_mouse_filter(ignore: bool) -> void:
	var hand: HandView = _get_hand_view()
	if hand == null:
		return
	for card_node in hand.cards:
		var other: Card = card_node as Card
		if other == null or other == self:
			continue
		var btn: Button = other.get_node_or_null("Button") as Button
		if btn == null:
			btn = other.get_node_or_null("FaceRoot/Button") as Button
		if btn == null:
			continue
		if ignore:
			if !btn.has_meta("prev_mouse_filter"):
				btn.set_meta("prev_mouse_filter", btn.mouse_filter)
			btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
		else:
			if btn.has_meta("prev_mouse_filter"):
				btn.mouse_filter = int(btn.get_meta("prev_mouse_filter"))
				btn.remove_meta("prev_mouse_filter")
			else:
				btn.mouse_filter = Control.MOUSE_FILTER_STOP


func _remove_from_hand() -> void:
	var node: Node = get_parent()
	while node != null:
		if node is HandView:
			(node as HandView).remove_card(self)
			return
		node = node.get_parent()
	queue_free()
