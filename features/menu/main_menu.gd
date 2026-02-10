extends Control

const RUN_MAP_PATH: String = "res://features/run_map/run_map.tscn"
const RUN_BATTLE_PATH: String = "res://features/battle/run_battle.tscn"
const DESIGN_SIZE := Vector2(1600.0, 1120.0)
const BASE_BG_POSITION := Vector2(800.0, 560.0)
const BASE_START_BUTTON_RECT := Rect2(-18.0, 121.0, 575.00006, 646.0)
const BASE_INFO_BUTTON_RECT := Rect2(1362.0, 925.0, 164.0, 164.0)
const BASE_INFO_PANEL_BG_RECT := Rect2(0.0, 0.0, 1600.0, 1120.0)
const BASE_INFO_TEAM_RECT := Rect2(305.0, 377.0, 1017.0, 500.0)
const BASE_INFO_EXIT_RECT := Rect2(1272.0, 162.0, 64.0, 64.0)

@export var bgm_intro: AudioStream
@export var bgm_loop: AudioStream

var _run_map_scene: PackedScene = null
var _run_battle_scene: PackedScene = null
var _preload_requested: bool = false
var _bgm_started: bool = false
var _pass_layer: CanvasLayer = null

@onready var bg2: Node2D = $BG2
@onready var start_battle_button: TextureButton = $StartBattleButton
@onready var start_battle_anim: AnimationPlayer = $StartBattleButton/AnimationPlayer
@onready var info_button: TextureButton = $InfoButton
@onready var about_info_layer: CanvasLayer = $AboutInfoLayer
@onready var info_panel: Control = $AboutInfoLayer/InfoPanel
@onready var info_panel_bg: TextureRect = $AboutInfoLayer/InfoPanel/BG
@onready var info_team_info: RichTextLabel = $AboutInfoLayer/InfoPanel/TeamInfo
@onready var info_exit_button: TextureButton = $AboutInfoLayer/InfoPanel/ExitButton
@onready var normal: TextureRect = $StartBattleButton/Normal


func _on_start_pressed() -> void:
	await _ensure_preload_ready()
	RunManager.start_run()
	BattleEventBus.go("run_map")
	SoundManager.play_sfx("MainPlayPress")


func _ready() -> void:
	# 强制应用中文字体主题
	var default_theme = load("res://default_theme.tres")
	if default_theme != null:
		theme = default_theme

	_play_room_bgm()
	if about_info_layer != null:
		about_info_layer.visible = false
	if start_battle_button != null:
		var start_texture := start_battle_button.texture_hover
		_apply_click_mask(start_battle_button, start_texture)
		start_battle_button.mouse_entered.connect(_on_start_hovered)
		start_battle_button.mouse_exited.connect(_on_start_unhovered)
	if info_button != null:
		_apply_click_mask(info_button, info_button.texture_normal)
		info_button.pivot_offset = info_button.size * 0.5
		info_button.pressed.connect(_on_info_pressed)
		info_button.mouse_entered.connect(_on_info_hovered)
		info_button.mouse_exited.connect(_on_info_unhovered)
	if info_panel != null:
		info_panel.mouse_filter = Control.MOUSE_FILTER_PASS
		info_panel.gui_input.connect(_on_info_panel_gui_input)
	if info_exit_button != null:
		info_exit_button.pressed.connect(_on_info_exit_pressed)
	var viewport := get_viewport()
	if viewport != null and !viewport.size_changed.is_connected(_layout_main_content):
		viewport.size_changed.connect(_layout_main_content)
	_layout_main_content()
	_start_preload()
	_check_game_cleared()


func _check_game_cleared() -> void:
	if GameState != null and GameState.game_cleared:
		GameState.game_cleared = false
		_show_pass_screen()


func _show_pass_screen() -> void:
	_pass_layer = CanvasLayer.new()
	_pass_layer.layer = 200  # Topmost
	add_child(_pass_layer)

	var bg = ColorRect.new()
	bg.color = Color(0, 0, 0, 0.8)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pass_layer.add_child(bg)

	var texture_rect = TextureRect.new()
	texture_rect.texture = load("res://assets/UI/Pass.PNG")
	texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	texture_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pass_layer.add_child(texture_rect)


func _input(event: InputEvent) -> void:
	if _pass_layer != null and is_instance_valid(_pass_layer):
		if (
			(event is InputEventMouseButton and event.pressed)
			or (event is InputEventKey and event.pressed)
		):
			_hide_pass_screen()
			get_viewport().set_input_as_handled()


func _hide_pass_screen() -> void:
	if _pass_layer != null and is_instance_valid(_pass_layer):
		_pass_layer.queue_free()
		_pass_layer = null


