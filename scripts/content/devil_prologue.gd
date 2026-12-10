extends RefCounted

## The run's prologue: the bet with the Devil at the cantina table.
## Pure data, edit freely. Each line is {"who": speaker, "text": what is said}.
## Emphasis in a line (dialogue_overlay.gd): *word* in ember and wavy (relish), _words_ typed
## slowly, letter by letter (weight), ^word^ in trembling capitals (a threat). Use few.
## who == "" is narration (shown in italics, no name plate).
## Optional keys:
##   "cue":   what happens on screen as the line starts (see CUES below).
##   "point": what the tutorial frames on screen while the line is read (see POINTS).
## The rules of the fight itself live in enemy_profiles.gd ("diablo").

const DEVIL := "LUCIFER"
const PLAYER := "TÚ"

## Cues the prologue understands (prototype_ui.gd, _on_prologue_cue):
##   "dark"    black screen, empty chair, camera far back at the door
##   "lamp"    the lamp flickers on over the table; the camera starts walking in
##   "appear"  the lamp fails, and when it comes back he is sitting there
##   "close"   the camera leans in on his face
##   "sit"     you sit down: the camera goes back to your seat
##   "tower"   he shows you his tower: the souls he has won, one chip each
##   "chips"   he slides you your soul as chips, off his tower, across the table
##   "deal"    he gathers his cards, yours arrive (with your arms and the HUD)
##   "red"     the lamp turns red
## Points the tutorial can frame: "pile", "hand", "draw", "health", "log".

## Before the first card. The shot is built up as it is read.
const INTRO: Array[Dictionary] = [
	{"who": "", "text": "La cantina se vacía y el piano se calla.", "cue": "dark"},
	{"who": "", "text": "Al fondo, bajo una lámpara, hay una mesa que antes no estaba.", "cue": "lamp"},
	{"who": "", "text": "En la silla del fondo, un hombre de blanco.", "cue": "appear"},
	{"who": DEVIL, "text": "Siéntate, forastero, juguemos una mano.", "cue": "close"},
	{"who": PLAYER, "text": "No tengo nada que apostar.", "cue": "sit"},
	{"who": DEVIL, "text": "Esa torre son 666 almas, todas ganadas en esta mesa.", "cue": "tower"},
	{"who": DEVIL, "text": "Te presto veinte fichas: son *tu alma*.", "cue": "chips"},
	{"who": DEVIL, "text": "Cada carta que tires pone una ficha en el *bote*, y quien haga _comer_ al otro se lo lleva."},
	{"who": DEVIL, "text": "Tumba mi torre y ganas, quédate sin fichas y te _quedas_."},
	{"who": DEVIL, "text": "Y hago ^trampa^, es mi baraja."},
	{"who": PLAYER, "text": "Reparte.", "cue": "deal"},
	{"who": "", "text": "La luz de la lámpara se vuelve roja.", "cue": "red"},
]

## The tutorial: the Devil explains the house rules himself, each lesson the first
## time it matters. Shown only until the player has finished one prologue (then the
## lessons are remembered in user://progress.cfg). Keys are the moments that trigger them.
const TUTORIAL := {
	# right after the intro, before the first card
	"start": [
		{"who": DEVIL, "text": "La carta del centro manda: tira una de su color o de su número.", "point": "pile"},
		{"who": DEVIL, "text": "Pasa el ratón por tus cartas y verás qué te cuesta cada una.", "point": "hand"},
	],
	# the player's turn and nothing in hand matches
	"no_match": [
		{"who": DEVIL, "text": "¿Nada te sirve? Toca el mazo: robas y pasas.", "point": "draw"},
	],
	# the first time a +2/+4 costs you chips
	"first_attack": [
		{"who": DEVIL, "text": "Cada carta que te hago comer te cuesta fichas.", "point": "health"},
	],
	# a Wild card is in the player's hand
	"wild": [
		{"who": DEVIL, "text": "Un Comodín va sobre cualquier carta y tú eliges el color.", "point": "hand"},
	],
	# a Replay or Skip card is in the player's hand
	"action": [
		{"who": DEVIL, "text": "Repetir te deja tirar otra, Salto me deja sin turno y un +2 me hace comer.", "point": "hand"},
	],
	# the player is down to two cards
	"all_out": [
		{"who": DEVIL, "text": "Vacía la mano y me das un golpe de tres.", "point": "hand"},
	],
	# the player is down to one card: the UNO call (the reflex duel)
	"growth": [
		{"who": DEVIL, "text": "Con una sola carta, canta ¡UNO! antes que yo.", "point": "hand"},
	],
}

