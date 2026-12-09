extends Control

## What is at stake and what just happened, drawn by hand (at half resolution, like the 3D):
## - top left, a saloon's chalk slate on a nail: "Tú ..... 14" / "Él ..... 666". A hit: the
##   chalk strikes the old number, writes the new one, a small "-2" hangs beside it, and the
##   slate swings. A chalk arrow points at whoever's turn it is. (Fight-game bars, 9/12: "no
##   encaja con el juego".) The pot's count is over the plate on the table (duel_view).
## - right side, the ledger: a few torn paper strips, the newest on top, saying what happened
##   ("Él roba 2", "Saca un Comodín de la nada"...). They slide in, older ones fade.

const RYE := preload("res://assets/fonts/SpecialElite-Regular.ttf")
const HAND := preload("res://assets/fonts/IMFellEnglish-Regular.ttf")   # (was PatrickHand: "esa fuente horrible")
const INK := Color("#120b08")
const PAPER := Color("#e9dcbc")
const BLOOD := Color("#c8321e")
const CHIP_COLS := [Color("#d8cfb8"), Color("#a5261c"), Color("#2b4a8c"), Color("#c99a2e")]
const MAX_LINES := 5
const EMBER := Color("#ff7a2a")

var _you := 20
var _you_max := 20
var _you_trail := 20.0
var _you_pop := {}          # {n: change, t: seconds since}
var _him := 0
var _him_max := 1
var _him_trail := 0.0
var _him_pop := {}
var _him_name := "Él"
var _turn := 1.0            # 1 your turn, 0 his (eased)
var _turn_mine := true
var _pot := 0
var _pot_kick := 0.0
var _primed := false
var _his_cards := 0
var _deck := 0
var _swing := 0.0
var _swing_v := 0.0
var _primed_name := ""
var _gold := -1             # your money on the run (-1: none to show, the prologue)

var _max := 20
var _count := 20
var _gone := {}             # chip index -> seconds since it left (for its pop)
var _next := 0              # how many his next charge takes
var _next_soon := false     # ...at the end of this round
var _hurt := 0.0
var _time := 0.0
var _lines: Array = []      # [{text, tone, age}]
var _shown := 1.0           # faded out in cinematics


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func reset(count: int, max_count := 20) -> void:
	_max = max_count
	_count = count
	_you = count
	_you_trail = count
	_you_pop = {}
	_him_pop = {}
	_gone.clear()
	_lines.clear()


## A chip left your stacks (the hop on the table just started).
func chip_lost(count: int) -> void:
	while _count > count:
		_count -= 1
		_gone[_count] = 0.0
		_hurt = 1.0
	_count = count


func set_count(count: int) -> void:
	if count < _count:
		chip_lost(count)
	else:
		_count = count


## Both lives, every frame (the animated counts: they move in step with the chips on the table).
func set_bars(you: int, you_max: int, him: int, him_max: int, him_name: String) -> void:
	_him_name = him_name
	if not _primed or him_name != _primed_name:
		# a new table: no "+666" for the stack that was already there
		_primed = true
		_primed_name = him_name
		_him = him
		_him_trail = him
		_you = you
		_you_trail = you
	_you_max = maxi(you_max, you)
	_him_max = maxi(him_max, him)
	_you_pop = _track(_you, you, _you_pop)
	_him_pop = _track(_him, him, _him_pop)
	_you = you
	_him = him


## A change starts (or adds to) the pop: hits close together read as one "-3", not three "-1".
func _track(old: int, now: int, pop: Dictionary) -> Dictionary:
	if now == old:
		return pop
	var p := pop.duplicate()
	if float(p.get("t", 9.0)) < 0.9 and signi(int(p.get("n", 0))) == signi(now - old):
		p["n"] = int(p["n"]) + now - old
	else:
		p["n"] = now - old
		p["from"] = old
	p["t"] = 0.0
	_swing_v += (0.35 if now < old else -0.2)
	return p


## The small print under the rule: his cards (in step with the fan) and the deck.
func set_info(his_cards: int, deck: int) -> void:
	_his_cards = his_cards
	_deck = deck


func set_gold(n: int) -> void:
	_gold = n


func set_turn(mine: bool) -> void:
	_turn_mine = mine


func set_pot(n: int) -> void:
	if n != _pot:
		_pot_kick = 1.0
	_pot = n


func set_next(amount: int, soon: bool) -> void:
	_next = amount
	_next_soon = soon