func _play_room_bgm() -> void:
	if _bgm_started:
		return
	_bgm_started = true
	if bgm_intro != null:
		SoundManager.play_bgm(bgm_intro)
		var intro_length := bgm_intro.get_length()
		if intro_length > 0.0 and bgm_loop != null:
			await get_tree().create_timer(intro_length).timeout
			SoundManager.play_bgm(bgm_loop)
			return
	if bgm_loop != null:
		SoundManager.play_bgm(bgm_loop)


func _on_start_hovered() -> void:
	if start_battle_anim != null:
		start_battle_anim.play("hover")
	SoundManager.play_sfx("MainPlaySplat")


func _on_start_unhovered() -> void:
	if start_battle_anim != null:
		start_battle_anim.play("RESET")


func _on_info_pressed() -> void:
	_set_info_visible(about_info_layer != null and !about_info_layer.visible)
	SoundManager.play_sfx("ComputerClick")


func _on_info_hovered() -> void:
	SoundManager.play_sfx("UiWoodClick")
	if info_button != null:
		var tween = create_tween()
		tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(info_button, "scale", Vector2(1.1, 1.1), 0.1)


func _on_info_unhovered() -> void:
	if info_button != null:
		var tween = create_tween()
		tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(info_button, "scale", Vector2(1.0, 1.0), 0.1)


func _on_info_exit_pressed() -> void:
	_set_info_visible(false)
	SoundManager.play_sfx("ComputerClick")


func _on_info_panel_gui_input(event: InputEvent) -> void:
	if about_info_layer == null or !about_info_layer.visible:
		return
	if !(event is InputEventMouseButton):
		return
	if !event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if (
		info_exit_button != null
		and info_exit_button.get_global_rect().has_point(event.global_position)
	):
		return
	if info_panel_bg != null and info_panel_bg.get_global_rect().has_point(event.global_position):
		return
	_set_info_visible(false)


func _set_info_visible(visible: bool) -> void:
	if about_info_layer != null:
		about_info_layer.visible = visible


func _start_preload() -> void:
	if _preload_requested:
		return
	_preload_requested = true
	ResourceLoader.load_threaded_request(RUN_MAP_PATH)
	ResourceLoader.load_threaded_request(RUN_BATTLE_PATH)


func _ensure_preload_ready() -> void:
	_start_preload()
	var level_status := ResourceLoader.load_threaded_get_status(RUN_MAP_PATH)
	var battle_status := ResourceLoader.load_threaded_get_status(RUN_BATTLE_PATH)
	while (
		level_status == ResourceLoader.THREAD_LOAD_IN_PROGRESS
		or battle_status == ResourceLoader.THREAD_LOAD_IN_PROGRESS
	):
		await get_tree().process_frame
		level_status = ResourceLoader.load_threaded_get_status(RUN_MAP_PATH)
		battle_status = ResourceLoader.load_threaded_get_status(RUN_BATTLE_PATH)
	if level_status == ResourceLoader.THREAD_LOAD_LOADED:
		_run_map_scene = ResourceLoader.load_threaded_get(RUN_MAP_PATH)
	if battle_status == ResourceLoader.THREAD_LOAD_LOADED:
		_run_battle_scene = ResourceLoader.load_threaded_get(RUN_BATTLE_PATH)


func _apply_click_mask(button: TextureButton, texture: Texture2D) -> void:
	if button == null or texture == null:
		return
	var image := texture.get_image()
	if image == null:
		return
	if image.is_compressed():
		image.decompress()
	var bitmap := BitMap.new()
	bitmap.create_from_image_alpha(image, 0.1)
	button.texture_click_mask = bitmap


func _layout_main_content() -> void:
	var viewport_size := get_viewport_rect().size
	var origin := (viewport_size - DESIGN_SIZE) * 0.5
	if bg2 != null:
		bg2.position = BASE_BG_POSITION + origin
	_apply_control_rect(start_battle_button, BASE_START_BUTTON_RECT, origin)
	_apply_control_rect(info_button, BASE_INFO_BUTTON_RECT, origin)
	_apply_control_rect(info_panel_bg, BASE_INFO_PANEL_BG_RECT, origin)
	_apply_control_rect(info_team_info, BASE_INFO_TEAM_RECT, origin)
	_apply_control_rect(info_exit_button, BASE_INFO_EXIT_RECT, origin)
	if info_button != null:
		info_button.pivot_offset = info_button.size * 0.5


func _apply_control_rect(control: Control, base_rect: Rect2, origin: Vector2) -> void:
	if control == null:
		return
	control.set_anchors_preset(Control.PRESET_TOP_LEFT)
	control.offset_left = base_rect.position.x + origin.x
	control.offset_top = base_rect.position.y + origin.y
	control.offset_right = base_rect.position.x + base_rect.size.x + origin.x
	control.offset_bottom = base_rect.position.y + base_rect.size.y + origin.y
