extends Node
# ItemForge: an easy layer on top of Lure for adding actions, rods and sounds to WEBFISHING.
# Other mods call this node: get_node_or_null("/root/ItemForge"). The full guide is docs/GUIDE.md in the repo.
#
# What it does, in one paragraph:
#  * register_action  : your function gets a ready-made "ctx" (the player, the held item, helpers) instead of nothing.
#  * register_sound   : your custom sound becomes a normal game sound id (nobody without the mod hears or gets an error).
#  * register_rod     : your Lure item becomes a styled rod (striped shaft, glowing tip, glowing line, event hooks).
#  * register_item    : same as register_rod but for any other tool, with a vanilla look-alike for players without the mod.
#  * players without the mod see a normal vanilla item in your hand (see _wire and the C# part of this mod).

var reels = {}

const ID = "ItemForge"
const VERSION = "0.7.0"
const API_VERSION = 5
const PREFIX = "[ItemForge] "

# Players without ItemForge get a vanilla item whose custom_name starts with this; ItemForge users decode it.
const MARKER = "~IF~"

# animation states of the game's player (enum STATES in player.gd)
const STATE_FISHING_CAST = 6
const STATE_FISHING = 7
const STATE_FISHING_STRUGGLE = 9

var ForgeContext = null
var ActionRelay = null
var ForgeFx = null
var LoopStop = null

var Lure = null

# "<mod>.<item>" -> {mod, item, kind ("rod" or "item"), fallback, def}
var registry = {}
# 8 hex characters of md5("<mod>.<item>") -> "<mod>.<item>"
var by_hash = {}
# sound node name -> {stream, mod, opts}
var sounds = {}
var sounds_version = 0

# per player (instance id) -> {key, state, caught, scene_id, sounds_version, line_styled}
var tracked = {}
var _scan_time = 0.0
var _players = []

func _ready():
	# Also style a rod right before each frame is drawn: the game rebuilds held rods every few seconds, and the new plain
	# copy must not reach the screen for even one frame before our look (and reel) is put on it.
	VisualServer.connect("frame_pre_draw", self, "_pre_draw")
	ForgeContext = load("res://mods/ItemForge/context.gd")
	ActionRelay = load("res://mods/ItemForge/action_relay.gd")
	ForgeFx = load("res://mods/ItemForge/forge_fx.gd")
	LoopStop = load("res://mods/ItemForge/loop_stop.gd")
	var settings = Node.new()
	settings.set_script(load("res://mods/ItemForge/forge_settings.gd"))
	settings.name = "ForgeSettings"
	add_child(settings)
	Lure = get_node_or_null("/root/SulayreLure")
	var waited = 0
	while Lure == null and waited < 600:
		yield(get_tree(), "idle_frame")
		waited += 1
		Lure = get_node_or_null("/root/SulayreLure")
	if Lure == null:
		print(PREFIX + "Lure was not found. Actions cannot be registered (rods and sounds still work).")
	print(PREFIX + "version " + VERSION + " ready (API " + str(API_VERSION) + ")")

# ---------------------------------------------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------------------------------------------

func api_version():
	return API_VERSION

# register_action("MyMod", "zap", self, "my_zap")  or  register_action("MyMod", "zap", self, "my_zap", "my_zap_released")
# Your function receives one argument, ctx (see context.gd). In your item's .tres set
#   action = "MyMod.zap"           (and release_action = "MyMod.zap_release" if you passed a release method)
# Returns the action id string ("MyMod.zap").
func register_action(mod_id, action_id, node, method, release_method = ""):
	if Lure == null:
		print(PREFIX + "register_action: Lure is not ready yet, wait for it first")
		return ""
	if node == null or not node.has_method(method):
		print(PREFIX + "register_action: " + str(node) + " has no method '" + str(method) + "'")
		return ""
	_make_relay(mod_id, action_id, node, method)
	if release_method != "":
		if not node.has_method(release_method):
			print(PREFIX + "register_action: " + str(node) + " has no method '" + str(release_method) + "'")
		else:
			_make_relay(mod_id, action_id + "_release", node, release_method)
	return mod_id + "." + action_id

