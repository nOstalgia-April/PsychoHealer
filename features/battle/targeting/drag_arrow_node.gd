extends PathFollow2D

@export var scale_factor: float = 1.0
@export var bone_rotation_deg: float = 90.0

var _base_scale: Vector2 = Vector2.ONE

@onready var bone_sprite: Sprite2D = $BoneSprite


func _ready() -> void:
	_apply_scale()


func set_bone_texture(texture: Texture2D) -> void:
	if bone_sprite == null:
		return
	bone_sprite.texture = texture
	bone_sprite.rotation_degrees = bone_rotation_deg


func set_base_scale(scale_value: Vector2) -> void:
	_base_scale = scale_value
	_apply_scale()


func set_scale_factor(value: float) -> void:
	scale_factor = max(0.01, value)
	_apply_scale()


func _apply_scale() -> void:
	scale = _base_scale * max(0.01, scale_factor)
	if bone_sprite != null:
		bone_sprite.rotation_degrees = bone_rotation_deg
