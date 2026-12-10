extends RefCounted

## A single experimental combat encounter. Values here are playtest parameters.

const EnemyAI = preload("res://scripts/game/enemy_ai.gd")
const EnemyProfiles = preload("res://scripts/game/enemy_profiles.gd")
const EnemyState = preload("res://scripts/game/enemy_state.gd")
const PlayerDeck = preload("res://scripts/game/player_deck.gd")
const EncounterDataScript = preload("res://scripts/content/encounter_data.gd")

const COLORS: Array[Card.CardColor] = CardSystem.STANDARD_COLORS
const STARTING_HEALTH := 20
const STARTING_HAND_SIZE := 5
const ALL_OUT_DAMAGE := 3
const MAX_REPLAY_CHAIN := 8
const PHASE_PLAYER := "player"
const PHASE_ENEMY := "enemy"
const PHASE_FINISHED := "finished"

var draw_pile: Array[Card] = []
var discard_pile: Array[Card] = []
var player_hand: Array[Card] = []
var player_deck: PlayerDeck
var _enemy_state: EnemyState
var enemy_hand: Array[Card]:
	get: return _enemy_state.hand
	set(value): _enemy_state.hand = value
var active_color: Card.CardColor = Card.CardColor.RED
var player_health := STARTING_HEALTH
var enemy_health: int:
	get: return _enemy_state.health
	set(value): _enemy_state.health = value
var completed_rounds := 0
var phase: String = PHASE_PLAYER
var result := ""
var events: Array[String] = []
var enemy_id: String:
	get: return _enemy_state.id
	set(value): _enemy_state.id = value

## Powers the enemy used since the player's last action, in order:
## {"power": id, "card": Card}. The table reads it to show them.
## A +2/+4 landing is logged here too: {"power": "penalty", "card": Card, "target": "player"|"enemy",
## "drawn": [Card...], "damage": int} (the cards it made them draw and the chips it cost).
var powers_used: Array[Dictionary] = []

var _player_actions := 1
var _skip_enemy_uno := false
var _skip_player_turn := false
var _profile_override: Dictionary = {}
## The fresh hand you were dealt after emptying yours this action (the table deals it in).
var player_fresh: Array[Card] = []
## Chips that came back to you this action off his tower ("soul_back"): the table needs it
## apart from the damage (your chips went down AND up in the same round).
var player_healed := 0
## Your chips when the duel began (what he lent you): "soul_back" heals up to it, not past.
var _start_health := STARTING_HEALTH

## THE BET (profile "pot_bets", the Devil's table): every card thrown puts one chip of the one who
## threw it in the pot in the middle (he matches you card for card). Whoever makes the other eat
## (a +2/+4, a lost ¡UNO!) or empties their hand takes the whole pot. Nobody bets their last chip.
var pot_player := 0
var pot_enemy := 0
## This action, for the table: the chips you bet, the pot you won, and which cards put a chip in
## (card instance id -> "player"/"enemy"). A "penalty" entry in powers_used carries "pot": what
## it won; player_allout_pot / enemy_allout_pot what a Golpe total won.
var player_bets := 0
var player_pot_won := 0
var bets_on: Dictionary = {}
var player_allout_pot := 0
var enemy_allout_pot := 0
## Your streak (racha): rounds in a row you played a card instead of drawing. Every card he eats
## from you costs him one more soul per step of it (capped): playing on and on keeps paying more.
var streak := 0
const STREAK_CAP := 5
## The combo your last card made ("" none): "number" (same number, another color: you turned the
## table) or "chain" (a second card in the same turn). A combo is one more step of streak.
var last_combo := ""
var _plays_this_turn := 0

## Objects you bring to the table (the debug duel, for now). Each one only helps you:
##  "herradura" (passive): the first +2/+4 he throws at you bounces off (no cards, no chips).
##  "espejo" (active, once): armed on your turn, his next +2/+4 goes back to him: he eats it.
##  "bala" (ulti): spends a streak of BULLET_COST or more: he eats BULLET_HIT now, your turn goes on.
const ITEM_IDS: Array[String] = ["herradura", "espejo", "bala"]
## Every object's kind: the inventory holds one of each (the keys stay two: Q active, E ulti).
const ITEM_KINDS := {"herradura": "pasiva", "espejo": "activa", "bala": "ulti"}
## The inventory holds this many: no more (choosing what to carry is part of it).
const INVENTORY_SLOTS := 3
const BULLET_COST := 4
const BULLET_HIT := 3
var items: Array[String] = []
var items_spent: Dictionary = {}
var mirror_armed := false
## The bullet just fired: the cards he took and the chips that came back to you (for the table).
var bullet_drawn: Array[Card] = []
var bullet_back := 0


