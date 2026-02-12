class_name RockSpawnGenerator
extends RefCounted


func generate(_spawn_kind: int, _enemy_key: String, _rng: RandomNumberGenerator) -> Dictionary:
	return {
		"n": 1,
		"e": 1,
		"s": 1,
		"w": 1,
	}
