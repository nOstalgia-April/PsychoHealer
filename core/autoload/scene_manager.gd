extends Node

const SCENES := {
	"main": "res://main.tscn",
	"main_menu": "res://main.tscn",
	"battle": "res://features/battle/run_battle.tscn",
	"run_battle": "res://features/battle/run_battle.tscn",
	"run_map": "res://features/run_map/run_map.tscn",
	"sacrifice_exchange": "res://features/reward/sacrifice_exchange_scene.tscn",
}

var _is_changing := false
var _prewarmed_instances: Dictionary = {}
var _pending_payload_by_scene: Dictionary = {}


func _ready() -> void:
	BattleEventBus.request_scene.connect(_on_request_scene)


func _on_request_scene(scene_key: String, payload: Dictionary) -> void:
	if _is_changing:
		return
	var path := str(SCENES.get(scene_key, ""))
	if path == "":
		push_error("Unknown scene_key: %s" % scene_key)
		return
	_pending_payload_by_scene[scene_key] = payload.duplicate(true)
	_is_changing = true
	if SoundManager:
		SoundManager.stop_all_sfx()
	if Transition:
		if Transition.has_method("prepare"):
			Transition.prepare(scene_key)
		await Transition.fade_out()

	_switch_scene(scene_key, path)
	await get_tree().process_frame
	await get_tree().process_frame
	if Transition:
		await Transition.fade_in()
	_is_changing = false
	if scene_key == "run_map":
		call_deferred("prewarm_scene", "run_battle")


func consume_scene_payload(scene_key: String) -> Dictionary:
	if !_pending_payload_by_scene.has(scene_key):
		return {}
	var payload: Dictionary = _pending_payload_by_scene.get(scene_key, {}) as Dictionary
	_pending_payload_by_scene.erase(scene_key)
	return payload.duplicate(true)


func _switch_scene(scene_key: String, path: String) -> void:
	var cached: Node = _prewarmed_instances.get(scene_key, null) as Node
	if cached != null and is_instance_valid(cached):
		var current := get_tree().current_scene
		if current != null and current != cached:
			current.queue_free()
		if cached.get_parent() == null:
			get_tree().root.add_child(cached)
		cached.process_mode = Node.PROCESS_MODE_INHERIT
		if cached is CanvasItem:
			cached.visible = true
		get_tree().current_scene = cached
		_prewarmed_instances.erase(scene_key)
		if cached.has_method("start_battle"):
			cached.call("start_battle")
		return
	get_tree().change_scene_to_file(path)


func prewarm_scene(scene_key: String) -> void:
	if _prewarmed_instances.has(scene_key):
		return
	if not SCENES.has(scene_key):
		push_error("Unknown scene_key: %s" % scene_key)
		return
	call_deferred("_do_prewarm_scene", scene_key)


func _do_prewarm_scene(scene_key: String) -> void:
	if _prewarmed_instances.has(scene_key):
		return
	var path := str(SCENES.get(scene_key, ""))
	if path == "":
		return
	var packed := await _load_threaded_scene(path)
	if packed == null:
		return
	var instance: Node = packed.instantiate()
	if _has_property(instance, "auto_start"):
		instance.set("auto_start", false)
	_prepare_prewarmed_instance(instance)
	get_tree().root.add_child(instance)
	await get_tree().process_frame
	_prepare_prewarmed_instance(instance)
	_prewarmed_instances[scene_key] = instance


func _load_threaded_scene(path: String) -> PackedScene:
	ResourceLoader.load_threaded_request(path)
	var status := ResourceLoader.load_threaded_get_status(path)
	while status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
		status = ResourceLoader.load_threaded_get_status(path)
	if status != ResourceLoader.THREAD_LOAD_LOADED:
		return null
	return ResourceLoader.load_threaded_get(path) as PackedScene


func _has_property(instance: Node, property_name: String) -> bool:
	for prop in instance.get_property_list():
		if prop.name == property_name:
			return true
	return false


func _prepare_prewarmed_instance(instance: Node) -> void:
	instance.process_mode = Node.PROCESS_MODE_DISABLED
	instance.set_process(false)
	instance.set_physics_process(false)
	if instance is CanvasItem:
		(instance as CanvasItem).hide()
