class_name ObstacleTypeEnum
extends RefCounted

enum Type {
	ROCK,
}

const TYPE_TO_KEY := {
	Type.ROCK: "石头",
}

const KEY_TO_TYPE := {
	"石头": Type.ROCK,
}


static func is_valid(type_id: int) -> bool:
	return TYPE_TO_KEY.has(type_id)


static func to_key(type_id: int) -> String:
	return str(TYPE_TO_KEY.get(type_id, ""))


static func from_key(key: String) -> int:
	var normalized := str(key).strip_edges()
	return int(KEY_TO_TYPE.get(normalized, -1))
