class_name PendingTargetOverlay
extends Control

@export var dim_color: Color = Color(0.0, 0.0, 0.0, 0.65)

@onready var dim_rect: ColorRect = $DimRect


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if dim_rect != null:
		dim_rect.color = dim_color


func set_dim_color(value: Color) -> void:
	dim_color = value
	if dim_rect != null:
		dim_rect.color = dim_color
