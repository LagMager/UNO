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
	{"who": "", "text": "La cantina se vacía. El piano se calla a media canción.", "cue": "dark"},
	{"who": "", "text": "Al fondo, bajo una lámpara, hay una mesa que hace un momento no estaba.", "cue": "lamp"},
	{"who": "", "text": "La silla de enfrente está vacía. Hasta que deja de estarlo.", "cue": "appear"},
	{"who": DEVIL, "text": "Siéntate, forastero. Juguemos una mano.", "cue": "close"},
	{"who": PLAYER, "text": "No me queda nada que apostar.", "cue": "sit"},
	{"who": DEVIL, "text": "Ya lo veo. Sin un peso, sin caballo, sin nadie que te espere."},
	{"who": DEVIL, "text": "Mira esto.", "cue": "tower"},
	{"who": DEVIL, "text": "Cada ficha de esa torre fue un alma. Seiscientas sesenta y seis. Todas me las gané en esta mesa."},
	{"who": DEVIL, "text": "Te presto veinte.", "cue": "chips"},
	{"who": DEVIL, "text": "No son fichas, forastero. Es *tu alma*, contada en fichas."},
	{"who": DEVIL, "text": "Si me ganas, te llevas la torre entera. Todas esas almas, tuyas."},
	{"who": PLAYER, "text": "¿Y cómo se te gana?"},
	{"who": DEVIL, "text": "Apostando. Cada carta que tires, una ficha tuya al *bote*. Yo igualo, carta por carta."},
	{"who": DEVIL, "text": "El que haga _comer_ al otro, con un +2, un +4 o un ¡UNO! lento, se lleva el bote entero."},
	{"who": DEVIL, "text": "Y lo que yo me coma lo pago en almas de mi torre. Si la torre se acaba, ganas."},
	{"who": DEVIL, "text": "Si se te acaban las tuyas, te _quedas_."},
	{"who": DEVIL, "text": "Ah, y hago ^trampa^. Es *mi* baraja."},
	{"who": PLAYER, "text": "Voy con todo."},
	{"who": DEVIL, "text": "¿_Seguro_?"},
	{"who": PLAYER, "text": "Reparte.", "cue": "deal"},
	{"who": DEVIL, "text": "No hace falta firmar nada. Ya te _sentaste_."},
	{"who": "", "text": "La luz de la lámpara se vuelve roja.", "cue": "red"},
]

## The tutorial: the Devil explains the house rules himself, each lesson the first
## time it matters. Shown only until the player has finished one prologue (then the
## lessons are remembered in user://progress.cfg). Keys are the moments that trigger them.
const TUTORIAL := {
	# right after the intro, before the first card
	"start": [
		{"who": DEVIL, "text": "Esa carta del centro manda.", "point": "pile"},
		{"who": DEVIL, "text": "Tira una del mismo color o del mismo número. Haz clic en ella.", "point": "hand"},
		{"who": DEVIL, "text": "Cada carta que tiras, una ficha al bote. Hazme *comer* y te lo llevas todo."},
	],
	# the player's turn and nothing in hand matches
	"no_match": [
		{"who": DEVIL, "text": "¿Nada? Toca el mazo y roba. Se te acaba el turno.", "point": "draw"},
	],
	# the first time a +2/+4 costs you chips
	"first_attack": [
		{"who": DEVIL, "text": "El bote es mío. Y cada carta que te hago comer, me la cobro de tu alma.", "point": "health"},
		{"who": DEVIL, "text": "Cuando no te quede ninguna... ^bang^."},
	],
	# a Wild card is in the player's hand
	"wild": [
		{"who": DEVIL, "text": "Un Comodín. Va sobre cualquier carta y tú eliges el color.", "point": "hand"},
	],
	# a Replay or Skip card is in the player's hand
	"action": [
		{"who": DEVIL, "text": "Esa es especial. Repetir: tiras otra. Salto: me quedo sin jugar. +2: me como dos y el bote es tuyo.", "point": "hand"},
	],
	# the player is down to two cards
	"all_out": [
		{"who": DEVIL, "text": "Vacía tu mano y me das un golpe de tres. Si llegas.", "point": "hand"},
	],
	# the player is down to one card: the UNO call (the reflex duel)
	"growth": [
		{"who": DEVIL, "text": "Si te quedas con una, la cantas antes que yo.", "point": "hand"},
	],
}

## His powers (enemy_profiles.gd, "powers"): what he says the first time each one goes
## off in a hand. While the tutorial is on he stops to say it all, framing what he did;
## afterwards only the first line is said in passing.
const POWER_LINES := {
	"conjure_wild": [
		{"who": DEVIL, "text": "¿Sin cartas? Yo no robo, forastero. Las *invento*.", "point": "pile"},
		{"who": DEVIL, "text": "Y lo que invento siempre es un +4. _Siempre._"},
	],
	"marked_cards": [
		{"who": DEVIL, "text": "Sé lo que tienes en la mano. Pido el color que menos tienes.", "point": "hand"},
	],
	"steal_card": [
		{"who": DEVIL, "text": "Esa me gusta. Me la quedo.", "point": "hand"},
		{"who": DEVIL, "text": "Cada dos rondas me llevo la mejor que tengas."},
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

## One per round while the hand lasts (the last one repeats).
const TAUNTS: Array[String] = [
	"Juegas bonito. Como un cordero.",
	"La deuda crece.",
	"Tómate tu tiempo. Yo tengo toda la eternidad.",
	"Cada carta que tiras ya era mía.",
	"Respira. Te quedan pocas.",
	"Ya casi.",
]

## Said when the player lands a hit on him (he never really drops).
const HIT_TAUNTS: Array[String] = [
	"Cosquillas.",
	"Casi lo sentí.",
	"Sigue. Me divierte.",
]

## After the inevitable loss; then the map run begins.
const OUTRO: Array[Dictionary] = [
	{"who": DEVIL, "text": "Se acabó."},
	{"who": DEVIL, "text": "No pongas esa cara. Nadie me gana la primera mano.", "cue": "close"},
	{"who": DEVIL, "text": "Tu alma se va conmigo. *Allá abajo*."},
	{"who": DEVIL, "text": "Si la quieres de vuelta, baja a buscarla."},
	{"who": DEVIL, "text": "Llega al fondo y jugamos otra. ^Doble o nada^."},
]


static func taunt_for_round(round_number: int) -> String:
	if TAUNTS.is_empty():
		return ""
	return TAUNTS[clampi(round_number - 1, 0, TAUNTS.size() - 1)]


static func hit_taunt() -> String:
	return HIT_TAUNTS.pick_random() if not HIT_TAUNTS.is_empty() else ""
