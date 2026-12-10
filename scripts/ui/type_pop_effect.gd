@tool
class_name TypePopEffect
extends RichTextEffect

## Letters typed in one by one, each with a little life of its own: it drops in from a hair
## above, fading up, so the line runs on like a hand writing it. `shown` (characters typed so
## far, fractional) is set by whoever types the text; a letter appears as `shown` passes it.
## Each letter also keeps a small wobble of its own (a hair up or down, a hair tilted, the same
## every time), so the line reads hand-lettered, not typeset.
## Used as [pop]...[/pop] in a RichTextLabel.

var bbcode := "pop"
var shown := 0.0
const SPREAD := 3.0        # letters still settling behind the newest one


func _process_custom_fx(char_fx: CharFXTransform) -> bool:
	var t := shown - float(char_fx.range.x)
	if t <= 0.0:
		char_fx.visible = false
		return true
	var k := clampf(t / SPREAD, 0.0, 1.0)
	var ease := 1.0 - pow(1.0 - k, 3.0)
	# its own wobble: fixed per letter (a hash of where it is), small
	var i := float(char_fx.range.x)
	var h1 := fposmod(sin(i * 12.9898) * 43758.5453, 1.0)
	var h2 := fposmod(sin(i * 78.233 + 1.7) * 24634.6345, 1.0)
	char_fx.offset = Vector2((h2 - 0.5) * 0.8, (h1 - 0.5) * 2.0 - 7.0 * (1.0 - ease))
	char_fx.transform = char_fx.transform.rotated_local((h2 - 0.5) * 0.11)
	char_fx.color.a *= ease
	return true