func log_line(text: String, tone := "") -> void:
	_lines.push_front({"text": text, "tone": tone, "age": 0.0})
	if _lines.size() > MAX_LINES:
		_lines.resize(MAX_LINES)


func set_shown(on: bool) -> void:
	create_tween().tween_property(self, "_shown", 1.0 if on else 0.0, 0.35)


func _process(delta: float) -> void:
	_time += delta
	_hurt = maxf(_hurt - delta * 1.2, 0.0)
	_turn = move_toward(_turn, 1.0 if _turn_mine else 0.0, delta * 4.0)
	_pot_kick = maxf(_pot_kick - delta * 4.0, 0.0)
	# the slate swings on its nail when the chalk hits it, and settles
	_swing_v += (-_swing * 40.0 - _swing_v * 4.0) * delta
	_swing += _swing_v * delta
	for pop: Dictionary in [_you_pop, _him_pop]:
		if pop.has("t"):
			pop["t"] = float(pop["t"]) + delta
	# the lost bit lingers a moment, then drains down to the bar
	_you_trail = _drain(_you_trail, _you, _you_pop, delta)
	_him_trail = _drain(_him_trail, _him, _him_pop, delta)
	for k: int in _gone.keys():
		_gone[k] = float(_gone[k]) + delta
	for l: Dictionary in _lines:
		l["age"] = float(l["age"]) + delta
	modulate.a = _shown
	queue_redraw()


func _drain(trail: float, v: int, pop: Dictionary, delta: float) -> float:
	if trail < v:
		return float(v)
	if float(pop.get("t", 9.0)) < 0.45:
		return trail
	return move_toward(trail, v, maxf((trail - v) * 4.0, 1.0) * delta * 1.5)


func _draw() -> void:
	if _shown <= 0.01:
		return
	_draw_soul()
	_draw_ledger()


