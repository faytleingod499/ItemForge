extends Node
# Lighthouse Rod: the example mod for ItemForge. Read it top to bottom, it is the whole recipe for a custom rod:
#   1. an item file (lighthouse_rod.tres, a copy of a vanilla rod item)  2. Lure.add_content  3. ItemForge.register_rod
# It also shows a custom sound (the foghorn) and an event hook (on_bite).

const ID = "LighthouseRod"
const PREFIX = "[LighthouseRod] "

var Lure = null
var Forge = null
var foghorn = ""   # the sound id ItemForge gives us for our foghorn

func _ready():
	# both Lure and ItemForge are loaded by the game's mod loader; wait until their nodes exist
	var waited = 0
	while (Lure == null or Forge == null) and waited < 600:
		Lure = get_node_or_null("/root/SulayreLure")
		Forge = get_node_or_null("/root/ItemForge")
		if Lure == null or Forge == null:
			yield(get_tree(), "idle_frame")
			waited += 1
	if Lure == null or Forge == null:
		print(PREFIX + "Lure or ItemForge was not found, so the rod was not added.")
		return

	# 1. the foghorn: faint (-20 dB), you only hear it when you are close to the rod's owner
	foghorn = Forge.register_sound(ID, "foghorn", "mod://foghorn.ogg", {"volume_db": -20.0, "max_distance": 30.0})

	# 2. add the item through Lure, exactly like any other Lure item (FREE_UNLOCK puts it in your inventory)
	Lure.add_content(ID, "lighthouse_rod", "mod://lighthouse_rod.tres", [Lure.FLAGS.FREE_UNLOCK])

	# 3. tell ItemForge how the rod looks and what it does
	Forge.register_rod(ID, "lighthouse_rod", {
		# red and white bands, like a lighthouse
		"shaft": {"colors": [Color(0.82, 0.08, 0.08), Color(0.97, 0.97, 0.97)], "bands": 9},
		"fittings": Color(0.95, 0.95, 0.95),
		# a small yellow light on the end that pulses slowly
		"tip": {"color": Color(1.0, 0.85, 0.2), "energy": 1.4, "range": 3.5, "size": 0.03, "pulse": 0.45},
		# a glowing white string
		"line": {"color": Color(1, 1, 1), "glow": 2.0},
		# when a fish first hooks, just before the fishing minigame starts
		"on_bite": [self, "_on_bite"],
	})
	print(PREFIX + "Lighthouse Rod added")

# ItemForge calls this on every player's screen (that has the mod) when the player holding the rod gets a bite.
func _on_bite(ctx):
	ctx.sound(foghorn)