func _init() -> void:
	_enemy_state = EnemyState.new("standard", STARTING_HEALTH)
	player_deck = PlayerDeck.new()
	new_game()


func start_encounter(id: String, starting_player_health: int = STARTING_HEALTH) -> bool:
	if not EnemyProfiles.is_valid(id):
		return false
	_profile_override.clear()
	enemy_id = id
	new_game(starting_player_health)
	return true


func start_encounter_from_data(encounter_data: EncounterDataScript, starting_player_health: int = STARTING_HEALTH) -> bool:
	if encounter_data == null or not encounter_data.is_valid():
		return false
	enemy_id = encounter_data.enemy_profile_id
	_profile_override = encounter_data.resolve_enemy_profile()
	new_game(starting_player_health)
	return true


func enemy_profile() -> Dictionary:
	if not _profile_override.is_empty() and _profile_override.get("id", enemy_id) == enemy_id:
		return _profile_override.duplicate(true)
	return EnemyProfiles.get_profile(enemy_id)


func new_game(starting_player_health: int = STARTING_HEALTH) -> void:
	draw_pile.clear()
	discard_pile.clear()
	player_hand.clear()
	enemy_hand.clear()
	events.clear()
	player_health = clampi(starting_player_health, 1, STARTING_HEALTH)
	_start_health = player_health
	player_healed = 0
	pot_player = 0
	pot_enemy = 0
	streak = 0
	last_combo = ""
	_plays_this_turn = 0
	items_spent.clear()
	mirror_armed = false
	bullet_drawn.clear()
	bullet_back = 0
	_new_action()
	enemy_health = enemy_profile()["health"]
	completed_rounds = 0
	phase = PHASE_PLAYER
	result = ""
	_player_actions = 1
	_skip_enemy_uno = false
	_skip_player_turn = false
	powers_used.clear()

	draw_pile = player_deck.make_draw_pile()
	draw_pile.shuffle()
	_draw_to(player_hand, STARTING_HAND_SIZE)
	_draw_to(enemy_hand, STARTING_HAND_SIZE)

	# Start on a number so the first matching decision is easy to read.
	for index: int in range(draw_pile.size()):
		if draw_pile[index].kind == Card.Kind.NUMBER:
			var starter: Card = draw_pile[index]
			draw_pile.remove_at(index)
			discard_pile.append(starter)
			active_color = starter.color
			break
	_log("Empieza el duelo contra %s. Juega una carta que sirva o roba una." % enemy_profile()["name"])


func top_card() -> Card:
	return discard_pile.back() if not discard_pile.is_empty() else null


func card_label(card: Card) -> String:
	return card.get_label() if card != null else ""


func active_color_name() -> String:
	return Card.color_to_string(active_color)


func can_play(card: Card) -> bool:
	if card == null:
		return false
	return CardSystem.can_play_card(card, top_card(), active_color)


