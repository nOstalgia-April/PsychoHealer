class_name ChestSpawnGenerator
extends RefCounted


func generate(_spawn_kind: int, _enemy_key: String, _rng: RandomNumberGenerator) -> Dictionary:
	return {
		"n": 0,
		"e": 0,
		"s": 0,
		"w": 0,
	}
