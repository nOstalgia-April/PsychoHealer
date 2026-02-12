extends Node

const TerrainSpawnPlanParserScript = preload("res://domain/run/terrain_spawn_plan_parser.gd")
const EnemySpawnGeneratorManagerScript = preload(
	"res://domain/run/enemy_spawn_generator_manager.gd"
)
const ChestTypeEnumScript = preload("res://Data/chests/chest_type_enum.gd")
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
const FLOOR_PATH_BY_INDEX := {
	1: FLOOR_1_PATH,
}
const FLOOR_TEMPLATE_DIR_BY_INDEX := {
	1: "res://Data/levels/floor_1",
	2: "res://Data/levels/floor_2",
	3: "res://Data/levels/floor_3",
}
const FLOOR_RULES_BY_INDEX := {
	1:
	{
		"monster_enemy_key": "小怪",
		"monster_count_min": 2,
		"monster_count_max": 2,
		"chest_count_min": 0,
		"chest_count_max": 1,
		"chest_type_pool": ["Upgrade", "Grow", "Extent"],
		"obstacle_key": "石头",
		"obstacle_count_min": 0,
		"obstacle_count_max": 2,
	},
	2:
	{
		"monster_enemy_key": "小怪",
		"monster_count_min": 2,
		"monster_count_max": 5,
		"chest_count_min": 0,
		"chest_count_max": 1,
		"chest_type_pool": ["Upgrade", "Grow", "Extent"],
		"obstacle_key": "石头",
		"obstacle_count_min": 0,
		"obstacle_count_max": 3,
	},
}
const CHEST_ENEMY_KEY_BY_TYPE := {
	ChestTypeEnumScript.Type.UPGRADE: "宝箱_Upgrade",
	ChestTypeEnumScript.Type.GROW: "宝箱_Grow",
	ChestTypeEnumScript.Type.EXTENT: "宝箱_Extent",
}

var floor_data: RunFloorData = null
var nodes_by_id: Dictionary = {}
var node_order: Array[String] = []
var unlocked: Dictionary = {}
var completed: Dictionary = {}
var current_node_id: String = ""
var pending_shell: String = ""
var build_cards: Array[String] = []
var run_seed: int = 0
var current_floor_index: int = 1
var battle_reward_result_by_node: Dictionary = {}

var _run_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _spawn_generator_manager: RefCounted = EnemySpawnGeneratorManagerScript.new()


func start_run(seed_override: int = -1, floor_index: int = 1) -> bool:
	var floor_path: String = _resolve_floor_path(floor_index)
	var loaded_floor: RunFloorData = load(floor_path) as RunFloorData
	if loaded_floor == null:
		return false
	floor_data = loaded_floor
	current_floor_index = int(floor_data.floor_index) if floor_data.floor_index > 0 else floor_index

	nodes_by_id.clear()
	node_order.clear()
	unlocked.clear()
	completed.clear()
	battle_reward_result_by_node.clear()
	for node_variant in floor_data.nodes:
		var node: RunNodeData = node_variant as RunNodeData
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

	_seed_run_rng(seed_override)
	_materialize_floor_rooms()
	_init_default_build()
	return true


func enter_node(node_id: String) -> Dictionary:
	if !can_enter(node_id):
		return {"kind": "blocked"}
	current_node_id = node_id
	battle_reward_result_by_node.erase(node_id)
	var node: RunNodeData = nodes_by_id.get(node_id, null) as RunNodeData
	if node == null:
		return {"kind": "blocked"}
	if str(node.node_type) == "campfire":
		open_campfire_shell()
		return {"kind": "shell", "shell": "campfire"}
	return {"kind": "battle", "node_type": node.node_type, "room": node.battle_room}


func complete_current_node() -> void:
	if current_node_id == "":
		return
	var node: RunNodeData = get_current_node()
	if node == null:
		return
	if str(node.node_type) == "campfire":
		go_to_next_node()
		return
	open_reward_shell()


func go_to_next_node() -> bool:
	if current_node_id == "":
		return false
	pending_shell = ""
	var node: RunNodeData = get_current_node()
	if node == null:
		return false
	completed[current_node_id] = true
	for next_id_variant in node.next_node_ids:
		var next_id: String = str(next_id_variant)
		if unlocked.has(next_id):
			unlocked[next_id] = true
	current_node_id = ""
	return true


