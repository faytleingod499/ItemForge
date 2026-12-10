extends Node
# Stands in for a sound player: when the game "plays" this sound it stops the looping sound named in `target`.
# That way a stop travels through the game's own sound sync, like a normal sound does.
var target = ""
var pitch_scale = 1.0

func play(_from = 0.0):
	var p = get_parent().get_node_or_null(target)
	if p != null:
		p.stop()
