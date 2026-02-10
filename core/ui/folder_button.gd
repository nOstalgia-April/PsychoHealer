extends Control

@export var hover_offset: Vector2 = Vector2(120, 0)
@export var hover_duration: float = 0.3
@export var back_scene_key: String = "main"
@export var battle_scene_key: String = "battle"

const BACK_TEXTURE: Texture2D = preload("res://assets/UI/Folder/ui_back_1.png")
const REMAKE_TEXTURE: Texture2D = preload("res://assets/UI/Folder/ui_remake.png")

@onready var fancy_back_button: TextureButton = %FancyBackButton
@onready var cover_image: TextureRect = %CoverImage

var _cover_origin: Vector2 = Vector2.ZERO
var _is_route_map: bool = false
var _scene_changed_conn: Callable = Callable()
var _last_scene: Node = null


func _ready() -> void:
	_update_mode()
	_last_scene = get_tree().current_scene
	if cover_image != null:
		_cover_origin = cover_image.position
	if fancy_back_button != null:
		fancy_back_button.mouse_entered.connect(_on_mouse_entered)
		fancy_back_button.mouse_exited.connect(_on_mouse_exited)
		fancy_back_button.pressed.connect(_on_pressed)
	var tree := get_tree()
	if tree != null and tree.has_signal("current_scene_changed"):
		_scene_changed_conn = Callable(self, "_update_mode")
		if not tree.is_connected("current_scene_changed", _scene_changed_conn):
			tree.connect("current_scene_changed", _scene_changed_conn)


func _process(_delta: float) -> void:
	var current := get_tree().current_scene
	if current == null:
		return
	if current == _last_scene:
		return
	_last_scene = current
	_update_mode()


func _on_mouse_entered() -> void:
	SoundManager.play_sfx("UiBack")
	_tween_cover_to(_cover_origin + hover_offset)


func _on_mouse_exited() -> void:
	_tween_cover_to(_cover_origin)


func _on_pressed() -> void:
	_update_mode()
	if _is_route_map:
		BattleEventBus.go(back_scene_key)
	else:
		var scene: Node = get_tree().current_scene
		if scene.has_method("restart_level"):
			scene.restart_level()
		else:
			BattleEventBus.go(battle_scene_key)
	SoundManager.play_sfx("ComputerClick")


func _tween_cover_to(target: Vector2) -> void:
	if cover_image == null:
		return
	var tween := create_tween()
	tween.set_ease(Tween.EASE_OUT)
	tween.set_trans(Tween.TRANS_BACK)
	tween.tween_property(cover_image, "position", target, hover_duration)


func _apply_click_mask() -> void:
	if fancy_back_button == null:
		return
	var tex: Texture2D = fancy_back_button.texture_normal
	if tex == null:
		return
	var img: Image = tex.get_image()
	if img == null:
		return
	var mask := BitMap.new()
	mask.create_from_image_alpha(img, 0.1)
	fancy_back_button.texture_click_mask = mask


func _update_mode() -> void:
	_is_route_map = _detect_route_map()
	if fancy_back_button != null:
		fancy_back_button.texture_normal = BACK_TEXTURE if _is_route_map else REMAKE_TEXTURE
	_apply_click_mask()


func _detect_route_map() -> bool:
	var scene: Node = get_tree().current_scene
	if scene == null:
		return false
	var script: Script = scene.get_script()
	if script == null:
		return false
	var path: String = str(script.resource_path)
	return path.ends_with("scripts/run_map.gd")
