extends RefCounted

## Small playtest profiles. Keep behavior choices here instead of branching in UI.
const ORDER: Array[String] = ["standard", "aggressor", "trickster"]
## Special powers a profile can list under "powers" (Encounter resolves them).
## The text is shown in the enemy panel; reuse them for any boss.
const POWERS := {
	# with nothing to play he never draws: a Wild appears in his hand and he plays it
	"conjure_wild": "Conjures a Wild when he can't play",
	# every "steal_interval" rounds, after his play, your best card goes to his hand
	"steal_card": "Steals your best card",
	# he sees your hand: his Wilds call the color you hold least of
	"marked_cards": "Marked cards: his Wilds call your weakest color",
}
const PROFILES := {
	"standard": {
		"name": "Standard",
		"description": "Original enemy: attacks every 2 rounds and plays its first match.",
		"health": 8,
		"attack_interval": 2,
		"attack_damage": 1,
		"prioritize_actions": false,
	},
	"aggressor": {
		"name": "Aggressor",
		"description": "Pressures you with an attack every round.",
		"health": 8,
		"attack_interval": 1,
		"attack_damage": 1,
		"prioritize_actions": false,
	},
	"trickster": {
		"name": "Trickster",
		"description": "Prefers Replay and Skip when they can be played.",
		"health": 8,
		"attack_interval": 2,
		"attack_damage": 1,
		"prioritize_actions": true,
	},
	# The first rival of every run: the Devil at the cantina table. A rigged hand —
	# the player is meant to lose it (see scripts/content/devil_prologue.gd).
	# Not in ORDER: it is never part of the three-fight test.
	"diablo": {
		"name": "Lucifer",
		"description": "The house always wins: 666 HP, never drops below 1, his attack grows every round (1, 2, 3...), and he cheats: conjures Wilds, steals your best card, reads your hand.",
		"health": 666,
		"attack_interval": 1,
		"attack_damage": 1,
		"prioritize_actions": true,
		# optional keys (any profile may use them)
		"attack_growth": 1,   # extra damage added to each attack after the first
		"unbeatable": true,   # damage never takes his health below 1
		"powers": ["conjure_wild", "steal_card", "marked_cards"],
		"steal_interval": 2,  # steal_card: every 2nd round (2, 4, 6...)
	},
}


static func get_profile(id: String) -> Dictionary:
	# Preserve the Standard fallback without exposing the shared dictionary to mutation.
	return PROFILES.get(id, PROFILES["standard"]).duplicate(true)


static func is_valid(id: String) -> bool:
	if not PROFILES.has(id):
		return false
	return is_valid_profile(PROFILES[id])


static func is_valid_profile(profile: Dictionary) -> bool:
	return profile.get("name") is String \
		and profile.get("description") is String \
		and profile.get("health") is int and profile["health"] > 0 \
		and profile.get("attack_interval") is int and profile["attack_interval"] > 0 \
		and profile.get("attack_damage") is int and profile["attack_damage"] >= 0 \
		and profile.get("prioritize_actions") is bool \
		and (not profile.has("attack_growth") or (profile["attack_growth"] is int and profile["attack_growth"] >= 0)) \
		and (not profile.has("unbeatable") or profile["unbeatable"] is bool) \
		and (not profile.has("steal_interval") or (profile["steal_interval"] is int and profile["steal_interval"] > 0)) \
		and _valid_powers(profile.get("powers", []))


static func _valid_powers(powers: Variant) -> bool:
	if not powers is Array:
		return false
	for power: Variant in powers:
		if not POWERS.has(power):
			return false
	return true
