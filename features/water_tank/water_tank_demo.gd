extends Control

const ANGRY_DATA: CardData = preload("res://Data/cards/card_Angry.tres")

@export_group("Card")
@export var card_visual_scale: float = 1.8

@export_group("Water")
@export var fill_follow_speed: float = 14.0
@export var slosh_gain: float = 0.65
@export var slosh_decay: float = 1.15
@export var slosh_max: float = 1.0
@export_group("")

var _water_material: ShaderMaterial = null
var _fill_target: float = 0.55
var _fill_smoothed: float = 0.55
var _slosh: float = 0.0
var _prev_fill_target: float = 0.55

@onready var slider: VSlider = %LevelSlider
@onready var water: ColorRect = %Water
@onready var percent_label: Label = %PercentLabel
@onready var angry_card: Card = %AngryCard


func _ready() -> void:
	_setup_card()
	_cache_water_material()
	if slider != null:
		var initial_fill: float = clampf(float(slider.value), 0.0, 1.0)
		_fill_target = initial_fill
		_fill_smoothed = initial_fill
		_prev_fill_target = initial_fill
		slider.value_changed.connect(_on_slider_changed)
		_update_percent_label(_fill_target)
	else:
		_update_percent_label(_fill_target)
	_apply_water_params(_fill_smoothed, _slosh)


func _setup_card() -> void:
	if angry_card == null:
		return
	var data: CardData = ANGRY_DATA
	if data == null:
		return

	angry_card.card_key = data.card_key
	angry_card.card_id = data.index
	angry_card.card_cast_type = data.cast_type
	angry_card.card_effect_script = data.effect_script
	angry_card.card_reveal_trigger_id = data.reveal_trigger_id
	angry_card.set_card_data(data.display_name, data.n, data.e, data.s, data.w)
	angry_card.set_desc_text(data.desc)
	angry_card.set_art(data.card_art, data.card_art_revealed)

	angry_card.set_scale_from_center(true)
	angry_card.set_hover_visuals(true, Vector2.ONE * card_visual_scale)
	angry_card.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var btn: Button = angry_card.get_node_or_null("Button") as Button
	if btn == null:
		btn = angry_card.get_node_or_null("FaceRoot/Button") as Button
	if btn != null:
		btn.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _on_slider_changed(value: float) -> void:
	_fill_target = clampf(value, 0.0, 1.0)
	_update_percent_label(_fill_target)


func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	_cache_water_material()
	if _water_material == null:
		return

	var follow_t: float = 1.0 - exp(-fill_follow_speed * delta)
	_fill_smoothed = lerpf(_fill_smoothed, _fill_target, follow_t)

	var target_delta: float = _fill_target - _prev_fill_target
	_prev_fill_target = _fill_target
	var target_speed: float = abs(target_delta) / maxf(delta, 0.0001)

	var injected: float = target_speed * slosh_gain
	var decay: float = exp(-slosh_decay * delta)
	_slosh = maxf(_slosh * decay, injected)
	_slosh = clampf(_slosh, 0.0, slosh_max)

	_apply_water_params(_fill_smoothed, _slosh)


func _cache_water_material() -> void:
	if _water_material != null:
		return
	if water == null:
		return
	_water_material = water.material as ShaderMaterial


func _apply_water_params(fill: float, slosh: float) -> void:
	if _water_material == null:
		return
	_water_material.set_shader_parameter("fill", clampf(fill, 0.0, 1.0))
	_water_material.set_shader_parameter("slosh", clampf(slosh, 0.0, 1.0))


func _update_percent_label(fill: float) -> void:
	if percent_label == null:
		return
	percent_label.text = "%d%%" % int(round(clampf(fill, 0.0, 1.0) * 100.0))
