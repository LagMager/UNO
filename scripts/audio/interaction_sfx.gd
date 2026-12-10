extends RefCounted

const PURCHASE := preload("res://assets/sfx/cues/purchase.ogg")
const REWARD := preload("res://assets/sfx/cues/reward.ogg")


static func purchase(parent: Node) -> void:
	_play(parent, PURCHASE, -20.0, 0.85)


static func reward(parent: Node) -> void:
	_play(parent, REWARD, -19.0)


static func rest(parent: Node) -> void:
	_play(parent, REWARD, -23.0, 0.75)


static func _play(parent: Node, stream: AudioStream, gain_db: float, pitch: float = 1.0) -> void:
	if not parent.is_inside_tree():
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = gain_db
	player.pitch_scale = pitch
	player.finished.connect(player.queue_free)
	parent.add_child(player)
	player.play()
