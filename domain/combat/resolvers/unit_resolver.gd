extends Resource
class_name UnitResolver

@export var enabled: bool = true

func _await_process_frame() -> void:
	# Resolvers can be awaited across animations/effects; the UnitCard may be freed by the time
	# we yield. Using the global SceneTree avoids "previously freed instance" errors.
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	await tree.process_frame

func _await_timeout(seconds: float) -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	if seconds <= 0.0:
		await tree.process_frame
		return
	await tree.create_timer(seconds).timeout

func resolve(unit: UnitCard) -> bool:
	if !enabled:
		await _await_process_frame()
		return false
	await _await_process_frame()
	return false