func _make_relay(mod_id, action_id, node, method):
	var relay = Node.new()
	relay.set_script(ActionRelay)
	relay.name = ("relay_" + mod_id + "_" + action_id).replace(".", "_")
	relay.forge = self
	relay.target = node
	relay.method = method
	add_child(relay)
	Lure.register_action(mod_id, action_id, relay, "fire")

# register_sound("MyMod", "bell", "mod://bell.ogg", {"volume_db": -6.0})
# Adds a sound to every player's sound manager. Returns the sound id to pass to ctx.sound(id) (it is also usable with
# the game's own player._sync_sfx(id)). Players without ItemForge simply hear nothing (the game ignores unknown ids).
# opts: volume_db (0), unit_size (3.0), max_distance (40), bus ("ItemForge", which the settings slider controls), pitch (1.0),
#       loop (false): true makes it repeat until stopped. Start it with ctx.sound(id), stop it with ctx.stop_sound(id).
#       A looping sound also stops by itself when the player puts the item away.
func register_sound(mod_id, sound_id, path_or_stream, opts = {}):
	var stream = path_or_stream
	if typeof(path_or_stream) == TYPE_STRING:
		stream = load(_real_path(mod_id, path_or_stream))
	if stream == null:
		print(PREFIX + "register_sound: could not load " + str(path_or_stream))
		return ""
	var node_name = (mod_id + "_" + sound_id).replace(".", "_")
	if opts.get("loop", false):
		stream = _looping_copy(stream)
	sounds[node_name] = {"stream": stream, "mod": mod_id, "opts": opts}
	sounds_version += 1
	return node_name

func _looping_copy(stream):
	var c = stream.duplicate()
	if c is AudioStreamSample:
		c.loop_mode = AudioStreamSample.LOOP_FORWARD
		c.loop_begin = 0
		var bytes = 2 if c.format == AudioStreamSample.FORMAT_16_BITS else 1
		if c.stereo: bytes *= 2
		c.loop_end = c.data.size() / bytes
	elif "loop" in c:
		c.loop = true
	return c

# Stops every looping sound of one player (used when the item is put away).
func _stop_loops(p):
	var sm = p.get_node_or_null("sound_manager")
	if sm == null:
		return
	for node_name in sounds.keys():
		if sounds[node_name].opts.get("loop", false) and sm.has_node(node_name):
			sm.get_node(node_name).stop()

# register_rod("MyMod", "my_rod", {...}) after Lure.add_content(...) has registered the item "my_rod".
# The rod item keeps the game's own action ("_cast_fishing_rod") so it fishes like a normal rod.
# def (all keys optional):
#   "shaft":  {"colors": [Color, Color], "bands": 9}  or  a single Color   -> paints the rod shaft
#   "fittings": Color                                                       -> paints the rings / small parts
#   "tip":    {"color": Color, "energy": 1.2, "range": 3.0, "size": 0.03, "pulse": 0.5}  -> light + glowing bead at the tip
#   "line":   {"color": Color, "glow": 1.5, "width": 1.0}                   -> restyles the fishing line while this rod is held
#   "on_equip" / "on_unequip" / "on_cast" / "on_bite" / "on_catch": [node, "method"]   (method receives ctx)
#   "wire_data": [node, "method"]   (API 2) the method returns a short string (letters, digits, _ and -, at most 16 characters)
#       that travels with the item to other ItemForge players, e.g. a color. They read it with forge_data_of(held_item).
#       Players without ItemForge never see it. Call refresh_held(player) after it changes to send it at once.
#   "fallback": vanilla item id other players see (default "fishing_rod_simple")
# A reel built from parts, shared by name: pass the returned id as a rod's "reel". Keys (all optional):
#   side "out" (default) / "in" / "under" / "top", or angle (degrees); size (1.0 = game reel); offset (float, along the rod)
#   body, plates, handle, knob, thread (Color); glow (knob brightness); plates_glow (true); spin (crank speed, default 12)
#   light {"color", "energy", "range"}; scene "mod://x.tscn" (your own model, with a node "Crank" that spins; origin on the
#   rod, the reel sticks out along -z, axle along x)
# The crank turns while the player reels in a fish. The game's reel is hidden. You can also write the same keys straight
# into a rod: "reel": {"parts": {...}}.
func register_reel(mod_id, reel_id, def = {}):
	var d = def.duplicate()
	if typeof(d.get("scene", null)) == TYPE_STRING:
		var path = str(d.scene)
		if path.begins_with("mod://"):
			path = "res://mods/" + mod_id + "/" + path.substr(6)
		d["scene"] = load(path)
	var key = mod_id + "." + reel_id
	reels[key] = d
	return key

