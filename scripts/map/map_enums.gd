class_name MapEnums
extends RefCounted

## Shared enumerations and helpers for the roguelike map system.

enum NodeType {
	ENCOUNTER,
	DECISION,
	SHOP,
	SAFE_ROOM,
	ELITE,
	BOSS,
}


static func node_type_to_string(node_type: NodeType) -> String:
	match node_type:
		NodeType.ENCOUNTER:
			return "Duelo"
		NodeType.DECISION:
			return "Decisión"
		NodeType.SHOP:
			return "Tienda"
		NodeType.SAFE_ROOM:
			return "Descanso"
		NodeType.ELITE:
			return "Élite"
		NodeType.BOSS:
			return "Jefe"
		_:
			return "Desconocido"


static func node_type_from_string(label: String) -> NodeType:
	match label.strip_edges().to_lower():
		"encounter", "duelo":
			return NodeType.ENCOUNTER
		"decision", "event", "decisión":
			return NodeType.DECISION
		"shop", "tienda":
			return NodeType.SHOP
		"safe_room", "safe room", "rest", "rest_site", "descanso":
			return NodeType.SAFE_ROOM
		"elite", "élite":
			return NodeType.ELITE
		"boss", "jefe":
			return NodeType.BOSS
		_:
			return NodeType.ENCOUNTER