func play_player_card(index: int, wild_color: Card.CardColor = Card.CardColor.WILD) -> bool:
	if phase != PHASE_PLAYER or index < 0 or index >= player_hand.size():
		return false
	var card: Card = player_hand[index]
	if not can_play(card):
		return false
	if card.is_wild() and not COLORS.has(wild_color):
		return false
	if not card.is_wild() and wild_color != Card.CardColor.WILD:
		return false

	powers_used.clear()
	player_fresh.clear()
	player_healed = 0
	_new_action()
	last_drawn = null
	_just_drawn = null
	_turn_start_hand = player_hand.duplicate()
	player_hand.remove_at(index)
	var before_top := top_card()
	last_combo = ""
	if _plays_this_turn > 0:
		last_combo = "chain"
	elif card.kind == Card.Kind.NUMBER and before_top != null and before_top.kind == Card.Kind.NUMBER 			and before_top.number == card.number and before_top.color != card.color:
		last_combo = "number"
	_plays_this_turn += 1
	_play_to_discard(card, wild_color)
	_bet("player", card)
	streak += 2 if last_combo != "" else 1
	var damage: int = card.get_damage()
	if enemy_profile().get("hurt_by_eating", false):
		damage = card.draw_penalty            # (only what he eats hurts him)
	var bonus := streak_bonus() if card.draw_penalty > 0 else 0
	damage += bonus
	var wild_suffix: String = " (%s)" % Card.color_to_string(wild_color) if card.is_wild() else ""
	_log("Jugaste %s%s. El rival recibe %d de daño." % [card_label(card), wild_suffix, damage])
	_damage_enemy(damage)
	if _check_outcome():
		return true
	if card.draw_penalty > 0:
		# (the damage is already in get_damage: he only draws)
		var had := enemy_hand.size()
		_draw_to(enemy_hand, card.draw_penalty)
		powers_used.append({"power": "penalty", "card": card, "target": "enemy", "drawn": enemy_hand.slice(had), "damage": 0, "bonus": bonus, "pot": _take_pot("player")})
		_log("El rival roba %d." % card.draw_penalty)

	if card.skips_next_uno:
		_skip_enemy_uno = true
		_log("El rival se queda sin acción UNO esta ronda.")
	if card.extra_actions > 0:
		_player_actions += card.extra_actions
		_log("Repetir te da otra jugada.")

	if player_hand.is_empty():
		_log("Te quedaste sin cartas: el Ataque total hace %d de daño." % ALL_OUT_DAMAGE)
		player_allout_pot = _take_pot("player")
		_damage_enemy(ALL_OUT_DAMAGE)
		if _check_outcome():
			return true
		_draw_to(player_hand, STARTING_HAND_SIZE)
		player_fresh.assign(player_hand)
		_log("Recibes una mano nueva de %d cartas." % player_hand.size())

	_player_actions -= 1
	if _player_actions <= 0:
		_complete_round()
	return true


## The card the player just drew this turn: he never steals that one (you have not even
## had it in your hand yet; it read as "he took a card I never saw").
var _just_drawn: Card = null
## The card the player drew this turn, for the table to show it arriving (the steal clears
## _just_drawn mid-round; this one stays until the next player action).
var last_drawn: Card = null
## The cards you held when your turn began: the only ones he can steal (not one drawn, dealt or
## handed to you this turn: "he took a card I never had / never saw").
var _turn_start_hand: Array = []


func draw_player_card() -> bool:
	if phase != PHASE_PLAYER:
		return false
	powers_used.clear()
	player_fresh.clear()
	player_healed = 0
	_new_action()
	_turn_start_hand = player_hand.duplicate()
	streak = 0
	last_combo = ""
	var had := player_hand.size()
	if _draw_to(player_hand, 1) == 0:
		_log("No queda carta para robar; se acaba tu turno.")
	else:
		_log("Robaste una carta y pasaste.")
	_just_drawn = player_hand[had] if player_hand.size() > had else null
	last_drawn = _just_drawn
	_player_actions = 0
	_complete_round()
	return true


## One trick a round at most (a conjured card, reading your hand, a steal): all at once was
## too much to follow. A steal that falls on a round with another trick waits for the next one.
var _tricked := false
var _steal_due := false


func _complete_round() -> void:
	# Public player actions are rejected until the entire enemy sequence resolves.
	phase = PHASE_ENEMY
	_tricked = false
	while phase != PHASE_FINISHED:
		if _skip_enemy_uno:
			_log("El rival pierde su acción UNO.")
			_skip_enemy_uno = false
		else:
			_enemy_uno_action()
		if phase == PHASE_FINISHED:
			return

		completed_rounds += 1
		_try_steal()
		# (no timed attack any more: he only hurts you with a reason, a +2/+4 or his Golpe total)

		_player_actions = 1
		_plays_this_turn = 0
		if _skip_player_turn:
			_skip_player_turn = false
			_log("Perdiste tu acción UNO.")
			continue
		phase = PHASE_PLAYER
		return