func register_rod(mod_id, item_id, def = {}):
	var fallback = def.get("fallback", "fishing_rod_simple")
	_register(mod_id, item_id, "rod", fallback, def)

# register_item("MyMod", "cowbell", "tambourine", {...hooks...}): any non-rod item. Players without the mod see the
# vanilla item "fallback" in your hand. ItemForge users see the real item scene.
func register_item(mod_id, item_id, fallback_id, def = {}):
	_register(mod_id, item_id, "item", fallback_id, def)

func _register(mod_id, item_id, kind, fallback, def):
	var key = mod_id + "." + item_id
	registry[key] = {"mod": mod_id, "item": item_id, "kind": kind, "fallback": fallback, "def": def}
	by_hash[_hash(key)] = key
	print(PREFIX + "registered " + kind + " " + key)

# ---------------------------------------------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------------------------------------------

func _real_path(mod_id, path):
	if path.begins_with("mod://"):
		return "res://mods/" + mod_id + "/" + path.substr(6)
	return path

func _hash(key):
	return key.md5_text().substr(0, 8)

func local_player():
	var list = get_tree().get_nodes_in_group("controlled_player")
	if list.size() > 0:
		return list[0]
	return null

# Which registered item does this held_item dictionary stand for? Returns "" when none.
func forge_key_of(held):
	if typeof(held) != TYPE_DICTIONARY or held.empty():
		return ""
	var id = str(held.get("id", ""))
	if registry.has(id):
		return id
	var cname = str(held.get("custom_name", ""))
	if cname.begins_with(MARKER):
		return by_hash.get(cname.substr(MARKER.length(), 8), "")
	return ""

# Called by the C# part of ItemForge for every packet the game sends to other players (see source/ItemForgePatch).
# For "_update_held_item" it swaps a registered item for its vanilla look-alike plus a marker name.
func _wire(action, params):
	if action != "_update_held_item" or typeof(params) != TYPE_ARRAY or params.size() == 0:
		return params
	var held = params[0]
	if typeof(held) != TYPE_DICTIONARY:
		return params
	var id = str(held.get("id", ""))
	if not registry.has(id):
		return params
	var entry = registry[id]
	var out = held.duplicate()
	out["id"] = entry.fallback
	out["custom_name"] = (MARKER + _hash(id) + _wire_data(entry)).left(MAX_NAME)
	out["tags"] = []
	var new_params = params.duplicate()
	new_params[0] = out
	return new_params

# The game keeps at most 28 characters of an item name, and removes [ and ]. The marker and hash use 12 of them.
const MAX_NAME = 28

