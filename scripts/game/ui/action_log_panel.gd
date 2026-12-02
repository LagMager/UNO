class_name ActionLogPanel
extends PanelContainer

const EnemyProfiles = preload("res://scripts/game/enemy_profiles.gd")

@onready var enemy_label: Label = $LogMargin/LogColumn/EnemyLabel
@onready var enemy_behavior_label: Label = $LogMargin/LogColumn/EnemyBehaviorLabel
@onready var entries_label: RichTextLabel = $LogMargin/LogColumn/Entries


func render_log(encounter: RefCounted) -> void:
	var profile: Dictionary = encounter.enemy_profile()
	enemy_label.text = "Enemy cards: %d" % encounter.enemy_hand.size()
	var rounds_until_attack: int = profile["attack_interval"] - encounter.completed_rounds % profile["attack_interval"]
	enemy_behavior_label.text = "Attack: %d damage in %d round%s\nUNO: %s" % [
		encounter.next_attack_damage(),
		rounds_until_attack,
		"" if rounds_until_attack == 1 else "s",
		"action cards first" if profile["prioritize_actions"] else "first playable card"
	]
	var traits: Array[String] = []
	for power: String in profile.get("powers", []):
		traits.append(EnemyProfiles.POWERS.get(power, power))
	if int(profile.get("attack_growth", 0)) > 0:
		traits.append("Each attack +%d damage" % profile["attack_growth"])
	if profile.get("unbeatable", false):
		traits.append("Never drops below 1 HP")
	if not traits.is_empty():
		enemy_behavior_label.text += "\nPowers:\n· " + "\n· ".join(traits)
	entries_label.text = "\n\n".join(encounter.events)