## His powers (enemy_profiles.gd, "powers"): what he says the first time each one goes
## off in a hand. While the tutorial is on he stops to say it all, framing what he did;
## afterwards only the first line is said in passing.
const POWER_LINES := {
	"conjure_wild": [
		{"who": DEVIL, "text": "¿Sin cartas? Yo no robo, las *invento*, y siempre es un +4.", "point": "pile"},
	],
	"marked_cards": [
		{"who": DEVIL, "text": "Sé lo que tienes: pido el color que menos tienes.", "point": "hand"},
	],
	"steal_card": [
		{"who": DEVIL, "text": "Esa me gusta, me la quedo.", "point": "hand"},
	],
}

## When he reads your hand and asks for the colour you lack (the colour itself is shown next
## to the line, a blot of paint).
const MARKED_ASK: Array[String] = [
	"Este color. Es el que menos tienes.",
	"Este. Ya vi cuántos te quedan.",
	"Juguemos a este.",
]
## ...and when you really hold none of it.
const MARKED_ASK_NONE: Array[String] = [
	"Pido este. No tienes ni uno.",
	"Este color. ¿Te falta?",
]

## One per round while the hand lasts (the last one repeats): only when nothing in the round
## earned a reaction of its own (REACTIONS).
const TAUNTS: Array[String] = [
	"Te toca.",
	"Sigue.",
	"¿Y bien?",
	"Vas perdiendo.",
	"Te quedan pocas.",
	"Ya casi.",
]

## Said when the player lands a hit on him (he never really drops).
const HIT_TAUNTS: Array[String] = [
	"Bien jugado.",
	"Eso me lo anoto.",
	"No te acostumbres.",
]

## Quick, short reactions to what just happened at the table (the table says them the moment
## it happens). Plain talk: a card player commenting the hand, not a villain monologue.
const REACTIONS := {
	"ate": ["Bien jugado.", "Eso me lo anoto.", "Vaya, sí sabes jugar.", "No te acostumbres."],
	"combo": ["Mira tú.", "Buena esa.", "No está mal.", "Eso estuvo bueno."],
	"streak": ["Vas bien. No dura.", "Racha de novato.", "A ver cuánto aguantas."],
	"drew": ["¿Nada?", "Mala mano.", "Roba, roba."],
	"fed": ["Come.", "Cómetelas.", "Eso dolió, ¿no?", "Para ti."],
	"stole": ["Gracias.", "Esta me sirve más a mí.", "Mía."],
	"timeout": ["Decide más rápido.", "Se te fue el tiempo.", "No tengo toda la noche."],
	"uno_you": ["Una sola. Veamos.", "Te queda una."],
}


static func react(kind: String) -> String:
	var lines: Array = REACTIONS.get(kind, [])
	return lines.pick_random() if not lines.is_empty() else ""

## After the inevitable loss; then the map run begins.
const OUTRO: Array[Dictionary] = [
	{"who": DEVIL, "text": "Se acabó, nadie me gana la primera mano.", "cue": "close"},
	{"who": DEVIL, "text": "Tu alma se viene conmigo, *allá abajo*."},
	{"who": DEVIL, "text": "Baja a buscarla y jugamos otra, ^doble o nada^."},
]


static func taunt_for_round(round_number: int) -> String:
	if TAUNTS.is_empty():
		return ""
	return TAUNTS[clampi(round_number - 1, 0, TAUNTS.size() - 1)]


static func hit_taunt() -> String:
	return HIT_TAUNTS.pick_random() if not HIT_TAUNTS.is_empty() else ""
