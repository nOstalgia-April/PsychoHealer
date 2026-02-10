extends Node

const FLOOR_1_PATH := "res://Data/run/floor_1.tres"
const INITIAL_BUILD_SIZE := 14
const STARTER_BUILD: Array[String] = [
	"charge",
	"brute",
	"deploy",
	"barrier",
	"bomb",
	"insight",
]

var floor_data = null
var nodes_by_id: Dictionary = {}
var node_order: Array[String] = []
var unlocked: Dictionary = {}
var completed: Dictionary = {}
var current_node_id: String = ""
var pending_shell: String = ""
var build_cards: Array[String] = []


func start_run() -> bool:
	floor_data = load(FLOOR_1_PATH)
	if floor_data == null:
		return false
	nodes_by_id.clear()
	node_order.clear()
	unlocked.clear()
	completed.clear()
	for node in floor_data.nodes:
		if node == null or node.node_id == "":
			continue
		nodes_by_id[node.node_id] = node
		node_order.append(node.node_id)
		completed[node.node_id] = false
		unlocked[node.node_id] = false
	if !node_order.is_empty():
		unlocked[node_order[0]] = true
	current_node_id = ""
	pending_shell = ""
	_init_default_build()
	return true


func enter_node(node_id: String) -> Dictionary:
	if !can_enter(node_id):
		return {"kind": "blocked"}
	current_node_id = node_id
	var node = nodes_by_id.get(node_id, null)
	if node == null:
		return {"kind": "blocked"}
	if node.node_type == "campfire":
		open_campfire_shell()
		return {"kind": "shell", "shell": "campfire"}
	return {"kind": "battle", "node_type": node.node_type, "room": node.battle_room}


func complete_current_node() -> void:
	if current_node_id == "":
		return
	var node = get_current_node()
	if node == null:
		return
	if node.node_type == "campfire":
		go_to_next_node()
		return
	open_reward_shell()


func go_to_next_node() -> bool:
	if current_node_id == "":
		return false
	pending_shell = ""
	var node = get_current_node()
	if node == null:
		return false
	completed[current_node_id] = true
	for next_id in node.next_node_ids:
		if unlocked.has(next_id):
			unlocked[next_id] = true
	current_node_id = ""
	return true


func open_reward_shell() -> void:
	pending_shell = "reward"


func open_campfire_shell() -> void:
	pending_shell = "campfire"


func can_enter(node_id: String) -> bool:
	return (
		bool(unlocked.get(node_id, false))
		and !bool(completed.get(node_id, false))
		and current_node_id == ""
		and pending_shell == ""
	)


func get_nodes() -> Array:
	var nodes: Array = []
	for id in node_order:
		var node = nodes_by_id.get(id, null)
		if node != null:
			nodes.append(node)
	return nodes


func get_node_status(node_id: String) -> String:
	if bool(completed.get(node_id, false)):
		return "completed"
	if current_node_id == node_id:
		return "current"
	if bool(unlocked.get(node_id, false)):
		return "unlocked"
	return "locked"


func get_current_node():
	if current_node_id == "":
		return null
	return nodes_by_id.get(current_node_id, null)


func get_current_battle_room():
	var node = get_current_node()
	if node == null:
		return null
	if str(node.node_type) == "campfire":
		return null
	return node.battle_room


func _init_default_build() -> void:
	build_cards = STARTER_BUILD.duplicate()
	if build_cards.size() > INITIAL_BUILD_SIZE:
		build_cards.resize(INITIAL_BUILD_SIZE)