func open_reward_shell() -> void:
	pending_shell = "reward"


func open_campfire_shell() -> void:
	pending_shell = "campfire"


func set_current_battle_reward_result(reward_types: Array[int]) -> void:
	if current_node_id == "":
		return
	var dedup: Dictionary = {}
	var accepted: Array[int] = []
	for reward_type_variant in reward_types:
		var reward_type: int = int(reward_type_variant)
		if !ChestTypeEnumScript.is_valid(reward_type):
			continue
		if dedup.has(reward_type):
			continue
		dedup[reward_type] = true
		accepted.append(reward_type)
	battle_reward_result_by_node[current_node_id] = accepted


func get_current_reward_context() -> Dictionary:
	var dynamic_reward_types: Array[int] = []
	var raw_types: Variant = battle_reward_result_by_node.get(current_node_id, [])
	if raw_types is Array:
		for reward_type_variant in raw_types as Array:
			var reward_type: int = int(reward_type_variant)
			if ChestTypeEnumScript.is_valid(reward_type):
				dynamic_reward_types.append(reward_type)
	var dynamic_reward_keys: Array[String] = []
	for reward_type in dynamic_reward_types:
		dynamic_reward_keys.append(ChestTypeEnumScript.to_key(reward_type))
	return {
		"fixed_card_enabled": true,
		"dynamic_reward_types": dynamic_reward_types,
		"dynamic_reward_keys": dynamic_reward_keys,
	}


func can_enter(node_id: String) -> bool:
	return (
		bool(unlocked.get(node_id, false))
		and !bool(completed.get(node_id, false))
		and current_node_id == ""
		and pending_shell == ""
	)


func get_nodes() -> Array:
	var nodes: Array = []
	for node_id in node_order:
		var node: RunNodeData = nodes_by_id.get(node_id, null) as RunNodeData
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


func get_current_node() -> RunNodeData:
	if current_node_id == "":
		return null
	return nodes_by_id.get(current_node_id, null) as RunNodeData


func get_current_battle_room() -> BattleRoomData:
	var node: RunNodeData = get_current_node()
	if node == null:
		return null
	if str(node.node_type) == "campfire":
		return null
	return node.battle_room as BattleRoomData


func _init_default_build() -> void:
	build_cards = STARTER_BUILD.duplicate()
	if build_cards.size() > INITIAL_BUILD_SIZE:
		build_cards.resize(INITIAL_BUILD_SIZE)


func _resolve_floor_path(floor_index: int) -> String:
	return str(FLOOR_PATH_BY_INDEX.get(floor_index, FLOOR_1_PATH))


func _seed_run_rng(seed_override: int) -> void:
	if seed_override >= 0:
		run_seed = seed_override
	else:
		_run_rng.randomize()
		run_seed = int(_run_rng.seed)
	_run_rng.seed = run_seed


func _materialize_floor_rooms() -> void:
	var template_dir_path: String = str(FLOOR_TEMPLATE_DIR_BY_INDEX.get(current_floor_index, ""))
	var template_paths: Array[String] = _scan_template_paths(template_dir_path)
	if template_paths.is_empty():
		return
	for node_id in node_order:
		var node: RunNodeData = nodes_by_id.get(node_id, null) as RunNodeData
		if node == null or str(node.node_type) == "campfire":
			continue
		var pick_index: int = _run_rng.randi_range(0, template_paths.size() - 1)
		var template_path: String = template_paths[pick_index]
		var room_rng := RandomNumberGenerator.new()
		room_rng.seed = _derive_room_seed(node_id, template_path)
		var resolved_rule: Dictionary = _build_resolved_rule_for_floor(room_rng)
		var plan: Dictionary = TerrainSpawnPlanParserScript.build_plan_from_file(
			template_path, resolved_rule, room_rng
		)
		var room: BattleRoomData = _build_room_from_plan(node_id, template_path, plan, room_rng)
		if room != null:
			node.battle_room = room
			node.expected_reward_type = _resolve_node_expected_reward_type(room)


func _resolve_node_expected_reward_type(room: BattleRoomData) -> int:
	if room == null:
		return -1
	if room.reward_target_types.is_empty():
		return -1
	var sorted_types: Array[int] = room.reward_target_types.duplicate()
	sorted_types.sort()
	var reward_type: int = int(sorted_types[0])
	return reward_type if ChestTypeEnumScript.is_valid(reward_type) else -1


