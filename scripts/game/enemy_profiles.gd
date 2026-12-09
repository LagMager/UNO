extends RefCounted

## Small playtest profiles. Keep behavior choices here instead of branching in UI.
const ORDER: Array[String] = ["standard", "aggressor", "trickster"]
## Special powers a profile can list under "powers" (Encounter resolves them).
## The text is shown in the enemy panel; reuse them for any boss.
const POWERS := {
	# with nothing to play he never draws: a Wild appears in his hand and he plays it
	"conjure_wild": "Saca un Comodín de la nada cuando no puede jugar",
	# every "steal_interval" rounds, after his play, your best card goes to his hand
	"steal_card": "Te roba tu mejor carta",
	# he sees your hand: his Wilds call the color you hold least of
	"marked_cards": "Cartas marcadas: sus Comodines piden tu color más flojo",
	# with conjure_wild: what he pulls out of nowhere is a Wild +4 (you draw four, four chips)
	"conjure_four": "Lo que saca de la nada es un Comodín +4",
}
const PROFILES := {
	"standard": {
		"name": "Estándar",
		"description": "El rival de siempre: ataca cada 2 rondas y juega la primera que le sirve.",
		"health": 8,
		"attack_interval": 2,
		"attack_damage": 1,
		"prioritize_actions": false,
	},
	"aggressor": {
		"name": "Agresor",
		"description": "Te aprieta con un ataque cada ronda.",
		"health": 8,
		"attack_interval": 1,
		"attack_damage": 1,
		"prioritize_actions": false,
	},
	"trickster": {
		"name": "Tramposo",
		"description": "Prefiere Repetir y Salto cuando puede jugarlos.",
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
		"description": "666 almas en fichas, nunca baja de 1, y hace trampa: cuando no puede jugar saca un Comodín +4 de la nada, te roba tu mejor carta, te lee la mano. Se apuesta: cada carta tirada pone una ficha en el bote y quien haga comer al otro se lo lleva. Comer cartas le cuesta almas de su torre, que vuelven a ti.",
		"health": 666,
		"attack_interval": 1,
		"attack_damage": 1,
		"prioritize_actions": true,
		# optional keys (any profile may use them)
		"attack_growth": 1,   # extra damage added to each attack after the first
		"unbeatable": true,   # damage never takes his health below 1
		"powers": ["conjure_wild", "conjure_four", "steal_card", "marked_cards"],
		"steal_interval": 2,  # steal_card: every 2nd round (2, 4, 6...)
		"penalty_bonus": 2,   # each +2/+4 of his costs this many chips more (his cards weigh more)
		"hurt_by_eating": true,   # a card you throw does not hurt him: only the cards he eats (+2/+4) and your Golpe total
		"soul_back": true,        # every chip you take off his tower comes back to you (heals, up to what he lent you)
		"starve_wilds_after": 6,  # from this round on no Wild comes to your hand (the prologue is there to be lost)
		"rush_after": 9,          # from this round on he pulls a +4 out of nowhere every round (it never drags on)
		"pot_bets": true,         # every card thrown is a chip in the pot; who makes the other eat takes it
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