func _enemy_uno_action() -> void:
	var actions := 1
	var played := 0
	while actions > 0 and played < MAX_REPLAY_CHAIN and phase != PHASE_FINISHED:
		var playable_index: int = EnemyAI.choose_card(enemy_hand, can_play, enemy_profile()["prioritize_actions"])
		if playable_index < -1 or playable_index >= enemy_hand.size():
			push_error("Enemy AI selected an invalid card index.")
			return
		if played == 0 and rushing() and has_power("conjure_wild") and not _tricked:
			playable_index = -1      # (bored of the game: he pulls his +4 even with a card to play)
		if playable_index == -1 and has_power("conjure_wild") and not _tricked:
			# the Devil's conjured card is a +4: he can't play, so it costs you
			var conjured := Card.new(Card.CardColor.WILD, Card.Kind.WILD_DRAW_FOUR if has_power("conjure_four") else Card.Kind.WILD)
			enemy_hand.append(conjured)
			playable_index = enemy_hand.size() - 1
			powers_used.append({"power": "conjure_wild", "card": conjured})
			_tricked = true
			_log("%s saca un Comodín de la nada." % enemy_profile()["name"])
		if playable_index == -1:
			if _draw_to(enemy_hand, 1) > 0:
				_log("El rival robó una carta.")
			else:
				_log("El rival no pudo robar.")
			return
		if not can_play(enemy_hand[playable_index]):
			push_error("Enemy AI selected a card that cannot be played.")
			return

		var card: Card = enemy_hand[playable_index]
		var chosen_color: Card.CardColor = Card.CardColor.WILD
		if card.is_wild():
			var remaining_hand: Array[Card] = enemy_hand.duplicate()
			remaining_hand.remove_at(playable_index)
			chosen_color = EnemyAI.choose_wild_color(remaining_hand)
			if has_power("marked_cards") and not _tricked:
				chosen_color = _weakest_player_color()
				powers_used.append({"power": "marked_cards", "card": card, "color": chosen_color, "held": _count_color(player_hand, chosen_color)})
				_tricked = true
				_log("%s te lee la mano y pide %s." % [enemy_profile()["name"], Card.color_to_string(chosen_color)])
			if not COLORS.has(chosen_color):
				push_error("Enemy AI selected an invalid Wild color.")
				return
		enemy_hand.remove_at(playable_index)
		_play_to_discard(card, chosen_color)
		_bet("enemy", card)
		var wild_suffix: String = " (%s)" % Card.color_to_string(chosen_color) if card.is_wild() else ""
		_log("El rival jugó %s%s." % [card_label(card), wild_suffix])
		if card.draw_penalty > 0 and mirror_armed:
			# your pocket mirror: it goes back at him, he eats it (and loses the souls)
			mirror_armed = false
			items_spent["espejo"] = true
			var had_e := enemy_hand.size()
			_draw_to(enemy_hand, card.draw_penalty)
			var healed_was := player_healed
			_damage_enemy(card.draw_penalty)
			powers_used.append({"power": "penalty", "card": card, "target": "enemy", "drawn": enemy_hand.slice(had_e), "damage": 0, "bonus": 0, "pot": _take_pot("player"), "item": "espejo", "back": player_healed - healed_was})
			_log("Tu espejo le devuelve el %s: roba %d." % [card_label(card), card.draw_penalty])
			if _check_outcome():
				return
		elif card.draw_penalty > 0 and item_ready("herradura"):
			# the horseshoe: his first +N on you bounces off (no cards, no chips)
			items_spent["herradura"] = true
			powers_used.append({"power": "penalty", "card": card, "target": "player", "drawn": [], "damage": 0, "pot": 0, "item": "herradura"})
			_log("La herradura te salva del %s." % card_label(card))
		elif card.draw_penalty > 0:
			# you draw them, and every card costs you a chip of your soul
			var had := player_hand.size()
			_draw_to(player_hand, card.draw_penalty)
			var hurt: int = card.draw_penalty + int(enemy_profile().get("penalty_bonus", 0))
			player_health -= hurt
			powers_used.append({"power": "penalty", "card": card, "target": "player", "drawn": player_hand.slice(had), "damage": hurt, "pot": _take_pot("enemy")})
			_log("Robas %d y pierdes %d %s." % [card.draw_penalty, hurt, "ficha" if hurt == 1 else "fichas"])
			if _check_outcome():
				return
		actions -= 1
		played += 1
		actions += card.extra_actions
		if card.skips_next_uno:
			_skip_player_turn = true
			_log("Vas a perder tu próxima acción UNO.")

		if enemy_hand.is_empty():
			enemy_allout_pot += _take_pot("enemy")
			player_health -= ALL_OUT_DAMAGE
			_log("Ataque total del rival: %d de daño." % ALL_OUT_DAMAGE)
			if _check_outcome():
				return
			_draw_to(enemy_hand, STARTING_HAND_SIZE)
			_log("El rival recibe una mano nueva.")
	if actions > 0 and played >= MAX_REPLAY_CHAIN:
		_log("La cadena de Repetir del rival se corta tras %d cartas." % MAX_REPLAY_CHAIN)