func _scan_template_paths(template_dir_path: String) -> Array[String]:
	var paths: Array[String] = []
	var clean_path: String = str(template_dir_path).strip_edges().trim_suffix("/")
	if clean_path == "":
		return paths
	for file_name in DirAccess.get_files_at(clean_path):
		if !str(file_name).to_lower().ends_with(".json"):
			continue
		paths.append("%s/%s" % [clean_path, str(file_name)])
	paths.sort()
	return paths


func _derive_room_seed(node_id: String, template_path: String) -> int:
	var raw: String = "%d|%d|%s|%s" % [run_seed, current_floor_index, node_id, template_path]
	var value: int = abs(int(hash(raw)))
	return value if value != 0 else 1


func _build_resolved_rule_for_floor(rng: RandomNumberGenerator) -> Dictionary:
	var raw_rule: Dictionary = FLOOR_RULES_BY_INDEX.get(
		current_floor_index, FLOOR_RULES_BY_INDEX[1]
	)
	var chest_type_pool: Array[String] = []
	var raw_pool: Variant = raw_rule.get("chest_type_pool", [])
	if raw_pool is Array:
		for key_variant in raw_pool as Array:
			var key: String = str(key_variant).strip_edges()
			if key != "":
				chest_type_pool.append(key)
	if chest_type_pool.is_empty():
		chest_type_pool.append("Upgrade")
	var chest_key: String = chest_type_pool[rng.randi_range(0, chest_type_pool.size() - 1)]
	return {
		"monster_targets":
		[
			{
				"enemy_key": str(raw_rule.get("monster_enemy_key", "小怪")),
				"count":
				_random_count(
					rng,
					int(raw_rule.get("monster_count_min", 2)),
					int(raw_rule.get("monster_count_max", 2))
				),
			}
		],
		"chest_targets":
		[
			{
				"chest_key": chest_key,
				"count":
				_random_count(
					rng,
					int(raw_rule.get("chest_count_min", 1)),
					int(raw_rule.get("chest_count_max", 1))
				),
			}
		],
		"obstacle_targets":
		[
			{
				"obstacle_key": str(raw_rule.get("obstacle_key", "石头")),
				"count":
				_random_count(
					rng,
					int(raw_rule.get("obstacle_count_min", 0)),
					int(raw_rule.get("obstacle_count_max", 2))
				),
			}
		],
	}


func _random_count(rng: RandomNumberGenerator, min_count: int, max_count: int) -> int:
	var low: int = mini(min_count, max_count)
	var high: int = maxi(min_count, max_count)
	return rng.randi_range(low, high)


func _build_room_from_plan(
	node_id: String, template_path: String, plan: Dictionary, rng: RandomNumberGenerator
) -> BattleRoomData:
	if !bool(plan.get("ok", false)):
		push_warning(
			(
				"RunManager: failed to parse template for node=%s template=%s error=%s"
				% [node_id, template_path, str(plan.get("error", "unknown"))]
			)
		)
		return null
	var room := BattleRoomData.new()
	room.room_id = "runtime_%s" % node_id
	room.template_path = template_path
	room.board_size = Vector2i(
		maxi(1, int(plan.get("width", 3))), maxi(1, int(plan.get("height", 3)))
	)
	room.blocked_cells = _extract_positions(plan.get("disabled_cells", []))

	var spawns: Array[EnemySpawnData] = []
	var reward_type_set: Dictionary = {}
	_append_monster_spawns(spawns, plan.get("monster_spawns", []), rng)
	_append_chest_spawns(spawns, plan.get("chest_spawns", []), rng, reward_type_set)
	_append_obstacle_spawns(spawns, plan.get("obstacle_spawns", []), rng)
	room.enemy_spawns = spawns
	room.reward_target_types = _sorted_reward_types(reward_type_set)
	return room


func _append_monster_spawns(
	spawns: Array[EnemySpawnData], rows_variant: Variant, rng: RandomNumberGenerator
) -> void:
	if !(rows_variant is Array):
		return
	for row_variant in rows_variant as Array:
		var row: Dictionary = row_variant as Dictionary
		var spawn := _build_spawn(
			EnemySpawnData.SpawnKind.MONSTER,
			_to_vec2i(row.get("pos", Vector2i.ZERO)),
			str(row.get("enemy_key", "小怪")),
			"",
			true,
			-1,
			rng
		)
		if spawn != null:
			spawns.append(spawn)


