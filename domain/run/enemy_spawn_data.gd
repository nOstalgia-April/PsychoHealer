class_name EnemySpawnData
extends Resource

enum SpawnKind {
	MONSTER,
	CHEST,
	OBSTACLE,
}

const ChestTypeEnumScript = preload("res://Data/chests/chest_type_enum.gd")

@export var enemy_key: String = ""
@export var pos: Vector2i = Vector2i.ZERO
@export var spawn_kind: SpawnKind = SpawnKind.MONSTER
@export var generator_key: String = ""
@export var required_for_victory: bool = true
@export var reward_type: int = -1
@export var n: int = 0
@export var e: int = 0
@export var s: int = 0
@export var w: int = 0


func has_reward_type() -> bool:
	return ChestTypeEnumScript.is_valid(reward_type)