func _draw_soul() -> void:
	var u := size.y / 720.0
	# a rusted tin sign hung on two chains from a nail, top left: who has what, whose turn
	# (9/12: the green chalk slate looked like a school game: "ponlo más rusty")
	var nail := Vector2(176.0 * u, 14.0 * u)
	var sz := Vector2(300.0, 176.0) * u
	draw_set_transform(nail, _swing, Vector2.ONE)
	var top := Vector2(-sz.x * 0.5, 24.0 * u)
	for side: float in [0.2, 0.8]:
		_chain(top + Vector2(sz.x * side, 4.0 * u), Vector2.ZERO, u)
	draw_circle(Vector2.ZERO, 4.5 * u, Color(0.16, 0.11, 0.08))
	draw_circle(Vector2(-1, -1) * u, 2.0 * u, Color(0.42, 0.3, 0.2))
	var frame := Rect2(top, sz)
	_scrap(Rect2(frame.position + Vector2(5, 7) * u, frame.size), Color(0, 0, 0, 0.55))
	# (9/12: the hand-drawn blotches read "dibujado, no textura real": now a corroded-iron
	# texture made from layered noise (_rust_texture), laid inside the sign's outline only)
	_textured(frame, Color(0.42, 0.36, 0.33))          # the rim: the same iron, in shadow
	var board := frame.grow(-7.0 * u)
	_textured(board, Color.WHITE)
	# a soft dark band inside the rim, so the sheet sits in it
	draw_rect(Rect2(board.position, Vector2(board.size.x, 4.0 * u)), Color(0, 0, 0, 0.25))
	# a bolt in each corner
	for k: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		var b := board.position + Vector2(9.0, 9.0) * u + (board.size - Vector2(18.0, 18.0) * u) * k
		draw_circle(b + Vector2(1, 1.5) * u, 3.6 * u, Color(0, 0, 0, 0.5))
		draw_circle(b, 3.4 * u, Color("#3a2418"))
		draw_circle(b - Vector2(1, 1) * u, 1.4 * u, Color("#8a5a36"))
	var chalk := Color(0.9, 0.83, 0.66, 0.95)
	var chalk_dim := Color(0.88, 0.8, 0.64, 0.7)
	var red := Color(0.85, 0.2, 0.08)
	var low := _you <= 5
	var x0 := board.position.x + 18.0 * u
	# 1) your soul: what it is, and how much is left, big (9/12: "no deja claro mi vida")
	var y1 := board.position.y + board.size.y * 0.24
	_chalk_text(Vector2(x0, y1), "TU ALMA", int(17 * u), chalk_dim if _turn < 0.5 else chalk)
	var big := str(_you)
	var bfs := int(46 * u)
	var bw := HAND.get_string_size(big, HORIZONTAL_ALIGNMENT_LEFT, -1, bfs).x
	var bt: float = _you_pop.get("t", 9.0)
	var bump := 1.0 + 0.25 * maxf(1.0 - bt / 0.35, 0.0)
	var big_at := Vector2(board.end.x - 18.0 * u - bw, y1 + 18.0 * u)
	_chalk_text(big_at, big, int(bfs * bump), red if low else chalk)
	_chalk_text(big_at + Vector2(-46.0 * u, -6.0 * u), "fichas", int(16 * u), chalk_dim)
	var n: int = _you_pop.get("n", 0)
	if n != 0 and bt < 2.0:
		var na := clampf(1.0 - (bt - 1.2) / 0.8, 0.0, 1.0)
		_chalk_text(big_at + Vector2(-46.0 * u, -30.0 * u), ("%d" % n) if n < 0 else ("+%d" % n), int(22 * u), Color(red if n < 0 else Color(0.7, 0.95, 0.55), na))
	# the chips themselves, in a row of fives: full ones you still have, hollow ones you lost
	var total := maxi(_you_max, _you)
	var per_row := 10
	var r := 5.2 * u
	var gap := 12.6 * u
	var cy := y1 + 13.0 * u
	for i: int in range(mini(total, 30)):
		var row := i / per_row
		var col := i % per_row
		var c := Vector2(x0 + r + col * gap + (col / 5) * 4.0 * u, cy + row * gap)
		if i < _you:
			var tint: Color = CHIP_COLS[(i / 5) % CHIP_COLS.size()]
			if low:
				tint = red.lerp(Color.WHITE, 0.15 + 0.15 * sin(_time * 8.0))
			draw_circle(c + Vector2(0.8, 1.2) * u, r, Color(0, 0, 0, 0.5))
			draw_circle(c, r, tint)
			draw_arc(c, r * 0.62, 0.0, TAU, 12, Color(1, 1, 1, 0.45), maxf(1.0 * u, 1.0))
		else:
			draw_arc(c, r * 0.9, 0.0, TAU, 12, Color(chalk_dim, 0.4), maxf(1.2 * u, 1.0))
	# 2) his line, small: the arrow says whose turn it is
	var y2 := board.position.y + board.size.y * 0.64
	_chalk_text(Vector2(x0 + 22.0 * u, y2), _him_name, int(20 * u), chalk_dim)
	var hs := str(_him)
	var hw := HAND.get_string_size(hs, HORIZONTAL_ALIGNMENT_LEFT, -1, int(20 * u)).x
	_chalk_text(Vector2(board.end.x - 18.0 * u - hw, y2), hs, int(20 * u), chalk_dim)
	var ay: float = lerpf(y2, y1 + 18.0 * u, _turn) - 6.0 * u
	var ax := board.position.x + 4.0 * u + sin(_time * 4.0) * 2.0 * u
	var w := maxf(2.5 * u, 1.5)
	draw_line(Vector2(ax, ay), Vector2(ax + 14.0 * u, ay), chalk, w)
	draw_line(Vector2(ax + 14.0 * u, ay), Vector2(ax + 9.0 * u, ay - 4.0 * u), chalk, w)
	draw_line(Vector2(ax + 14.0 * u, ay), Vector2(ax + 9.0 * u, ay + 4.0 * u), chalk, w)
	# 3) the small print: his hand, the deck, your gold
	var ly := board.position.y + board.size.y * 0.78
	draw_line(Vector2(board.position.x + 14.0 * u, ly), Vector2(board.end.x - 14.0 * u, ly + 2.0 * u), Color(chalk_dim, 0.35), maxf(2.0 * u, 1.0))
	var iy := board.position.y + board.size.y * 0.95
	var ifs := int(17 * u)
	var hand_col := chalk_dim
	if _his_cards == 1:
		hand_col = Color(0.85, 0.2, 0.1, 0.75 + 0.25 * sin(_time * 9.0))     # one card: ¡UNO! coming
	_chalk_text(Vector2(board.position.x + 16.0 * u, iy), "Su mano %d" % _his_cards, ifs, hand_col)
	var deck_txt := "Mazo %d" % _deck
	var dw := HAND.get_string_size(deck_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, ifs).x
	_chalk_text(Vector2(board.get_center().x - dw * 0.5, iy), deck_txt, ifs, chalk_dim)
	if _gold >= 0:
		var gold_txt := "Oro %d" % _gold
		var gw := HAND.get_string_size(gold_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, ifs).x
		var gx := board.end.x - 16.0 * u - gw
		_chalk_text(Vector2(gx, iy), gold_txt, ifs, Color(0.95, 0.78, 0.35, 0.95))
		var coin := Vector2(gx - 9.0 * u, iy - 5.0 * u)
		draw_circle(coin, 4.5 * u, Color(0.85, 0.62, 0.2))
		draw_arc(coin, 2.6 * u, 0.0, TAU, 10, Color(0.55, 0.36, 0.1), maxf(1.0 * u, 1.0))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## One line of the slate: "Tú ........ 14". When it changes, the chalk strikes the old number,