func _append_chest_spawns(
	spawns: Array[EnemySpawnData],
	rows_variant: Variant,
	rng: RandomNumberGenerator,
	reward_type_set: Dictionary
) -> void:
	if !(rows_variant is Array):
		return
	for row_variant in rows_variant as Array:
		var row: Dictionary = row_variant as Dictionary
		var reward_type: int = _resolve_reward_type_from_chest_row(row)
		if reward_type < 0:
			continue
		reward_type_set[reward_type] = true
		var enemy_key: String = _resolve_chest_enemy_key(reward_type)
		var spawn := _build_spawn(
			EnemySpawnData.SpawnKind.CHEST,
			_to_vec2i(row.get("pos", Vector2i.ZERO)),
			enemy_key,
			enemy_key,
			false,
			reward_type,
			rng
		)
		if spawn != null:
			spawns.append(spawn)


func _resolve_reward_type_from_chest_row(row: Dictionary) -> int:
	var reward_type: int = int(row.get("chest_type", -1))
	if ChestTypeEnumScript.is_valid(reward_type):
		return reward_type
	reward_type = ChestTypeEnumScript.from_key(str(row.get("chest_key", "")))
	return reward_type if ChestTypeEnumScript.is_valid(reward_type) else -1


func _resolve_chest_enemy_key(reward_type: int) -> String:
	var enemy_key: String = str(CHEST_ENEMY_KEY_BY_TYPE.get(reward_type, ""))
	if enemy_key != "":
		return enemy_key
	return "宝箱_Upgrade"


func _append_obstacle_spawns(
	spawns: Array[EnemySpawnData], rows_variant: Variant, rng: RandomNumberGenerator
) -> void:
	if !(rows_variant is Array):
		return
	for row_variant in rows_variant as Array:
		var row: Dictionary = row_variant as Dictionary
		var enemy_key: String = str(row.get("obstacle_key", "石头"))
		var spawn := _build_spawn(
			EnemySpawnData.SpawnKind.OBSTACLE,
			_to_vec2i(row.get("pos", Vector2i.ZERO)),
			enemy_key,
			enemy_key,
			false,
			-1,
			rng
		)
		if spawn != null:
			spawns.append(spawn)


func _build_spawn(
	spawn_kind: EnemySpawnData.SpawnKind,
	pos: Vector2i,
	enemy_key: String,
	generator_key: String,
	required_for_victory: bool,
	reward_type: int,
	rng: RandomNumberGenerator
) -> EnemySpawnData:
	var spawn := EnemySpawnData.new()
	spawn.pos = pos
	spawn.enemy_key = enemy_key
	spawn.spawn_kind = spawn_kind
	spawn.generator_key = generator_key
	spawn.required_for_victory = required_for_victory
	spawn.reward_type = reward_type
	var generated_stats: Dictionary = _spawn_generator_manager.generate_stats(
		int(spawn_kind), enemy_key, generator_key, rng
	)
	spawn.n = int(generated_stats.get("n", spawn.n))
	spawn.e = int(generated_stats.get("e", spawn.e))
	spawn.s = int(generated_stats.get("s", spawn.s))
	spawn.w = int(generated_stats.get("w", spawn.w))
	return spawn


func _extract_positions(rows_variant: Variant) -> Array[Vector2i]:
	var positions: Array[Vector2i] = []
	if !(rows_variant is Array):
		return positions
	for row_variant in rows_variant as Array:
		positions.append(_to_vec2i(row_variant))
	return positions


func _to_vec2i(value: Variant) -> Vector2i:
	if value is Vector2i:
		return value as Vector2i
	if value is Vector2:
		var vec: Vector2 = value as Vector2
		return Vector2i(int(vec.x), int(vec.y))
	if value is Dictionary:
		var dict: Dictionary = value as Dictionary
		return Vector2i(int(dict.get("x", -1)), int(dict.get("y", -1)))
	return Vector2i(-1, -1)


func _sorted_reward_types(reward_type_set: Dictionary) -> Array[int]:
	var values: Array[int] = []
	for key in reward_type_set.keys():
		values.append(int(key))
	values.sort()
	return values
