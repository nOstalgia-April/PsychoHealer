class_name AStarPathfinder
extends RefCounted

const INF := 1_000_000_000.0


func find_path(
	start: Variant, goal: Variant, neighbors_fn: Callable, heuristic_fn: Callable
) -> Array:
	if start == null or goal == null:
		return []
	if !neighbors_fn.is_valid() or !heuristic_fn.is_valid():
		return []
	if start == goal:
		return [start]

	var open_set: Array = [start]
	var came_from: Dictionary = {}
	var g_score: Dictionary = {start: 0.0}
	var f_score: Dictionary = {start: float(heuristic_fn.call(start, goal))}

	while !open_set.is_empty():
		var current: Variant = _pop_lowest_f(open_set, f_score)
		if current == goal:
			return _reconstruct_path(came_from, current)

		var neighbors_variant: Variant = neighbors_fn.call(current)
		if !(neighbors_variant is Array):
			continue
		var neighbors: Array = neighbors_variant as Array
		for neighbor in neighbors:
			if neighbor == null:
				continue
			var tentative_g: float = float(g_score.get(current, INF)) + 1.0
			var known_g: float = float(g_score.get(neighbor, INF))
			if tentative_g >= known_g:
				continue
			came_from[neighbor] = current
			g_score[neighbor] = tentative_g
			f_score[neighbor] = tentative_g + float(heuristic_fn.call(neighbor, goal))
			if !open_set.has(neighbor):
				open_set.append(neighbor)

	return []


func _pop_lowest_f(open_set: Array, f_score: Dictionary) -> Variant:
	var best_index: int = 0
	var best_node: Variant = open_set[0]
	var best_score: float = float(f_score.get(best_node, INF))
	for i in range(1, open_set.size()):
		var node: Variant = open_set[i]
		var score: float = float(f_score.get(node, INF))
		if score < best_score:
			best_score = score
			best_index = i
			best_node = node
	open_set.remove_at(best_index)
	return best_node


func _reconstruct_path(came_from: Dictionary, current: Variant) -> Array:
	var path: Array = [current]
	var cursor: Variant = current
	while came_from.has(cursor):
		cursor = came_from[cursor]
		path.push_front(cursor)
	return path