## Damage of the next scheduled attack. Profiles with "attack_growth" hit harder
## each time (the Devil: 1, 2, 3...); attacks already made = rounds / interval.
func current_attack_damage() -> int:
	return attack_damage_for_round(completed_rounds)


## The attack that lands at the end of round_number (a multiple of the interval).
func attack_damage_for_round(round_number: int) -> int:
	var profile: Dictionary = enemy_profile()
	var interval: int = profile["attack_interval"]
	var done: int = maxi(ceili(float(round_number) / interval) - 1, 0)
	return int(profile["attack_damage"]) + int(profile.get("attack_growth", 0)) * done


## What his next attack will deal (for the enemy panel).
func next_attack_damage() -> int:
	var interval: int = enemy_profile()["attack_interval"]
	return attack_damage_for_round((completed_rounds / interval + 1) * interval)


## The ¡UNO! duel: whenever a hand is down to one card, both race to call it; the slower one
## eats two. Played at the table (a reflex test); the encounter only says when one is due and
## settles it. Each time a hand gets down to one card there is one duel.
const UNO_DRAW := 2
var _uno_done := {"player": false, "enemy": false}


## "player", "enemy" or "": a hand at one card that has not had its duel yet.
func uno_due() -> String:
	if phase == PHASE_FINISHED:
		return ""
	if player_hand.size() != 1:
		_uno_done["player"] = false
	if enemy_hand.size() != 1:
		_uno_done["enemy"] = false
	if player_hand.size() == 1 and not _uno_done["player"]:
		return "player"
	if enemy_hand.size() == 1 and not _uno_done["enemy"]:
		return "enemy"
	return ""


## The duel over `who`'s last card: pure reflex, and somebody always pays. `player_first` the
## player called it first, `false_start` the player called before the signal. The first to call
## wins, whoever's card it is: the other eats UNO_DRAW (each card eaten, one of their chips,
## same as a +2) and the winner takes the pot. Returns {"loser", "drawn", "hurt", "healed", "pot"}.
func resolve_uno(who: String, player_first: bool, false_start: bool) -> Dictionary:
	_uno_done[who] = true
	var loser := "player" if false_start or not player_first else "enemy"
	var drawn: Array[Card] = []
	var hurt := 0
	var healed := 0
	if loser == "player":
		var had := player_hand.size()
		_draw_to(player_hand, UNO_DRAW)
		drawn.assign(player_hand.slice(had))
		hurt = drawn.size()
		player_health -= hurt
		_log("UNO: robas %d y pierdes %d." % [drawn.size(), hurt])
	else:
		var had_e := enemy_hand.size()
		_draw_to(enemy_hand, UNO_DRAW)
		drawn.assign(enemy_hand.slice(had_e))
		_log("UNO: el rival roba %d." % drawn.size())
		if not drawn.is_empty():
			var h0 := player_healed
			_damage_enemy(drawn.size())
			healed = player_healed - h0
	var pot := _take_pot("enemy" if loser == "player" else "player")
	_check_outcome()
	return {"loser": loser, "drawn": drawn, "hurt": hurt, "healed": healed, "pot": pot}


func has_power(power: String) -> bool:
	return (enemy_profile().get("powers", []) as Array).has(power)


