class_name SmallMonsterSpawnGenerator
extends RefCounted


func generate(_spawn_kind: int, _enemy_key: String, rng: RandomNumberGenerator) -> Dictionary:
	var local_rng: RandomNumberGenerator = rng
	if local_rng == null:
		local_rng = RandomNumberGenerator.new()
		local_rng.randomize()
	return {
		"n": local_rng.randi_range(1, 6),
		"e": local_rng.randi_range(1, 6),
		"s": local_rng.randi_range(1, 6),
		"w": local_rng.randi_range(1, 6),
	}