## writes the new one beside it a stroke at a time, and a small "-2" hangs there a moment.
func _chalk_row(board: Rect2, y: float, label: String, v: int, pop: Dictionary, low: bool, u: float) -> void:
	var chalk := Color(0.9, 0.83, 0.66, 0.95)       # (worn white paint)
	var red := Color(0.8, 0.15, 0.07, 1.0)           # (red paint, gone dark)
	var fs := int(30 * u)
	var x0 := board.position.x + 40.0 * u
	_chalk_text(Vector2(x0, y), label, fs, chalk)
	var lw := HAND.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var t: float = pop.get("t", 9.0)
	var from: int = pop.get("from", v)
	var nx := board.end.x - 52.0 * u      # (the last 40: the "-2" column, inside the sheet)
	var num_col := red if low else chalk
	var new_s := str(v)
	var nw := HAND.get_string_size(new_s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var dots_end := nx - nw - 8.0 * u
	if t < 0.9 and from != v:
		# the old number, struck out, fading as the new one goes up
		var old_s := str(from)
		var ow := HAND.get_string_size(old_s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var oa := clampf(1.0 - (t - 0.45) / 0.45, 0.0, 1.0)
		var op := Vector2(nx - ow, y)
		_chalk_text(op, old_s, fs, Color(chalk, chalk.a * oa))
		var k := clampf(t / 0.25, 0.0, 1.0)
		draw_line(op + Vector2(-3, -fs * 0.3), op + Vector2(-3 + (ow + 6) * k, -fs * 0.42), Color(red, oa), maxf(3.0 * u, 1.5))
		var wk := clampf((t - 0.3) / 0.45, 0.0, 1.0)
		var shown := new_s.substr(0, int(ceil(new_s.length() * wk)))
		if shown != "":
			_chalk_text(Vector2(nx - nw, y - (1.0 - wk) * 4.0 * u), shown, fs, num_col)
		dots_end = minf(dots_end, nx - ow - 8.0 * u)
	else:
		_chalk_text(Vector2(nx - nw, y), new_s, fs, num_col)
	if low:
		# circled twice in red chalk, like a debt that is due
		var cc := Vector2(nx - nw * 0.5, y - fs * 0.32)
		var wob := 1.0 + 0.04 * sin(_time * 6.0)
		draw_arc(cc, (nw * 0.5 + 9.0 * u) * wob, 0.3, TAU + 0.1, 24, Color(red, 0.8), maxf(2.0 * u, 1.0))
	# dotted leader between the name and the number
	var dx := x0 + lw + 8.0 * u
	while dx < dots_end:
		draw_circle(Vector2(dx, y - 4.0 * u), 1.3 * u, Color(chalk, 0.45))
		dx += 9.0 * u
	var n: int = pop.get("n", 0)
	if n != 0 and t < 2.2:
		var a := clampf(1.0 - (t - 1.4) / 0.8, 0.0, 1.0) * clampf(t / 0.15, 0.0, 1.0)
		var txt := ("%d" % n) if n < 0 else ("+%d" % n)
		_chalk_text(Vector2(board.end.x - 44.0 * u, y - 2.0 * u), txt, int(24 * u), Color(red if n < 0 else Color(0.75, 0.95, 0.6), a))


## Chalk: the words twice, a hair apart and faint, so the edge is dusty rather than crisp.
func _chalk_text(at: Vector2, text: String, fs: int, col: Color) -> void:
	draw_string(HAND, at + Vector2(1.2, 0.8), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(col, col.a * 0.35))
	draw_string(HAND, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## A steady pseudo-random 0..1 (the rust stays where it is, frame to frame).
func _h(i: int) -> float:
	return fposmod(sin(i * 12.9898 + 4.1) * 43758.5453, 1.0)


func _chain(a: Vector2, b: Vector2, u: float) -> void:
	var n := 7
	for i: int in range(n):
		var p := a.lerp(b, (i + 0.5) / n)
		var d := (b - a).normalized()
		var link := 3.2 * u
		if i % 2 == 0:
			draw_arc(p, link, 0.0, TAU, 8, Color("#3a2a20"), maxf(1.6 * u, 1.0))
		else:
			draw_line(p - d * link, p + d * link, Color("#4a3426"), maxf(2.2 * u, 1.0))


func _chalk_skull(c: Vector2, r: float) -> void:
	var col := Color(0.62, 0.09, 0.05, 0.75)     # (scratched in red)
	var w := maxf(r * 0.18, 1.0)
	draw_arc(c, r, PI * 0.85, PI * 2.15, 14, col, w)
	draw_line(c + Vector2(-r * 0.8, r * 0.45), c + Vector2(-r * 0.5, r * 1.05), col, w)
	draw_line(c + Vector2(r * 0.8, r * 0.45), c + Vector2(r * 0.5, r * 1.05), col, w)
	draw_line(c + Vector2(-r * 0.5, r * 1.05), c + Vector2(r * 0.5, r * 1.05), col, w)
	draw_circle(c + Vector2(-r * 0.38, 0.0), r * 0.24, col)
	draw_circle(c + Vector2(r * 0.38, 0.0), r * 0.24, col)
	for i: int in range(3):
		var x := -r * 0.25 + r * 0.25 * i
		draw_line(c + Vector2(x, r * 0.75), c + Vector2(x, r * 1.05), col, w * 0.8)


func _smudge(c: Vector2, r: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for i: int in range(12):
		var ang := TAU * i / 12.0
		pts.append(c + Vector2(cos(ang) * r.x, sin(ang) * r.y))
	draw_colored_polygon(pts, col)


func _draw_ledger() -> void:
	var u := size.y / 720.0
	var x := size.x - 300.0 * u
	var y := 250.0 * u      # (below his speech bubbles, which sit up there)
	for i: int in range(_lines.size()):
		var l: Dictionary = _lines[i]
		var age: float = l["age"]
		var slide := clampf(age / 0.25, 0.0, 1.0)
		slide = 1.0 - pow(1.0 - slide, 3.0)
		var fade := clampf(1.0 - i * 0.18, 0.25, 1.0) * clampf(1.6 - (age - 8.0) * 0.2, 0.25, 1.0)
		var text: String = l["text"]
		var sz := int((20 if i == 0 else 17) * u)
		var tw := HAND.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
		var rect := Rect2(Vector2(x + (1.0 - slide) * 260.0 * u, y), Vector2(minf(tw + 28.0 * u, 290.0 * u), sz + 14.0 * u))
		var tilt := sin(i * 3.1 + text.length()) * 0.02
		draw_set_transform(rect.get_center(), tilt, Vector2.ONE)
		var local := Rect2(-rect.size * 0.5, rect.size)
		var paper := PAPER
		var ink := INK
		match str(l["tone"]):
			"bad":
				paper = Color("#2a120d")
				ink = Color("#ff8a66")
			"cheat":
				paper = Color("#120a08")
				ink = Color("#ff4a2a")
			"good":
				paper = Color("#dfe6c4")
		_scrap(Rect2(local.position + Vector2(3, 4) * u, local.size), Color(0, 0, 0, 0.45 * fade))
		_scrap(local, Color(paper, fade))
		draw_string(HAND, local.position + Vector2(14.0 * u, sz + 2.0 * u), text, HORIZONTAL_ALIGNMENT_LEFT, 270.0 * u, sz, Color(ink, fade))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		y += rect.size.y + 8.0 * u


## A torn paper shape (its edge wobbles a little, steady: seeded by where it is).
## The torn outline filled with the rust texture (its uvs follow the rect: nothing spills out).
func _textured(r: Rect2, tint: Color) -> void:
	var pts := _scrap_pts(r)
	var uvs := PackedVector2Array()
	for p: Vector2 in pts:
		uvs.append((p - r.position) / r.size)
	draw_polygon(pts, PackedColorArray([tint]), uvs, _rust_texture())


static var _rust_tex: ImageTexture


## Corroded iron, made once: an orange-brown rust ground (fbm) with darker blooms, pits eaten into
## it (cellular), rust run-off streaking down, fine grain, and islands of an old grey-green
## paint still clinging, chipped at the edges.
static func _rust_texture() -> ImageTexture:
	if _rust_tex != null:
		return _rust_tex
	var w := 288
	var h := 156
	var ground := FastNoiseLite.new()
	ground.seed = 7
	ground.fractal_octaves = 5
	ground.frequency = 0.018
	var pits := FastNoiseLite.new()
	pits.seed = 11
	pits.noise_type = FastNoiseLite.TYPE_CELLULAR
	pits.frequency = 0.09
	pits.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	var paint := FastNoiseLite.new()
	paint.seed = 23
	paint.fractal_octaves = 4
	paint.frequency = 0.012
	var grain := FastNoiseLite.new()
	grain.seed = 31
	grain.frequency = 0.6
	var streak := FastNoiseLite.new()
	streak.seed = 41
	streak.frequency = 0.05
	var dark := Color("#2a140b")
	var rust := Color("#5e3119")
	var orange := Color("#945024")
	var old_paint := Color("#5b5f52")
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y: int in range(h):
		for x: int in range(w):
			var g := ground.get_noise_2d(x, y) * 0.5 + 0.5
			var c := dark.lerp(rust, smoothstep(0.15, 0.55, g)).lerp(orange, smoothstep(0.6, 0.85, g))
			# run-off: streaks hanging down from the top (stretched noise)
			var st := streak.get_noise_2d(x * 1.0, y * 0.08) * 0.5 + 0.5
			c = c.darkened(smoothstep(0.62, 0.8, st) * 0.35 * (1.0 - float(y) / h * 0.5))
			# old paint, flaking: where it holds, a lighter edge where it chips
			var pv := paint.get_noise_2d(x, y) * 0.5 + 0.5
			if pv > 0.66:
				var hold := smoothstep(0.66, 0.72, pv)
				c = c.lerp(old_paint.darkened(0.25 * (1.0 - g)), hold * 0.85)
				if pv < 0.685:
					c = c.lightened(0.18)
			# pits: little dark craters
			var pd := pits.get_noise_2d(x, y)
			if pd < -0.86:
				c = c.darkened(0.55)
			c = c.lightened(grain.get_noise_2d(x, y) * 0.08)
			img.set_pixel(x, y, c)
	_rust_tex = ImageTexture.create_from_image(img)
	return _rust_tex


func _scrap_pts(r: Rect2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var n := 10
	var seed_k := r.size.x * 0.13 + r.size.y * 0.7
	for i: int in range(n):
		pts.append(r.position + Vector2(r.size.x * i / n, sin(i * 2.1 + seed_k) * 1.8))
	for i: int in range(4):
		pts.append(r.position + Vector2(r.size.x + sin(i * 1.7 + seed_k) * 1.8, r.size.y * i / 4.0))
	for i: int in range(n):
		pts.append(r.position + Vector2(r.size.x * (1.0 - float(i) / n), r.size.y + sin(i * 2.9 + seed_k) * 1.8))
	for i: int in range(4):
		pts.append(r.position + Vector2(sin(i * 2.3 + seed_k) * 1.8, r.size.y * (1.0 - i / 4.0)))
	return pts


func _scrap(r: Rect2, col: Color) -> void:
	var pts := PackedVector2Array()
	var n := 10
	var seed_k := r.size.x * 0.13 + r.size.y * 0.7
	for i: int in range(n):
		pts.append(r.position + Vector2(r.size.x * i / n, sin(i * 2.1 + seed_k) * 1.8))
	for i: int in range(4):
		pts.append(r.position + Vector2(r.size.x + sin(i * 1.7 + seed_k) * 1.8, r.size.y * i / 4.0))
	for i: int in range(n):
		pts.append(r.position + Vector2(r.size.x * (1.0 - float(i) / n), r.size.y + sin(i * 2.9 + seed_k) * 1.8))
	for i: int in range(4):
		pts.append(r.position + Vector2(sin(i * 2.3 + seed_k) * 1.8, r.size.y * (1.0 - i / 4.0)))
	draw_colored_polygon(pts, col)