## steal_card: every steal_interval rounds he takes the player's best card
## (Wild, then Replay/Skip, then the highest number). Never the last one.
func _try_steal() -> void:
	if not has_power("steal_card") or player_hand.size() < 2:
		return
	var interval: int = enemy_profile().get("steal_interval", 2)
	if completed_rounds % interval == 0:
		_steal_due = true
	if not _steal_due:
		return
	if _tricked:
		return              # (he already pulled something this round: it waits)
	var best := -1
	for index: int in range(player_hand.size()):
		if player_hand[index] == _just_drawn or not _turn_start_hand.has(player_hand[index]):
			continue
		if best < 0 or _steal_value(player_hand[index]) > _steal_value(player_hand[best]):
			best = index
	_just_drawn = null
	if best < 0:
		return
	_steal_due = false
	_tricked = true
	var stolen: Card = player_hand[best]
	player_hand.remove_at(best)
	enemy_hand.append(stolen)
	powers_used.append({"power": "steal_card", "card": stolen})
	_log("%s te roba tu %s." % [enemy_profile()["name"], card_label(stolen)])


func _steal_value(card: Card) -> int:
	match card.kind:
		Card.Kind.WILD_DRAW_FOUR:
			return 120
		Card.Kind.WILD:
			return 100
		Card.Kind.DRAW_TWO:
			return 70
		Card.Kind.REPLAY, Card.Kind.SKIP:
			return 50
	return card.number


static func _count_color(hand: Array[Card], color: Card.CardColor) -> int:
	var n := 0
	for card: Card in hand:
		if card.color == color:
			n += 1
	return n


## marked_cards: the standard color the player holds least of.
func _weakest_player_color() -> Card.CardColor:
	var best: Card.CardColor = COLORS[0]
	var best_count := 999999
	for color: Card.CardColor in COLORS:
		var count := 0
		for card: Card in player_hand:
			if card.color == color:
				count += 1
		if count < best_count:
			best_count = count
			best = color
	return best


## "unbeatable" profiles (the Devil) never drop below 1 HP: the hand is rigged.
func _damage_enemy(amount: int) -> void:
	if amount <= 0:
		return
	enemy_health -= amount
	if enemy_profile().get("unbeatable", false):
		enemy_health = maxi(enemy_health, 1)
	if enemy_profile().get("soul_back", false):
		# the chips you knock off his tower are yours: they come back to your stacks
		var room := maxi(_start_health - player_health, 0)
		if enemy_profile().get("pot_bets", false):
			room = amount        # (at his table his souls are yours to win: no ceiling)
		var back := clampi(amount, 0, room)
		if back > 0:
			player_health += back
			player_healed += back
			_log("Recuperas %d %s de tu alma." % [back, "ficha" if back == 1 else "fichas"])


func _new_action() -> void:
	player_bets = 0
	player_pot_won = 0
	bets_on.clear()
	player_allout_pot = 0
	enemy_allout_pot = 0


## The card just thrown by `who` puts one of their chips in the pot (the Devil's table).
func _bet(who: String, card: Card) -> void:
	if not enemy_profile().get("pot_bets", false):
		return
	if who == "player":
		if player_health <= 1:
			return
		player_health -= 1
		pot_player += 1
		player_bets += 1
	else:
		if enemy_health <= 1:
			return
		enemy_health -= 1
		pot_enemy += 1
	bets_on[card.get_instance_id()] = who


## `who` takes the whole pot. Returns how many chips it was.
func _take_pot(who: String) -> int:
	var amount := pot_player + pot_enemy
	if amount <= 0:
		return 0
	pot_player = 0
	pot_enemy = 0
	if who == "player":
		player_health += amount
		player_pot_won += amount
		_log("Te llevas el bote: %d fichas." % amount)
	else:
		enemy_health += amount
		_log("Se lleva el bote: %d fichas." % amount)
	return amount


func pot_total() -> int:
	return pot_player + pot_enemy


## The prologue does not drag on forever: from round "rush_after" on he is done playing and
## pulls a +4 out of nowhere every round (your chips run out in a few rounds).
func rushing(round_number: int = -1) -> bool:
	var after: int = enemy_profile().get("rush_after", -1)
	if round_number < 0:
		round_number = completed_rounds
	return after >= 0 and round_number >= after


## Rounds left before he starts rushing (-1: he never does).
func rounds_to_rush() -> int:
	var after: int = enemy_profile().get("rush_after", -1)
	if after < 0:
		return -1
	return maxi(after - completed_rounds, 0)


