extends RefCounted

## The run's prologue: the bet with the Devil at the cantina table.
## Pure data, edit freely. Each line is {"who": speaker, "text": what is said}.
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
##   "deal"    he gathers his cards, yours arrive (with your arms and the HUD)
##   "red"     the lamp turns red
## Points the tutorial can frame: "pile", "hand", "draw", "health", "log".

## Before the first card. The shot is built up as it is read.
const INTRO: Array[Dictionary] = [
	{"who": "", "text": "La cantina se vacía. El piano deja de sonar a media canción.", "cue": "dark"},
	{"who": "", "text": "Al fondo, una lámpara parpadea sobre una mesa que hace un momento no estaba ahí.", "cue": "lamp"},
	{"who": "", "text": "La silla de enfrente está vacía. Hasta que deja de estarlo.", "cue": "appear"},
	{"who": DEVIL, "text": "Siéntate, forastero. Llevas toda la noche perdiendo contra borrachos... ¿no quieres perder contra alguien que valga la pena?", "cue": "close"},
	{"who": PLAYER, "text": "No me queda ni un peso.", "cue": "sit"},
	{"who": DEVIL, "text": "No quiero tu dinero. Quiero lo que llevas debajo de la camisa. Ese foquito tibio que llamas alma."},
	{"who": DEVIL, "text": "Una mano. Si ganas, te llevas todo lo que ha pasado por las mesas de esta cantina. Si pierdo... bueno. Yo no pierdo."},
	{"who": DEVIL, "text": "Y para que no digas que no te avisé: hago trampa. Es mi baraja, son mis reglas."},
	{"who": PLAYER, "text": "Reparte.", "cue": "deal"},
	{"who": DEVIL, "text": "Así me gusta. No hace falta tinta: firmaste en cuanto te sentaste."},
	{"who": "", "text": "La luz de la lámpara se vuelve roja. La baraja huele a azufre.", "cue": "red"},
]

## The tutorial: the Devil explains the house rules himself, each lesson the first
## time it matters. Shown only until the player has finished one prologue (then the
## lessons are remembered in user://progress.cfg). Keys are the moments that trigger them.
const TUTORIAL := {
	# right after the intro, before the first card
	"start": [
		{"who": DEVIL, "text": "Reglas de la casa. Esa carta del centro manda.", "point": "pile"},
		{"who": DEVIL, "text": "Tira una de tus cartas que tenga su mismo color o su mismo número. Haz clic en ella.", "point": "hand"},
		{"who": DEVIL, "text": "Cada carta que me tiras me hace daño. A ver si me sacas sangre."},
	],
	# the player's turn and nothing in hand matches
	"no_match": [
		{"who": DEVIL, "text": "¿Nada que tirar? Entonces roba una carta. Pero ojo: robar termina tu turno.", "point": "draw"},
	],
	# after his first shot
	"first_attack": [
		{"who": DEVIL, "text": "Ah, y se me olvidaba: al final de cada ronda, disparo.", "point": "health"},
		{"who": DEVIL, "text": "Esa es tu vida. Cuando llegue a cero, se acabó."},
	],
	# a Wild card is in the player's hand
	"wild": [
		{"who": DEVIL, "text": "Tienes un Wild, un comodín: va sobre cualquier carta, y tú eliges el color que sigue.", "point": "hand"},
	],
	# a Replay or Skip card is in the player's hand
	"action": [
		{"who": DEVIL, "text": "Tienes una carta especial. Replay te deja tirar otra carta enseguida; Skip me quita mi próxima jugada.", "point": "hand"},
	],
	# the player is down to two cards
	"all_out": [
		{"who": DEVIL, "text": "Si vacías tu mano, me das un golpe de tres y te reparto cartas nuevas. Si llegas.", "point": "hand"},
	],
	# his attack has grown for the first time
	"growth": [
		{"who": DEVIL, "text": "¿Notaste? Cada disparo pesa más que el anterior. La deuda crece, forastero.", "point": "log"},
	],
}

## His powers (enemy_profiles.gd, "powers"): what he says the first time each one goes
## off in a hand. While the tutorial is on he stops to say it all, framing what he did;
## afterwards only the first line is said in passing.
const POWER_LINES := {
	"conjure_wild": [
		{"who": DEVIL, "text": "¿Que no tengo qué tirar? Yo no robo cartas, forastero. Las invento.", "point": "pile"},
		{"who": DEVIL, "text": "Cuando no puedo jugar, un comodín aparece en mi mano. Siempre."},
	],
	"marked_cards": [
		{"who": DEVIL, "text": "Y conozco tu mano mejor que tú. Mis comodines piden el color que menos tienes.", "point": "hand"},
	],
	"steal_card": [
		{"who": DEVIL, "text": "Esa carta te quedaba grande. Mejor me la quedo yo.", "point": "hand"},
		{"who": DEVIL, "text": "Cada dos rondas me llevo lo mejor que tengas. Considéralo un adelanto de tu alma."},
	],
}

## One per round while the hand lasts (the last one repeats).
const TAUNTS: Array[String] = [
	"Qué bonito juegas. Como un corderito.",
	"¿Sientes eso? Es la deuda, creciendo.",
	"Yo inventé este juego, ¿sabías? Antes de que existiera el color rojo.",
	"Cada carta que tiras ya era mía.",
	"Respira hondo. Te quedan pocas.",
	"Ya casi... ya casi...",
]

## Said when the player lands a hit on him (he never really drops).
const HIT_TAUNTS: Array[String] = [
	"Cosquillas.",
	"Ay. Casi lo sentí.",
	"Sigue, sigue. Me divierte.",
]

## After the inevitable loss; then the map run begins.
const OUTRO: Array[Dictionary] = [
	{"who": DEVIL, "text": "Y así, sin más, se acaba."},
	{"who": DEVIL, "text": "No pongas esa cara. Nadie me ha ganado la primera mano. Ni siquiera Él.", "cue": "close"},
	{"who": "", "text": "Algo tibio y ligero se desprende de tu pecho y cae en el bolsillo de su chaleco."},
	{"who": DEVIL, "text": "Pero me caes bien, forastero. Tu alma la guardo allá abajo, bajo nueve círculos."},
	{"who": DEVIL, "text": "Baja por ella. Cada círculo tiene su dueño, y cada dueño juega peor que yo... aunque no mucho."},
	{"who": DEVIL, "text": "Si llegas al fondo, volvemos a jugar. Doble o nada."},
	{"who": "", "text": "El piso de la cantina se abre como una boca.", "cue": "dark"},
]


static func taunt_for_round(round_number: int) -> String:
	if TAUNTS.is_empty():
		return ""
	return TAUNTS[clampi(round_number - 1, 0, TAUNTS.size() - 1)]


static func hit_taunt() -> String:
	return HIT_TAUNTS.pick_random() if not HIT_TAUNTS.is_empty() else ""
