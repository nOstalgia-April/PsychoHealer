class_name MoveTowardEnemyResolver
extends UnitResolver

const AStarPathfinderScript = preload("res://domain/combat/pathfinding/a_star_pathfinder.gd")

var _pathfinder: AStarPathfinder = AStarPathfinderScript.new()
var _path_goal: Cell = null


func resolve(unit: UnitCard) -> bool:
	if !enabled:
		await _await_process_frame()
		return false
	var origin_cell: Cell = _get_unit_cell(unit)
	if origin_cell == null:
		return false
	var enemy_filter: String = "player" if unit.is_enemy else "enemy"
	var enemies: Array = _request_units(enemy_filter)
	var target_cell: Cell = _choose_next_step_with_astar(unit, origin_cell, enemies)
	if target_cell == null:
		return false

	var action_context: Dictionary = {
		"accepted": false,
	}
	BattleEventBus.emit_signal("unit_action_requested", unit, target_cell, action_context)
	await _await_process_frame()
	return bool(action_context.get("accepted", false))


func _choose_next_step_with_astar(unit: UnitCard, origin_cell: Cell, enemies: Array) -> Cell:
	var origin_pos: Vector2i = origin_cell.get_pos()
	var best_next_step: Cell = null
	var best_priority: int = 99
	var best_steps: int = 1_000_000
	var best_enemy_dist: int = 1_000_000
	var best_tie: int = 1_000_000

	for enemy_variant in enemies:
		var enemy: UnitCard = enemy_variant as UnitCard
		if enemy == null:
			continue
		var enemy_cell: Cell = _get_unit_cell(enemy)
		if enemy_cell == null:
			continue
		var enemy_pos: Vector2i = enemy_cell.get_pos()
		var enemy_dist: int = abs(origin_pos.x - enemy_pos.x) + abs(origin_pos.y - enemy_pos.y)
		for goal_cell in _request_neighbors(enemy_cell):
			if goal_cell == null or goal_cell.is_occupied():
				continue
			var path: Array[Cell] = _find_path_cells(origin_cell, goal_cell)
			if path.size() < 2:
				continue
			var step_count: int = path.size() - 1
			var goal_pos: Vector2i = goal_cell.get_pos()
			var dir_to_enemy: int = _dir_from_positions(goal_pos, enemy_pos)
			var can_attack_from_goal: bool = (
				dir_to_enemy >= 0 and unit.get_dir_value(dir_to_enemy) > 0
			)
			var priority: int = 0 if can_attack_from_goal else 1
			var tie_breaker: int = goal_pos.y * 1000 + goal_pos.x
			if _is_better_candidate(
				priority,
				step_count,
				enemy_dist,
				tie_breaker,
				best_priority,
				best_steps,
				best_enemy_dist,
				best_tie
			):
				best_priority = priority
				best_steps = step_count
				best_enemy_dist = enemy_dist
				best_tie = tie_breaker
				best_next_step = path[1]

	return best_next_step


func _is_better_candidate(
	priority: int,
	steps: int,
	enemy_dist: int,
	tie_breaker: int,
	best_priority: int,
	best_steps: int,
	best_enemy_dist: int,
	best_tie: int
) -> bool:
	if priority != best_priority:
		return priority < best_priority
	if steps != best_steps:
		return steps < best_steps
	if enemy_dist != best_enemy_dist:
		return enemy_dist < best_enemy_dist
	return tie_breaker < best_tie


func _find_path_cells(start_cell: Cell, goal_cell: Cell) -> Array[Cell]:
	_path_goal = goal_cell
	var raw_path: Array = _pathfinder.find_path(
		start_cell, goal_cell, Callable(self, "_path_neighbors"), Callable(self, "_path_heuristic")
	)
	_path_goal = null
	var typed_path: Array[Cell] = []
	for node in raw_path:
		var cell: Cell = node as Cell
		if cell != null:
			typed_path.append(cell)
	return typed_path


func _path_neighbors(current_cell: Cell) -> Array[Cell]:
	var neighbors: Array[Cell] = _request_neighbors(current_cell)
	var passable: Array[Cell] = []
	for neighbor in neighbors:
		if neighbor == null:
			continue
		if neighbor != _path_goal and neighbor.is_occupied():
			continue
		passable.append(neighbor)
	return passable


func _path_heuristic(from_cell: Cell, to_cell: Cell) -> float:
	var from_pos: Vector2i = from_cell.get_pos()
	var to_pos: Vector2i = to_cell.get_pos()
	return float(abs(from_pos.x - to_pos.x) + abs(from_pos.y - to_pos.y))


func _request_neighbors(cell: Cell) -> Array[Cell]:
	var neighbors_context: Dictionary = {
		"neighbors": [],
	}
	BattleEventBus.emit_signal("cell_neighbors_requested", cell, neighbors_context)
	var raw_neighbors: Variant = neighbors_context.get("neighbors", [])
	var neighbors: Array[Cell] = []
	if raw_neighbors is Array:
		for neighbor_variant in raw_neighbors as Array:
			var neighbor: Cell = neighbor_variant as Cell
			if neighbor != null:
				neighbors.append(neighbor)
	return neighbors


func _request_units(filter_key: String) -> Array:
	var units_context: Dictionary = {
		"units": [],
	}
	BattleEventBus.emit_signal("units_requested", filter_key, units_context)
	var raw_units: Variant = units_context.get("units", [])
	return raw_units as Array if raw_units is Array else []


func _get_unit_cell(unit: UnitCard) -> Cell:
	var unit_context: Dictionary = {
		"cell": null,
	}
	BattleEventBus.emit_signal("unit_cell_requested", unit, unit_context)
	return unit_context.get("cell", null) as Cell


func _dir_from_positions(from_pos: Vector2i, to_pos: Vector2i) -> int:
	var delta: Vector2i = to_pos - from_pos
	if delta == Vector2i(0, -1):
		return 0
	if delta == Vector2i(1, 0):
		return 1
	if delta == Vector2i(0, 1):
		return 2
	if delta == Vector2i(-1, 0):
		return 3
	return -1