## The objects of this duel (unknown ids are dropped).
func give_items(list: Array) -> void:
	items.clear()
	for id: Variant in list:
		var kind: String = ITEM_KINDS.get(str(id), "")
		if kind == "" or items.size() >= INVENTORY_SLOTS:
			continue
		if items.any(func(have: String) -> bool: return ITEM_KINDS.get(have, "") == kind):
			continue
		items.append(str(id))
	items_spent.clear()
	mirror_armed = false


## Can `id` do its thing now (the horseshoe: is it still waiting for his +N).
func item_ready(id: String) -> bool:
	if not items.has(id) or items_spent.get(id, false):
		return false
	match id:
		"espejo":
			return not mirror_armed
		"bala":
			return streak >= BULLET_COST
	return true


## Your turn: the mirror goes up (it waits for his next +2/+4). Does not end the turn.
func arm_mirror() -> bool:
	if phase != PHASE_PLAYER or not item_ready("espejo"):
		return false
	mirror_armed = true
	_log("Sacas el espejo: su próximo +2/+4 le vuelve.")
	return true


## Your turn: the silver bullet. He eats BULLET_HIT (cards and souls), your streak is spent,
## your turn goes on.
func fire_bullet() -> bool:
	if phase != PHASE_PLAYER or not item_ready("bala"):
		return false
	streak = 0
	last_combo = ""
	var had := enemy_hand.size()
	_draw_to(enemy_hand, BULLET_HIT)
	bullet_drawn.assign(enemy_hand.slice(had))
	var healed_was := player_healed
	_damage_enemy(BULLET_HIT)
	bullet_back = player_healed - healed_was
	_log("Bala de plata: el rival roba %d." % BULLET_HIT)
	_check_outcome()
	return true


## What one of your objects says of his next +N ("" none): it bounces, or it goes back to him.
func _shield_note() -> String:
	if mirror_armed:
		return "g:Espejo: se lo come él"
	if item_ready("herradura"):
		return "g:Herradura: lo esquivas"
	return ""


## What your streak adds to each card he eats now.
func streak_bonus() -> int:
	return clampi(streak - 1, 0, STREAK_CAP)


## What one of his +N costs you.
func penalty_cost(card: Card) -> int:
	return card.draw_penalty + int(enemy_profile().get("penalty_bonus", 0))


## The steal that falls on the coming round (his turn after yours), or null: the card of
## `hand` he would take (never one you are about to play: pass it as `playing`).
func steal_target(playing: Card = null) -> Card:
	if not has_power("steal_card") or player_hand.size() < 2:
		return null
	var interval: int = enemy_profile().get("steal_interval", 2)
	if not _steal_due and (completed_rounds + 1) % interval != 0:
		return null
	var best: Card = null
	for card: Card in player_hand:
		if card == playing:
			continue
		if best == null or _steal_value(card) > _steal_value(best):
			best = card
	return best


## What he is about to do, said plainly before you choose (lines, most pressing first). Every
## line here and in the previews starts with its tone: "g:" good for you, "b:" bad, "n:" neither.
func rival_intent() -> Array[String]:
	var out: Array[String] = []
	if phase != PHASE_PLAYER:
		return out
	if rushing(completed_rounds + 1) and has_power("conjure_wild"):
		out.append("b:Saca un +4 cada ronda")
	elif rounds_to_rush() > 0 and rounds_to_rush() <= 3:
		out.append("b:Se cansa en %d" % rounds_to_rush())
	var target := steal_target()
	if target != null:
		out.append("b:Te roba: %s" % card_label(target))
	if enemy_hand.size() == 1:
		out.append("n:Le queda 1")
	if mirror_armed:
		out.append("g:Espejo listo")
	return out


