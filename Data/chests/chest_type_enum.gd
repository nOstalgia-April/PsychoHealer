class_name ChestTypeEnum
extends RefCounted

enum Type {
	UPGRADE,
	GROW,
	EXTENT,
}

const TYPE_TO_KEY := {
	Type.UPGRADE: "Upgrade",
	Type.GROW: "Grow",
	Type.EXTENT: "Extent",
}

const KEY_TO_TYPE := {
	"Upgrade": Type.UPGRADE,
	"Grow": Type.GROW,
	"Extent": Type.EXTENT,
}


static func is_valid(type_id: int) -> bool:
	return TYPE_TO_KEY.has(type_id)


static func to_key(type_id: int) -> String:
	return str(TYPE_TO_KEY.get(type_id, ""))


static func from_key(key: String) -> int:
	var normalized := str(key).strip_edges()
	return int(KEY_TO_TYPE.get(normalized, -1))
