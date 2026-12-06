extends SceneTree
# ItemForge core test inside the decompiled game: real player scene, real Globals/PlayerData, the packed mods, a stub Lure.
# env: IF_PCK=<ItemForge.pck>  LR_PCK=<LighthouseRod.pck>  TESTS_DIR=<abs tests dir>
var fails = 0
func ck(c, msg):
	if c: print("ok   ", msg)
	else:
		print("FAIL ", msg); fails += 1
func wait(sec):
	yield(create_timer(sec), "timeout")
class Probe:
	extends Node
	var got = null
	var calls = 0
	func hit(ctx):
		got = ctx
		calls += 1
func _wd():
	print("FAIL watchdog"); print("RESULT fails=", fails + 1); quit(1)
func _init():
	var wd = Timer.new(); wd.wait_time = 100; wd.one_shot = true; root.add_child(wd)
	wd.connect("timeout", self, "_wd"); wd.start()
	var N = root.get_node("Network")
	N.STEAM_LOBBY_ID = 0; N.PLAYING_OFFLINE = true; N.OWNED_ACTORS = []
	var G = root.get_node("Globals")
	ck(ProjectSettings.load_resource_pack(OS.get_environment("IF_PCK")), "ItemForge pck mounted")
	ck(ProjectSettings.load_resource_pack(OS.get_environment("LR_PCK")), "LighthouseRod pck mounted")
	var tdir = OS.get_environment("TESTS_DIR")

	var lure = Node.new(); lure.set_script(load(tdir + "/stub_lure.gd")); lure.name = "SulayreLure"; root.add_child(lure)
	var forge = Node.new(); forge.set_script(load("res://mods/ItemForge/main.gd")); forge.name = "ItemForge"; root.add_child(forge)
	yield(self, "idle_frame"); yield(self, "idle_frame")
	var rod = Node.new(); rod.set_script(load("res://mods/LighthouseRod/main.gd")); rod.name = "LighthouseRod"; root.add_child(rod)
	yield(self, "idle_frame"); yield(self, "idle_frame"); yield(self, "idle_frame")

	var KEY = "LighthouseRod.lighthouse_rod"
	ck(forge.registry.has(KEY) and forge.registry[KEY].kind == "rod", "example rod registered with ItemForge")
	ck(G.item_data.has(KEY), "example item registered through (stub) Lure")
	ck(G.item_data[KEY]["file"].item_name == "Lighthouse Rod" and G.item_data[KEY]["file"].icon != null, "item resource loads from the pck (name, icon)")
	ck(forge.sounds.has("LighthouseRod_foghorn") and forge.sounds["LighthouseRod_foghorn"].stream != null, "foghorn sound loaded from the pck")

	# ---- the local player ----
	var p = load("res://Scenes/Entities/Player/player.tscn").instance()
	root.add_child(p)
	p.set_physics_process(false); p.set_process(false)
	p.controlled = true
	p.add_to_group("player"); p.add_to_group("controlled_player")
	p.in_zone = true
	yield(self, "idle_frame")
	var held = {"id": KEY, "ref": 7, "size": 1.0, "quality": 0, "tags": [], "custom_name": ""}
	p._update_held_item(held)
	ck(is_instance_valid(p.item_scene), "the game builds the rod scene from the registered item")
	yield(wait(0.7), "completed")
	var sm = p.get_node("sound_manager")
	ck(sm.has_node("LighthouseRod_foghorn"), "foghorn node installed in the player's sound manager")
	var fx = p.item_scene.get_node_or_null("ItemForgeFx")
	ck(fx != null, "ItemForgeFx added to the held rod")
	var mi = p.item_scene.get_node("fishing_rod_main/Armature/Skeleton/Cylinder")
	ck(mi.get_surface_material(0) is ShaderMaterial, "shaft has the striped material")
	ck(mi.get_surface_material(1) is SpatialMaterial, "fittings repainted")
	ck(mi.mesh.surface_get_material(0) is SpatialMaterial, "the shared game mesh was not changed (instance override only)")
	var hot = p.item_scene.get_node(p.item_scene.hotspot_node)
	var lights = []
	for c in hot.get_children():
		if c is OmniLight: lights.append(c)
	ck(lights.size() == 1 and lights[0].light_color.r > 0.9 and lights[0].light_color.b < 0.4, "one yellow light at the tip")
	var beads = 0
	for c in hot.get_children():
		if c is MeshInstance: beads += 1
	ck(beads == 1, "one glowing bead at the tip")
	var segs = p.get_node("bobber/line/points").get_children()
	var orig_scale = Vector3(segs[0].get_meta("itemforge_scale").x, 1.0, segs[0].get_meta("itemforge_scale").y)
	ck(abs(segs[0].scale.x - orig_scale.x) < 0.0001, "line keeps the game's own thickness at width 1.0 (scale.x %.4f)" % segs[0].scale.x)
	var all_mat = segs.size() == 8
	for s in segs:
		if not (s.material_override is SpatialMaterial and s.material_override.emission_enabled): all_mat = false
	ck(all_mat, "all 8 line segments carry the glowing material")
	ck(segs[0].material_override.albedo_color == Color(1, 1, 1), "line is white")
	var e1 = lights[0].light_energy
	yield(wait(0.6), "completed")
	ck(abs(lights[0].light_energy - e1) > 0.001, "tip light pulses (%.3f -> %.3f)" % [e1, lights[0].light_energy])

	# ---- the foghorn plays when a fish first hooks (the minigame starts), and at no other time ----
	var horn = sm.get_node("LighthouseRod_foghorn")
	ck(not horn.playing, "foghorn is quiet before a bite")
	p.animation_data["state"] = 6
	yield(wait(0.3), "completed")
	ck(not horn.playing, "foghorn does not play on the cast")
	p.animation_data["state"] = 7
	yield(wait(0.3), "completed")
	ck(not horn.playing, "foghorn does not play while waiting")
	p.animation_data["state"] = 9
	yield(wait(0.3), "completed")
	ck(horn.playing, "foghorn plays when the fish hooks (minigame starts)")
	ck(abs(horn.unit_db - (-8.0)) < 0.01, "foghorn is twice the amplitude of 0.1.2 (unit_db -8)")
	horn.stop()
	yield(wait(0.3), "completed")
	ck(not horn.playing, "no repeat during the same fight")
	p.animation_data["caught_item"] = {"id": "fish_lake_bass", "size": 30.0}
	yield(wait(0.3), "completed")
	ck(not horn.playing, "foghorn does NOT play on the catch")
	p.animation_data["caught_item"] = {}
	p.animation_data["state"] = 7
	yield(wait(0.3), "completed")
	p.animation_data["state"] = 9
	yield(wait(0.3), "completed")
	ck(horn.playing, "plays again for the next fish")
	horn.stop()
	p.animation_data["state"] = 0
	yield(wait(0.3), "completed")

	# ---- cast / bite hooks and a custom rod def with hooks ----
	var probe = Probe.new(); root.add_child(probe)
	forge.registry[KEY].def["on_cast"] = [probe, "hit"]
	forge.registry[KEY].def["on_bite"] = [probe, "hit"]
	p.animation_data["state"] = 6
	yield(wait(0.25), "completed")
	ck(probe.calls == 1 and probe.got.player == p and probe.got.synced == false and probe.got.is_local, "on_cast hook runs with a ctx")
	p.animation_data["state"] = 9
	yield(wait(0.25), "completed")
	ck(probe.calls == 2, "on_bite hook runs")

	# ---- what other players get ----
	var wire = forge._wire("_update_held_item", [held])
	ck(wire[0]["id"] == "fishing_rod_simple" and str(wire[0]["custom_name"]).begins_with("~IF~") and wire[0]["tags"] == [], "outgoing item is a vanilla simple rod with a marker")
	ck(str(wire[0]["custom_name"]).length() <= 28 and wire[0]["custom_name"].find("[") < 0, "marker fits the name rules (28 chars, no brackets)")
	ck(held["id"] == KEY, "the local held item itself is untouched")
	ck(forge._wire("_play_sfx", ["x"]) == ["x"], "other packets pass through unchanged")
	var plain = {"id": "fishing_rod_simple", "ref": 1, "size": 1.0, "quality": 0, "tags": [], "custom_name": ""}
	ck(forge._wire("_update_held_item", [plain])[0] == plain, "vanilla items pass through unchanged")

	var q = load("res://Scenes/Entities/Player/player.tscn").instance()
	root.add_child(q)
	q.set_physics_process(false); q.set_process(false)
	q.controlled = false
	q.add_to_group("player")
	q.in_zone = true
	yield(self, "idle_frame")
	q._update_held_item(wire[0])
	ck(forge.forge_key_of(q.held_item) == KEY, "a remote ItemForge client decodes the marker back to the rod")
	yield(wait(0.7), "completed")
	var fxq = q.item_scene.get_node_or_null("ItemForgeFx")
	ck(fxq != null, "remote player's vanilla rod gets the same look")
	var miq = q.item_scene.get_node("fishing_rod_main/Armature/Skeleton/Cylinder")
	ck(miq.get_surface_material(0) is ShaderMaterial, "remote rod is striped")
	# a client WITHOUT ItemForge just keeps a vanilla rod: nothing in the game script needs our item id
	ck(G.item_data.has(wire[0]["id"]), "players without the mod know the substituted item id")

	# ---- actions ----
	var target = Probe.new(); root.add_child(target)
	var id = forge.register_action("TestMod", "zap", target, "hit", "hit")
	ck(id == "TestMod.zap" and lure.actions.has("TestMod.zap") and lure.actions.has("TestMod.zap_release"), "register_action registers the action and the release action with Lure")
	var relay = lure.actions["TestMod.zap"][0]
	relay.callv(lure.actions["TestMod.zap"][1], [5, "x"])
	ck(target.calls == 1 and target.got.player == p and target.got.params == [5, "x"] and target.got.item["id"] == KEY and target.got.synced, "the action function gets ctx with player, item and params")
	relay.callv("fire", [])
	ck(target.got.params == [], "an action without params gets an empty list")
	var c = target.got
	var b = p.animation_data["land"]
	c.bounce(0.1)
	ck(abs(p.animation_data["land"] - (b + 0.1)) < 0.001, "ctx.bounce changes the body bounce")

	# ---- reels ----
	var rid = forge.register_reel("TestMod", "silver", {"side": "out", "size": 1.2, "body": Color(0.8, 0.8, 0.85), "plates": Color(0.7, 0.1, 0.1), "handle": Color(0.1, 0.1, 0.1), "knob": Color(1, 0.8, 0.2), "glow": 2.0, "light": {"color": Color(1, 0.8, 0.2), "energy": 0.8, "range": 1.0}, "spin": 10.0})
	ck(rid == "TestMod.silver" and forge.reels.has("TestMod.silver"), "register_reel stores the reel and returns its id")
	var rdef = forge.registry[KEY].def
	rdef["reel"] = "TestMod.silver"
	p.animation_data["state"] = 7
	forge._style_scene(p, p.item_scene, rdef)
	yield(wait(0.3), "completed")
	var rodmain = p.item_scene.get_node("fishing_rod_main")
	var mount = rodmain.get_node_or_null("ItemForgeReel")
	ck(mount != null, "the reel is mounted on the rod")
	var crank = mount.get_node_or_null("Crank") if mount != null else null
	ck(crank != null and mount.get_child_count() >= 6, "the reel has its parts and a crank (%d parts)" % (mount.get_child_count() if mount != null else 0))
	ck(mount != null and abs(mount.rotation_degrees.y - 90.0) < 0.01, "side out is a quarter turn around the rod")
	var cmi = p.item_scene.get_node("fishing_rod_main/Armature/Skeleton/Cylinder")
	ck(cmi.get_surface_material(1) is ShaderMaterial, "the vanilla reel is hidden")
	var a0 = crank.rotation
	yield(wait(0.4), "completed")
	ck(crank.rotation.is_equal_approx(a0), "the crank is still while the rod waits")
	p.animation_data["state"] = 9
	yield(wait(0.6), "completed")
	var a1 = crank.rotation
	yield(wait(0.3), "completed")
	ck(not crank.transform.basis.is_equal_approx(Basis(a1)) or not crank.rotation.is_equal_approx(a1), "the crank turns while a fish is being reeled in")
	p.animation_data["state"] = 7
	yield(wait(1.2), "completed")
	var a2 = crank.transform.basis
	yield(wait(0.3), "completed")
	ck(crank.transform.basis.is_equal_approx(a2), "the crank stops again after the fight")
	# an inline reel definition, a right-hand reel, and keeping the vanilla reel
	rdef["reel"] = {"side": "in", "hide_vanilla": false}
	forge._style_scene(p, p.item_scene, rdef)
	yield(wait(0.3), "completed")
	var mounts = []
	for ch in rodmain.get_children():
		if ch.name.begins_with("ItemForgeReel") or ch.name.begins_with("@ItemForgeReel"): mounts.append(ch)
	ck(mounts.size() == 1, "restyling replaces the reel instead of adding a second one (%d)" % mounts.size())
	ck(mounts.size() == 1 and abs(mounts[0].rotation_degrees.y + 90.0) < 0.01, "side in is a quarter turn the other way")
	ck(not (cmi.get_surface_material(1) is ShaderMaterial), "hide_vanilla false keeps the vanilla reel (and a restyle starts clean)")
	rdef["reel"] = "Nobody.nothing"
	forge._style_scene(p, p.item_scene, rdef)
	yield(wait(0.3), "completed")
	var left = 0
	for ch in rodmain.get_children():
		if ch.name.find("ItemForgeReel") >= 0: left += 1
	ck(left == 0, "an unknown reel id adds no reel and does not crash")
	rdef.erase("reel")
	forge._style_scene(p, p.item_scene, rdef)
	yield(wait(0.3), "completed")

	# ---- putting the rod away restores the line ----
	p._update_held_item({"id": "fishing_rod_simple", "ref": 9, "size": 1.0, "quality": 0, "tags": [], "custom_name": ""})
	yield(wait(0.5), "completed")
	var restored = true
	for s in p.get_node("bobber/line/points").get_children():
		if s.material_override != null or abs(s.scale.x - orig_scale.x) > 0.0001 or abs(s.scale.z - orig_scale.z) > 0.0001: restored = false
	ck(restored, "line is back to normal when the rod is put away")

	print("RESULT fails=", fails)
	quit(1 if fails > 0 else 0)
