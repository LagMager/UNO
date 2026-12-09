extends SceneTree

const Encounter = preload("res://scripts/game/encounter.gd")
const EnemyAI = preload("res://scripts/game/enemy_ai.gd")
const EnemyProfiles = preload("res://scripts/game/enemy_profiles.gd")
const RewardSystem = preload("res://scripts/game/reward_system.gd")

var failures := 0


func _initialize() -> void:
	seed(42)
	_test_catalog()
	_test_player_deck()
	_test_reward_system()
	_test_enemy_profiles()
	_test_enemy_ai_and_state_contract()
	_test_event_order()
	_test_round_progression()
	_test_replay_and_skip()
	_test_all_out_attacks()
	_test_wild_and_terminal_states()
	_test_restart()
	_test_full_encounters()
	_test_devil()
	_test_devil_powers()
	_test_uno_duel()
	_test_devil_soul_rules()
	if failures == 0:
		print("Encounter tests passed.")
	quit(1 if failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func _setup() -> RefCounted:
	var game = Encounter.new()
	game.draw_pile.clear()
	game.discard_pile.clear()
	game.player_hand.clear()
	game.enemy_hand.clear()
	game.events.clear()
	game.discard_pile.append(Card.new(Card.CardColor.RED, Card.Kind.NUMBER, 1))
	game.active_color = Card.CardColor.RED
	return game


func _test_catalog() -> void:
	var deck: Array[Card] = CardSystem.make_starting_deck()
	_check(deck.size() == 66, "CardSystem should build the 66-card starting deck (60 + four +2 + two Wild +4).")
	var replay_card := Card.new(Card.CardColor.RED, Card.Kind.REPLAY)
	_check(replay_card.get_label() == "Repetir rojo", "Card label changed.")
	var wild_card := Card.new(Card.CardColor.WILD, Card.Kind.WILD)
	_check(wild_card.get_damage() == 1, "Wild damage changed.")
	replay_card.upgrade()
	_check(replay_card.get_label() == "+Repetir rojo" and replay_card.get_damage() == 3, "Upgraded card should have + prefix and +2 damage.")
	_check(CardSystem.get_card_by_id(deck, deck[0].instance_id) == deck[0], "get_card_by_id should locate card by instance_id.")


func _test_player_deck() -> void:
	var game = Encounter.new()
	_check(game.player_deck.size() == 66, "Player collection should start with the original card mix.")
	var invalid_card := Card.new(Card.CardColor.RED, Card.Kind.NUMBER, 99)
	_check(not game.player_deck.add_card(invalid_card), "Invalid cards should not enter the collection.")
	var bonus := Card.new(Card.CardColor.RED, Card.Kind.NUMBER, 9)
	_check(game.player_deck.add_card(bonus), "Valid card should be added to the collection.")
	bonus.color = Card.CardColor.BLUE
	_check(game.player_deck.cards().back().color == Card.CardColor.RED, "Adding a card should copy it.")
	var snapshot: Array[Card] = game.player_deck.cards()
	snapshot.back().color = Card.CardColor.GREEN
	_check(game.player_deck.cards().back().color == Card.CardColor.RED, "Reading the collection should not expose its cards.")
	_check(game.draw_pile.size() + game.player_hand.size() + game.enemy_hand.size() + game.discard_pile.size() == 66, "Editing the collection should not alter active combat piles.")
	_check(game.start_encounter("standard"), "Encounter should restart with the player collection.")
	_check(game.draw_pile.size() + game.player_hand.size() + game.enemy_hand.size() + game.discard_pile.size() == 67, "Next encounter should use the edited collection.")
	_check(game.player_deck.size() == 67, "Starting another encounter should preserve the collection.")
	game.player_deck.reset_to_starter()
	_check(game.player_deck.size() == 66, "A new run should restore the starter collection.")


func _test_reward_system() -> void:
	var game = Encounter.new()
	var rewards: Array[Card] = RewardSystem.generate_card_rewards(3)
	_check(rewards.size() == 3, "RewardSystem should generate 3 card choices.")
	for card: Card in rewards:
		_check(CardSystem.is_valid_card(card), "Generated reward card should be valid.")
	var chosen: Card = rewards[0]
	_check(RewardSystem.claim_reward(game.player_deck, chosen), "Claiming a valid reward should succeed.")
	_check(game.player_deck.size() == 67, "Claiming a reward should increase the player's deck size by 1.")


func _test_enemy_profiles() -> void:
	var game = _setup()
	_check(not game.start_encounter("missing"), "Unknown enemy should be rejected.")
	_check(game.enemy_id == "standard", "Invalid enemy should not change the encounter.")
	_check(game.start_encounter("trickster", 5), "Trickster encounter should start.")
	_check(game.player_health == 5 and game.enemy_id == "trickster", "Selected profile and carried health should be applied.")
	game.draw_pile.clear()
	game.discard_pile.clear()
	game.enemy_hand.clear()
	game.discard_pile.append(Card.new(Card.CardColor.RED, Card.Kind.NUMBER, 1))
	game.active_color = Card.CardColor.RED
	game.enemy_hand.append(Card.new(Card.CardColor.RED, Card.Kind.NUMBER, 2))
	game.enemy_hand.append(Card.new(Card.CardColor.RED, Card.Kind.SKIP))
	_check(EnemyAI.choose_card(game.enemy_hand, game.can_play, game.enemy_profile()["prioritize_actions"]) == 1, "Trickster should prefer a playable action card.")
	game.enemy_id = "standard"
	_check(EnemyAI.choose_card(game.enemy_hand, game.can_play, game.enemy_profile()["prioritize_actions"]) == 0, "Standard enemy should keep first-match behavior.")

	game = _setup()
	game.enemy_id = "aggressor"
	game.enemy_hand.append(Card.new(Card.CardColor.BLUE, Card.Kind.NUMBER, 3))
	_check(game.draw_player_card(), "Aggressor round should resolve.")
	_check(game.completed_rounds == 1 and game.player_health == Encounter.STARTING_HEALTH, "Rivals never hurt on a timer: only +2/+4 and the all-out cost chips.")


func _test_enemy_ai_and_state_contract() -> void:
	var game = _setup()
	_check(EnemyProfiles.is_valid("standard") and EnemyProfiles.is_valid("aggressor") and EnemyProfiles.is_valid("trickster"), "Built-in profiles should validate.")
	_check(not EnemyProfiles.is_valid("missing") and EnemyProfiles.get_profile("missing")["name"] == "Estándar", "Unknown profile should retain the Standard read fallback.")
	var edited_profile: Dictionary = EnemyProfiles.get_profile("standard")
	edited_profile["attack_interval"] = 0
	_check(not EnemyProfiles.is_valid_profile(edited_profile), "Zero attack interval should be rejected.")
	edited_profile["attack_interval"] = -1
	_check(not EnemyProfiles.is_valid_profile(edited_profile), "Negative attack interval should be rejected.")
	_check(EnemyProfiles.get_profile("standard")["attack_interval"] == 2, "Reading a profile should not expose shared configuration.")
	game.enemy_health = 5
	game.enemy_id = "trickster"
	_check(game.enemy_health == 5 and game.enemy_profile()["name"] == "Tramposo", "Public enemy state accessors should remain writable.")
	game.enemy_id = "missing"
	_check(game.enemy_profile()["name"] == "Estándar", "Direct unknown enemy ID should retain Standard fallback.")
	game.enemy_id = "standard"
	var replacement_hand: Array[Card] = [Card.new(Card.CardColor.BLUE, Card.Kind.NUMBER, 2)]
	game.enemy_hand = replacement_hand
	_check(game.enemy_hand.size() == 1 and game.enemy_hand[0].color == Card.CardColor.BLUE, "Public enemy hand assignment should remain writable.")
	_check(EnemyAI.choose_card(game.enemy_hand, game.can_play, false) == -1, "AI should report no playable card when none matches.")
	game.enemy_hand.append(Card.new(Card.CardColor.RED, Card.Kind.NUMBER, 2))
	_check(EnemyAI.choose_card(game.enemy_hand, game.can_play, true) == 1, "AI should fall back to the first playable card when no action is playable.")
	game.enemy_hand.clear()
	game.enemy_hand.append(Card.new(Card.CardColor.YELLOW, Card.Kind.NUMBER, 1))
	game.enemy_hand.append(Card.new(Card.CardColor.RED, Card.Kind.NUMBER, 2))
	_check(EnemyAI.choose_wild_color(game.enemy_hand) == Card.CardColor.RED, "Wild color ties should keep the first catalog color.")

	game = _setup()
	game.enemy_hand.append(Card.new(Card.CardColor.WILD, Card.Kind.WILD))
	game.enemy_hand.append(Card.new(Card.CardColor.GREEN, Card.Kind.NUMBER, 2))
	game.enemy_hand.append(Card.new(Card.CardColor.GREEN, Card.Kind.NUMBER, 3))
	game.enemy_hand.append(Card.new(Card.CardColor.RED, Card.Kind.NUMBER, 4))
	_check(game.draw_player_card(), "Enemy Wild scenario should resolve.")
	_check(game.active_color == Card.CardColor.GREEN and game.events.any(func(event: String) -> bool: return event.contains("El rival jugó Comodín (Verde)")), "Enemy Wild should choose from remaining cards and log the choice.")


func _test_event_order() -> void:
	var game = _setup()
	game.player_hand.append(Card.new(Card.CardColor.RED, Card.Kind.NUMBER, 2))
	game.player_hand.append(Card.new(Card.CardColor.GREEN, Card.Kind.NUMBER, 9))
	game.enemy_hand.append(Card.new(Card.CardColor.BLUE, Card.Kind.NUMBER, 3))
	game.draw_pile.append(Card.new(Card.CardColor.BLUE, Card.Kind.NUMBER, 5))
	_check(game.play_player_card(0), "Deterministic player card should play.")
	_check(game.events == [
		"Ronda 1: El rival robó una carta.",
		"Ronda 1: Jugaste Rojo 2. El rival recibe 1 de daño."
	], "Action log messages and newest-first order should remain unchanged.")


func _test_round_progression() -> void:
	var game = _setup()
	game.player_hand.append(Card.new(Card.CardColor.RED, Card.Kind.NUMBER, 2))
	game.player_hand.append(Card.new(Card.CardColor.BLUE, Card.Kind.NUMBER, 9))
	game.enemy_hand.append(Card.new(Card.CardColor.BLUE, Card.Kind.NUMBER, 3))
	_check(not game.play_player_card(0, Card.CardColor.BLUE), "A color choice on a non-Wild card should be rejected.")
	_check(game.play_player_card(0), "Valid card should play.")
	_check(game.phase == "player" and game.completed_rounds == 1, "One player and enemy sequence should complete one round.")
	_check(game.player_health == Encounter.STARTING_HEALTH and game.enemy_health == 7, "Ordinary card damage changed.")
	var event_count: int = game.events.size()
	_check(not game.play_player_card(-1) and not game.play_player_card(99), "Invalid indices should be rejected.")
	_check(game.events.size() == event_count, "Rejected input should not change the log.")
	game.phase = "enemy"
	_check(not game.draw_player_card() and not game.play_player_card(0), "Player actions should be rejected during enemy resolution.")


func _test_replay_and_skip() -> void:
	var game = _setup()
	game.player_hand.append(Card.new(Card.CardColor.RED, Card.Kind.REPLAY))
	game.player_hand.append(Card.new(Card.CardColor.RED, Card.Kind.SKIP))
	game.player_hand.append(Card.new(Card.CardColor.BLUE, Card.Kind.NUMBER, 9))
	game.enemy_hand.append(Card.new(Card.CardColor.RED, Card.Kind.SKIP))
	game.enemy_hand.append(Card.new(Card.CardColor.BLUE, Card.Kind.NUMBER, 3))
	_check(game.play_player_card(0), "Replay should play.")
	_check(game.completed_rounds == 0 and game.phase == "player", "Replay should leave one player action.")
	_check(game.play_player_card(0), "Skip should play after Replay.")
	_check(game.completed_rounds == 1 and game.enemy_hand.size() == 2, "Player Skip should omit enemy UNO action.")
	_check(game.draw_player_card(), "Drawing should end the next turn.")
	_check(game.completed_rounds == 3 and game.player_health == Encounter.STARTING_HEALTH, "Enemy Skip should advance through the skipped player round.")
	_check(game.phase == "player", "Turn should return to player after skipped action.")


func _test_all_out_attacks() -> void:
	var game = _setup()
	game.player_hand.append(Card.new(Card.CardColor.RED, Card.Kind.NUMBER, 2))
	game.enemy_hand.append(Card.new(Card.CardColor.BLUE, Card.Kind.NUMBER, 3))
	for number: int in range(5):
		game.draw_pile.append(Card.new(Card.CardColor.GREEN, Card.Kind.NUMBER, number))
	_check(game.play_player_card(0), "Last player card should play.")
	_check(game.enemy_health == 4 and game.player_hand.size() == 5, "Player All-Out Attack should deal 3 extra damage and refill.")
	_check(game.events.any(func(event: String) -> bool: return event.contains("Ataque total")), "All-Out Attack should appear in the log.")

	game = _setup()
	game.enemy_hand.append(Card.new(Card.CardColor.RED, Card.Kind.NUMBER, 2))
	_check(game.draw_player_card(), "Player should be able to end turn with a draw attempt.")
	_check(game.player_health == Encounter.STARTING_HEALTH - 3 and game.enemy_hand.size() == 1, "Enemy All-Out Attack should deal 3 damage and refill from discard.")


func _test_wild_and_terminal_states() -> void:
	var game = _setup()
	game.player_hand.append(Card.new(Card.CardColor.WILD, Card.Kind.WILD))
	game.player_hand.append(Card.new(Card.CardColor.BLUE, Card.Kind.NUMBER, 9))
	game.enemy_hand.append(Card.new(Card.CardColor.BLUE, Card.Kind.NUMBER, 3))
	_check(not game.play_player_card(0, Card.CardColor.WILD), "Wild without a chosen standard color should be rejected.")
	_check(game.player_hand.size() == 2 and game.active_color == Card.CardColor.RED, "Invalid Wild color changed state.")
	game.enemy_health = 1
	_check(game.play_player_card(0, Card.CardColor.BLUE), "Valid Wild should play.")
	_check(game.phase == "finished" and game.result == "Victory", "Lethal card should finish encounter before enemy action.")
	_check(game.completed_rounds == 0 and not game.draw_player_card(), "Finished encounter should reject further turns.")
	_check(game.events[0].contains("VICTORIA") and game.events[1].contains("Comodín (Azul)"), "Victory and Wild choice should be visible in log.")

	game = _setup()
	game.player_health = 1
	game.completed_rounds = 1
	game.enemy_hand.append(Card.new(Card.CardColor.RED, Card.Kind.DRAW_TWO))
	game.enemy_hand.append(Card.new(Card.CardColor.BLUE, Card.Kind.NUMBER, 3))
	_check(game.draw_player_card(), "Drawing with an empty pile should still end the turn.")
	_check(game.phase == "finished" and game.result == "Defeat", "His +2 should resolve defeat.")
	_check(game.completed_rounds == 1 and game.events[0].contains("DERROTA"), "Defeat should have the correct round and result log.")

	# your +2: he draws two and takes two
	game = _setup()
	game.player_hand.append(Card.new(Card.CardColor.RED, Card.Kind.DRAW_TWO))
	game.player_hand.append(Card.new(Card.CardColor.BLUE, Card.Kind.NUMBER, 9))
	game.enemy_hand.append(Card.new(Card.CardColor.BLUE, Card.Kind.NUMBER, 3))
	for number: int in range(4):
		game.draw_pile.append(Card.new(Card.CardColor.GREEN, Card.Kind.NUMBER, number))
	var enemy_hp: int = game.enemy_health
	_check(game.play_player_card(0), "+2 should play.")
	_check(game.enemy_health == enemy_hp - 2, "+2 should deal 2.")
	_check(game.powers_used.any(func(u: Dictionary) -> bool: return u["power"] == "penalty" and u["target"] == "enemy" and (u["drawn"] as Array).size() == 2), "+2 should make him draw two (reported).")


func _test_restart() -> void:
	var game = _setup()
	game.phase = "finished"
	game.result = "Defeat"
	game.new_game()
	_check(game.phase == "player" and game.result == "" and game.completed_rounds == 0, "Restart should reset turn state.")
	_check(game.player_hand.size() == 5 and game.enemy_hand.size() == 5 and game.top_card().kind == Card.Kind.NUMBER, "Restart should deal valid hands and starter.")


func _test_full_encounters() -> void:
	for id in EnemyProfiles.ORDER:
		for _trial: int in range(10):
			var game = Encounter.new()
			_check(game.start_encounter(id), "Simulation profile should start.")
			for _action: int in range(100):
				if game.phase == "finished":
					break
				_check(game.phase == "player", "Simulation should return control to the player or finish.")
				var playable_index := -1
				for index: int in range(game.player_hand.size()):
					if game.can_play(game.player_hand[index]):
						playable_index = index
						break
				if playable_index == -1:
					_check(game.draw_player_card(), "Simulation draw should be valid.")
				elif game.player_hand[playable_index].is_wild():
					_check(game.play_player_card(playable_index, Card.CardColor.RED), "Simulation Wild should be valid.")
				else:
					_check(game.play_player_card(playable_index), "Simulation card should be valid.")
			_check(game.phase == "finished" and game.result in ["Victory", "Defeat"], "Simulation should reach exactly one terminal outcome.")


## The prologue's Devil: whatever the player does, the hand is lost, in a handful of rounds.
func _test_devil() -> void:
	_check(EnemyProfiles.is_valid("diablo"), "Devil profile should be valid.")
	_check(not EnemyProfiles.ORDER.has("diablo"), "Devil should stay out of the three-fight test.")
	var longest := 0
	for _trial: int in range(50):
		var game = Encounter.new()
		_check(game.start_encounter("diablo"), "Devil encounter should start.")
		for _action: int in range(200):
			if game.phase == "finished":
				break
			var playable_index := -1
			for index: int in range(game.player_hand.size()):
				if game.can_play(game.player_hand[index]):
					playable_index = index
					break
			if playable_index == -1:
				game.draw_player_card()
			elif game.player_hand[playable_index].is_wild():
				game.play_player_card(playable_index, Card.CardColor.RED)
			else:
				game.play_player_card(playable_index)
		_check(game.result == "Defeat", "The Devil should always win.")
		_check(game.enemy_health >= 1, "The Devil should never drop below 1 HP.")
		longest = maxi(longest, game.completed_rounds)
	_check(longest <= 30, "The Devil should end the hand by round 30 (got %d)." % longest)
	var hurt = Encounter.new()
	hurt.start_encounter("diablo")
	hurt.enemy_health = 2
	hurt._damage_enemy(50)
	_check(hurt.enemy_health == 1, "Damage should floor the Devil at 1 HP.")


## The Devil's powers: conjured Wilds, stolen cards, marked cards.
func _test_devil_powers() -> void:
	_check(not EnemyProfiles.is_valid_profile({"name": "x", "description": "", "health": 1, "attack_interval": 1, "attack_damage": 0, "prioritize_actions": false, "powers": ["fly"]}), "Unknown powers should be rejected.")
	var game = Encounter.new()
	game.start_encounter("diablo")
	# conjure + marked: nothing playable in his hand -> he conjures a Wild and calls the player's weakest color
	game.discard_pile.assign([Card.new(Card.CardColor.RED, Card.Kind.NUMBER, 5)])
	game.active_color = Card.CardColor.RED
	game.enemy_hand.assign([Card.new(Card.CardColor.BLUE, Card.Kind.NUMBER, 1)])
	game.player_hand.assign([
		Card.new(Card.CardColor.RED, Card.Kind.NUMBER, 2),
		Card.new(Card.CardColor.RED, Card.Kind.NUMBER, 3),
		Card.new(Card.CardColor.GREEN, Card.Kind.NUMBER, 4),
		Card.new(Card.CardColor.BLUE, Card.Kind.NUMBER, 4),
		Card.new(Card.CardColor.YELLOW, Card.Kind.NUMBER, 9),
		Card.new(Card.CardColor.GREEN, Card.Kind.NUMBER, 7),
		Card.new(Card.CardColor.BLUE, Card.Kind.NUMBER, 8),
	])
	var pile_before: int = game.draw_pile.size()
	_check(game.play_player_card(0), "Player should play the red 2.")
	var powers: Array = game.powers_used.map(func(u: Dictionary) -> String: return u["power"])
	_check(powers.has("conjure_wild") and game.top_card().kind == Card.Kind.WILD_DRAW_FOUR, "With nothing to play he should conjure and play a Wild +4.")
	_check(game.draw_pile.size() == pile_before - 4, "Conjuring should not draw from the pile (only your four do).")
	_check(not powers.has("marked_cards"), "One trick a round: a conjured card, then no hand-reading on top.")
	# marked: a Wild of his own (no other trick this round) calls the color the player holds least of
	game = Encounter.new()
	game.start_encounter("diablo")
	game.discard_pile.assign([Card.new(Card.CardColor.RED, Card.Kind.NUMBER, 5)])
	game.active_color = Card.CardColor.RED
	game.enemy_hand.assign([Card.new(Card.CardColor.WILD, Card.Kind.WILD), Card.new(Card.CardColor.BLUE, Card.Kind.NUMBER, 1), Card.new(Card.CardColor.BLUE, Card.Kind.NUMBER, 2)])
	game.player_hand.assign([
		Card.new(Card.CardColor.RED, Card.Kind.NUMBER, 2),
		Card.new(Card.CardColor.RED, Card.Kind.NUMBER, 3),
		Card.new(Card.CardColor.GREEN, Card.Kind.NUMBER, 4),
		Card.new(Card.CardColor.BLUE, Card.Kind.NUMBER, 4),
		Card.new(Card.CardColor.YELLOW, Card.Kind.NUMBER, 9),
		Card.new(Card.CardColor.GREEN, Card.Kind.NUMBER, 7),
		Card.new(Card.CardColor.BLUE, Card.Kind.NUMBER, 8),
	])
	_check(game.play_player_card(0), "Player should play the red 2.")
	var marked: Array = game.powers_used.filter(func(u: Dictionary) -> bool: return u["power"] == "marked_cards")
	_check(marked.size() == 1 and game.active_color == Card.CardColor.RED and int(marked[0]["held"]) == 1, "His Wild should call the color the player holds least of (and say how many you held).")
	_check(not game.powers_used.any(func(u: Dictionary) -> bool: return u["power"] == "steal_card"), "No steal on a round he already read your hand.")
	# steal: round 2 takes the player's best card
	game = Encounter.new()
	game.start_encounter("diablo")
	game.completed_rounds = 1
	# (a plain hand for him: no Wild to read yours with, something to play, so no other trick)
	game.discard_pile.assign([Card.new(Card.CardColor.RED, Card.Kind.NUMBER, 5)])
	game.active_color = Card.CardColor.RED
	game.enemy_hand.assign([Card.new(Card.CardColor.RED, Card.Kind.NUMBER, 1), Card.new(Card.CardColor.RED, Card.Kind.NUMBER, 3), Card.new(Card.CardColor.GREEN, Card.Kind.NUMBER, 3)])
	var wild := Card.new(Card.CardColor.WILD, Card.Kind.WILD)
	game.player_hand.assign([Card.new(Card.CardColor.RED, Card.Kind.NUMBER, 9), wild, Card.new(Card.CardColor.BLUE, Card.Kind.NUMBER, 2)])
	game.draw_player_card()
	_check(not game.player_hand.has(wild) and game.enemy_hand.has(wild), "On round 2 he should steal the player's Wild.")
	_check(game.powers_used.any(func(u: Dictionary) -> bool: return u["power"] == "steal_card"), "The steal should be reported.")
	# no powers leak into ordinary profiles
	var plain = Encounter.new()
	plain.start_encounter("trickster")
	_check(not plain.has_power("conjure_wild") and not plain.has_power("steal_card"), "Ordinary enemies should have no powers.")


## The ¡UNO! duel: due once per time a hand gets to one card; the loser draws two.
func _test_uno_duel() -> void:
	var game = Encounter.new()
	game.start_encounter("diablo")
	game.player_hand.assign([Card.new(Card.CardColor.RED, Card.Kind.NUMBER, 2)])
	_check(game.uno_due() == "player", "One card in your hand: an UNO duel is due.")
	var res: Dictionary = game.resolve_uno("player", true, false)
	_check(res["loser"] == "enemy" and game.player_hand.size() == 1 and game.enemy_hand.size() > 5, "Calling your own UNO first makes him eat two.")
	_check(game.uno_due() == "", "One duel per time a hand reaches one card.")
	game.enemy_hand.assign([Card.new(Card.CardColor.BLUE, Card.Kind.NUMBER, 3)])
	res = game.resolve_uno("enemy", true, false)
	_check(res["loser"] == "enemy" and game.enemy_hand.size() == 3, "Beating him to his UNO makes him draw two.")
	game.player_hand.assign([Card.new(Card.CardColor.RED, Card.Kind.NUMBER, 2), Card.new(Card.CardColor.RED, Card.Kind.NUMBER, 4)])
	_check(game.uno_due() == "", "Two cards: no duel.")
	game.player_hand.assign([Card.new(Card.CardColor.RED, Card.Kind.NUMBER, 2)])
	_check(game.uno_due() == "player", "Back down to one card: a new duel.")
	var hp: int = game.player_health
	res = game.resolve_uno("player", false, true)
	_check(res["loser"] == "player" and game.player_hand.size() == 3 and res["hurt"] == 2 and game.player_health == hp - 2, "A false start makes you eat two: two chips.")
	game.enemy_hand.assign([Card.new(Card.CardColor.BLUE, Card.Kind.NUMBER, 3)])
	res = game.resolve_uno("enemy", false, false)
	_check(res["loser"] == "player", "Slower than him on his UNO: you eat.")


## Against the Devil only eating hurts him, and what he loses comes back to you; late in the
## prologue no Wild reaches your hand.
func _test_devil_soul_rules() -> void:
	var game = Encounter.new()
	game.start_encounter("diablo")
	game.discard_pile.assign([Card.new(Card.CardColor.RED, Card.Kind.NUMBER, 5)])
	game.active_color = Card.CardColor.RED
	game.player_hand.assign([Card.new(Card.CardColor.RED, Card.Kind.NUMBER, 3), Card.new(Card.CardColor.RED, Card.Kind.DRAW_TWO, 0), Card.new(Card.CardColor.BLUE, Card.Kind.NUMBER, 1)])
	var plain: Card = game.player_hand[0]
	game.play_player_card(0)
	_check(game.player_healed == 0, "A plain card does not hurt the Devil.")
	_check(game.bets_on.get(plain.get_instance_id(), "") == "player" and game.player_bets == 1, "Every card you throw bets one of your chips.")
	game = Encounter.new()
	game.start_encounter("diablo")
	game.discard_pile.assign([Card.new(Card.CardColor.RED, Card.Kind.NUMBER, 5)])
	game.active_color = Card.CardColor.RED
	game.player_hand.assign([Card.new(Card.CardColor.RED, Card.Kind.DRAW_TWO, 0), Card.new(Card.CardColor.BLUE, Card.Kind.NUMBER, 1), Card.new(Card.CardColor.BLUE, Card.Kind.NUMBER, 2)])
	game.player_health = 10
	game.play_player_card(0)
	var pen: Dictionary = game.powers_used[0]
	_check(pen["power"] == "penalty" and pen["target"] == "enemy" and int(pen["pot"]) == 1, "Your +2 makes him eat: you take the pot (your own chip in it).")
	_check(game.player_healed == 2, "The two souls he eats come back to you (healed %d)." % game.player_healed)
	game = Encounter.new()
	game.start_encounter("diablo")
	game.pot_player = 3
	game.pot_enemy = 4
	var e0: int = game.enemy_health
	_check(game._take_pot("enemy") == 7 and game.enemy_health == e0 + 7 and game.pot_total() == 0, "Whoever makes the other eat takes the whole pot.")
	game.player_health = 1
	game._bet("player", Card.new(Card.CardColor.RED, Card.Kind.NUMBER, 1))
	_check(game.player_health == 1 and game.pot_player == 0, "Nobody bets their last chip.")
	game = Encounter.new()
	game.start_encounter("diablo")
	game.completed_rounds = 6
	game.draw_pile.assign([Card.new(Card.CardColor.RED, Card.Kind.NUMBER, 1), Card.new(Card.CardColor.WILD, Card.Kind.WILD, 0)])
	var had: int = game.player_hand.size()
	game._draw_to(game.player_hand, 1)
	_check(not game.player_hand[had].is_wild(), "Late in the prologue no Wild reaches your hand.")
