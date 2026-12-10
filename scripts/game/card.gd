# Place this file at: res://scripts/game/card.gd
class_name Card
extends Resource

enum CardColor {
	RED,
	YELLOW,
	GREEN,
	BLUE,
	WILD,
	BLANK,
}

enum Kind {
	NUMBER,
	REPLAY,
	SKIP,
	WILD,
	DRAW_TWO,          # +2: the other one draws two (and pays two chips)
	WILD_DRAW_FOUR,    # Comodín +4: a Wild that makes the other one draw four
}

@export var instance_id: String = ""
@export var color: CardColor = CardColor.RED
@export var kind: Kind = Kind.NUMBER
@export var number: int = -1
@export var is_upgraded: bool = false
@export var bonus_damage: int = 0
@export var extra_actions: int = 0
@export var skips_next_uno: bool = false
## Cards the other one must draw when this lands (+2 / +4); each one also costs a chip.
@export var draw_penalty: int = 0
@export var modifier: String = "none"


func _init(p_color: CardColor = CardColor.RED, p_kind: Kind = Kind.NUMBER, p_number: int = -1) -> void:
	color = p_color
	kind = p_kind
	number = p_number if p_kind == Kind.NUMBER else -1

	if p_kind == Kind.WILD:
		color = CardColor.WILD
	elif p_kind == Kind.WILD_DRAW_FOUR:
		color = CardColor.WILD
		draw_penalty = 4
	elif p_kind == Kind.DRAW_TWO:
		draw_penalty = 2
	elif p_kind == Kind.REPLAY:
		extra_actions = 1
	elif p_kind == Kind.SKIP:
		skips_next_uno = true

	instance_id = "card_%d_%d" % [Time.get_ticks_usec(), get_instance_id()]


func get_damage() -> int:
	var base_damage: int = draw_penalty if draw_penalty > 0 else 1
	var upgrade_bonus: int = 2 if is_upgraded else 0
	return base_damage + bonus_damage + upgrade_bonus


func get_label() -> String:
	var prefix: String = "+" if is_upgraded else ""
	if kind == Kind.WILD:
		return "%sComodín" % prefix
	if kind == Kind.WILD_DRAW_FOUR:
		return "%sComodín +4" % prefix

	var color_name: String = color_to_string(color)
	match kind:
		Kind.NUMBER:
			return "%s%s %d" % [prefix, color_name, number]
		Kind.REPLAY:
			return "%sRepetir %s" % [prefix, color_name.to_lower()]
		Kind.SKIP:
			return "%sSalto %s" % [prefix, color_name.to_lower()]
		Kind.DRAW_TWO:
			return "%s+2 %s" % [prefix, color_name.to_lower()]
		_:
			return "%s%s" % [prefix, color_name]


## Wild and Wild +4: played on anything, you call the color.
func is_wild() -> bool:
	return kind == Kind.WILD or kind == Kind.WILD_DRAW_FOUR


func upgrade() -> void:
	is_upgraded = true


func clone() -> Card:
	var copy := Card.new(color, kind, number)
	copy.instance_id = instance_id
	copy.is_upgraded = is_upgraded
	copy.bonus_damage = bonus_damage
	copy.extra_actions = extra_actions
	copy.skips_next_uno = skips_next_uno
	copy.modifier = modifier
	copy.draw_penalty = draw_penalty
	return copy


static func color_to_string(c: CardColor) -> String:
	match c:
		CardColor.RED:
			return "Rojo"
		CardColor.YELLOW:
			return "Amarillo"
		CardColor.GREEN:
			return "Verde"
		CardColor.BLUE:
			return "Azul"
		CardColor.WILD:
			return "Comodín"
		CardColor.BLANK:
			return "En blanco"
		_:
			return "Desconocido"


## Stable English key for a color (texture names, lookups); never shown to the player.
static func color_key(c: CardColor) -> String:
	match c:
		CardColor.RED:
			return "red"
		CardColor.YELLOW:
			return "yellow"
		CardColor.GREEN:
			return "green"
		CardColor.BLUE:
			return "blue"
		CardColor.WILD:
			return "wild"
		CardColor.BLANK:
			return "blank"
		_:
			return "unknown"
