class_name TableStage
extends Control

## The duel screen: the 3D scene (DuelView) plus the 2D layer on top of it:
## the player's own stickman arms holding their hand, the card the player throws,
## captions and the hit flash. Combat logic stays in Encounter; this only replays
## what changed in a round, step by step, and locks the hand meanwhile.

## True while a round is being replayed; the hand should not accept clicks then.
signal busy_changed(busy: bool)
signal devil_bark(text: String)   # a line he says in passing (prototype_ui shows it in his bubble)
signal item_used(id: String)   # one of your objects did its thing (the tray lights it)
signal hands_changed            # the table changed a hand on its own (the UNO duel): redraw the dock

const DuelViewScript = preload("res://scripts/game/ui/duel_view.gd")
const CardViewScript = preload("res://scripts/game/card_view.gd")
const INK := Color(0.078, 0.063, 0.063)
const HAND_CARD := Vector2(116, 136)

var duel: DuelViewScript
var hand_row: Control  # set by the main UI: the player's cards, for the arms to hold
var rest_xf: Callable  # set by the main UI: index -> resting global transform of a fan card

var _fly: Control
var _caption: Label
var _flash: ColorRect
var _arms: Control
var _fists: Control
var _cards_over: TextureRect
var _fists_front: Control
var _discard: Array[Card] = []
var _draw_count := 0
var _active := Card.CardColor.RED
var _time := 0.0
var _run := 0
var _animating := false
var _pending: RefCounted
var _rng := RandomNumberGenerator.new()
var _grip_l := Vector2.ZERO
var _grip_r := Vector2.ZERO
var _override_r := Vector2.INF
var _override_l := Vector2.INF
var _jolt := Vector2.ZERO
var _fid_l := Vector2.ZERO
var _fid_r := Vector2.ZERO
var _fear := 0.0
var _fidget_wait := 4.0
var _indicator: Control
var _ind_px: SubViewportContainer   # (the indicator's picture is drawn in here, low resolution)
var _ind_text: Control              # (and its words over it, crisp)
const IND_SCALE := 0.85
var _eye: Control                 # the Devil's eye: opens over your hand when he reads it
const EYE_PAD := 1.7
var _eye_px: SubViewportContainer # (it is drawn in here, at low resolution)
var _eye_open := 0.0              # 0 shut .. 1 wide
var _eye_look := 0.0              # -1 .. 1 where the pupil is (along your hand)
var _eye_tint := 0.0              # 0..1 the iris takes the color he is going to ask for
var _eye_color := Color.WHITE
var _indicator_card: Card
var _ind_color := Card.CardColor.RED     # the color the indicator shows (follows the pile)
var _ind_pop := 0.0                       # 1 right after a new card lands beside your hand
var _ind_seed := 0                        # the splash's shape
const RYE := preload("res://assets/fonts/SpecialElite-Regular.ttf")
const FELL := preload("res://assets/fonts/IMFellEnglish-Italic.ttf")
## Your chips' count, written over your stacks, and what he collects next.
var _chip_label: Label
var _charge_label: Label
var _chip_hurt := 0.0
var _next_charge := 0
var _charge_in := 1
var _deck_hover := false
## Set by the main UI: what a click on the deck does (draw a card and pass).
var draw_action: Callable = Callable()
var can_draw: Callable = Callable()
## Set by the main UI: the index of the card under the mouse in your fan (-1: none).
var hovered_card: Callable = Callable()
## Set by the main UI: your gold on the run (-1: none, the prologue).
var gold_source: Callable = Callable()
## Use one of your objects (prototype_ui.use_item): called with its id, from a key (1/2/3) or a
## click on its tag.
var item_action: Callable = Callable()
## What he is about to do (under him) and what the card under your mouse would do (over your
## hand): every choice shows its price before you make it. And your streak, over your chips.
var _intent_panel: PanelContainer
var _intent_text: RichTextLabel
var _intent_key := ""
var _intent_pop := 0.0
var _preview_panel: PanelContainer
var _preview_text: RichTextLabel
var _streak_label: Label
var _streak_shown := 0
var _streak_pop := 0.0
var _preview_key := ""


const SoulHudScript := preload("res://scripts/game/ui/soul_hud.gd")
const ItemBarScript := preload("res://scripts/game/ui/item_bar.gd")
## Your objects, top right (item_bar.gd).
var item_bar: Control
const DevilLines := preload("res://scripts/content/devil_prologue.gd")
## He has already said something about this round (prototype_ui then skips its round taunt).
var barked_this_round := false
## Your turn has a fuse: when it burns out you draw and pass on your own.
const TURN_TIME := 15.0
var _turn_left := TURN_TIME
var _tick_at := 0
var _timed_out := false   # the draw that comes is the fuse's: he comments the clock, not the draw
const Encounter := preload("res://scripts/game/encounter.gd")
## Your soul (the chips, up top) and the ledger of what happened (soul_hud.gd).
var soul: Control


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.randomize()
	duel = DuelViewScript.new()
	duel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(duel)
	var film := ColorRect.new()
	film.set_anchors_preset(Control.PRESET_FULL_RECT)
	film.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fm := ShaderMaterial.new()
	fm.shader = preload("res://resources/shaders/film_look.gdshader")
	film.material = fm
	add_child(film)
	_arms = _layer()
	_fly = _layer()
	_fists = _layer()
	# your cards above your drawn hands: the duel renders them on their own layer (a twin
	# camera); shown here with the same dither as the 3D picture
	_cards_over = TextureRect.new()
	_cards_over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cards_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cards_over.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cards_over.stretch_mode = TextureRect.STRETCH_SCALE
	_cards_over.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_cards_over.texture = duel.cards_viewport.get_texture()
	# (no dither material: it does not keep the transparency)
	add_child(_cards_over)
	# a hand doing something else (pointing, reaching, throwing) is drawn here, in front of the
	# cards; the one still holding the fan stays behind them
	_fists_front = _layer()
	_fists_front.draw.connect(_draw_hands_front)
	# your hands: drawn (Gemini, assets/ui/hands), the sleeve carried on down off the screen
	_arms.draw.connect(_draw_sleeves)
	_fists.draw.connect(_draw_hands)
	var hm := ShaderMaterial.new()
	hm.shader = preload("res://resources/shaders/comic_panel.gdshader")
	hm.set_shader_parameter("px", 3.0)
	hm.set_shader_parameter("grain", 0.03)
	# (the hands boil a little like the comic, but no page dirt on them)
	hm.set_shader_parameter("boil", 0.6)
	hm.set_shader_parameter("stains", 0.0)
	hm.set_shader_parameter("edge_dirt", 0.0)
	hm.set_shader_parameter("bleed", 0.3)
	_fists.material = hm
	_fists_front.material = hm
	_caption = Label.new()
	_caption.theme_type_variation = &"HeaderLabel"
	_caption.add_theme_font_size_override("font_size", 40)
	_caption.add_theme_font_override("font", preload("res://assets/fonts/IMFellEnglish-Regular.ttf"))
	_caption.add_theme_color_override("font_outline_color", INK)
	_caption.add_theme_constant_override("outline_size", 12)
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.modulate.a = 0.0
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_caption)
	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1, 0.35, 0.2, 0)
	add_child(_flash)
	# the card in play: its picture drawn at low resolution and blown up with hard pixels, like
	# the 3D; its words over it, crisp (9/12: "ponlo más en la esquina... pixélalo un poco")
	_indicator = Control.new()
	_indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_indicator.draw.connect(_draw_indicator.bind(false))
	_ind_px = SubViewportContainer.new()
	_ind_px.stretch = true
	_ind_px.stretch_shrink = duel.PIXEL_SHRINK
	_ind_px.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ind_px.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ind_vp := SubViewport.new()
	ind_vp.transparent_bg = true
	ind_vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_ind_px.add_child(ind_vp)
	ind_vp.add_child(_indicator)
	add_child(_ind_px)
	_ind_text = Control.new()
	_ind_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ind_text.draw.connect(_draw_indicator.bind(true))
	add_child(_ind_text)
	_eye = Control.new()
	_eye.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_eye.draw.connect(_draw_eye)
	_eye.visible = false
	# drawn at half resolution and blown up with hard pixels, like the 3D (not a crisp sticker)
	_eye_px = SubViewportContainer.new()
	_eye_px.stretch = true
	_eye_px.stretch_shrink = duel.PIXEL_SHRINK
	_eye_px.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_eye_px.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var eye_vp := SubViewport.new()
	eye_vp.transparent_bg = true
	eye_vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_eye_px.add_child(eye_vp)
	eye_vp.add_child(_eye)
	add_child(_eye_px)
	_chip_label = Label.new()
	_chip_label.add_theme_font_override("font", RYE)
	_chip_label.add_theme_font_size_override("font_size", 40)
	_chip_label.add_theme_color_override("font_color", Color("#f1e3c2"))
	_chip_label.add_theme_color_override("font_outline_color", INK)
	_chip_label.add_theme_constant_override("outline_size", 12)
	_chip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_chip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_chip_label)
	# his omen: a scorched tag hanging under the life sign (dark, ember edge, his colors)
	var omen := _note_panel(Color(0.06, 0.03, 0.025, 0.78), Color(0.5, 0.15, 0.07), "", Color.BLACK, 16)
	_intent_panel = omen[0]
	_intent_text = omen[1]
	# the price of a card: a slip of paper over the card under your mouse (your colors: paper, ink)
	var slip := _note_panel(Color(0.06, 0.03, 0.025, 0.82), Color(0.35, 0.22, 0.14), "", Color.BLACK, 15)
	_preview_panel = slip[0]
	_preview_text = slip[1]
	_streak_label = _note_label(26, Color("#ffc46a"))
	_streak_label.add_theme_font_override("font", preload("res://assets/fonts/IMFellEnglish-Regular.ttf"))
	_charge_label = Label.new()
	_charge_label.add_theme_font_override("font", FELL)
	_charge_label.add_theme_font_size_override("font_size", 17)
	_charge_label.add_theme_color_override("font_color", Color("#d9c7a4"))
	_charge_label.add_theme_color_override("font_outline_color", INK)
	_charge_label.add_theme_constant_override("outline_size", 8)
	_charge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_charge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_charge_label)
	soul = SoulHudScript.new()
	var soul_px := SubViewportContainer.new()
	soul_px.stretch = true
	soul_px.stretch_shrink = duel.PIXEL_SHRINK
	soul_px.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	soul_px.mouse_filter = Control.MOUSE_FILTER_IGNORE
	soul_px.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var soul_vp := SubViewport.new()
	soul_vp.transparent_bg = true
	soul_vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	soul_px.add_child(soul_vp)
	soul_vp.add_child(soul)
	add_child(soul_px)
	duel.chips_changed.connect(soul.chip_lost)
	item_bar = ItemBarScript.new()
	add_child(item_bar)
	item_used.connect(func(id: String) -> void:
		var real := "espejo" if id == "espejo_armed" else id
		item_bar.announce(real, ITEM_NAMES.get(real, real), ITEM_LINES.get(id, "")))
	move_child(_caption, -1)
	move_child(_flash, -1)
	resized.connect(_layout)
	_layout()


func _layer() -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	return c


func _layout() -> void:
	if _caption == null:
		return
	_caption.size = Vector2(size.x, 40)
	if _indicator != null:
		# in the bottom-left corner, out of your cards' way (9/12: "más en la esquina, que no tape
		# mis cartas"), a little above the bottom edge
		var u := size.y / 720.0
		var box := Vector2(190, 230) * u * IND_SCALE
		_ind_px.size = box
		_ind_px.position = Vector2(10.0 * u, size.y - box.y - 44.0 * u)
		_indicator.position = Vector2.ZERO
		_indicator.size = box / float(_ind_px.stretch_shrink)
		_indicator.scale = Vector2.ONE * IND_SCALE / float(_ind_px.stretch_shrink)
		_ind_text.position = _ind_px.position
		_ind_text.size = box
		_ind_text.scale = Vector2.ONE * IND_SCALE
	if _eye != null:
		var ue := size.y / 720.0
		# (96x66 was lost on the felt: the user did not see it at all. Big enough to notice,
		# well short of the "gigante" first one)
		var eye_sz := Vector2(118, 82) * ue      # (168 was too big, 96 got lost: between)
		# (the box is EYE_PAD times the eye: its smoky smudge and flames spill past the almond,
		# and a tight box cut them off square)
		var box := eye_sz * EYE_PAD
		_eye_px.size = box
		_eye_px.position = Vector2(size.x * 0.5 - box.x * 0.5, size.y - 172.0 * ue - eye_sz.y * 0.5 - box.y * 0.5)
		_eye.position = Vector2.ZERO
		_eye.size = box / float(_eye_px.stretch_shrink)
	_caption.position = Vector2(0, size.y * 0.47)