# Asks the item's "wire_data" function for its extra string and makes it safe to put in the name.
func _wire_data(entry):
	var def = entry.def
	if not def.has("wire_data"):
		return ""
	var h = def["wire_data"]
	if typeof(h) != TYPE_ARRAY or h.size() < 2 or not is_instance_valid(h[0]) or not h[0].has_method(h[1]):
		return ""
	var raw = str(h[0].call(h[1]))
	var clean = ""
	for i in range(raw.length()):
		var ch = raw[i]
		if (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch == "_" or ch == "-":
			clean += ch
	return clean.left(MAX_NAME - MARKER.length() - 8)

# The extra string another ItemForge player attached to the item they hold (see "wire_data"); "" when there is none.
# Your own held item has none (you know your own settings).
func forge_data_of(held):
	if typeof(held) != TYPE_DICTIONARY or held.empty():
		return ""
	var cname = str(held.get("custom_name", ""))
	if not cname.begins_with(MARKER) or forge_key_of(held) == "":
		return ""
	return cname.substr(MARKER.length() + 8)

# Sends your held item to the other players again right now (the game does it by itself every few seconds). Use it after
# the "wire_data" string changed, so others see the change at once.
func refresh_held(player = null):
	if player == null:
		player = local_player()
	if player == null or not player.get("controlled") or player.held_item.empty():
		return
	var net = get_node_or_null("/root/Network")
	if net != null:
		net._send_actor_action(player.actor_id, "_update_held_item", [player.held_item], false)

# The YAAM auto-fishing mod only auto-casts when the held item's id starts with "fishing_rod", and a registered rod's id
# is "<mod>.<item>". So for our rods we do the same check here and cast for it (the same rules as YAAM's own patch).
func _yaam_autocast(p):
	var yaam = get_node_or_null("/root/YAAM")
	if yaam == null or typeof(yaam.get("config")) != TYPE_DICTIONARY:
		return
	var cfg = yaam.config
	if not cfg.get("Autocast", false) or p.state != p.STATES.DEFAULT:
		return
	if cfg.get("AutocastRequiresBait", true) and PlayerData.bait_inv.get(PlayerData.bait_selected, 0) <= 0:
		return
	p._cast_fishing_rod()

func _call_hook(def, name, player, extra):
	if not def.has(name):
		return
	var h = def[name]
	var fr = null
	if h is FuncRef:
		fr = h
	elif typeof(h) == TYPE_ARRAY and h.size() >= 2 and is_instance_valid(h[0]) and h[0].has_method(h[1]):
		fr = funcref(h[0], h[1])
	if fr == null:
		return
	var ctx = ForgeContext.new()
	ctx.forge = self
	ctx.player = player
	ctx.item = player.held_item
	ctx.synced = false
	ctx.is_local = player.controlled
	for k in extra.keys():
		ctx.set(k, extra[k])
	fr.call_func(ctx)

func _run_action(target, method, params):
	if not is_instance_valid(target) or not target.has_method(method):
		print(PREFIX + "action target is gone: " + str(method))
		return
	var p = local_player()
	if p == null:
		return
	var ctx = ForgeContext.new()
	ctx.forge = self
	ctx.player = p
	ctx.item = p.held_item
	ctx.params = params
	ctx.synced = true
	ctx.is_local = true
	target.call(method, ctx)

# ---------------------------------------------------------------------------------------------------------------
# Per-frame work: sounds on every player, rod looks, events
# ---------------------------------------------------------------------------------------------------------------

# Slow work is logged (at most 25 lines per session) so a frame-rate complaint comes with numbers: look for "[ItemForge] slow".
var _slow_logged = 0
func _log_slow(what, started):
	var us = OS.get_ticks_usec() - started
	if us > 4000 and _slow_logged < 25:
		_slow_logged += 1
		print(PREFIX + "slow " + what + ": " + str(snapped_ms(us)) + " ms")

func snapped_ms(us):
	return stepify(us / 1000.0, 0.1)

var _light_time = 0.0
# "Item Lights" off: every OmniLight under a held item is hidden (ItemForge's own tip and reel lights, and those other mods add,
# like the Lightning Rod's). Each light in range makes the game draw nearby scenery again, which can cost a lot of frame rate.
func _sweep_lights():
	var fs = get_node_or_null("ForgeSettings")
	var on = fs == null or fs.lights_on
	for p in _players:
		if is_instance_valid(p):
			var scene = p.get("item_scene")
			if scene != null and is_instance_valid(scene):
				_set_lights(scene, on)

func _set_lights(n, on):
	if n is OmniLight or n is SpotLight:
		if n.visible != on:
			n.visible = on
	for c in n.get_children():
		_set_lights(c, on)

# The game starts closing about half a second before it really exits (it tells the network, removes the players, then quits).
# From that moment we do nothing more: no per-frame updates, no pre-draw step, nothing touching players that are being removed.
var quitting = false

func _notification(what):
	if what == MainLoop.NOTIFICATION_WM_QUIT_REQUEST:
		_stop_for_quit()

func _exit_tree():
	_stop_for_quit()

func _stop_for_quit():
	quitting = true
	# The cached rod meshes and shaders live in Engine metadata, which is only cleared after the graphics system has shut down;
	# freeing them that late crashed the game on quit whenever a modded rod had been out. Let go of them now.
	for k in Engine.get_meta_list():
		if str(k).begins_with("itemforge_"):
			Engine.remove_meta(k)
	if VisualServer.is_connected("frame_pre_draw", self, "_pre_draw"):
		VisualServer.disconnect("frame_pre_draw", self, "_pre_draw")

func _process(delta):
	if quitting:
		return
	_light_time += delta
	if _light_time >= 0.5:
		_light_time = 0.0
		_sweep_lights()
	_scan_time += delta
	if _scan_time >= 0.25:
		_scan_time = 0.0
		_players = get_tree().get_nodes_in_group("player")
	var started = OS.get_ticks_usec()
	for p in _players:
		if is_instance_valid(p):
			_update_player(p)
	_log_slow("per-frame update", started)

# Called from the C# patch at the top of player._update_held_item(new) (see source/ItemForgePatch, HeldItemPatch). The game re-sends
# every player's held item every few seconds and compares the copies with ==, which in Godot 3 means "the same Dictionary object",
# so an unchanged item is never recognised and its scene is torn down and built again. True = nothing changed, skip the rebuild.
var skip_unchanged_held = true

func _same_held(p, new):
	if not skip_unchanged_held or typeof(new) != TYPE_DICTIONARY or new.empty():
		return false
	var cur = p.get("held_item")
	if typeof(cur) != TYPE_DICTIONARY or cur.empty() or cur.hash() != new.hash():
		return false
	# the item must still be drawn the way it was last time: a scene that should exist must be alive
	var data = Globals.item_data.get(new.get("id", ""), null)
	if data == null:
		return false
	var res = data["file"]
	if res.show_scene and res.item_scene != null:
		var scene = p.get("item_scene")
		if scene == null or not is_instance_valid(scene) or scene.is_queued_for_deletion():
			return false
	return true

# Right before a frame is drawn: players who just took out one of our items, put it away, or whose item scene was just rebuilt
# are handled here, so not even one frame shows the plain look-alike (the full update runs in _process).
func _pre_draw():
	if quitting:
		return
	for p in _players:
		if not is_instance_valid(p):
			continue
		var t = tracked.get(p.get_instance_id(), null)
		var key = forge_key_of(p.get("held_item"))
		var had = t != null and t.key != ""
		if key == "" and not had:
			continue
		if t != null and key == t.key:
			var scene = p.get("item_scene")
			if scene != null and is_instance_valid(scene) and scene.get_instance_id() == t.scene_id:
				continue
		_update_player(p)

func _update_player(p):
	var pid = p.get_instance_id()
	if not tracked.has(pid):
		tracked[pid] = {"key": "", "state": -1, "caught": false, "scene_id": 0, "sounds_version": -1, "line_styled": false}
	var t = tracked[pid]

	if t.sounds_version != sounds_version:
		_install_sounds(p)
		t.sounds_version = sounds_version

	var key = forge_key_of(p.held_item)
	if key != t.key:
		if t.key != "":
			_stop_loops(p)
			_call_hook(registry[t.key].def, "on_unequip", p, {})
			_clear_line(p, t)
		t.key = key
		t.state = -1
		t.caught = false
		t.scene_id = 0
		if key != "":
			_call_hook(registry[key].def, "on_equip", p, {})
	if key == "":
		return
	var entry = registry[key]
	var def = entry.def

	# a remote player holds the vanilla look-alike: put the real item scene in their hand if it differs
	if not p.controlled and entry.kind == "item":
		_swap_scene_if_needed(p, key)

	# style the rod whenever its scene (re)appears
	var scene = p.item_scene
	if is_instance_valid(scene):
		if scene.get_instance_id() != t.scene_id:
			t.scene_id = scene.get_instance_id()
			_style_scene(p, scene, def, entry.mod)
	if def.has("line"):
		_style_line(p, t, def.line)

	if entry.kind == "rod" and p.controlled:
		_yaam_autocast(p)

	# events (on every client with the mod, for every player holding the item)
	var state = int(p.animation_data.get("state", -1))
	if state != t.state:
		if state == STATE_FISHING_CAST:
			_call_hook(def, "on_cast", p, {})
		elif state == STATE_FISHING_STRUGGLE:
			_call_hook(def, "on_bite", p, {})
		t.state = state
	var caught = p.animation_data.get("caught_item", {})
	var has_catch = typeof(caught) == TYPE_DICTIONARY and not caught.empty()
	if has_catch and not t.caught:
		_call_hook(def, "on_catch", p, {"fish": caught})
	t.caught = has_catch

func _install_sounds(p):
	var sm = p.get_node_or_null("sound_manager")
	if sm == null:
		return
	for node_name in sounds.keys():
		if sm.has_node(node_name):
			continue
		var s = sounds[node_name]
		var o = s.opts
		var a = AudioStreamPlayer3D.new()
		a.name = node_name
		a.stream = s.stream
		a.unit_db = float(o.get("volume_db", 0.0))
		a.unit_size = float(o.get("unit_size", 3.0))
		a.max_distance = float(o.get("max_distance", 40.0))
		a.pitch_scale = float(o.get("pitch", 1.0))
		a.bus = str(o.get("bus", "ItemForge"))
		if AudioServer.get_bus_index(a.bus) == -1:
			a.bus = "SFX"
		a.attenuation_filter_cutoff_hz = 8000.0
		sm.add_child(a)
		if o.get("loop", false):
			var st = Node.new()
			st.set_script(LoopStop)
			st.name = node_name + "_stop"
			st.target = node_name
			sm.add_child(st)

func _swap_scene_if_needed(p, key):
	var data = Globals.item_data.get(key, null)
	if data == null:
		return
	var res = data["file"]
	if res.item_scene == null or not res.show_scene:
		return
	var current = p.item_scene
	if is_instance_valid(current) and current.filename == res.item_scene.resource_path:
		return
	if is_instance_valid(current):
		current.queue_free()
	var scene = res.item_scene.instance()
	p.hand_bone.add_child(scene)
	p.item_scene = scene

func _style_scene(p, scene, def, mod_id = ""):
	var old = scene.get_node_or_null("ItemForgeFx")
	if old != null:
		scene.remove_child(old)
		old.queue_free()
	var started = OS.get_ticks_usec()
	var fx = Node.new()
	fx.set_script(ForgeFx)
	fx.name = "ItemForgeFx"
	scene.add_child(fx)
	fx.mod_id = mod_id
	fx.setup(scene, def)
	_log_slow("restyle of a held rod", started)

func _style_line(p, t, style):
	var line = p.get_node_or_null("bobber/line")
	if line == null:
		return
	var points = line.get_node_or_null("points")
	if points == null:
		return
	var width = float(style.get("width", 1.0))
	var mat = null
	if not t.line_styled:
		mat = SpatialMaterial.new()
		var c = style.get("color", Color(1, 1, 1))
		mat.albedo_color = c
		mat.emission_enabled = true
		mat.emission = c
		mat.emission_energy = float(style.get("glow", 1.5))
		mat.flags_unshaded = bool(style.get("unshaded", false))
	for seg in points.get_children():
		if mat != null:
			seg.material_override = mat
		# the game only sets scale.y on a segment each frame, so x and z are ours (remember the originals)
		if not seg.has_meta("itemforge_scale"):
			seg.set_meta("itemforge_scale", Vector2(seg.scale.x, seg.scale.z))
		var orig = seg.get_meta("itemforge_scale")
		seg.scale.x = orig.x * width
		seg.scale.z = orig.y * width
	t.line_styled = true

func _clear_line(p, t):
	if not t.line_styled:
		return
	t.line_styled = false
	var points = p.get_node_or_null("bobber/line/points")
	if points == null:
		return
	for seg in points.get_children():
		seg.material_override = null
		if seg.has_meta("itemforge_scale"):
			var orig = seg.get_meta("itemforge_scale")
			seg.scale.x = orig.x
			seg.scale.z = orig.y