## What playing `card` now does, before you do it (empty if it can't be played): what you win,
## what you risk, and how he can answer.
func preview_play(card: Card) -> Array[String]:
	var out: Array[String] = []
	if phase != PHASE_PLAYER or card == null or not can_play(card):
		return out
	var profile := enemy_profile()
	var top := top_card()
	var combo := _plays_this_turn > 0 or (card.kind == Card.Kind.NUMBER and top != null and top.kind == Card.Kind.NUMBER 		and top.number == card.number and top.color != card.color)
	var next_streak := streak + (2 if combo else 1)
	if combo:
		out.append("g:Combo")
	if card.draw_penalty > 0:
		var bonus := clampi(next_streak - 1, 0, STREAK_CAP)
		var hurt: int = (card.draw_penalty if profile.get("hurt_by_eating", false) else card.get_damage()) + bonus
		out.append("g:-%d a él" % hurt)
		if profile.get("pot_bets", false):
			out.append("g:Bote +%d" % (pot_total() + 2))
	if card.skips_next_uno:
		out.append("g:Sin turno")
	if card.extra_actions > 0:
		out.append("g:Otra")
	if player_hand.size() == 2:
		out.append("n:¡UNO!")
	elif player_hand.size() == 1:
		out.append("g:Golpe total")
	if steal_target() == card:
		out.append("g:La salvas")
	# his answer (nothing he does is a mystery at his own table: he only cheats)
	if card.skips_next_uno or card.extra_actions > 0:
		return out
	if rushing(completed_rounds + 1) and has_power("conjure_wild"):
		out.append(_answer("b:+4: -%d" % (4 + int(profile.get("penalty_bonus", 0)))))
		return out
	if card.is_wild():
		return out
	var color := card.color
	var answer := EnemyAI.choose_card(enemy_hand, func(c: Card) -> bool: return CardSystem.can_play_card(c, card, color), profile["prioritize_actions"])
	if answer == -1:
		if has_power("conjure_wild"):
			var four := Card.new(Card.CardColor.WILD, Card.Kind.WILD_DRAW_FOUR if has_power("conjure_four") else Card.Kind.WILD)
			out.append(_answer("b:+4: -%d" % penalty_cost(four)) if four.draw_penalty > 0 else "b:Comodín")
		else:
			out.append("g:Roba")
	elif enemy_hand[answer].draw_penalty > 0:
		out.append(_answer("b:+%d: -%d" % [enemy_hand[answer].draw_penalty, penalty_cost(enemy_hand[answer])]))
	return out


## His +N as you will see it: one of your objects may take it.
func _answer(token: String) -> String:
	var shield := _shield_note()
	return shield if shield != "" else token


## What drawing does now.
func preview_draw() -> Array[String]:
	var out: Array[String] = []
	if phase != PHASE_PLAYER:
		return out
	out.append("n:Robas y pasas")
	if streak > 1:
		out.append("b:Racha a 0")
	return out


## No Wild comes to your hand any more: the prologue has gone on long enough.
func _starving_wilds() -> bool:
	var after: int = enemy_profile().get("starve_wilds_after", -1)
	return after >= 0 and completed_rounds >= after


func _play_to_discard(card: Card, wild_color: Card.CardColor) -> void:
	discard_pile.append(card)
	active_color = wild_color if card.is_wild() else card.color


func _draw_to(hand: Array[Card], count: int) -> int:
	var drawn := 0
	for _attempt: int in range(count):
		if draw_pile.is_empty():
			_recycle_discard()
		if draw_pile.is_empty():
			break
		var at := draw_pile.size() - 1
		if is_same(hand, player_hand) and _starving_wilds():
			# (the deepest non-Wild instead: the Wilds stay down there for him)
			while at >= 0 and draw_pile[at].is_wild():
				at -= 1
			if at < 0:
				at = draw_pile.size() - 1
		hand.append(draw_pile.pop_at(at))
		drawn += 1
	return drawn


func _recycle_discard() -> void:
	if discard_pile.size() <= 1:
		return
	var top: Card = discard_pile.pop_back()
	draw_pile.append_array(discard_pile)
	discard_pile.clear()
	discard_pile.append(top)
	draw_pile.shuffle()
	_log("El descarte se baraja de vuelta al mazo.")


func _check_outcome() -> bool:
	if phase == PHASE_FINISHED:
		return true
	if enemy_health <= 0:
		phase = PHASE_FINISHED
		result = "Victory"
		_log("VICTORIA — Rival derrotado.")
		return true
	if player_health <= 0:
		phase = PHASE_FINISHED
		result = "Defeat"
		_log("DERROTA — Te ganaron.")
		return true
	return false


func _log(message: String, round_number: int = -1) -> void:
	var logged_round := completed_rounds + 1 if round_number == -1 else round_number
	events.push_front("Ronda %d: %s" % [logged_round, message])
	if events.size() > 10:
		events.resize(10)