func _process(delta: float) -> void:
	var mine: bool = _enc != null and _enc.phase == "player" and not _animating and not _dealing
	if _enc != null:
		soul.set_turn(mine or (_enc.phase == "player" and not _dealing))
		var devil: bool = duel.rival_kind == "diablo"
		var him: int = duel.tower_souls if devil else _enc.enemy_health
		var him_max: int = duel.TOWER_SOULS if devil else int(_enc.enemy_profile().get("health", him))
		soul.set_bars(duel._chip_count, 20, him, him_max, "El Diablo" if devil else str(_enc.enemy_profile().get("name", "Él")))
		soul.set_pot(duel.pot_count())
		soul.set_info(duel._hand_count, _draw_count)
		soul.set_gold(int(gold_source.call()) if gold_source.is_valid() else -1)
		item_bar.set_slots(_item_tags(), Encounter.INVENTORY_SLOTS)
		item_bar.visible = not _in_cinematic and not _defeated
	_time += delta
	_fear = maxf(_fear - delta * 0.6, 0.0) if not _aimed_at else minf(_fear + delta * 3.0, 1.0)
	if not _animating:
		_fidget_wait -= delta
		if _fidget_wait <= 0.0:
			_fidget_wait = randf_range(5.0, 10.0)
			_hand_fidget()
	_update_cinematic()
	_update_arms()
	_arms.queue_redraw()
	_fists.queue_redraw()
	_fists_front.queue_redraw()
	_update_chip_label(delta)
	_update_notes(delta)
	_update_fuse(delta)
	_update_deck_hover()
	_ind_pop = move_toward(_ind_pop, 0.0, delta * 3.0)
	_indicator.queue_redraw()
	_ind_text.queue_redraw()
	if _eye != null and _eye.visible:
		_eye.queue_redraw()
	var buttons: Array = []
	if hand_row != null and is_instance_valid(hand_row) and hand_row.is_visible_in_tree():
		var k := 0
		for b in hand_row.get_children():
			if b is Button:
				# while the Devil deals: only the cards already picked up are in the hand
				(b as Control).visible = _player_reveal < 0 or k < _player_reveal
				k += 1
				if not (b as Control).visible:
					continue
				# the button stays for clicks and hover; the 3D card is what you see
				(b as Control).modulate.a = 0.0
				buttons.append(b)
	duel.update_player_hand(buttons, _grip_l, _grip_r)


# ------------------------------------------------------------------ player arms
func _hand_center() -> Vector2:
	if hand_row != null and is_instance_valid(hand_row) and hand_row.is_visible_in_tree() and hand_row.get_child_count() > 0:
		var r := hand_row.get_global_rect()
		return Vector2(r.get_center().x, r.end.y) - global_position
	return Vector2(size.x * 0.5, size.y * 0.9)


func _shoulder(side: int) -> Vector2:
	return Vector2(_hand_center().x + size.y * 0.21 * side, size.y * 1.32)


func _default_grip(side: int) -> Vector2:
	# each fist holds a bottom corner of the fan, thumb over the cards
	if hand_row != null and is_instance_valid(hand_row) and hand_row.get_child_count() > 0:
		var to_local := get_global_transform().affine_inverse()
		var idx := 0 if side < 0 else hand_row.get_child_count() - 1
		var b := hand_row.get_child(idx) as Control
		# the resting pose of the edge card, not where hover has pulled it: both fists stay level
		var xf := to_local * (rest_xf.call(idx) as Transform2D if rest_xf.is_valid() else b.get_global_transform())
		# the pinch on the fan's outer bottom corner: the hand stays outside the cards
		if side < 0:
			return xf * Vector2(b.size.x * 0.04, b.size.y * 0.97)
		return xf * Vector2(b.size.x * 0.96, b.size.y * 0.97)
	return _hand_center() + Vector2(46 * side, -40)


func _update_arms() -> void:
	var breath := Vector2(0, sin(_time * TAU / 3.8) * 3.0)
	var shiver := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _fear * 5.0
	_grip_l = (_default_grip(-1) if _override_l == Vector2.INF else _override_l) + breath + _jolt + _fid_l + shiver
	_grip_r = (_default_grip(1) if _override_r == Vector2.INF else _override_r) + breath * 0.8 + _jolt + _fid_r + shiver * 0.8


func _arm_points(side: int) -> PackedVector2Array:
	var s := _shoulder(side)
	var h := _grip_l if side < 0 else _grip_r
	var seg := size.y * 0.21
	var d := clampf(s.distance_to(h), 1.0, seg * 2.0 - 1.0)
	h = s + (h - s).normalized() * d
	var a := acos(clampf(d / (2.0 * seg), -1.0, 1.0))
	var dir := (h - s).normalized()
	var e := s + dir.rotated(-a * side) * seg
	var ctrl := e * 2.0 - (s + h) * 0.5
	var pts := PackedVector2Array()
	for i: int in range(13):
		var t := i / 12.0
		pts.append(s.lerp(ctrl, t).lerp(ctrl.lerp(h, t), t))
	return pts


func _draw_arms() -> void:
	var w := size.y * 0.036
	for side: int in [-1, 1]:
		var pts := _arm_points(side)
		_arms.draw_polyline(pts, INK, w, true)
		for p: Vector2 in pts:
			_arms.draw_circle(p, w * 0.5, INK, true, -1.0, true)


func _draw_fists() -> void:
	var w := size.y * 0.036
	for side: int in [-1, 1]:
		var pts := _arm_points(side)
		var h := pts[pts.size() - 1]
		var dir := (pts[pts.size() - 1] - pts[pts.size() - 3]).normalized()
		_fists.draw_circle(h, w * 0.78, INK, true, -1.0, true)
		var thumb := h + dir.rotated(-0.9 * side) * w * 0.9
		_fists.draw_line(h, thumb, INK, w * 0.5, true)
		_fists.draw_circle(thumb, w * 0.25, INK, true, -1.0, true)


