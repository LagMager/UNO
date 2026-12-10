class_name ActionLogPanel
extends PanelContainer

const EnemyProfiles = preload("res://scripts/game/enemy_profiles.gd")

@onready var enemy_label: Label = $LogMargin/LogColumn/EnemyLabel
@onready var enemy_behavior_label: Label = $LogMargin/LogColumn/EnemyBehaviorLabel
@onready var entries_label: RichTextLabel = $LogMargin/LogColumn/Entries


func render_log(encounter: RefCounted) -> void:
	var profile: Dictionary = encounter.enemy_profile()
	enemy_label.text = "Cartas del rival: %d" % encounter.enemy_hand.size()
	var rounds_until_attack: int = profile["attack_interval"] - encounter.completed_rounds % profile["attack_interval"]
	enemy_behavior_label.text = "Ataque: %d de daño en %d ronda%s\nUNO: %s" % [
		encounter.next_attack_damage(),
		rounds_until_attack,
		"" if rounds_until_attack == 1 else "s",
		"cartas de acción primero" if profile["prioritize_actions"] else "la primera que pueda jugar"
	]
	var traits: Array[String] = []
	for power: String in profile.get("powers", []):
		traits.append(EnemyProfiles.POWERS.get(power, power))
	if int(profile.get("attack_growth", 0)) > 0:
		traits.append("Cada ataque +%d de daño" % profile["attack_growth"])
	if profile.get("unbeatable", false):
		traits.append("Nunca baja de 1 de vida")
	if not traits.is_empty():
		enemy_behavior_label.text += "\nPoderes:\n· " + "\n· ".join(traits)
	entries_label.text = "\n\n".join(encounter.events)
