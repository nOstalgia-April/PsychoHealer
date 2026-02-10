class_name DragArrow
extends CanvasLayer

const LOG_BASE_2: float = 0.6931471805599453
const DRAG_ARROW_NODE_SCENE: PackedScene = preload(
	"res://features/battle/targeting/drag_arrow_node.tscn"
)
const DEFAULT_ARROW_TEXTURE: Texture2D = preload("res://icon.svg")

@export_group("Textures")
@export var arrow_texture: Texture2D = DEFAULT_ARROW_TEXTURE
@export var bone_texture: Texture2D = DEFAULT_ARROW_TEXTURE
@export var arrow_head_rotation_deg: float = 90.0

@export_group("Arrow Nodes")
@export_range(2, 64, 1) var arrow_node_num: int = 10
@export var node_scale_multiplier: float = 1.0
@export var node_scale_factors: PackedFloat32Array = PackedFloat32Array()
@export var bone_base_scale: Vector2 = Vector2(0.8, 0.8)
@export var arrow_head_scale: Vector2 = Vector2(0.5, 0.5)

@export_group("Curve")
@export var start_point: Vector2 = Vector2(360.0, 620.0)
@export var end_point: Vector2 = Vector2(980.0, 260.0)
@export var start_forward_ratio: float = 0.34
@export var end_back_ratio: float = 0.22
@export var min_curve_extension_px: float = 460.0
@export var base_lift_px: float = 130.0
@export var short_drag_extra_lift_px: float = 180.0
@export var start_min_tangent_px: float = 220.0
@export_range(0.0, 1.0, 0.01) var start_up_bias: float = 0.55
@export_range(0.0, 1.0, 0.01) var end_up_bias: float = 0.2

@export_group("Distribution")
@export var use_log_distribution: bool = true
@export var expanding_spacing_from_start: bool = true

var _bone_nodes: Array[PathFollow2D] = []
var _arrow_head_follow: PathFollow2D = null
var _arrow_head_sprite: Sprite2D = null
@onready var path_2d: Path2D = $Path2D


func _ready() -> void:
	_rebuild()


func set_drag_points(from: Vector2, to: Vector2) -> void:
	start_point = from
	end_point = to
	_rebuild_curve()
	_refresh_node_layout()


func refresh() -> void:
	_rebuild()


func _rebuild() -> void:
	_rebuild_curve()
	_rebuild_nodes()
	_refresh_node_layout()


func _rebuild_curve() -> void:
	var curve: Curve2D = path_2d.curve
	if curve == null:
		curve = Curve2D.new()
		path_2d.curve = curve
	curve.clear_points()

	var delta: Vector2 = end_point - start_point
	var dist: float = delta.length()
	if dist <= 0.01:
		curve.add_point(start_point, Vector2.ZERO, Vector2.ZERO)
		curve.add_point(end_point, Vector2.ZERO, Vector2.ZERO)
		return

	var direction: Vector2 = delta / dist
	var visual_dist: float = max(dist, min_curve_extension_px)
	var short_t: float = 1.0 - clamp(dist / min_curve_extension_px, 0.0, 1.0)
	var lift: float = base_lift_px + short_drag_extra_lift_px * short_t
	var lift_offset: Vector2 = Vector2(0.0, -lift)
	var up_vec: Vector2 = Vector2.UP

	var start_tangent_len: float = max(start_min_tangent_px, visual_dist * start_forward_ratio)
	var start_tangent_dir: Vector2 = direction.lerp(up_vec, start_up_bias).normalized()
	var end_tangent_len: float = visual_dist * end_back_ratio
	var end_tangent_dir: Vector2 = direction.lerp(up_vec, end_up_bias).normalized()

	var control_1: Vector2 = start_point + start_tangent_dir * start_tangent_len + lift_offset
	var control_2: Vector2 = end_point - end_tangent_dir * end_tangent_len + lift_offset * 0.55

	# For a cubic from P0(start) to P3(end):
	# start out handle = P1 - P0, end in handle = P2 - P3.
	curve.add_point(start_point, Vector2.ZERO, control_1 - start_point)
	curve.add_point(end_point, control_2 - end_point, Vector2.ZERO)


func _rebuild_nodes() -> void:
	for bone in _bone_nodes:
		if is_instance_valid(bone):
			bone.queue_free()
	_bone_nodes.clear()

	for index in range(max(2, arrow_node_num)):
		var node_instance: PathFollow2D = DRAG_ARROW_NODE_SCENE.instantiate() as PathFollow2D
		if node_instance == null:
			continue
		path_2d.add_child(node_instance)
		_bone_nodes.append(node_instance)
		_apply_bone_visual(node_instance, index)

	_ensure_arrow_head()
	_apply_arrow_head_visual()


func _apply_bone_visual(node_instance: PathFollow2D, index: int) -> void:
	if node_instance.has_method("set_bone_texture"):
		node_instance.call("set_bone_texture", bone_texture)
	if node_instance.has_method("set_base_scale"):
		node_instance.call("set_base_scale", bone_base_scale)
	if node_instance.has_method("set_scale_factor"):
		node_instance.call("set_scale_factor", _scale_factor_for_node(index))


func _ensure_arrow_head() -> void:
	if _arrow_head_follow == null or !is_instance_valid(_arrow_head_follow):
		_arrow_head_follow = PathFollow2D.new()
		_arrow_head_follow.name = "ArrowHeadFollow"
		_arrow_head_follow.loop = false
		_arrow_head_follow.rotates = true
		path_2d.add_child(_arrow_head_follow)
	if _arrow_head_sprite == null or !is_instance_valid(_arrow_head_sprite):
		_arrow_head_sprite = Sprite2D.new()
		_arrow_head_sprite.name = "ArrowHeadSprite"
		_arrow_head_follow.add_child(_arrow_head_sprite)


func _apply_arrow_head_visual() -> void:
	if _arrow_head_sprite == null:
		return
	_arrow_head_sprite.texture = arrow_texture
	_arrow_head_sprite.scale = arrow_head_scale
	_arrow_head_sprite.rotation_degrees = arrow_head_rotation_deg


func _refresh_node_layout() -> void:
	var count: int = _bone_nodes.size()
	if count <= 0:
		return
	for index in range(count):
		var ratio: float = _sample_ratio(index, count)
		var node_instance: PathFollow2D = _bone_nodes[index]
		node_instance.progress_ratio = ratio

	if _arrow_head_follow != null and is_instance_valid(_arrow_head_follow):
		_arrow_head_follow.progress_ratio = 1.0


func _sample_ratio(index: int, count: int) -> float:
	if count <= 1:
		return 0.0
	var linear_ratio: float = float(index) / float(count - 1)
	if !use_log_distribution:
		return clamp(linear_ratio, 0.0, 1.0)
	if expanding_spacing_from_start:
		return clamp(_reversed_log_ratio(linear_ratio), 0.0, 1.0)
	return clamp(_log_ratio(linear_ratio), 0.0, 1.0)


func _log_ratio(value: float) -> float:
	# Reference formula in the screenshot: log2(1 + i/(n-1)).
	return log(1.0 + value) / LOG_BASE_2


func _reversed_log_ratio(value: float) -> float:
	# Generates the opposite trend (small spacing near start, larger later).
	var reversed_input: float = 1.0 - value
	return 1.0 - (log(1.0 + reversed_input) / LOG_BASE_2)


func _scale_factor_for_node(index: int) -> float:
	var per_node: float = 1.0
	if index < node_scale_factors.size():
		per_node = node_scale_factors[index]
	return max(0.01, per_node * node_scale_multiplier)
