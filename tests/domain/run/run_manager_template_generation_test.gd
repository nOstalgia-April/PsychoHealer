# GdUnit generated TestSuite
class_name RunManagerTemplateGenerationTest
extends GdUnitTestSuite

const RunManagerScript = preload("res://domain/run/run_manager.gd")
const ChestTypeEnumScript = preload("res://Data/chests/chest_type_enum.gd")


func test_build_room_from_plan_maps_spawn_kinds_and_rewards() -> void:
	var run_manager: Node = RunManagerScript.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var plan: Dictionary = {
		"ok": true,
		"width": 3,
		"height": 3,
		"disabled_cells": [Vector2i(1, 1)],
		"monster_spawns": [{"pos": Vector2i(0, 0), "enemy_key": "小怪"}],
		"chest_spawns":
		[
			{
				"pos": Vector2i(2, 0),
				"chest_type": ChestTypeEnumScript.Type.UPGRADE,
				"chest_key": "Upgrade",
			}
		],
		"obstacle_spawns": [{"pos": Vector2i(0, 2), "obstacle_key": "石头"}],
	}

	var room: BattleRoomData = (
		run_manager.call("_build_room_from_plan", "n_test", "res://mock.json", plan, rng)
		as BattleRoomData
	)
	assert_that(room).is_not_null()
	assert_that(room.board_size).is_equal(Vector2i(3, 3))
	assert_that(room.blocked_cells).contains(Vector2i(1, 1))
	assert_that(room.enemy_spawns.size()).is_equal(3)
	assert_that(room.reward_target_types).contains(ChestTypeEnumScript.Type.UPGRADE)

	var monster_spawn: EnemySpawnData = room.enemy_spawns[0]
	assert_that(monster_spawn.spawn_kind).is_equal(EnemySpawnData.SpawnKind.MONSTER)
	assert_that(monster_spawn.required_for_victory).is_true()
	assert_that(monster_spawn.n).is_between(1, 6)
	assert_that(monster_spawn.e).is_between(1, 6)
	assert_that(monster_spawn.s).is_between(1, 6)
	assert_that(monster_spawn.w).is_between(1, 6)

	var chest_spawn: EnemySpawnData = room.enemy_spawns[1]
	assert_that(chest_spawn.spawn_kind).is_equal(EnemySpawnData.SpawnKind.CHEST)
	assert_that(chest_spawn.required_for_victory).is_false()
	assert_that(chest_spawn.reward_type).is_equal(ChestTypeEnumScript.Type.UPGRADE)
	assert_that(chest_spawn.enemy_key).is_equal("宝箱_Upgrade")

	var obstacle_spawn: EnemySpawnData = room.enemy_spawns[2]
	assert_that(obstacle_spawn.spawn_kind).is_equal(EnemySpawnData.SpawnKind.OBSTACLE)
	assert_that(obstacle_spawn.required_for_victory).is_false()
	assert_that(obstacle_spawn.n).is_equal(1)
	assert_that(obstacle_spawn.e).is_equal(1)
	assert_that(obstacle_spawn.s).is_equal(1)
	assert_that(obstacle_spawn.w).is_equal(1)


func test_start_run_materializes_battle_rooms_from_floor_templates() -> void:
	var run_manager: Node = RunManagerScript.new()
	var started: bool = bool(run_manager.call("start_run", 9988, 1))
	assert_that(started).is_true()
	var nodes: Array = run_manager.call("get_nodes") as Array
	assert_that(nodes.is_empty()).is_false()

	for node_variant in nodes:
		var node: RunNodeData = node_variant as RunNodeData
		assert_that(node).is_not_null()
		if str(node.node_type) == "campfire":
			continue
		var room: BattleRoomData = node.battle_room as BattleRoomData
		assert_that(room).is_not_null()
		assert_that(room.template_path.begins_with("res://Data/levels/floor_1/")).is_true()
		assert_that(room.board_size).is_equal(Vector2i(3, 3))
		if room.reward_target_types.is_empty():
			assert_that(node.expected_reward_type).is_equal(-1)
		else:
			assert_that(node.expected_reward_type).is_equal(room.reward_target_types[0])


func test_reward_context_deduplicates_invalid_types() -> void:
	var run_manager: Node = RunManagerScript.new()
	run_manager.set("current_node_id", "n1")
	var reward_types_input: Array[int] = [
		ChestTypeEnumScript.Type.GROW,
		-1,
		ChestTypeEnumScript.Type.GROW,
		ChestTypeEnumScript.Type.EXTENT
	]
	run_manager.call("set_current_battle_reward_result", reward_types_input)

	var context: Dictionary = run_manager.call("get_current_reward_context") as Dictionary
	var reward_types: Array = context.get("dynamic_reward_types", []) as Array
	assert_that(reward_types).contains(ChestTypeEnumScript.Type.GROW)
	assert_that(reward_types).contains(ChestTypeEnumScript.Type.EXTENT)
	assert_that(reward_types.size()).is_equal(2)
	assert_that(bool(context.get("fixed_card_enabled", false))).is_true()
