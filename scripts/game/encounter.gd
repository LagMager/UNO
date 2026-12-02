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
var powers_used: Array[Dictionary] = []

var _player_actions := 1
var _skip_enemy_uno := false
var _skip_player_turn := false
var _profile_override: Dictionary = {}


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
	_log("%s encounter started. Play a matching card or draw one." % enemy_profile()["name"])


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
	if card.kind == Card.Kind.WILD and not COLORS.has(wild_color):
		return false
	if card.kind != Card.Kind.WILD and wild_color != Card.CardColor.WILD:
		return false

	powers_used.clear()
	player_hand.remove_at(index)
	_play_to_discard(card, wild_color)
	var damage: int = card.get_damage()
	var wild_suffix: String = " (%s)" % Card.color_to_string(wild_color) if card.kind == Card.Kind.WILD else ""
	_log("You played %s%s. Enemy takes %d damage." % [card_label(card), wild_suffix, damage])
	_damage_enemy(damage)
	if _check_outcome():
		return true

	if card.skips_next_uno:
		_skip_enemy_uno = true
		_log("Enemy UNO action will be skipped this round.")
	if card.extra_actions > 0:
		_player_actions += card.extra_actions
		_log("Replay gives you another card action.")

	if player_hand.is_empty():
		_log("Your hand is empty: All-Out Attack deals %d damage." % ALL_OUT_DAMAGE)
		_damage_enemy(ALL_OUT_DAMAGE)
		if _check_outcome():
			return true
		_draw_to(player_hand, STARTING_HAND_SIZE)
		_log("You receive a new hand of %d cards." % player_hand.size())

	_player_actions -= 1
	if _player_actions <= 0:
		_complete_round()
	return true


func draw_player_card() -> bool:
	if phase != PHASE_PLAYER:
		return false
	powers_used.clear()
	if _draw_to(player_hand, 1) == 0:
		_log("No card is available to draw; your turn ends.")
	else:
		_log("You drew one card and ended your turn.")
	_player_actions = 0
	_complete_round()
	return true


func _complete_round() -> void:
	# Public player actions are rejected until the entire enemy sequence resolves.
	phase = PHASE_ENEMY
	while phase != PHASE_FINISHED:
		if _skip_enemy_uno:
			_log("Enemy UNO action skipped.")
			_skip_enemy_uno = false
		else:
			_enemy_uno_action()
		if phase == PHASE_FINISHED:
			return

		completed_rounds += 1
		_try_steal()
		if completed_rounds % enemy_profile()["attack_interval"] == 0:
			var attack_damage: int = current_attack_damage()
			player_health -= attack_damage
			_log("Scheduled enemy attack deals %d damage." % attack_damage, completed_rounds)
			if _check_outcome():
				return

		_player_actions = 1
		if _skip_player_turn:
			_skip_player_turn = false
			_log("Your next UNO action was skipped.")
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
		if playable_index == -1 and has_power("conjure_wild"):
			var conjured := Card.new(Card.CardColor.WILD, Card.Kind.WILD)
			enemy_hand.append(conjured)
			playable_index = enemy_hand.size() - 1
			powers_used.append({"power": "conjure_wild", "card": conjured})
			_log("%s conjures a Wild out of thin air." % enemy_profile()["name"])
		if playable_index == -1:
			if _draw_to(enemy_hand, 1) > 0:
				_log("Enemy drew one card.")
			else:
				_log("Enemy could not draw.")
			return
		if not can_play(enemy_hand[playable_index]):
			push_error("Enemy AI selected a card that cannot be played.")
			return

		var card: Card = enemy_hand[playable_index]
		var chosen_color: Card.CardColor = Card.CardColor.WILD
		if card.kind == Card.Kind.WILD:
			var remaining_hand: Array[Card] = enemy_hand.duplicate()
			remaining_hand.remove_at(playable_index)
			chosen_color = EnemyAI.choose_wild_color(remaining_hand)
			if has_power("marked_cards"):
				chosen_color = _weakest_player_color()
				powers_used.append({"power": "marked_cards", "card": card, "color": chosen_color})
				_log("%s reads your hand and calls %s." % [enemy_profile()["name"], Card.color_to_string(chosen_color)])
			if not COLORS.has(chosen_color):
				push_error("Enemy AI selected an invalid Wild color.")
				return
		enemy_hand.remove_at(playable_index)
		_play_to_discard(card, chosen_color)
		var wild_suffix: String = " (%s)" % Card.color_to_string(chosen_color) if card.kind == Card.Kind.WILD else ""
		_log("Enemy played %s%s." % [card_label(card), wild_suffix])
		actions -= 1
		played += 1
		actions += card.extra_actions
		if card.skips_next_uno:
			_skip_player_turn = true
			_log("Your next UNO action will be skipped.")

		if enemy_hand.is_empty():
			player_health -= ALL_OUT_DAMAGE
			_log("Enemy All-Out Attack deals %d damage." % ALL_OUT_DAMAGE)
			if _check_outcome():
				return
			_draw_to(enemy_hand, STARTING_HAND_SIZE)
			_log("Enemy receives a new hand.")
	if actions > 0 and played >= MAX_REPLAY_CHAIN:
		_log("Enemy Replay chain ended after %d cards." % MAX_REPLAY_CHAIN)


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


func has_power(power: String) -> bool:
	return (enemy_profile().get("powers", []) as Array).has(power)


## steal_card: every steal_interval rounds he takes the player's best card
## (Wild, then Replay/Skip, then the highest number). Never the last one.
func _try_steal() -> void:
	if not has_power("steal_card") or player_hand.size() < 2:
		return
	var interval: int = enemy_profile().get("steal_interval", 2)
	if completed_rounds % interval != 0:
		return
	var best := 0
	for index: int in range(player_hand.size()):
		if _steal_value(player_hand[index]) > _steal_value(player_hand[best]):
			best = index
	var stolen: Card = player_hand[best]
	player_hand.remove_at(best)
	enemy_hand.append(stolen)
	powers_used.append({"power": "steal_card", "card": stolen})
	_log("%s steals your %s." % [enemy_profile()["name"], card_label(stolen)])


func _steal_value(card: Card) -> int:
	match card.kind:
		Card.Kind.WILD:
			return 100
		Card.Kind.REPLAY, Card.Kind.SKIP:
			return 50
	return card.number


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
	enemy_health -= amount
	if enemy_profile().get("unbeatable", false):
		enemy_health = maxi(enemy_health, 1)


func _play_to_discard(card: Card, wild_color: Card.CardColor) -> void:
	discard_pile.append(card)
	active_color = wild_color if card.kind == Card.Kind.WILD else card.color


func _draw_to(hand: Array[Card], count: int) -> int:
	var drawn := 0
	for _attempt: int in range(count):
		if draw_pile.is_empty():
			_recycle_discard()
		if draw_pile.is_empty():
			break
		hand.append(draw_pile.pop_back())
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
	_log("Discard pile shuffled into the draw pile.")


func _check_outcome() -> bool:
	if phase == PHASE_FINISHED:
		return true
	if enemy_health <= 0:
		phase = PHASE_FINISHED
		result = "Victory"
		_log("VICTORY — Enemy defeated.")
		return true
	if player_health <= 0:
		phase = PHASE_FINISHED
		result = "Defeat"
		_log("DEFEAT — You were defeated.")
		return true
	return false


func _log(message: String, round_number: int = -1) -> void:
	var logged_round := completed_rounds + 1 if round_number == -1 else round_number
	events.push_front("Round %d: %s" % [logged_round, message])
	if events.size() > 10:
		events.resize(10)