func _reach(side: int, target: Vector2, dur: float) -> void:
	var t := create_tween()
	var from := _grip_l if side < 0 else _grip_r
	t.tween_method(func(p: Vector2) -> void:
		if side < 0:
			_override_l = p
		else:
			_override_r = p, from, target, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await t.finished


func _release(side: int) -> void:
	if side < 0:
		_override_l = Vector2.INF
	else:
		_override_r = Vector2.INF


# ------------------------------------------------------------------ state
## The hand the dock draws while a round replays (null: the real one). See play_round.
var _shown: Variant = null


func shown_hand() -> Variant:
	return _shown


## A card flies off the deck into your fan, and only then joins the hand you see.
func _seen_draw(card: Card, dur: float) -> void:
	await duel.player_draw_fly(card, dur)
	if _shown != null and not (_shown as Array).has(card):
		(_shown as Array).append(card)
		hands_changed.emit()


## His hand has torn a card out of your fan: only now it leaves the hand you see.
func _hand_remove(card: Card) -> void:
	if _shown != null and (_shown as Array).has(card):
		(_shown as Array).erase(card)
		hands_changed.emit()


func snapshot(encounter: RefCounted) -> Dictionary:
	var ids := {}
	for card: Card in encounter.discard_pile:
		ids[card.get_instance_id()] = true
	return {
		"discard_ids": ids,
		"enemy_count": encounter.enemy_hand.size(),
		"player_count": encounter.player_hand.size(),
		"player_cards": encounter.player_hand.duplicate(),
		"player_hp": encounter.player_health,
		"enemy_hp": encounter.enemy_health,
	}


var _enc: RefCounted = null
var _fresh_sync := false


func sync_now(encounter: RefCounted) -> void:
	_enc = encounter
	if _animating:
		_pending = encounter
		return
	_shown = null            # (not mid-round: render() syncs too, the replay owns the hand then)
	duel.set_tower_souls(encounter.enemy_health)     # (his tower IS his health, chip for chip)
	if duel.pot_count() != encounter.pot_total():
		duel.set_pot(encounter.pot_total())
	_discard.assign(encounter.discard_pile)
	_draw_count = encounter.draw_pile.size()
	_active = encounter.active_color
	_refresh_table()
	_player_hand_n = encounter.player_hand.size()
	# your chips are set once per duel (the Devil's start at none: he gives them to you); after
	# that only the table moves them (his collect), or a sync mid-round took them off twice and
	# the next one put them back ("they grew back")
	if _chips_run != _duel_id:
		_chips_run = _duel_id
		var hp0: int = 0 if duel.rival_kind == "diablo" and not _staked else maxi(encounter.player_health, 0)
		duel.set_chips(hp0)
		soul.reset(hp0)
	# (no timed charge any more: he only takes chips with a +2/+4 or his Golpe total)
	soul.set_next(0, false)
	if not _dealing and not _deal_waiting:   # before and while he gathers his first hand, the deal sets the count
		# (never a jump: what his fan is missing burns in, what it has too many burns away)
		if _fresh_sync:
			duel.set_hand_count(encounter.enemy_hand.size())
		else:
			duel.settle_hand_count(encounter.enemy_hand.size())
	var max_hp := 20.0
	duel.set_danger(clampf(1.0 - float(encounter.player_health) / (max_hp * 0.4), 0.0, 1.0))
	_set_indicator(encounter.top_card())
	_indicator.queue_redraw()
	_ind_text.queue_redraw()


func _refresh_table() -> void:
	duel.show_piles(_discard, _draw_count, _active)
	if _indicator != null:
		_indicator_card = _discard.back() if not _discard.is_empty() else null
		_indicator.queue_redraw()
		_ind_text.queue_redraw()


## staged: a cutscene opens the duel, so the rival waits for deal_rival_hand() and the
## player's arms wait for set_player_present(true).
func new_encounter(encounter: RefCounted, staged := false) -> void:
	_run += 1
	_shown = null
	_duel_id += 1
	_set_busy(false)
	for child in _fly.get_children():
		child.queue_free()
	_release(-1)
	_release(1)
	# each enemy has his own face: the Aggressor is the Gila (the lizard gunman),
	# the rest (Standard, Trickster) face the card sharp.
	# Lucifer ("diablo") sits there himself (assets/models/devil.glb).
	var kinds := {"aggressor": "gila", "diablo": "diablo"}
	duel.set_rival(kinds.get(encounter.enemy_id, "tahur"))
	# the Devil deals the player's hand too, card by card: it starts empty
	_player_reveal = 0 if duel.rival_kind == "diablo" else -1
	duel.rival_reset()
	duel.unstake()
	duel.player_unfall()
	_staked = false
	_chips_run = -1
	duel._steal_hold.clear()
	_caption.modulate.a = 0.0
	_fresh_sync = true          # (a new duel: his hand is set, not burned in)
	sync_now(encounter)
	_fresh_sync = false
	set_player_present(not staged)
	_deal_waiting = staged
	if staged:
		_deal_id += 1
		_dealing = false
		duel.set_hand_count(0)
	else:
		_deal_rival(encounter.enemy_hand.size())


## The rival gathers his hand from the deck (a staged duel's "deal" moment).
func deal_rival_hand(count: int) -> void:
	_deal_rival(count)


## The bet, before the cards: your two hands go to your chips and push them out into the
## middle; they stay there, your soul on the table. He grins.
var _staked := false
var _chips_run := -1   # the duel whose chips are already on the table
var _duel_id := 0      # +1 per duel (_run changes every round)


func _play_stake() -> void:
	_staked = true
	soul.log_line("Apuestas tu alma: %d fichas" % duel._chip_count, "bad")
	var at := duel.stake_screen_pos(false)
	var to := duel.stake_screen_pos(true)
	set_hand_pose(-1, "open")
	set_hand_pose(1, "open")
	_reach(-1, at + Vector2(-50, 30), 0.35)
	await _reach(1, at + Vector2(40, 34), 0.35)
	await _wait(0.12)
	_reach(-1, to + Vector2(-50, 30), 0.45)
	duel.player_stake(0.45)
	await _reach(1, to + Vector2(40, 34), 0.45)
	duel._grin_to(1.4, 1.2)
	duel.kick(Vector3(0, 0, -0.02))
	await _wait(0.25)
	set_hand_pose(-1, "grip")
	set_hand_pose(1, "grip")
	_release_smooth(-1, 0.45)
	_release_smooth(1, 0.45)
	await _wait(0.45)


## The player's own arms at the bottom of the screen and the active-color card
## (hidden while nobody is seated).
func set_player_present(present: bool) -> void:
	_defeated = false
	if _indicator != null:
		_indicator.modulate.a = 1.0
	_hands_gone = 0.0
	_pose = ["grip", "grip"]
	soul.visible = present
	_arms.visible = present
	_fists.visible = present
	_fists_front.visible = present
	# the card in play beside your hand (the user asked for it: the pile alone reads too little)
	_indicator.visible = present
	# (no numbers: your chips on the table are your life)
	_chip_label.visible = false
	_charge_label.visible = false
	duel.stage_player_arms(present)


## At the start of a duel his hand is empty: he takes his cards from the deck, so they
## never pop into his fan out of nowhere.
## It doesn't block the player: if a card is played meanwhile, the rival finishes
## gathering his cards before he answers (play_round waits on _dealing).
var _dealing := false
var _deal_waiting := false   # a staged duel: his hand stays empty until deal_rival_hand()
var _deal_id := 0
## How many of the player's cards are shown while the Devil deals them (-1: all; the rest of
## the hand stays hidden and can't be played until his card lands and is picked up).
var _player_reveal := -1
var _player_hand_n := 0


## The Devil lends you chips to bet (you came with nothing): your soul, in chips. Once per duel.
var _soul_given := -1


func give_soul() -> void:
	if _soul_given == _duel_id or duel.rival_kind != "diablo" or _enc == null or _enc.player_health <= 0:
		return
	_soul_given = _duel_id
	if duel._chip_count > 0:
		return
	soul.log_line("Te presta %d fichas: tu alma" % _enc.player_health, "cheat")
	await duel.rival_give_chips(_enc.player_health)


func _deal_rival(count: int) -> void:
	if count <= 0:
		return
	_deal_id += 1
	var id := _deal_id
	_you_ate = 0
	_he_ate = 0
	_last_blow = ""
	_dealing = true
	_deal_waiting = false
	duel.set_hand_count(0)
	await _wait(0.6)
	# first his soul, in chips: he shows you his tower (it is not just there)
	if id == _deal_id and duel.rival_kind == "diablo":
		# (after he has finished talking: the dialogue's camera would hide it)
		while id == _deal_id and cinematic.is_valid() and bool(cinematic.call()):
			await get_tree().process_frame
		await _wait(0.4)          # (the intro's last camera release lands just after it ends)
		if id == _deal_id:
			await duel.present_tower()
	# from here on, the deal runs quick (a dealer's hands, not a show: "reparte muy lento")
	_deal_tempo(true)
	# you sat down with nothing: he gives you your soul in chips, then you bet them
	if id == _deal_id:
		await give_soul()
	if id == _deal_id and not _staked and _arms.visible:
		await _play_stake()
	if id == _deal_id:
		if duel.rival_kind == "diablo":
			duel.dealing = true
			# first the player's hand: one card at a time flicked across the table, each picked
			# up as it lands (the player's fan grows card by card)
			if _player_reveal >= 0:
				# he takes the deck up in his hand and pitches them like a dealer
				duel.focus_deal(1.6 * _player_hand_n + 1.0)
				await duel.deal_begin()
				var dealt: Array = _enc.player_hand.duplicate() if _enc != null else []
				# each card joins your fan as your hand takes it up (while he already pitches
				# the next): one counter, not one connection per card
				var got := {"n": 0}
				var on_pick := func() -> void:
					got["n"] += 1
					_player_reveal = -1 if got["n"] >= _player_hand_n else got["n"]
				duel.picked.connect(on_pick)
				for i: int in range(_player_hand_n):
					if id != _deal_id:
						break
					# your right hand goes to the card on the felt and takes it up
					duel.deal_landed.connect(func(at: Vector2) -> void:
						set_hand_pose(1, "pinch", 0.7)
						_reach(1, at, 0.2)
						get_tree().create_timer(0.5).timeout.connect(func() -> void: _release_smooth(1, 0.3)), CONNECT_ONE_SHOT)
					await duel.deal_to_player(dealt[i] if i < dealt.size() else null)
				var wait_t := 0.0
				while got["n"] < _player_hand_n and wait_t < 1.0 and id == _deal_id:
					await get_tree().process_frame
					wait_t += get_process_delta_time()
				duel.picked.disconnect(on_pick)
				_player_reveal = -1
				await duel.deal_end()
			# then his own: all of them in ONE call of his finger (one gesture, they fly together)
			if id == _deal_id:
				await duel.rival_draw_card(count)
				await duel.rival_settle()
			duel.dealing = false
		else:
			await duel.rival_draw_card(count)
		await duel.rival_settle()
	_deal_tempo(false)
	if id == _deal_id:
		_dealing = false


## The deal at a quicker pace than life (and back to the table's own after it).
const DEAL_TEMPO := 1.3


func _deal_tempo(on: bool) -> void:
	duel.base_time_scale = DEAL_TEMPO if on else (TEMPO if _animating else 1.0)
	if _uno_state == "" and Engine.time_scale > 0.5:
		Engine.time_scale = duel.base_time_scale


# ------------------------------------------------------------------ round replay
func play_round(before: Dictionary, encounter: RefCounted, player_card: Card, from_rect: Rect2, player_drew: bool) -> void:
	_run += 1
	var run := _run
	barked_this_round = false
	for child in _fly.get_children():
		child.queue_free()
	_set_busy(true)
	_pending = encounter
	# a card he steals this round stays in your fan, where you see it, until his hand takes it
	# (held now, at once: after your throw's animation it had already vanished from your hand)
	for used: Dictionary in encounter.powers_used:
		if used["power"] == "steal_card":
			duel.hold_for_steal(used["card"])
	# your fan shows what you have SEEN: the hand you had minus the card you threw; drawn cards
	# join it as they land, stolen ones leave it as his hand takes them (not the round's end state)
	var seen_hand: Array = (before["player_cards"] as Array).duplicate()
	if player_card != null:
		seen_hand.erase(player_card)
	_shown = seen_hand
	hands_changed.emit()
	var shown: Array[Card] = []
	var new_cards: Array[Card] = []
	for card: Card in encounter.discard_pile:
		if before["discard_ids"].has(card.get_instance_id()):
			shown.append(card)
		else:
			new_cards.append(card)
	_discard = shown.duplicate()
	_refresh_table()
	# you emptied your hand: the fresh one comes off the deck card by card after the hit (not
	# there all at once, out of nowhere)
	var fresh_hand: Array[Card] = []
	for card: Card in encounter.player_fresh:
		if encounter.player_hand.has(card):
			fresh_hand.append(card)
			duel.hide_hand_card(card)
	# the +2/+4 that land this round: the cards they make you draw wait on the deck until then
	var penalties: Dictionary = {}     # card instance id -> the "penalty" entry
	for used: Dictionary in encounter.powers_used:
		if used["power"] == "penalty":
			penalties[(used["card"] as Card).get_instance_id()] = used
			if used["target"] == "player":
				for card: Card in used["drawn"]:
					duel.hide_hand_card(card)
	var enemy_damage: int = before["enemy_hp"] - encounter.enemy_health
	# (your chips can go down AND come back in one round: the coming back is shown on its own)
	var healed_left: int = encounter.player_healed
	# (and at the Devil's table: what you bet went to the pot, what a pot won came back)
	var player_damage: int = before["player_hp"] - encounter.player_health + healed_left + encounter.player_pot_won - encounter.player_bets
	var bets: Dictionary = encounter.bets_on
	var enemy_penalty_drawn := 0
	# the Devil: a card you throw does not hurt him, only what he eats (and your Golpe total)
	var eats := duel.rival_kind == "diablo" and bool(encounter.enemy_profile().get("hurt_by_eating", false))

	if player_card != null:
		new_cards.erase(player_card)
		var start := from_rect if from_rect.size != Vector2.ZERO else Rect2(Vector2(size.x * 0.5 - 58, size.y - 160), HAND_CARD)
		var c := start.get_center()
		var wild := duel.holding_wild()
		if not wild:
			duel.player_pick(player_card)             # the card waits in the fan for the fist
		soul.log_line("Juegas %s" % player_card.get_label())
		# the hand on the card's side takes it (the right one reaching across for a card at the
		# left end twisted the wrist the wrong way); the other braces the fan
		var hs := -1 if c.x < _hand_center().x - 20.0 else 1
		duel.play_side = "L" if hs < 0 else "R"
		set_hand_pose(hs, "pinch")
		_reach(hs, c + Vector2(0, start.size.y * 0.3), 0.1)   # the fist snaps to the card
		await _wait(0.1)
		if run != _run: return
		if not wild:
			duel.player_attach(0.1)                   # ...and closes on it
		var lift := c + Vector2(26 * hs * -1, -64)
		_reach(hs, lift, 0.13)                        # yank it up out of the fan, cock the wrist
		_nudge(-hs, Vector2(6 * hs, 16), 0.6)         # the other hand braces the fan
		await _wait(0.13)
		if run != _run: return
		_reach(hs, c.lerp(duel.pile_screen_pos(), 0.7), 0.16)  # the swing...
		await _wait(0.06)                              # ...it lets go mid-swing, with its speed
		if run != _run: return
		set_hand_pose(hs, "throw", 0.45)           # it flies: the fingers spring loose
		await duel.player_throw(player_card, lift)
		if run != _run: return
		_release_smooth(hs, 0.5)
		duel.play_side = "R"
		_land(player_card)
		_combo_fx(encounter)
		if bets.get(player_card.get_instance_id(), "") == "player":
			duel.pot_bet(true)                        # your chip goes in with it
		if enemy_damage > 0 and not eats:
			duel.rival_hurt()
			_rival_soul_hit(enemy_damage)
			# the number over the tower you just knocked chips off (diablo), or over his head
			_popup("-%d" % enemy_damage, duel.tower_screen_pos() if duel.rival_kind == "diablo" and duel._tower_presented else duel.head_screen_pos())
			await _wait(0.9)
		else:
			await _wait(0.3)
		if run != _run: return
		if penalties.has(player_card.get_instance_id()):
			# your +2/+4: he has to take them off the deck, one by one
			var n: int = player_card.draw_penalty
			_caption_show("¡Roba %d!" % n)
			duel.impact(1.2, Vector3(0, -1, 0))
			enemy_penalty_drawn = (penalties[player_card.get_instance_id()]["drawn"] as Array).size()
			_he_ate += enemy_penalty_drawn
			var bonus: int = int(penalties[player_card.get_instance_id()].get("bonus", 0))
			if enemy_penalty_drawn > 0:
				await _rival_draws(enemy_penalty_drawn)
				if run != _run: return
				await _pot_to(true, int(penalties[player_card.get_instance_id()].get("pot", 0)))
				if bonus > 0 and run == _run:
					_caption_show("¡Racha! +%d" % bonus)
				_react("ate")
				if eats and run == _run:
					var hurt := enemy_penalty_drawn + bonus
					var back := mini(healed_left, hurt)
					healed_left -= back
					await _soul_back(hurt, back)
			if run != _run: return
		if not fresh_hand.is_empty():
			# your last card: the all-out hit, then a new hand dealt off the deck
			soul.log_line("¡Te vacías la mano! Golpe total", "good")
			await _your_shot(1.3, false)
			if run != _run: return
			if eats:
				await _soul_back(ALL_OUT_HIT, healed_left)
				healed_left = 0
				if run != _run: return
			item_bar.announce("golpe", "¡Golpe total!", "Te vaciaste la mano: -%d almas" % ALL_OUT_HIT)
			await _pot_to(true, encounter.player_allout_pot, true)
			if run != _run: return
			soul.log_line("Mano nueva: %d cartas" % fresh_hand.size())
			for card: Card in fresh_hand:
				await _seen_draw(card, 0.3)
				if run != _run: return
				_nudge(1, Vector2(3, 8), 0.25)
			await _wait(0.3)
	elif player_drew:
		soul.log_line("Robas una carta y pasas el turno")
		_react("timeout" if _timed_out else "drew")
		var timed: bool = _timed_out
		_timed_out = false
		if timed:
			# the fuse burned out: said first, then you see the card come
			_caption_show("¡Se te acabó el tiempo!")
			soul.log_line("Se te acabó el tiempo: robas y pasas", "bad")
			await _wait(0.8)
			if run != _run: return
		# (not "the hand grew": a steal in the same round keeps it the same size)
		var drawn: Card = encounter.last_drawn
		if drawn != null and encounter.player_hand.has(drawn):
			duel.hide_hand_card(drawn)               # it is still on the deck
			# the card hops off the deck into your fan on its own: the hands keep holding the
			# cards (drawn behind them), so the flight is never covered
			set_hand_pose(1, "grip")
			await _seen_draw(drawn, 0.5)
			if run != _run: return
			_nudge(1, Vector2(4, 12), 0.35)          # the fan gives a little as it lands
			_nudge(-1, Vector2(-2, 6), 0.35)
		# robbing ends your turn: said plainly before he moves (and why, when it was the fuse)
		if timed:
			_caption_show("Robas una y pasas")
		else:
			_caption_show("Pasas el turno")
		await _wait(0.75)
	if run != _run: return

	if encounter.result == "Victory":
		duel.rival_defeat()
		_finish(run)
		return
	while _dealing:   # he is still gathering his first hand
		await get_tree().process_frame
	if run != _run: return

	# every card that enters his hand is seen coming off the deck: how many he drew this
	# round = what he holds now - what he held + what he played (a draw, a fresh hand
	# after playing his last card, several draws in one round)
	var hand_count: int = before["enemy_count"]
	var mirrored := 0
	for used: Dictionary in encounter.powers_used:
		if used["power"] == "penalty" and str(used.get("item", "")) == "espejo":
			mirrored += (used["drawn"] as Array).size()
	var to_draw: int = encounter.enemy_hand.size() - hand_count + new_cards.size() - enemy_penalty_drawn - mirrored
	hand_count += enemy_penalty_drawn
	if OS.get_environment("DBG_HAND") != "":
		print("DBG round before=%d fan=%d after=%d new=%d powers=%s log=%s" % [hand_count, duel._hand_count, encounter.enemy_hand.size(), new_cards.size(), encounter.powers_used.map(func(u): return u["power"]), encounter.events.slice(0, 6)])
	# his powers bring cards from elsewhere: a conjured Wild, a card stolen from you
	var conjured := {}
	var marked := {}
	var stolen: Array[Card] = []
	for used: Dictionary in encounter.powers_used:
		var card: Card = used["card"]
		match used["power"]:
			"conjure_wild":
				conjured[card.get_instance_id()] = true
				to_draw -= 1
			"marked_cards":
				marked[card.get_instance_id()] = used["color"]
			"steal_card":
				stolen.append(card)
				duel.hold_for_steal(card)
				to_draw -= 1
	if new_cards.is_empty():
		if to_draw > 0:
			await _rival_draws(to_draw)
			if run != _run: return
			to_draw = 0
		else:
			_caption_show("El rival pierde el turno")
			soul.log_line("Él pierde el turno", "good")
			await _wait(0.8)
	for card: Card in new_cards:
		if run != _run: return
		var was_conjured: bool = conjured.has(card.get_instance_id())
		if was_conjured:
			# nothing to play: a Wild burns into his hand out of nowhere
			soul.log_line("Saca un Comodín de la nada", "cheat")
			# (no caption, no flash: you see it happen. A card burns into his fan out of
			# nothing, and he plays it on the spot)
			await duel.conjure_card()
			if run != _run: return
		soul.log_line("Él juega %s" % card.get_label(), "bad")
		if marked.has(card.get_instance_id()):
			# he reads your hand: an eye opens over it, looks your cards over and fixes on
			# the color you hold least of (the one his Wild is about to ask for)
			await _eye_read(marked[card.get_instance_id()])
			if run != _run: return
		await duel.rival_play_card(card)
		if run != _run: return
		if marked.has(card.get_instance_id()):
			# he knew what you hold: no caption, your hands go cold and shake, he grins
			soul.log_line("Sabía qué tenías en la mano", "cheat")
			_fear = 1.0
			duel._grin_to(1.5, 1.2)
		_land(card)
		if bets.get(card.get_instance_id(), "") == "enemy":
			duel.pot_bet(false)                       # ...and a soul off his tower into the pot
		if penalties.has(card.get_instance_id()):
			# his +2/+4: the cards jump off the deck into your hand, then he collects what they cost
			var pen: Dictionary = penalties[card.get_instance_id()]
			if pen["target"] == "enemy":
				# your mirror sent it back: he takes them off the deck, his souls go
				var n_back: int = (pen["drawn"] as Array).size()
				await _mirror_back(card, pen)
				if run != _run: return
				hand_count += n_back
				var back_m := mini(healed_left, int(pen.get("back", 0)))
				healed_left -= back_m
				await _soul_back(card.draw_penalty, back_m)
				if run != _run: return
				if encounter.result == "Victory":
					duel.rival_defeat()
					_finish(run)
					return
			player_damage -= int(pen["damage"])
			if pen["target"] == "player":
				await _penalty_on_you(card, pen, encounter)
			if run != _run: return
			if encounter.result == "Defeat" and player_damage <= 0:
				await _finisher(run)
				return
		await duel.rival_settle()
		if not was_conjured:
			hand_count -= 1
		if hand_count <= 0 and player_damage >= ALL_OUT_HIT:
			# he emptied his hand: his Golpe total, a shot (that is why it costs you)
			_caption_show("¡Golpe total!")
			soul.log_line("Vacía la mano: Golpe total", "bad")
			_last_blow = "Vacié la mano antes que tú, y eso cuesta."

			player_damage -= ALL_OUT_HIT
			_hud_away(true)            # (the shot: nothing on screen but him and the gun)
			await duel.rival_shoot()
			if run != _run: return
			duel.player_hit(1.0)
			_shot_hit()
			_chip_hurt = 1.0
			await _pot_to(false, encounter.enemy_allout_pot)
			if run != _run: return
			await duel.rival_collect(ALL_OUT_HIT)
			if run != _run: return
			if encounter.result != "Defeat":
				_hud_away(false)
			if encounter.result == "Defeat" and player_damage <= 0:
				_defeated = true
				await _finisher(run)
				return
		if hand_count <= 0 and to_draw > 0:
			# he played his last card: he takes a fresh hand from the deck
			if run != _run: return
			var fresh := mini(to_draw, ENEMY_FRESH_HAND)
			await _rival_draws(fresh)
			hand_count += fresh
			to_draw -= fresh
	if run != _run: return
	if to_draw > 0:
		await _rival_draws(to_draw)
	if run != _run: return
	for card: Card in stolen:
		# your best card leaves your hand for his
		soul.log_line("Te roba tu %s" % card.get_label(), "cheat")
		_react("stole")
		_power_flash()
		_nudge(-1, Vector2(-20, 30), 0.7)    # your hands jerk as it is torn out
		_nudge(1, Vector2(20, 30), 0.7)
		# (your fan closes the moment his threads tear it out, not when it reaches his hand)
		duel.card_torn.connect(_hand_remove, CONNECT_ONE_SHOT)
		await duel.rival_steal(card)
		if duel.card_torn.is_connected(_hand_remove):
			duel.card_torn.disconnect(_hand_remove)
		_hand_remove(card)
		await _wait(0.3)
		if run != _run: return

	if player_damage > 0:
		# he collects what you owe: your chips hop over to his side
		soul.log_line("Te cobra %d %s de tu alma" % [player_damage, "ficha" if player_damage == 1 else "fichas"], "bad")
		_nudge(-1, Vector2(-8, 22), 0.8)
		_chip_hurt = 1.0
		set_hand_pose(-1, "fist", 2.0)            # your soul going chip by chip: fists clench
		set_hand_pose(1, "fist", 2.0)
		await duel.rival_collect(player_damage)
		if run != _run: return
		if encounter.result == "Defeat":
			await _finisher(run)
			return
	elif encounter.result == "Defeat":
		duel.rival_taunt()
	var lost_before: bool = encounter.result == "Defeat"
	await _uno_duel(run, encounter)
	if run != _run: return
	if not lost_before and encounter.result == "Defeat":
		_last_blow = "Fuiste lento con el ¡UNO!"
		await _finisher(run)        # (the two he made you eat on the ¡UNO! were your last chips)
		return
	_finish(run)


## A +2/+4 of his landed on you: a hard knock, the cards hop off the deck into your fan one by
## one (each one a jolt), and he rakes in the chips they cost.
func _penalty_on_you(card: Card, pen: Dictionary, encounter: RefCounted) -> void:
	var run := _run
	var n: int = card.draw_penalty
	if str(pen.get("item", "")) == "herradura":
		# the horseshoe: it bounces off (a clang, a gold flash, the hand shows it), nothing to eat
		soul.log_line("La herradura te salva del %s" % card.get_label(), "good")
		set_hand_pose(-1, "horseshoe", 1.3)
		_nudge(-1, Vector2(30, -70), 0.5)
		duel.impact(0.9, Vector3(0, -1, 0.4))
		duel._sfx(duel.HAMMER, -2.0, 1.6)
		_gold_flash()
		item_used.emit("herradura")
		await _wait(0.9)
		return
	_caption_show("¡Roba %d!" % n)
	_power_flash()
	duel.impact(1.6, Vector3(0, -1, 0.4))
	duel.focus_pile(0.6)
	set_hand_pose(-1, "fist", 1.2)
	set_hand_pose(1, "fist", 1.2)
	await _wait(0.22)
	if run != _run: return
	soul.log_line("Te hace robar %d" % n, "bad")
	_you_ate += n
	_last_blow = "Ese %s se llevó lo que te quedaba." % card.get_label()
	_react("fed")
	set_hand_pose(1, "grip")
	for drawn: Card in pen["drawn"]:
		if not encounter.player_hand.has(drawn):
			duel.player_bring_to_hand(drawn, 0.0)    # (already gone again: stolen, played)
			continue
		await _seen_draw(drawn, 0.2)
		if run != _run: return
		duel.shake(0.5)
		_nudge(1, Vector2(4, 14), 0.25)
		_nudge(-1, Vector2(-3, 10), 0.25)
	await _pot_to(false, int(pen.get("pot", 0)))
	if run != _run: return
	var hurt: int = pen["damage"]
	if hurt > 0:
		soul.log_line("Te cobra %d %s de tu alma" % [hurt, "ficha" if hurt == 1 else "fichas"], "bad")
		_chip_hurt = 1.0
		set_hand_pose(-1, "fist", 1.6)
		set_hand_pose(1, "fist", 1.6)
		await duel.rival_collect(hurt)


## No chips left: the finisher (hands up, the shot, you fall on the table).
func _finisher(run: int) -> void:
	# (9/12: the shot went by too fast: the end plays at life's pace, a little slower even)
	duel.base_time_scale = 0.9
	Engine.time_scale = 0.9
	_caption_show("¡Se acabaron tus fichas!")
	_hud_away(true)
	await _wait(0.5)
	if run != _run: return
	# before the gun: he tells you how it went (what you ate, what finished you)
	if duel.rival_kind == "diablo":
		devil_bark.emit(_end_speech())
		await _wait(3.2)
		if run != _run: return
	_aimed_at = true
	# you let the cards go and put your hands up (as if that would stop it)
	duel.drop_player_cards()
	set_hand_pose(-1, "open")
	set_hand_pose(1, "open")
	_reach(-1, Vector2(size.x * 0.32, size.y * 0.55), 0.25)
	_reach(1, Vector2(size.x * 0.68, size.y * 0.55), 0.25)
	# (the user preferred the shot over taking the soul, 9/12: every rival shoots you)
	await duel.rival_shoot()
	_aimed_at = false
	if run != _run: return
	duel.player_hit(1.6)
	_shot_hit()
	_defeated = true
	hands_away(true, 0.5)             # you slump: your hands fall out of the picture
	soul.set_shown(false)
	soul.log_line("Se acabó tu alma", "cheat")
	await duel.player_fall()          # ...face down on the table, looking up at him
	await duel.rival_settle()
	_finish(run)


## What he says before the shot: plain, one or two clauses, what happened.
var _you_ate := 0          # cards he made you eat this duel
var _he_ate := 0           # cards you made him eat
var _last_blow := ""       # what took your last chips


func _end_speech() -> String:
	var rounds: int = _enc.completed_rounds if _enc != null else 0
	var said := "Comiste %d cartas en %d rondas" % [_you_ate, rounds]
	if _he_ate > 0:
		said += ", a mí me hiciste comer %d" % _he_ate
	return said + ". " + (_last_blow if _last_blow != "" else "Y se acabaron tus fichas.")


## Same as Encounter.STARTING_HAND_SIZE: the hand he gets after playing his last card.
const ENEMY_FRESH_HAND := 5
## Same as Encounter.ALL_OUT_DAMAGE: what his Golpe total takes.
const ALL_OUT_HIT := 3


func _rival_draws(count: int) -> void:
	soul.log_line("Él roba %d %s" % [count, "carta" if count == 1 else "cartas"], "bad")
	_draw_count = maxi(_draw_count - count, 0)
	_refresh_table()
	await duel.rival_draw_card(count)
	await duel.rival_settle()


func _finish(run: int) -> void:
	if run != _run:
		return
	_shown = null
	_set_busy(false)
	if _pending != null:
		sync_now(_pending)


## True while a round is still being replayed on the table.
func is_busy() -> bool:
	return _animating


## Called before the game state changes for a round the table is about to animate: until the
## animation has played it, a sync must not jump the table to the round's end (it burned his
## fan down to the final count, then the animation played every card again from there).
func begin_round() -> void:
	_set_busy(true)


## The action was refused (nothing changed): the table is free again.
func end_round_unplayed() -> void:
	_shown = null
	_set_busy(false)
	if _pending != null:
		var e = _pending
		_pending = null
		sync_now(e)


## The replay of a round runs this much quicker than life (the user: "más frenético").
const TEMPO := 1.3


func _set_busy(value: bool) -> void:
	if _animating != value:
		_animating = value
		busy_changed.emit(value)
		if not value:
			_turn_left = TURN_TIME      # a fresh fuse for every turn of yours
	duel.base_time_scale = TEMPO if value else 1.0
	if _uno_state == "" and Engine.time_scale > 0.5:
		Engine.time_scale = duel.base_time_scale


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _land(card: Card) -> void:
	_discard.append(card)
	_refresh_table()
	# the card beside your hand follows the pile at once (not at the end of the round)
	if not card.is_wild():
		_active = card.color
	elif _pending != null and card == _pending.top_card():
		_active = _pending.active_color
	_set_indicator(card)


## The card in play (and its color) changes: it slaps down beside your hand.
func _set_indicator(card: Card) -> void:
	if card == _indicator_card and _ind_color == _active:
		return
	_indicator_card = card
	_ind_color = _active
	_ind_pop = 1.0
	_ind_seed = randi()


func _card_rect(tex: Texture2D) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## The player's card leaves the hand and shrinks toward the pile on the table.
func _fly_card_to(card: Card, from: Rect2, target_center: Vector2) -> void:
	var r := _card_rect(CardViewScript.face_for(card))
	r.position = from.position
	r.size = from.size
	r.pivot_offset = from.size * 0.5
	_fly.add_child(r)
	var end_size := from.size * 0.42
	var t := create_tween().set_parallel(true)
	t.tween_property(r, "position", target_center - end_size * 0.5, 0.34).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(r, "size", end_size, 0.34).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(r, "pivot_offset", end_size * 0.5, 0.34)
	t.tween_property(r, "rotation", deg_to_rad(_rng.randf_range(-12.0, 12.0)), 0.34)
	t.tween_property(r, "scale:y", 0.45, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await t.finished
	if is_instance_valid(r):
		r.queue_free()


## A drawn card comes off the deck, travels to the player's hand and turns over.
func _fly_to_hand(card: Card) -> void:
	var r := _card_rect(CardViewScript.back_texture())
	var from_size := HAND_CARD * 0.4
	r.size = from_size
	r.pivot_offset = from_size * 0.5
	r.position = duel.deck_screen_pos() - from_size * 0.5
	_fly.add_child(r)
	var target := _hand_center() - Vector2(HAND_CARD.x * 0.5, HAND_CARD.y + 10)
	var t := create_tween().set_parallel(true)
	t.tween_property(r, "position", target, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(r, "size", HAND_CARD, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(r, "pivot_offset", HAND_CARD * 0.5, 0.55)
	var flip := create_tween()
	flip.tween_interval(0.3)
	flip.tween_property(r, "scale:x", 0.04, 0.12)
	flip.tween_callback(func() -> void: r.texture = CardViewScript.face_for(card))
	flip.tween_property(r, "scale:x", 1.0, 0.13)
	await t.finished
	await get_tree().create_timer(0.05).timeout
	if is_instance_valid(r):
		r.queue_free()


var _caption_tween: Tween


## A caption slammed onto the screen like a comic's sound effect: it comes in big and tilted,
## lands with a bounce, trembles a hair while it is read, and drops away.
func _caption_show(text: String) -> void:
	_caption.text = text.to_upper()
	_caption.pivot_offset = _caption.size * 0.5
	var hot := text.begins_with("¡")
	_caption.add_theme_color_override("font_color", Color("#ff5a36") if hot else Color("#f1e3c2"))
	if _caption_tween != null:
		_caption_tween.kill()
	_caption.scale = Vector2.ONE * (2.1 if hot else 1.6)
	_caption.rotation = _rng.randf_range(-0.12, 0.12)
	_caption.modulate.a = 0.0
	_caption_tween = create_tween()
	_caption_tween.set_parallel(true)
	_caption_tween.tween_property(_caption, "modulate:a", 1.0, 0.06)
	_caption_tween.tween_property(_caption, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_caption_tween.tween_property(_caption, "rotation", _rng.randf_range(-0.03, 0.03), 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_caption_tween.chain().tween_interval(1.0)
	_caption_tween.chain().tween_property(_caption, "modulate:a", 0.0, 0.25)
	_caption_tween.parallel().tween_property(_caption, "position:y", _caption.position.y + 18.0, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_caption_tween.chain().tween_callback(func() -> void: _caption.position.y = size.y * 0.47)
	if hot:
		duel.shake(0.9)


func _popup(text: String, at: Vector2) -> void:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = &"HeaderLabel"
	l.add_theme_font_size_override("font_size", 38)
	l.add_theme_color_override("font_color", Color("#ffd2c4"))
	l.position = at - Vector2(30, 20)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fly.add_child(l)
	var t := l.create_tween().set_parallel(true)
	t.tween_property(l, "position:y", l.position.y - 70, 0.8).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(l, "modulate:a", 0.0, 0.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.chain().tween_callback(l.queue_free)


## A rival's power going off: the screen glows hellish red for a moment.
## His cheat (a card out of nowhere, a card stolen): a short red pulse, in step with the red
## strip in the ledger that says what he did (it read as "you got hurt" when it was full-screen
## and unexplained).
func _power_flash() -> void:
	var t := create_tween()
	t.tween_property(_flash, "color", Color(0.75, 0.06, 0.02, 0.16), 0.1)
	t.tween_property(_flash, "color", Color(0.75, 0.06, 0.02, 0.0), 0.5)
	t.tween_callback(func() -> void: _flash.color = Color(1, 0.35, 0.2, 0))


func _shot_hit() -> void:
	# flinch: hands snap down, hold a beat, ease back up
	var flinch := create_tween()
	flinch.tween_property(self, "_jolt", Vector2(0, 48), 0.06).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	flinch.tween_interval(0.12)
	flinch.tween_property(self, "_jolt", Vector2.ZERO, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var t := create_tween()
	t.tween_property(_flash, "color:a", 0.0, 0.01)
	t.tween_property(_flash, "color:a", 0.0, 0.5)
	var shake := create_tween()
	for offset: Vector2 in [Vector2(26, -14), Vector2(-22, 18), Vector2(15, -10), Vector2(-8, 6), Vector2(3, -2), Vector2.ZERO]:
		shake.tween_property(self, "position", offset, 0.035)


const INDICATOR_TINTS := {
	Card.CardColor.RED: Color("#b3261e"),
	Card.CardColor.YELLOW: Color("#c9953a"),
	Card.CardColor.GREEN: Color("#4e8a3e"),
	Card.CardColor.BLUE: Color("#2f5e9e"),
}
const INDICATOR_NAMES := {
	Card.CardColor.RED: "ROJO",
	Card.CardColor.YELLOW: "AMARILLO",
	Card.CardColor.GREEN: "VERDE",
	Card.CardColor.BLUE: "AZUL",
}


## Beside your hand: the card on the pile, tilted, over a splash of paint in the color in
## play. A Wild's called color is "PIDE <color>" and its paint trembles (he asked for it).
## A new card slaps down (it pops and wobbles).
func _draw_indicator(words := false) -> void:
	var ci := _ind_text if words else _indicator
	if _indicator_card == null:
		return
	if words:
		_ind_text.modulate = _indicator.modulate
		if not _indicator.visible:
			return
	var u := size.y / 720.0
	var col: Color = INDICATOR_TINTS.get(_ind_color, Color("#8a7a62"))
	var wild := _indicator_card.is_wild()
	var c := Vector2(95, 112) * u
	var pop := _ind_pop * _ind_pop
	var shake := Vector2.ZERO
	if wild:
		var k := floori(_time * 14.0)
		shake = Vector2(sin(k * 12.9898) , cos(k * 78.233)) * 2.2 * u
	# the splash: an uneven blot with a few drops around it (the same shape until the card changes)
	var rng := RandomNumberGenerator.new()
	rng.seed = _ind_seed
	var pts := PackedVector2Array()
	var r0 := 78.0 * u * (1.0 + pop * 0.25)
	for k2: int in range(28):
		var a := k2 * TAU / 28.0
		var r := r0 * rng.randf_range(0.78, 1.08)
		if k2 % 7 == 3:
			r *= 1.25
		pts.append(c + shake + Vector2(cos(a), sin(a) * 0.9) * r)
	if not words:
		ci.draw_colored_polygon(pts, col.darkened(0.45))
		var inner := PackedVector2Array()
		for p: Vector2 in pts:
			inner.append(c + shake + (p - c - shake) * 0.86)
		ci.draw_colored_polygon(inner, col)
		for k3: int in range(6):
			var a2 := rng.randf() * TAU
			var d := r0 * rng.randf_range(1.15, 1.45)
			ci.draw_circle(c + shake + Vector2(cos(a2), sin(a2)) * d, rng.randf_range(3.0, 8.0) * u, col)
	# the card, tilted, with a shadow; it lands from a little bigger and wobbles
	var tex := CardViewScript.face_for(_indicator_card)
	if tex != null and not words:
		var ang := -0.12 + sin(_ind_pop * 9.0) * 0.12 * _ind_pop
		var sc := 1.0 + pop * 0.35
		var half := Vector2(52, 61) * u
		ci.draw_set_transform(c + Vector2(6, 8) * u, ang, Vector2.ONE * sc)
		ci.draw_rect(Rect2(-half, half * 2.0), Color(0, 0, 0, 0.5))
		ci.draw_set_transform(c, ang, Vector2.ONE * sc)
		ci.draw_texture_rect(tex, Rect2(-half, half * 2.0), false)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# what it says: "EN LA MESA" over it, the color under it
	if not words:
		return
	var top := "EN LA MESA"
	var fs := int(15 * u)
	var w := FELL.get_string_size(top, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	ci.draw_string_outline(FELL, Vector2(c.x - w * 0.5, 14 * u), top, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(6 * u), INK)
	ci.draw_string(FELL, Vector2(c.x - w * 0.5, 14 * u), top, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("#d9c7a4"))
	var name: String = INDICATOR_NAMES.get(_ind_color, "")
	if wild:
		name = "PIDE " + name
	if not name.is_empty():
		var ns := int(22 * u)
		var nw := RYE.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, ns).x
		var np := Vector2(c.x - nw * 0.5, c.y + 98 * u) + shake
		ci.draw_string_outline(RYE, np, name, HORIZONTAL_ALIGNMENT_LEFT, -1, ns, int(9 * u), INK)
		ci.draw_string(RYE, np, name, HORIZONTAL_ALIGNMENT_LEFT, -1, ns, col.lightened(0.4))



var _aimed_at := false


## Eases a hand from where it is back to its grip on the fan (no snap).
func _release_smooth(side: int, dur: float) -> void:
	var from := _grip_l if side < 0 else _grip_r
	var t := create_tween()
	t.tween_method(func(u: float) -> void:
		var p := from.lerp(_default_grip(side), u)
		if side < 0:
			_override_l = p
		else:
			_override_r = p, 0.0, 1.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_callback(func() -> void: _release(side))


## A small push on one hand that springs back.
func _nudge(side: int, offset: Vector2, dur: float) -> void:
	var prop := "_fid_l" if side < 0 else "_fid_r"
	var t := create_tween()
	t.tween_property(self, prop, offset, dur * 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(self, prop, Vector2.ZERO, dur * 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Idle: the player's hands are restless too.
func _hand_fidget() -> void:
	match randi() % 3:
		0:  # squares the cards: taps their top edge twice
			var t := create_tween()
			for i: int in range(2):
				t.tween_property(self, "_fid_r", Vector2(-18, -34), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				t.tween_property(self, "_fid_r", Vector2(-10, -18), 0.09)
			t.tween_property(self, "_fid_r", Vector2.ZERO, 0.25).set_trans(Tween.TRANS_SINE)
		1:  # tilts the fan toward himself to check it
			var t := create_tween().set_parallel(true)
			t.tween_property(self, "_fid_l", Vector2(4, 16), 0.35).set_trans(Tween.TRANS_SINE)
			t.tween_property(self, "_fid_r", Vector2(-4, -14), 0.35).set_trans(Tween.TRANS_SINE)
			t.chain().tween_interval(0.6)
			t.chain().tween_property(self, "_fid_l", Vector2.ZERO, 0.4).set_trans(Tween.TRANS_SINE)
			t.parallel().tween_property(self, "_fid_r", Vector2.ZERO, 0.4).set_trans(Tween.TRANS_SINE)
		_:  # a nervous squeeze: both hands pull in and down
			_nudge(-1, Vector2(10, 10), 0.6)
			_nudge(1, Vector2(-10, 10), 0.6)


# ------------------------------------------------------------------ your chips, the deck
## You hurt him: his tower of chips shudders, and what you took floats back onto it.
## He ate cards: that many of his souls come off his tower, and the ones you can take back (up to
## what he lent you) fly onto your stacks. The number over his tower, yours over your chips.
func _soul_back(amount: int, back: int) -> void:
	if amount <= 0:
		return
	duel.rival_hurt(0.7 + 0.15 * amount)
	_popup("-%d" % amount, duel.tower_screen_pos() if duel._tower_presented else duel.head_screen_pos())
	soul.log_line("Se come %d: %d %s de su torre" % [amount, amount, "alma" if amount == 1 else "almas"], "good")
	await duel.tower_pay(amount, back)
	if back > 0:
		_popup("+%d" % back, duel.chips_screen_pos())
		soul.log_line("Recuperas %d %s de tu alma" % [back, "ficha" if back == 1 else "fichas"], "good")


## Somebody made the other eat: the pot goes to them (yours: it flies onto your stacks).
func _pot_to(yours: bool, amount: int, quiet := false) -> void:
	if amount <= 0 or duel.pot_count() <= 0:
		return
	if yours:
		if not quiet:          # (the Golpe total's banner is up: one thing said at a time)
			_caption_show("¡El bote es tuyo!")
		soul.log_line("Te llevas el bote: %d fichas" % amount, "good")
		_popup("+%d" % amount, duel.chips_screen_pos())
	else:
		_caption_show("Se lleva el bote")
		soul.log_line("Se lleva el bote: %d fichas" % amount, "bad")
		_chip_hurt = 1.0
	await duel.pot_take(yours)


func _rival_soul_hit(amount: int) -> void:
	duel.tower_hit(amount)


## A note panel: a flat card with a hard edge and an offset shadow (no rounded "app" look), an
## optional small heading, and the lines (RichTextLabel: each line colored by its tone).
func _note_panel(bg: Color, edge: Color, heading: String, heading_col: Color, font_size := 21) -> Array:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = edge
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(0)
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 0
	sb.shadow_offset = Vector2(3, 3)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 3
	sb.content_margin_bottom = 4
	p.add_theme_stylebox_override("panel", sb)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 2)
	p.add_child(box)
	if heading != "":
		var h := Label.new()
		h.text = heading
		h.add_theme_font_override("font", preload("res://assets/fonts/IMFellEnglish-Regular.ttf"))
		h.add_theme_font_size_override("font_size", 14)
		h.add_theme_color_override("font_color", heading_col)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(h)
		var rule := ColorRect.new()
		rule.color = Color(heading_col, 0.5)
		rule.custom_minimum_size = Vector2(0, 2)
		rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(rule)
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.fit_content = true
	t.autowrap_mode = TextServer.AUTOWRAP_OFF
	t.scroll_active = false
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.add_theme_font_override("normal_font", preload("res://assets/fonts/IMFellEnglish-Regular.ttf"))
	t.add_theme_font_size_override("normal_font_size", font_size)
	t.add_theme_constant_override("line_separation", 2)
	box.add_child(t)
	p.modulate.a = 0.0
	add_child(p)
	return [p, t]


## Tone-tagged lines ("g:", "b:", "n:") as colored rows, each with its mark.
func _tone_bbcode(lines: Array[String], dark_paper: bool) -> String:
	var rows: Array[String] = []
	for line: String in lines:
		var tone := line.substr(0, 2)
		var text := line.substr(2) if tone in ["g:", "b:", "n:"] else line
		var col: String
		var mark: String
		match tone:
			"g:":
				col = "#9fe07a" if dark_paper else "#2c6a25"
				mark = "+"
			"b:":
				col = "#ff6b4a" if dark_paper else "#a3201a"
				mark = "!"
			_:
				col = "#f1e3c2" if dark_paper else "#2a1d16"
				mark = "-"
		rows.append("[color=%s]%s[/color]" % [col, text.replace("[", "[lb]")])
	return "   ".join(rows) if not dark_paper else "\n".join(rows)


## He comments what just happened, at once, in his bubble (once a round: never a monologue).
func _react(kind: String) -> void:
	if barked_this_round or duel.rival_kind != "diablo":
		return
	var line := DevilLines.react(kind)
	if line != "":
		barked_this_round = true
		devil_bark.emit(line)


## Your card made a combo, or your streak hit a mark: it lands with weight (a slam, a gold flash,
## a rising run of chips, the word punched onto the screen).
func _combo_fx(encounter: RefCounted) -> void:
	var st: int = encounter.streak
	var combo: String = encounter.last_combo
	var milestone := st == 3 or st == 5 or st == 7 or st >= 9
	if combo == "" and not milestone:
		return
	if combo != "":
		_caption_show("¡Mismo número!" if combo == "number" else "¡Cadena!")
		_react("combo")
	else:
		_caption_show("¡Racha x%d!" % st)
		_react("streak")
	duel.impact(0.8 + 0.12 * minf(st, 8), Vector3(0, -1, 0))
	duel.shake(0.5 + 0.08 * minf(st, 8))
	_gold_flash()
	# a run of chip clicks going up in pitch with the streak
	for i: int in range(mini(2 + st / 2, 6)):
		get_tree().create_timer(0.05 * i).timeout.connect(func() -> void:
			duel._sfx(duel.CHIP_SFX[i % 3], -6.0, 1.0 + 0.07 * (i + st)))


func _gold_flash() -> void:
	var t := create_tween()
	t.tween_property(_flash, "color", Color(1.0, 0.78, 0.3, 0.16), 0.06)
	t.tween_property(_flash, "color", Color(1.0, 0.78, 0.3, 0.0), 0.45)
	t.tween_callback(func() -> void: _flash.color = Color(1, 0.35, 0.2, 0))


## His +N met your mirror: your hand holds it up, a flash, the card's cards go to HIM.
func _mirror_back(card: Card, pen: Dictionary) -> void:
	var run := _run
	soul.log_line("Tu espejo le devuelve el %s" % card.get_label(), "good")
	set_hand_pose(-1, "mirror", 1.4)
	_nudge(-1, Vector2(40, -90), 0.6)
	duel.impact(1.1, Vector3(0, -1, 0))
	duel._sfx(duel.STEAL_RIP, -4.0, 1.5)
	_gold_flash()
	item_used.emit("espejo")
	_react("ate")
	await _wait(0.45)
	if run != _run: return
	var n: int = (pen["drawn"] as Array).size()
	if n > 0:
		_he_ate += n
		await _rival_draws(n)
	if run != _run: return
	await _pot_to(true, int(pen.get("pot", 0)))


## The ulti: your silver bullet (the turn is still yours afterwards). A finger gun, the shot,
## he takes the cards off the deck and his souls go.
func play_bullet(encounter: RefCounted) -> void:
	_run += 1
	var run := _run
	_set_busy(true)
	_pending = encounter
	soul.log_line("Bala de plata: roba %d" % encounter.bullet_drawn.size(), "good")
	await _your_shot(1.6, true)
	if run != _run: return
	# (9/12: the hurt comes with the shot, not after he has eaten: "queda raro")
	await _soul_back(Encounter.BULLET_HIT, encounter.bullet_back)
	if run != _run: return
	item_used.emit("bala")
	_react("ate")
	var n: int = encounter.bullet_drawn.size()
	if n > 0:
		_he_ate += n
		await _rival_draws(n)
		if run != _run: return
	if encounter.result == "Victory":
		duel.rival_defeat()
	_finish(run)


## You shoot him (the silver bullet, your Golpe total): the revolver comes up as the camera
## pushes into his face and time drags while you aim (the hammer clicks back), then the shot:
## a white flash, a hit-stop, a streak from the muzzle to his face, the kick in your hand, him
## reeling. `silver`: the streak and the flash run white-gold.
func _your_shot(power: float, silver: bool) -> void:
	var run := _run
	set_hand_pose(1, "gun", 2.2)
	# (9/12: the other hand keeps holding your cards; it does not let go of them to brace)
	var aim := duel.head_screen_pos().lerp(_hand_center(), 0.62)
	_reach(1, aim, 0.22)
	duel.focus_menace(1.1)
	duel._sfx(duel.HAMMER, -2.0, 0.85)
	# the aim: time drags
	Engine.time_scale = duel.base_time_scale * 0.45
	await get_tree().create_timer(0.55 * Engine.time_scale).timeout
	if run != _run:
		Engine.time_scale = duel.base_time_scale
		return
	Engine.time_scale = duel.base_time_scale
	# BANG
	duel._sfx(duel.GUNSHOT, duel.GUNSHOT_VOLUME_DB, 1.0 if not silver else 1.12)
	duel.impact(1.8 * power, Vector3(0, 0, -1))
	duel.hitstop(0.16 + 0.05 * power)
	duel.shake(1.4 * power)
	duel.punch(4.0 * power)
	duel._lamp_kick = 1.0
	duel.rival_hurt(1.6 * power)
	var tip := _hand_at(1) + Vector2(-70, -150)
	_tracer(tip, duel.head_screen_pos(), Color(1.0, 0.95, 0.75) if silver else Color(1.0, 0.7, 0.35))
	var f := create_tween()
	f.tween_property(_flash, "color", Color(1, 0.97, 0.88, 0.75), 0.02)
	f.tween_property(_flash, "color", Color(1, 0.8, 0.5, 0.0), 0.35)
	f.tween_callback(func() -> void: _flash.color = Color(1, 0.35, 0.2, 0))
	_nudge(1, Vector2(26, 70), 0.4)              # the kick
	_popup("¡BANG!", duel.head_screen_pos() + Vector2(90, -40))
	await _wait(0.55)
	if run != _run: return
	_release_smooth(1, 0.5)


## A streak of light from the muzzle to where it hit, gone in a blink (and a burst there).
func _tracer(from: Vector2, to: Vector2, col: Color) -> void:
	var line := Line2D.new()
	line.points = PackedVector2Array([from, to])
	line.width = 9.0
	line.default_color = col
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	var grad := Gradient.new()
	grad.set_color(0, Color(col, 0.0))
	grad.set_color(1, col)
	line.gradient = grad
	add_child(line)
	var burst := Line2D.new()
	for k: int in range(10):
		var ang := TAU * k / 10.0
		burst.add_point(to)
		burst.add_point(to + Vector2.from_angle(ang) * (60.0 if k % 2 == 0 else 34.0))
	burst.width = 4.0
	burst.default_color = col
	add_child(burst)
	var t := create_tween().set_parallel()
	t.tween_property(line, "width", 0.0, 0.18)
	t.tween_property(line, "modulate:a", 0.0, 0.2)
	t.tween_property(burst, "scale", Vector2(1.8, 1.8), 0.25)
	t.tween_property(burst, "modulate:a", 0.0, 0.25)
	burst.position = to
	burst.points = burst.points.duplicate()
	for k: int in range(burst.get_point_count()):
		burst.set_point_position(k, burst.get_point_position(k) - to)
	t.chain().tween_callback(func() -> void:
		line.queue_free()
		burst.queue_free())


## Your mirror goes up (armed, waiting for his next +N): a glint, a word.
func show_mirror_armed() -> void:
	set_hand_pose(-1, "mirror", 1.0)
	duel._sfx(duel.CHIP_SFX[2], -6.0, 1.8)
	item_used.emit("espejo_armed")


## The fuse: burns down while it is your turn and you are free to act (frozen while a dialogue,
## a Wild's color or the ¡UNO! has you). Out: you draw and pass on your own.
func _fuse_live() -> bool:
	return _enc != null and _enc.phase == Encounter.PHASE_PLAYER and not _animating and not _dealing and not inventory_open() \
		and _arms.visible and _uno_state == "" \
		and not (cinematic.is_valid() and bool(cinematic.call())) \
		and can_draw.is_valid() and bool(can_draw.call())


func _update_fuse(delta: float) -> void:
	if not _fuse_live():
		duel.fuse_left = -1.0
		return
	duel.fuse_seconds = TURN_TIME
	duel.fuse_left = clampf(_turn_left / TURN_TIME, 0.0, 1.0)
	_turn_left -= delta
	var sec := ceili(_turn_left)
	if sec <= 4 and sec != _tick_at and _turn_left > 0.0:
		_tick_at = sec
		# each second harder than the last: louder, higher, the table jumps more
		duel._sfx(duel.HAMMER, -10.0 + (4 - sec) * 3.0, 1.0 + (4 - sec) * 0.1)
		duel.shake(0.1 + (4 - sec) * 0.1)
		var pulse := create_tween()
		pulse.tween_property(_flash, "color", Color(0.7, 0.05, 0.02, 0.05 + 0.04 * (4 - sec)), 0.05)
		pulse.tween_property(_flash, "color", Color(0.7, 0.05, 0.02, 0.0), 0.4)
	if _turn_left <= 0.0:
		_turn_left = TURN_TIME
		_tick_at = 0
		_timed_out = true
		if draw_action.is_valid():
			draw_action.call()


func _note_label(font_size: int, col: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", FELL)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", INK)
	l.add_theme_constant_override("outline_size", 9)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.modulate.a = 0.0
	add_child(l)
	return l


## The notes: his intent, the price of the card under your mouse, your streak. Only on your turn
## with nothing being replayed (they fade in and out, never pop).
func _update_notes(delta: float) -> void:
	var live: bool = _enc != null and _enc.phase == Encounter.PHASE_PLAYER and not _animating and not _dealing 		and _arms.visible and _uno_state == "" and duel.rival_kind != ""
	var intent: Array[String] = []
	var preview: Array[String] = []
	if live:
		intent = _enc.rival_intent()
		var i: int = int(hovered_card.call()) if hovered_card.is_valid() else -1
		if i >= 0 and i < _enc.player_hand.size():
			preview = _enc.preview_play(_enc.player_hand[i])
		elif _deck_hover:
			preview = _enc.preview_draw()
	# (9/12: the notes live in the scene now, in 3D: softer, and they never cover your cards)
	duel.set_notes3d("intent", intent)
	duel.set_notes3d("preview", preview)
	_intent_panel.visible = false
	_preview_panel.visible = false
	# the streak: it pops each time it grows, and drops away when you draw
	var st: int = _enc.streak if _enc != null else 0
	if st != _streak_shown and not _animating:
		if st > _streak_shown:
			_streak_pop = 1.0
		_streak_shown = st
	_streak_pop = move_toward(_streak_pop, 0.0, delta * 3.0)
	_streak_label.text = "Racha x%d" % _streak_shown
	_streak_label.reset_size()
	_streak_label.pivot_offset = _streak_label.size * 0.5
	_streak_label.scale = Vector2.ONE * (1.0 + 0.45 * _streak_pop)
	_streak_label.rotation = sin(_streak_pop * 9.0) * 0.08 * _streak_pop
	# (right of your fan, on the felt: over your chips the price slip covered it)
	_streak_label.position = Vector2(size.x * 0.72 - _streak_label.size.x * 0.5, size.y * 0.76)
	_streak_label.modulate.a = move_toward(_streak_label.modulate.a, 1.0 if _streak_shown >= 2 and _arms.visible and not _defeated else 0.0, delta * 4.0)


func _update_chip_label(delta: float) -> void:
	_chip_hurt = move_toward(_chip_hurt, 0.0, delta * 0.8)
	var n: int = duel._chip_count
	_chip_label.text = str(n)
	_chip_label.reset_size()
	var at := duel.chips_screen_pos()
	var low := n <= 5
	var throb := (0.08 * sin(_time * 8.0)) if low else 0.0
	_chip_label.pivot_offset = _chip_label.size * 0.5
	_chip_label.scale = Vector2.ONE * (1.0 + _chip_hurt * 0.5 + throb)
	_chip_label.position = at - Vector2(_chip_label.size.x * 0.5, _chip_label.size.y) + Vector2(sin(_time * 50.0), 0) * _chip_hurt * 6.0
	_chip_label.add_theme_color_override("font_color", Color("#f1e3c2").lerp(Color("#ff4a2a"), clampf(_chip_hurt * 2.0 + (0.6 if low else 0.0), 0.0, 1.0)))
	_charge_label.visible = false
	_charge_label.text = "cobra %d %s" % [_next_charge, "al final de esta ronda" if _charge_in <= 1 else "en %d rondas" % _charge_in]
	_charge_label.reset_size()
	_charge_label.position = at + Vector2(-_charge_label.size.x * 0.5, 2.0)
	_charge_label.add_theme_color_override("font_color", Color("#ff7a5a") if _charge_in <= 1 else Color("#d9c7a4"))


## The deck on the table is the draw button: under the mouse (on your turn) its top card lifts
## and glows; a click draws.
func _deck_hit(mouse: Vector2) -> bool:
	var d := duel.deck_screen_pos()
	return absf(mouse.x - d.x) < 70.0 and absf(mouse.y - d.y) < 50.0


## Stuck: your turn, and nothing in your hand fits. After a few seconds the deck lifts and
## glows, your hand points at it and a small note says so (the mouse still works as usual).
var _stuck_t := 0.0
var _hint: Label


func _no_play() -> bool:
	if _enc == null or _enc.phase != Encounter.PHASE_PLAYER:
		return false
	for c: Card in _enc.player_hand:
		if _enc.can_play(c):
			return false
	return true


func _update_deck_hover() -> void:
	# (not while he is still dealing you in: you cannot know you have no play yet)
	var ok := _arms.visible and not _animating and not _dealing and _player_reveal < 0 and can_draw.is_valid() and bool(can_draw.call())
	if ok and _no_play():
		_stuck_t += get_process_delta_time()
	else:
		_stuck_t = 0.0
	var hinting := _stuck_t > 4.0
	# (the hint lives in the scene now, small and in perspective over the deck, with an arrow)
	duel.set_draw_hint(hinting)
	var over := ok and (_deck_hit(get_local_mouse_position()) or hinting)
	if over != _deck_hover:
		_deck_hover = over
		duel.set_deck_hover(over)
		# (the deck's glow is the hover: the hands stay on the fan, so nothing covers the card
		# hopping into it after the click)
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if over else Input.CURSOR_ARROW)


## The objects' tags for the sign (what each needs, what key uses it).
const ITEM_NAMES := {"herradura": "Herradura", "espejo": "Espejo", "bala": "Bala de plata"}
## What it just did, said under it as it is used.
const ITEM_LINES := {"herradura": "Su carta rebota: no robas", "espejo": "Su carta vuelve a él", "espejo_armed": "Su próximo +2 o +4 le vuelve", "bala": "Roba 3 y pierde 3 almas"}


func _item_tags() -> Array:
	var out: Array = []
	if _enc == null:
		return out
	for i: int in range(_enc.items.size()):
		var id: String = _enc.items[i]
		var spent: bool = _enc.items_spent.get(id, false)
		var ready: bool = _enc.item_ready(id)
		var info: Array = ITEM_INFO.get(id, ["", "", ""])
		var tag := {"id": id, "name": ITEM_NAMES.get(id, id), "kind": info[0], "text": info[1], "how": info[2],
			"ready": ready, "spent": spent, "key": {"Activa": "Q", "Ulti": "E"}.get(info[0], ""), "armed": false, "charge": -1.0}
		match id:
			"herradura":
				tag["ready"] = false
			"espejo":
				tag["armed"] = _enc.mirror_armed
				if _enc.mirror_armed:
					tag["how"] = "Está arriba: espera su próximo +2 o +4."
			"bala":
				tag["charge"] = float(mini(_enc.streak, Encounter.BULLET_COST)) / Encounter.BULLET_COST
				if not ready and not spent:
					tag["how"] = "%s (racha %d/%d)" % [info[2], mini(_enc.streak, Encounter.BULLET_COST), Encounter.BULLET_COST]
		out.append(tag)
	return out


## What each object is, for the inventory window: [kind, what it does, how to use it].
const ITEM_INFO := {
	"herradura": ["Pasiva", "El primer +2 o +4 que te tire rebota: no robas ni pierdes fichas.", "Funciona sola, una vez por duelo."],
	"espejo": ["Activa", "Su próximo +2 o +4 vuelve hacia él: se lo come y pierde esas almas.", "En tu turno: Q o clic. No gasta el turno. Una vez por duelo."],
	"bala": ["Ulti", "Le metes una bala: roba 3 y pierde 3 almas al instante.", "Se carga con racha 4. E o clic: gasta la racha y tu turno sigue."],
}
const INV_FONT := preload("res://assets/fonts/IMFellEnglish-Regular.ttf")
var _inv: PanelContainer = null


func inventory_open() -> bool:
	return _inv != null and _inv.visible


## The inventory: a small tin-and-paper window over the table (I or Tab). The fuse waits while
## it is open. Every slot: the object, what it is, what it does, how to use it; empty slots too.
func toggle_inventory() -> void:
	if _enc == null or _enc.items.is_empty():
		return
	if _inv == null:
		_inv = PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.13, 0.085, 0.06, 0.96)
		sb.border_color = Color(0.45, 0.3, 0.18)
		sb.set_border_width_all(4)
		sb.shadow_color = Color(0, 0, 0, 0.6)
		sb.shadow_size = 10
		sb.shadow_offset = Vector2(6, 8)
		sb.set_content_margin_all(22)
		_inv.add_theme_stylebox_override("panel", sb)
		_inv.mouse_filter = Control.MOUSE_FILTER_STOP
		_inv.visible = false
		add_child(_inv)
	if _inv.visible:
		var t_out := create_tween()
		t_out.tween_property(_inv, "modulate:a", 0.0, 0.15)
		t_out.tween_callback(func() -> void: _inv.visible = false)
		duel._sfx(duel.CARD_WHOOSH, -14.0, 1.1)
		return
	for c in _inv.get_children():
		_inv.remove_child(c)
		c.queue_free()
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	_inv.add_child(col)
	var title := Label.new()
	title.text = "Inventario (%d/%d)" % [_enc.items.size(), Encounter.INVENTORY_SLOTS]
	title.add_theme_font_override("font", INV_FONT)
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(0.95, 0.85, 0.62))
	col.add_child(title)
	for i: int in range(Encounter.INVENTORY_SLOTS):
		var row := RichTextLabel.new()
		row.bbcode_enabled = true
		row.fit_content = true
		row.scroll_active = false
		row.custom_minimum_size.x = 540
		row.add_theme_font_override("normal_font", INV_FONT)
		row.add_theme_font_override("bold_font", INV_FONT)
		row.add_theme_font_size_override("normal_font_size", 19)
		row.add_theme_font_size_override("bold_font_size", 24)
		row.add_theme_color_override("default_color", Color(0.86, 0.78, 0.62))
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if i < _enc.items.size():
			var id: String = _enc.items[i]
			var info: Array = ITEM_INFO.get(id, ["", "", ""])
			var spent: bool = _enc.items_spent.get(id, false)
			var kind_col: String = {"Pasiva": "#9fc07a", "Activa": "#e0b050", "Ulti": "#e06a3a"}.get(info[0], "#cccccc")
			var key_txt := "" if id == "herradura" else "  [color=#806a58][%s][/color]" % ("Q" if info[0] == "Activa" else "E")
			row.text = "[b][color=#f2e2b8]%s[/color][/b]  [color=%s]%s[/color]%s%s\n%s\n[color=#a89878]%s[/color]" % [
				ITEM_NAMES.get(id, id), kind_col, info[0], key_txt, "  [color=#806a58](gastado)[/color]" if spent else "", info[1], info[2]]
		else:
			row.text = "[color=#6a5848]Vacío[/color]"
		col.add_child(row)
	var hint := Label.new()
	hint.text = "I o Tab para cerrar"
	hint.add_theme_font_override("font", INV_FONT)
	hint.add_theme_font_size_override("font_size", 16)
	hint.add_theme_color_override("font_color", Color(0.6, 0.5, 0.4))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	col.add_child(hint)
	_inv.visible = true
	_inv.modulate.a = 0.0
	move_child(_inv, -1)
	await get_tree().process_frame
	if _inv == null or not _inv.visible:
		return
	_inv.reset_size()
	_inv.position = (size - _inv.size) * 0.5 + Vector2(0, -40)
	_inv.pivot_offset = _inv.size * 0.5
	_inv.scale = Vector2(0.92, 0.92)
	var t := create_tween().set_parallel()
	t.tween_property(_inv, "modulate:a", 1.0, 0.15)
	t.tween_property(_inv, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	duel._sfx(duel.CARD_WHOOSH, -10.0, 1.3)


func _try_item(i: int) -> bool:
	if _enc == null or i < 0 or i >= _enc.items.size() or not item_action.is_valid():
		return false
	if _animating or _dealing or _uno_state != "" or _enc.phase != Encounter.PHASE_PLAYER:
		return false
	item_action.call(_enc.items[i])
	return true


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_I or event.keycode == KEY_TAB or (event.keycode == KEY_ESCAPE and inventory_open())) and _enc != null and not _enc.items.is_empty():
		toggle_inventory()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_Q or event.keycode == KEY_E) and _enc != null:
		var want := "Activa" if event.keycode == KEY_Q else "Ulti"
		for k: int in range(_enc.items.size()):
			if str((ITEM_INFO.get(_enc.items[k], [""]) as Array)[0]) == want:
				_try_item(k)
				get_viewport().set_input_as_handled()
				return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _enc != null:
		var i: int = item_bar.slot_at(item_bar.get_local_mouse_position())
		if i >= 0:
			# an active one that is ready gets used; anything else opens the window
			if i >= _enc.items.size() or _enc.items[i] == "herradura" or not _enc.item_ready(_enc.items[i]) or not _try_item(i):
				toggle_inventory()
			get_viewport().set_input_as_handled()
			return
	if _uno_state != "" and _uno_press_ms < 0:
		var key: bool = event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_SPACE or event.keycode == KEY_ENTER)
		var click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
		if key or click:
			_uno_press_ms = Time.get_ticks_msec()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _deck_hover and _deck_hit(get_local_mouse_position()) and not (get_viewport().gui_get_hovered_control() is BaseButton):
		if draw_action.is_valid():
			_deck_hover = false
			duel.set_deck_hover(false)
			draw_action.call()
			get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ your hands, drawn
## Each sprite: the grip (thumb over the index, where the fan's corner is pinched) and the
## direction the forearm leaves in, in the picture's own pixels; and where the sleeve's bottom
## edge is (it is carried on off the screen from there).
const SLEEVE_COL := Color(0.16, 0.12, 0.1)
var _pose := ["grip", "grip"]        # left, right: which drawing each hand is
var _pose_pop := [0.0, 0.0]          # a little swell when a hand changes pose (1 -> 0)
## The change between two drawings is never a swap: the old one fades out over the new one
## (1 -> 0), and a hand coming back to the fan travels the last stretch into its corner.
var _pose_prev := ["grip", "grip"]
var _pose_fade := [0.0, 0.0]
var _pose_travel := [Vector2.ZERO, Vector2.ZERO]
var _pose_seq := [0, 0]
var _hands_gone := 0.0               # 0: your hands are there, 1: dropped off the bottom
var _defeated := false               # shot: your hands stay down
var _in_cinematic := false
## True while a cinematic (the dialogue with its black bars, a comic page) has the screen: your
## hands and cards get out of the way. Set by prototype_ui.
var cinematic: Callable


## A hand changes how it is held (grip, point, reach, pinch, throw, fist...): it swells a hair
## as it does, so the change reads as a movement and not a swap. With `hold`, it goes back to
## holding the fan after that many seconds.
func set_hand_pose(side: int, pose: String, hold := -1.0) -> void:
	var k := 0 if side < 0 else 1
	if not DrawnHands.has_pose(pose):
		pose = "grip"
	_pose_seq[k] += 1
	if _pose[k] != pose:
		_pose_prev[k] = _pose[k]
		_pose_fade[k] = 1.0
		if pose == "grip":
			# (it went straight to holding the cards, 9/12: now it comes down and in onto the
			# fan's corner, settling as the fingers close on it)
			_pose_travel[k] = Vector2(26.0 * side, -38.0)
		_pose[k] = pose
		_pose_pop[k] = 1.0
	if hold > 0.0:
		var seq: int = _pose_seq[k]
		get_tree().create_timer(hold).timeout.connect(func() -> void:
			if _pose_seq[k] == seq:
				set_hand_pose(side, "grip"))


## The card-in-play indicator and the eye fade out (a shot, a cutscene, your death) or back.
var _hud_tween: Tween


func _hud_away(away: bool) -> void:
	if _hud_tween != null:
		_hud_tween.kill()
	_hud_tween = create_tween().set_parallel()
	for c: Control in [_indicator, _eye]:
		if c != null:
			_hud_tween.tween_property(c, "modulate:a", 0.0 if away else 1.0, 0.25)


## Your hands drop away off the bottom of the screen (beaten), or come back.
func hands_away(away: bool, dur := 0.6) -> void:
	var t := create_tween()
	t.tween_property(self, "_hands_gone", 1.0 if away else 0.0, dur).set_trans(Tween.TRANS_BACK if away else Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN if away else Tween.EASE_OUT)


func _update_cinematic() -> void:
	var cin := cinematic.is_valid() and bool(cinematic.call())
	if cin == _in_cinematic:
		return
	_in_cinematic = cin
	if _defeated:
		return
	hands_away(cin, 0.5)
	soul.set_shown(not cin)
	_hud_away(cin)
	# the fan goes with the hands (down out of sight while they are gone)
	if cin:
		get_tree().create_timer(0.3).timeout.connect(func() -> void:
			if _in_cinematic: duel.stage_player_arms(false))
	elif _arms.visible:
		duel.stage_player_arms(true)


func _hand_at(side: int) -> Vector2:
	var travel: Vector2 = _pose_travel[0 if side < 0 else 1]
	return (_grip_l if side < 0 else _grip_r) + travel + Vector2(0, _hands_gone * size.y * 0.7)


func _hand_xf(side: int, pose := "") -> Transform2D:
	var k := 0 if side < 0 else 1
	var pop: float = _pose_pop[k]
	# the swell: up and back down, a single beat
	var sw := 1.0 + 0.12 * sin(pop * PI)
	if pose == "":
		pose = _pose[k]
	return DrawnHands.xf(pose, side, _hand_at(side), _shoulder(side), size.y * 0.5, 0.0, sw)


func _draw_hands() -> void:
	var dt := get_process_delta_time()
	for k: int in range(2):
		_pose_pop[k] = maxf(float(_pose_pop[k]) - dt * 5.0, 0.0)
		_pose_fade[k] = maxf(float(_pose_fade[k]) - dt * 7.0, 0.0)
		# the travel eases out (fast at first, settling into the corner)
		_pose_travel[k] = (_pose_travel[k] as Vector2).lerp(Vector2.ZERO, 1.0 - exp(-dt * 11.0))
	if _hands_gone >= 0.999:
		return
	_draw_layer(_fists, true)


## The hands that are doing something (not holding the fan): in front of the cards.
func _draw_hands_front() -> void:
	if _hands_gone >= 0.999:
		return
	_draw_layer(_fists_front, false)


## One layer of hands: those holding the fan (behind the cards) or the others (in front). During
## a change the old drawing fades out in its own layer while the new one fades in.
func _draw_layer(ci: CanvasItem, holding: bool) -> void:
	for side: int in [-1, 1]:
		var k := 0 if side < 0 else 1
		var fade: float = _pose_fade[k]
		var pose: String = _pose[k]
		var prev: String = _pose_prev[k]
		if fade > 0.0 and prev != pose and (prev == "grip") == holding:
			DrawnHands.draw_hand(ci, prev, side, _hand_xf(side, prev), Color(1, 1, 1, fade))
		if (pose == "grip") == holding:
			DrawnHands.draw_hand(ci, pose, side, _hand_xf(side), Color(1, 1, 1, 1.0 - fade * 0.6))


func _draw_sleeves() -> void:
	if _hands_gone >= 0.999:
		return
	for side: int in [-1, 1]:
		DrawnHands.draw_sleeve(_arms, _pose[0 if side < 0 else 1], side, _hand_xf(side),
			_shoulder(side) - _hand_at(side), size.y, SLEEVE_COL)


## The eye: opens (lids part, a little overshoot), the pupil sweeps your hand left and right,
## stops, the iris fills with the color he will call; it stays a beat and closes slowly
## (while he plays). Awaits until it has fixed on the color.
func _eye_read(color: Variant) -> void:
	_eye_color = INDICATOR_TINTS.get(color, Color(0.8, 0.1, 0.05))
	_eye_open = 0.0
	_eye_look = 0.0
	_eye_tint = 0.0
	_eye.visible = true
	_eye_px.move_to_front()
	_layout()
	# the moment reads: the table jolts as it snaps open and your hands go cold
	duel.shake(0.35)
	_fear = maxf(_fear, 0.7)
	var t := create_tween()
	t.tween_property(self, "_eye_open", 1.0, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "_eye_look", -0.8, 0.28).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(self, "_eye_look", 0.8, 0.42).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(self, "_eye_look", 0.0, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "_eye_tint", 1.0, 0.3)
	await t.finished
	await _wait(0.45)
	var c := create_tween()
	c.tween_interval(0.5)
	c.tween_property(self, "_eye_open", 0.0, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	c.tween_callback(func() -> void: _eye.visible = false)


## The eye, drawn like an engraving on a wanted poster (dark western): a smoky shadow behind,
## an old-bone white hatched with ink under the lid, a heavy inked outline with thorn lashes,
## an ember iris with a slit, and a few thin tongues of fire curling off the upper lid.
func _draw_eye() -> void:
	if _eye_open <= 0.001:
		return
	# (9/12: the clean engraving read too neat: now rusty, an old tin sign of an eye. The look
	# itself (the sweep, the tint) is the same)
	var sz := _eye.size / EYE_PAD
	var c := _eye.size * 0.5 + Vector2(0.0, sz.y * 0.12)
	var w := sz.x * 0.4
	var h := sz.y * 0.24 * _eye_open
	var ink := Color(0.13, 0.05, 0.02)            # rust-brown, not black
	var rust := Color(0.48, 0.2, 0.07)
	var n := 22                                   # (fewer points: a cruder, chipped edge)
	var upper := PackedVector2Array()
	var lower := PackedVector2Array()
	for i: int in range(n + 1):
		var x := -1.0 + 2.0 * i / float(n)
		var y := pow(1.0 - x * x, 0.75)
		var jit := (_hash(i) - 0.5) * sz.y * 0.035
		upper.append(c + Vector2(x * w, -y * h + jit * _eye_open))
		lower.append(c + Vector2(x * w, y * h * 0.7 + (_hash(i + 50) - 0.5) * sz.y * 0.03 * _eye_open))
	var almond := upper.duplicate()
	for i: int in range(n - 1, 0, -1):
		almond.append(lower[i])
	# a grimy smudge behind it, so it reads on the red table
	for k: int in range(4):
		_ellipse(c + Vector2(0, -h * 0.25), w * (1.18 + k * 0.1), (h + sz.y * 0.1) * (1.05 + k * 0.12), Color(0.03, 0.01, 0.0, 0.17 * _eye_open))
	# smouldering, not blazing: low dull tongues off the upper lid
	for f: int in range(5):
		var u := -0.6 + 1.2 * f / 4.0
		var base := c + Vector2(u * w, -pow(1.0 - u * u, 0.75) * h)
		var tall := sz.y * (0.1 + 0.08 * (1.0 - absf(u))) * (0.7 + 0.3 * sin(_time * (4.0 + f) + f * 1.7)) * _eye_open
		var sway := sin(_time * 2.3 + f * 2.3) * sz.x * 0.02
		_flame(base, sz.x * 0.04, tall, sway, Color(0.4, 0.09, 0.03, 0.6 * _eye_open))
		_flame(base, sz.x * 0.02, tall * 0.55, sway * 0.8, Color(0.85, 0.42, 0.12, 0.55 * _eye_open))
	# the white: yellowed, stained bone
	_eye.draw_colored_polygon(almond, Color(0.7, 0.57, 0.36))
	# iris: an ember that takes the colour he will call; a slit pupil (no shine: nothing glossy)
	var r := h * 0.95
	var ic := c + Vector2(_eye_look * w * 0.42, h * 0.05)
	var iris := Color(0.62, 0.14, 0.04).lerp(_eye_color, _eye_tint * 0.85)
	if r > 1.0:
		var rx := minf(r, w * 0.5)
		_ellipse_clip(ic, rx, r, iris.darkened(0.5), upper, lower, c)
		_ellipse_clip(ic, rx * 0.8, r * 0.8, iris.darkened(0.1), upper, lower, c)
		_ellipse_clip(ic, rx * 0.45, r * 0.45, iris.lerp(Color(0.95, 0.62, 0.25), 0.35 + 0.12 * sin(_time * 7.0)), upper, lower, c)
		_ellipse_clip(ic, rx * 0.14, r * 0.78, Color(0.05, 0.01, 0.0), upper, lower, c)
	# rust: blotches and pits over the white and the lids (fixed, like corrosion on tin)
	for i: int in range(26):
		var p := c + Vector2((_hash(i * 3) * 2.0 - 1.0) * w * 0.95, (_hash(i * 3 + 1) * 2.0 - 1.0) * h * 0.85)
		var k := clampi(int(roundf((p.x - upper[0].x) / (upper[n].x - upper[0].x) * n)), 0, n)
		if p.y < upper[k].y or p.y > lower[k].y:
			continue
		var rr := sz.y * (0.012 + 0.03 * _hash(i * 3 + 2))
		_ellipse(p, rr * 1.3, rr, Color(rust, 0.35 + 0.3 * _hash(i + 9)) if i % 3 != 0 else Color(0.2, 0.08, 0.03, 0.5))
	# hatching: rough, uneven strokes under the upper lid
	for i: int in range(2, n - 1, 2):
		var a := upper[i]
		var len := h * (0.3 + 0.25 * _hash(i + 70))
		_eye.draw_line(a, a + Vector2(-h * 0.1, len), Color(ink, 0.5), maxf(sz.y / 80.0, 1.0), false)
	# the outline, broken in places (worn off), the upper lid heavier; rough thorn lashes
	var lw := maxf(sz.y / 34.0, 1.5)
	for i: int in range(n):
		if _hash(i + 31) < 0.12:
			continue
		_eye.draw_line(upper[i], upper[i + 1], ink, lw * (1.3 + 0.4 * _hash(i + 5)), false)
		if _hash(i + 41) > 0.15:
			_eye.draw_line(lower[i], lower[i + 1], ink, lw * (0.8 + 0.4 * _hash(i + 6)), false)
	for i: int in range(3, n - 2, 4):
		var a := upper[i]
		var out := (a - c).normalized()
		var tip := a + (out + Vector2(0, -0.6)).normalized() * sz.y * (0.06 + 0.04 * _hash(i + 90)) * _eye_open
		_eye.draw_colored_polygon(PackedVector2Array([a - out.orthogonal() * lw, tip, a + out.orthogonal() * lw]), ink)


## A fixed pseudo-random 0..1 per index (rust spots, worn ink: they must not crawl each frame).
static func _hash(i: int) -> float:
	return fposmod(sin(float(i) * 12.9898 + 78.233) * 43758.5453, 1.0)


## One tongue of fire: a curved, pointed shape from `base` up by `tall`, leaning by `sway`.
func _flame(base: Vector2, wide: float, tall: float, sway: float, col: Color) -> void:
	var pts := PackedVector2Array()
	var m := 10
	for i: int in range(m + 1):
		var t := i / float(m)
		var half := wide * sin(t * PI * 0.92 + 0.1) * (1.0 - t * 0.85)
		pts.append(base + Vector2(-half + sway * t * t, -tall * t))
	for i: int in range(m, -1, -1):
		var t := i / float(m)
		var half := wide * sin(t * PI * 0.92 + 0.1) * (1.0 - t * 0.85)
		pts.append(base + Vector2(half + sway * t * t, -tall * t))
	_eye.draw_colored_polygon(pts, col)


## An ellipse kept between the lids (rows outside the almond are cut off).
func _ellipse_clip(at: Vector2, rx: float, ry: float, col: Color, upper: PackedVector2Array, lower: PackedVector2Array, c: Vector2) -> void:
	var pts := PackedVector2Array()
	var n := upper.size() - 1
	var x0 := upper[0].x
	var x1 := upper[n].x
	for i: int in range(32):
		var a := TAU * i / 32.0
		var p := at + Vector2(cos(a) * rx, sin(a) * ry)
		var k := clampi(int(roundf((p.x - x0) / (x1 - x0) * n)), 0, n)
		p.y = clampf(p.y, upper[k].y + 0.5, lower[k].y - 0.5)
		p.x = clampf(p.x, x0, x1)
		pts.append(p)
	_eye.draw_colored_polygon(pts, col)


func _ellipse(at: Vector2, rx: float, ry: float, col: Color) -> void:
	if ry <= 0.5:
		return
	var pts := PackedVector2Array()
	for i: int in range(28):
		var a := TAU * i / 28.0
		pts.append(at + Vector2(cos(a) * rx, sin(a) * ry))
	_eye.draw_colored_polygon(pts, col)


# ------------------------------------------------------------------ the ¡UNO! duel
## One card left in a hand: a reflex duel. The table darkens and time slows; a plate reads
## ESPERA... and at a random moment it catches fire: ¡UNO! First to call it (space / click)
## wins; calling before the fire is a false start. He is quick (0.3-0.55 s) but beatable.
## Your last card and he is first: you draw 2. His last card and you are first: he draws 2.
var _uno_state := ""            # "" | "wait" | "go" | "won" | "lost" | "early"
var _uno_press_ms := -1
var _uno_who := ""
var _uno_fire := 0.0


## A practice duel (the corner's UNO button): the whole thing, sign, wait, fire, who won, but
## nothing is drawn or paid.
func practice_uno() -> void:
	if _animating or _enc == null or _uno_state != "":
		return
	_set_busy(true)
	await _uno_duel(_run, _enc, ["player", "enemy"].pick_random())
	_set_busy(false)


func _uno_duel(run: int, encounter: RefCounted, practice_who := "") -> void:
	var who: String = practice_who if practice_who != "" else encounter.uno_due()
	if who == "" or _defeated:
		return
	_uno_who = who
	_uno_taunt = UNO_TAUNTS.pick_random()
	_uno_seed = randf() * 100.0
	_uno_press_ms = -1
	_uno_fire = 0.0
	_uno_state = "wait"
	duel.uno_sign("wait")
	devil_bark.emit(_uno_taunt)        # (he says it, in his bubble: no words on the table)
	soul.log_line("¡Una carta! Duelo de UNO", "cheat")
	duel.impact(0.6, Vector3(0, -1, 0))
	# slow time (the table, his breathing) while you wait; the clock is real time
	Engine.time_scale = 0.35
	var wait_ms := randi_range(900, 2600)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < wait_ms:
		if _uno_press_ms >= 0:
			break
		await get_tree().process_frame
	var false_start := _uno_press_ms >= 0
	var player_first := false
	if not false_start:
		_uno_state = "go"
		duel.uno_sign("go")
		duel._sfx(duel.CARD_SLAM, -6.0, 1.4)
		var go_ms := Time.get_ticks_msec()
		var his_ms := randi_range(300, 550)
		duel.devil_reach_bell(his_ms / 1000.0 * Engine.time_scale)    # (his hand races you to it; the clock is real time)
		while _uno_press_ms < 0 and Time.get_ticks_msec() - go_ms < his_ms:
			_uno_fire = minf(_uno_fire + 0.2, 1.0)
			await get_tree().process_frame
		player_first = _uno_press_ms >= 0
		if player_first:
			duel.devil_reach_off()
	Engine.time_scale = duel.base_time_scale
	if run != _run:
		_uno_end()
		return
	var cap := ""
	if false_start:
		_uno_state = "early"
		cap = "Te comes 2"
		soul.log_line("Cantaste antes de tiempo", "bad")
	elif player_first:
		_uno_state = "won"
		cap = "Se come 2"
		soul.log_line("Cantas UNO primero", "good")
		_nudge(-1, Vector2(0, 30), 0.3)        # your hands slap the table
		_nudge(1, Vector2(0, 30), 0.3)
		_power_flash()
		duel.impact(1.8, Vector3(0, -1, 0))
	else:
		_uno_state = "lost"
		cap = "Te comes 2"
		soul.log_line("Él canta UNO primero", "bad")
		duel._devil_slam()                     # his knock on the wood: he called it
	match _uno_state:
		"won": duel.uno_sign("won", "¡Tuyo!")
		"lost": duel.uno_sign("lost", "Lento")
		"early": duel.uno_sign("early", "¡Tramposo!")
	if practice_who != "":
		# (practice: the verdict, then back to the game as it was)
		var pt := 0.0
		while pt < 1.4:
			await get_tree().process_frame
			pt += get_process_delta_time()
		_uno_end()
		if cap != "":
			_caption_show(cap)
		return
	var res: Dictionary = encounter.resolve_uno(who, player_first, false_start)
	var rt := 0.0
	while rt < 0.8:
		await get_tree().process_frame
		rt += get_process_delta_time()
	if run != _run:
		_uno_end()
		return
	_uno_end()
	if cap != "":
		_caption_show(cap)
	var drawn: Array = res["drawn"]
	var uno_pot := int(res.get("pot", 0))
	if res["loser"] == "player":
		set_hand_pose(-1, "fist", 1.2)
		for card: Card in drawn:
			await _seen_draw(card, 0.2)
			if run != _run: return
			_nudge(1, Vector2(4, 14), 0.25)
		await _pot_to(false, uno_pot)
		if run != _run: return
		var hurt := int(res.get("hurt", 0))
		if hurt > 0:
			soul.log_line("Te cobra %d %s de tu alma" % [hurt, "ficha" if hurt == 1 else "fichas"], "bad")
			_chip_hurt = 1.0
			await duel.rival_collect(hurt)
	elif res["loser"] == "enemy" and not drawn.is_empty():
		await _rival_draws(drawn.size())
		if run != _run: return
		await _pot_to(true, uno_pot)
		if duel.rival_kind == "diablo" and run == _run:
			await _soul_back(drawn.size(), int(res.get("healed", 0)))
	if run != _run: return
	hands_changed.emit()


func _uno_end() -> void:
	_uno_state = ""
	Engine.time_scale = duel.base_time_scale
	duel.uno_sign_off()


const UNO_TAUNTS := ["Anda... inténtalo.", "¿Tienes manos o qué?", "Yo nunca pierdo esta.", "Te veo temblar.", "Cuando quieras, cordero."]
var _uno_taunt := ""
var _uno_seed := 0.0
var _uno_t0 := 0.0
