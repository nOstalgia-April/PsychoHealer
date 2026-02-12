# GdUnit generated TestSuite
class_name AStarPathfinderTest
extends GdUnitTestSuite

const AStarPathfinderScript = preload("res://domain/combat/pathfinding/a_star_pathfinder.gd")


func test_find_path_routes_around_blocked_center_cell() -> void:
	var pathfinder: AStarPathfinder = AStarPathfinderScript.new()
	var blocked: Dictionary = {
		Vector2i(1, 1): true,
	}
	var start: Vector2i = Vector2i(1, 0)
	var goal: Vector2i = Vector2i(1, 2)
	var path: Array = pathfinder.find_path(
		start,
		goal,
		Callable(self, "_neighbors_with_block").bind(blocked, 3, 3),
		Callable(self, "_manhattan")
	)

	assert_that(path.is_empty()).is_false()
	assert_that(path[0]).is_equal(start)
	assert_that(path[path.size() - 1]).is_equal(goal)
	assert_that(path.has(Vector2i(1, 1))).is_false()
	assert_that(path.size()).is_equal(5)


func test_find_path_returns_empty_when_goal_unreachable() -> void:
	var pathfinder: AStarPathfinder = AStarPathfinderScript.new()
	var blocked: Dictionary = {
		Vector2i(1, 0): true,
		Vector2i(0, 1): true,
		Vector2i(2, 1): true,
		Vector2i(1, 2): true,
	}
	var start: Vector2i = Vector2i(1, 1)
	var goal: Vector2i = Vector2i(0, 0)
	var path: Array = pathfinder.find_path(
		start,
		goal,
		Callable(self, "_neighbors_with_block").bind(blocked, 3, 3),
		Callable(self, "_manhattan")
	)

	assert_that(path).is_empty()


func _neighbors_with_block(
	current: Vector2i, blocked: Dictionary, width: int, height: int
) -> Array:
	var result: Array = []
	var deltas: Array[Vector2i] = [
		Vector2i(0, -1),
		Vector2i(1, 0),
		Vector2i(0, 1),
		Vector2i(-1, 0),
	]
	for delta in deltas:
		var next: Vector2i = current + delta
		if next.x < 0 or next.y < 0:
			continue
		if next.x >= width or next.y >= height:
			continue
		if blocked.has(next):
			continue
		result.append(next)
	return result


func _manhattan(from_pos: Vector2i, to_pos: Vector2i) -> float:
	return float(abs(from_pos.x - to_pos.x) + abs(from_pos.y - to_pos.y))
