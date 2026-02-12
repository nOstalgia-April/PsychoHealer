class_name BattleRoomData
extends Resource

@export var room_id: String = ""
@export var board_size: Vector2i = Vector2i(3, 3)
@export var template_path: String = ""
@export var blocked_cells: Array[Vector2i] = []
@export var enemy_spawns: Array[EnemySpawnData] = []
@export var reward_target_types: Array[int] = []
