extends Reference
# The "ctx" object that ItemForge hands to your functions (actions and rod/item hooks).
#
#   ctx.player     the game's player node (the one using the item; in a hook it can be another player)
#   ctx.item       the held item dictionary {id, ref, size, quality, tags, custom_name}
#   ctx.params     the item's action_params array (actions only)
#   ctx.fish       the caught fish {id, size} (on_catch only)
#   ctx.is_local   true when the player is you
#   ctx.synced     true in an action (you used the item: effects are sent to everybody),
#                  false in a hook (every ItemForge client runs the hook itself: effects stay local)
#
# The helpers below do the right thing for both cases, so the same line works everywhere.

var forge = null
var player = null
var item = {}
var params = []
var fish = {}
var is_local = true
var synced = true

# Play a sound by id: a vanilla id ("tambourine", "woosh") or an id returned by ItemForge.register_sound.
func sound(id, pitch = 1.0, delay = 0.0):
	if player == null:
		return
	if synced:
		player._sync_sfx(id, null, pitch, delay)
	else:
		player._play_sfx(id, null, pitch)

# Stop a looping sound (one registered with {"loop": true}). Everyone who heard it start hears it stop.
func stop_sound(id):
	sound(str(id) + "_stop")

# Change the face: "strum", "angry", ... (the game's own face emotes)
func face(emotion):
	if player == null:
		return
	if synced:
		player._sync_face_emote(emotion)
	else:
		player._face_emote(emotion)

# The little body bounce the tambourine does. amount is about 0.05 (tiny) to 0.3 (big).
func bounce(amount = 0.14):
	if player == null:
		return
	player.animation_data["land"] = clamp(player.animation_data["land"] + amount, 0.0, 0.3)

# Spawn one of the game's particles (for example "music"). offset is relative to the player.
func particle(id, offset = Vector3.ZERO, is_global = false):
	if player == null:
		return
	if synced:
		player._sync_particle(id, offset, is_global)
	else:
		player._play_particle(id, offset, is_global)

func position():
	if player == null:
		return Vector3.ZERO
	return player.global_transform.origin
