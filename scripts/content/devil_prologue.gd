extends RefCounted

## The run's prologue: the bet with the Devil at the cantina table.
## Pure data, edit freely. Each line is {"who": speaker, "text": what is said}.
## who == "" is narration (shown in italics, no name plate).
## The rules of the fight itself live in enemy_profiles.gd ("diablo").

const DEVIL := "LUCIFER"
const PLAYER := "TÚ"

## Before the first card: the table is already set behind the letterbox.
const INTRO: Array[Dictionary] = [
	{"who": "", "text": "La cantina se vacía. El piano deja de sonar a media canción."},
	{"who": "", "text": "Al fondo hay una mesa que hace un momento no estaba ahí. Un hombre de traje rojo baraja sin mirar las cartas."},
	{"who": DEVIL, "text": "Siéntate, forastero. Llevas toda la noche perdiendo contra borrachos... ¿no quieres perder contra alguien que valga la pena?"},
	{"who": PLAYER, "text": "No me queda ni un peso."},
	{"who": DEVIL, "text": "No quiero tu dinero. Quiero lo que llevas debajo de la camisa. Ese foquito tibio que llamas alma."},
	{"who": DEVIL, "text": "Una mano. Si ganas, te llevas todo lo que ha pasado por las mesas de esta cantina. Si pierdo... bueno. Yo no pierdo."},
	{"who": PLAYER, "text": "Reparte."},
	{"who": DEVIL, "text": "Así me gusta. No hace falta tinta: firmaste en cuanto te sentaste."},
	{"who": "", "text": "Las velas se tiñen de rojo. La baraja huele a azufre."},
]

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
	{"who": DEVIL, "text": "No pongas esa cara. Nadie me ha ganado la primera mano. Ni siquiera Él."},
	{"who": "", "text": "Algo tibio y ligero se desprende de tu pecho y cae en el bolsillo de su chaleco."},
	{"who": DEVIL, "text": "Pero me caes bien, forastero. Tu alma la guardo allá abajo, bajo nueve círculos."},
	{"who": DEVIL, "text": "Baja por ella. Cada círculo tiene su dueño, y cada dueño juega peor que yo... aunque no mucho."},
	{"who": DEVIL, "text": "Si llegas al fondo, volvemos a jugar. Doble o nada."},
	{"who": "", "text": "El piso de la cantina se abre como una boca."},
]


static func taunt_for_round(round_number: int) -> String:
	if TAUNTS.is_empty():
		return ""
	return TAUNTS[clampi(round_number - 1, 0, TAUNTS.size() - 1)]


static func hit_taunt() -> String:
	return HIT_TAUNTS.pick_random() if not HIT_TAUNTS.is_empty() else ""
