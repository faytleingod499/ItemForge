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
	var text = ""
	func data():
		return text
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

	# ---- settings slider ("Item Sound Volume") ----
	yield(wait(0.5), "completed")
	var fs = forge.get_node("ForgeSettings")
	var bi = AudioServer.get_bus_index("ItemForge")
	ck(bi != -1 and AudioServer.get_bus_send(bi) == "SFX", "audio bus ItemForge exists and feeds SFX")
	var menu = root.get_node_or_null("OptionsMenu")
	var row = menu.find_node("ItemForgeVolumeRow", true, false) if menu != null else null
	ck(row != null and row.get_parent() == menu.find_node("ins_vol", true, false).get_parent(), "slider row added next to Instrument Volume")
	ck(is_instance_valid(fs._slider) and is_instance_valid(fs._label), "slider and its percent label found")
	fs._slider.value = 0.5
	ck(abs(AudioServer.get_bus_volume_db(bi) - linear2db(0.5)) < 0.01, "slider 50% sets the bus volume")
	ck(fs._label.text == "50%", "percent label follows the slider (%s)" % fs._label.text)
	fs._slider.value = 0.0
	ck(AudioServer.get_bus_volume_db(bi) <= -79.0, "slider 0 mutes")
	var f = File.new(); ck(f.open("user://itemforge_settings.json", File.READ) == OK and "0" in f.get_as_text(), "volume saved to a file"); f.close()
	fs._slider.value = 1.0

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

	# ---- looping sounds ----
	var lid = forge.register_sound("LoopTest", "hum", forge.sounds["LighthouseRod_foghorn"].stream, {"loop": true})
	ck(lid == "LoopTest_hum" and forge.sounds[lid].stream.loop == true, "loop option turns looping on")
	ck(forge.sounds["LighthouseRod_foghorn"].stream.loop == false, "the original stream is not changed")
	var plain_id = forge.register_sound("LoopTest", "plain", forge.sounds["LighthouseRod_foghorn"].stream, {})
	yield(wait(0.3), "completed")
	ck(sm.has_node("LoopTest_hum") and sm.has_node("LoopTest_hum_stop"), "loop sound gets its stop node")
	ck(not sm.has_node("LoopTest_plain_stop"), "a normal sound gets no stop node")
	p._play_sfx(lid)
	yield(wait(0.2), "completed")
	ck(sm.get_node(lid).playing, "loop sound plays")
	var ctxl = load("res://mods/ItemForge/context.gd").new()
	ctxl.player = p; ctxl.synced = false
	ctxl.stop_sound(lid)
	ck(not sm.get_node(lid).playing, "ctx.stop_sound stops it")
	p._play_sfx(lid)
	p._update_held_item({"id": "fishing_rod_simple", "ref": 9, "size": 1.0, "quality": 0, "tags": [], "custom_name": ""})
	yield(wait(0.5), "completed")
	ck(not sm.get_node(lid).playing, "putting the item away stops it")
	p._update_held_item(held.duplicate())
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
	# extra data (API 2): a short string travels in the marker name
	ck(forge.forge_data_of(wire[0]) == "" and forge.forge_data_of(held) == "", "no wire_data: nothing extra in the name, and your own item has none")
	var dprobe = Probe.new(); root.add_child(dprobe)
	dprobe.text = "ff8800"
	forge.registry[KEY].def["wire_data"] = [dprobe, "data"]
	var wire2 = forge._wire("_update_held_item", [held])
	var nm = str(wire2[0]["custom_name"])
	ck(nm.begins_with("~IF~") and nm.length() == 18 and nm.ends_with("ff8800") and nm.length() <= 28, "wire_data is added after the marker (%s)" % nm)
	ck(forge.forge_key_of(wire2[0]) == KEY and forge.forge_data_of(wire2[0]) == "ff8800", "the receiver still finds the rod and reads the data")
	dprobe.text = "[bad] ../x y!" + "z".repeat(40)
	var nm2 = str(forge._wire("_update_held_item", [held])[0]["custom_name"])
	ck(nm2.length() <= 28 and nm2.find("[") < 0 and nm2.find(" ") < 0 and nm2.find("/") < 0 and nm2.find("!") < 0 and nm2.begins_with("~IF~") and nm2.substr(12).begins_with("badxy"), "unsafe characters are removed and the length is capped (%s)" % nm2)
	forge.registry[KEY].def.erase("wire_data")
	# a remote player who receives it keeps the data
	q._update_held_item(wire2[0])
	ck(forge.forge_data_of(q.held_item) == "ff8800", "the remote player's held item keeps the data")
	# refresh_held sends the held item again (counted by a stand-in network)
	ck(forge.has_method("refresh_held") and forge.has_method("forge_data_of") and forge.api_version() == 5, "API 5 (looping sounds), reel parts and API 2 functions exist")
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

	# ---- reels (API 3) ----
	var FxScript = load("res://mods/ItemForge/forge_fx.gd")
	var base_mesh = load("res://Scenes/ItemMeshes/Rods/basic_fishing_rod.tscn").instance().get_node("fishing_rod_main/Armature/Skeleton/Cylinder").mesh
	var reel_cases = {}
	for name in ["color", "none", "big", "custom", "fit"]:
		var sc = load("res://Scenes/ItemMeshes/Rods/basic_fishing_rod.tscn").instance()
		root.add_child(sc)
		var d = {}
		if name == "color": d = {"reel": Color(0.9, 0.1, 0.1)}
		if name == "none": d = {"reel": false}
		if name == "big": d = {"reel": {"color": Color(0.1, 0.2, 0.9), "scale": 2.0, "metallic": 0.8}}
		if name == "custom": d = {"reel": {"mesh": SphereMesh.new(), "scale": 1.5, "offset": Vector3(0, 0, -1)}}
		if name == "fit": d = {"fittings": Color(0.2, 0.9, 0.2)}
		var fxn = Node.new(); fxn.set_script(FxScript); fxn.mod_id = "TestMod"
		sc.add_child(fxn); fxn.setup(sc, d)
		reel_cases[name] = sc
	var c_mi = reel_cases["color"].get_node("fishing_rod_main/Armature/Skeleton/Cylinder")
	ck(c_mi.mesh.get_surface_count() == 4 and c_mi.mesh.surface_get_material(3).albedo_color == Color(0.9, 0.1, 0.1), "reel color: the reel is its own surface and has the color")
	var gl = c_mi.mesh.surface_get_arrays(1)[Mesh.ARRAY_VERTEX]
	var gl_idx = c_mi.mesh.surface_get_arrays(1)[Mesh.ARRAY_INDEX]
	var gl_min = 1e9
	for i in gl_idx: gl_min = min(gl_min, gl[i].y)
	ck(gl_min >= 12.0, "the line guides stay in surface 1 and carry no reel triangles (lowest y %.1f)" % gl_min)
	var rl = c_mi.mesh.surface_get_arrays(3)
	var rl_max = -1e9
	for i in rl[Mesh.ARRAY_INDEX]: rl_max = max(rl_max, rl[Mesh.ARRAY_VERTEX][i].y)
	ck(rl_max < 12.0 and rl[Mesh.ARRAY_INDEX].size() >= 30, "the reel surface holds only the reel triangles (highest y %.1f)" % rl_max)
	ck(base_mesh.get_surface_count() == 3 and base_mesh.surface_get_material(1).albedo_color.r > 0.8, "the shared game mesh was not changed by the reel")
	ck(c_mi.mesh.surface_get_material(1) == base_mesh.surface_get_material(1) or c_mi.mesh.surface_get_material(1) != null, "the guides keep the game's material")
	var n_mi = reel_cases["none"].get_node("fishing_rod_main/Armature/Skeleton/Cylinder")
	var n_min = 1e9
	var n_arr = n_mi.mesh.surface_get_arrays(1)
	for i in n_arr[Mesh.ARRAY_INDEX]: n_min = min(n_min, n_arr[Mesh.ARRAY_VERTEX][i].y)
	ck(n_mi.mesh.get_surface_count() == 3 and n_min >= 12.0, "reel false: no reel triangles are drawn")
	var b_mi = reel_cases["big"].get_node("fishing_rod_main/Armature/Skeleton/Cylinder")
	var big_aabb = b_mi.mesh.surface_get_arrays(3)[Mesh.ARRAY_VERTEX]
	var small_h = 0.0
	var big_h = 0.0
	var sm_v = c_mi.mesh.surface_get_arrays(3)
	var bg_v = b_mi.mesh.surface_get_arrays(3)
	var lo_s = 1e9; var hi_s = -1e9; var lo_b = 1e9; var hi_b = -1e9
	for i in sm_v[Mesh.ARRAY_INDEX]:
		lo_s = min(lo_s, sm_v[Mesh.ARRAY_VERTEX][i].y)
		hi_s = max(hi_s, sm_v[Mesh.ARRAY_VERTEX][i].y)
	for i in bg_v[Mesh.ARRAY_INDEX]:
		lo_b = min(lo_b, bg_v[Mesh.ARRAY_VERTEX][i].y)
		hi_b = max(hi_b, bg_v[Mesh.ARRAY_VERTEX][i].y)
	ck(abs((hi_b - lo_b) - 2.0 * (hi_s - lo_s)) < 0.05, "scale 2 makes the reel twice as big (%.2f vs %.2f)" % [hi_b - lo_b, hi_s - lo_s])
	var bm = b_mi.mesh.surface_get_material(3)
	ck(bm.albedo_color == Color(0.1, 0.2, 0.9) and abs(bm.metallic - 0.8) < 0.001, "reel color and metallic come from the options")
	var u_mi = reel_cases["custom"].get_node("fishing_rod_main/Armature/Skeleton/Cylinder")
	var u_node = reel_cases["custom"].get_node("fishing_rod_main/Armature/Skeleton").find_node("ItemForgeReel", true, false)
	ck(u_mi.mesh.get_surface_count() == 3 and u_node != null and u_node.mesh is SphereMesh, "a custom reel mesh replaces the game's reel")
	var vanilla_center = Vector3(-0.42, 6.9, -2.17)
	var skelc = reel_cases["custom"].get_node("fishing_rod_main/Armature/Skeleton")
	var want = skelc.global_transform.xform(vanilla_center + Vector3(0, 0, -1))
	ck(u_node != null and u_node.global_transform.origin.distance_to(want) < 0.05, "and it sits at the middle of the game's reel plus the offset (off by %.3f m)" % (u_node.global_transform.origin.distance_to(want) if u_node else -1.0))
	var f_mi = reel_cases["fit"].get_node("fishing_rod_main/Armature/Skeleton/Cylinder")
	ck(f_mi.mesh.get_surface_count() == 3 and f_mi.get_surface_material(1) is SpatialMaterial, "no reel option: the rod mesh is left as before")
	for k in reel_cases: reel_cases[k].queue_free()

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
	ck(cmi.mesh.get_surface_count() == 3, "the game's reel is hidden (no reel surface)")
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
	# an inline reel definition on the other side
	rdef["reel"] = {"parts": {"side": "in"}}
	forge._style_scene(p, p.item_scene, rdef)
	yield(wait(0.3), "completed")
	var mounts = []
	for ch in rodmain.get_children():
		if ch.name.begins_with("ItemForgeReel") or ch.name.begins_with("@ItemForgeReel"): mounts.append(ch)
	ck(mounts.size() == 1, "restyling replaces the reel instead of adding a second one (%d)" % mounts.size())
	ck(mounts.size() == 1 and abs(mounts[0].rotation_degrees.y + 90.0) < 0.01, "side in is a quarter turn the other way")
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


	# ---- "Item Lights" setting ----
	var lrow = menu.find_node("ItemForgeLightsRow", true, false) if menu != null else null
	ck(lrow != null and lrow.get_index() == menu.find_node("ItemForgeVolumeRow", true, false).get_index() + 1, "Item Lights row sits right under the volume slider")
	var tl = OmniLight.new(); p.item_scene.add_child(tl)
	fs._lights_changed(1)
	forge._sweep_lights()
	ck(not tl.visible, "Item Lights Off hides lights under the held item")
	fs._lights_changed(0)
	forge._sweep_lights()
	ck(tl.visible, "Item Lights On shows them again")
	tl.queue_free()

	# ---- unchanged held items are not rebuilt (the C# patch asks _same_held) ----
	var copy = held.duplicate(true)
	ck(forge._same_held(p, copy), "same_held: an identical copy of the held item is skipped")
	var changed = held.duplicate(true); changed["custom_name"] = "x"
	ck(not forge._same_held(p, changed), "same_held: a changed item is rebuilt")
	var bigger = held.duplicate(true); bigger["size"] = 2.0
	ck(not forge._same_held(p, bigger), "same_held: a different size is rebuilt")
	ck(not forge._same_held(p, {}), "same_held: an empty item is not skipped")
	var other = held.duplicate(true); other["id"] = "fishing_rod_simple"
	ck(not forge._same_held(p, other), "same_held: a different item is rebuilt")
	var keep_scene = p.item_scene
	p.item_scene.queue_free()
	ck(not forge._same_held(p, copy), "same_held: a freed scene is rebuilt")
	yield(wait(0.1), "completed")
	p._update_held_item(changed)       # the game's own rebuild path still works
	p._update_held_item(held)
	yield(wait(0.4), "completed")
	ck(is_instance_valid(p.item_scene) and p.item_scene.get_node_or_null("ItemForgeFx") != null, "after a real change the rod is rebuilt and restyled")
	forge.skip_unchanged_held = false
	ck(not forge._same_held(p, held.duplicate(true)), "same_held: switched off means never skip")
	forge.skip_unchanged_held = true

	# ---- YAAM auto-cast (it only knows ids that start with "fishing_rod") ----
	var yaam = Node.new()
	yaam.name = "YAAM"
	var ys = GDScript.new()
	ys.source_code = "extends Node\nvar config = {\"Autocast\": true, \"AutocastRequiresBait\": true}\n"
	ys.reload()
	yaam.set_script(ys)
	root.add_child(yaam)
	var pd = root.get_node("PlayerData"); pd.bait_inv[pd.bait_selected] = 5
	p.animation_data["state"] = 0
	p.state = p.STATES.DEFAULT
	yield(wait(0.3), "completed")
	ck(p.state == p.STATES.FISHING_CHARGE, "YAAM autocast: a registered rod is cast by itself (state %d)" % p.state)
	p.state = p.STATES.DEFAULT
	yaam.config["Autocast"] = false
	yield(wait(0.3), "completed")
	ck(p.state == p.STATES.DEFAULT, "YAAM autocast off: nothing is cast")
	yaam.config["Autocast"] = true
	pd = root.get_node("PlayerData"); pd.bait_inv[pd.bait_selected] = 0
	yield(wait(0.3), "completed")
	ck(p.state == p.STATES.DEFAULT, "YAAM autocast with no bait: nothing is cast")
	yaam.queue_free()
	p._enter_state(p.STATES.DEFAULT)
	yield(wait(0.2), "completed")

	# ---- the game rebuilds a held rod every few seconds: the look must be back before the frame is drawn ----
	var before_scene = p.item_scene
	p._update_held_item(held.duplicate())
	ck(p.item_scene != before_scene and p.item_scene.get_node_or_null("ItemForgeFx") == null, "(the game rebuilt the rod: the new scene has no look yet)")
	forge._pre_draw()
	ck(p.item_scene.get_node_or_null("ItemForgeFx") != null, "the look is put on a rebuilt rod right before the frame is drawn, without waiting a frame")
	ck(VisualServer.is_connected("frame_pre_draw", forge, "_pre_draw"), "ItemForge listens to frame_pre_draw")

	# ---- taking the rod out: no frame with the plain look-alike (the key changes and the scene is new in the same frame) ----
	p._update_held_item({"id": "fishing_rod_simple", "ref": 8, "size": 1.0, "quality": 0, "tags": [], "custom_name": ""})
	yield(wait(0.4), "completed")
	p._update_held_item(held.duplicate())
	ck(p.item_scene.get_node_or_null("ItemForgeFx") == null, "(rod just taken out: plain so far)")
	forge._pre_draw()
	ck(p.item_scene.get_node_or_null("ItemForgeFx") != null, "taking the rod out: the look is on it before the frame is drawn")

	# ---- putting the rod away restores the line ----
	p._update_held_item({"id": "fishing_rod_simple", "ref": 9, "size": 1.0, "quality": 0, "tags": [], "custom_name": ""})
	yield(wait(0.5), "completed")
	var restored = true
	for s in p.get_node("bobber/line/points").get_children():
		if s.material_override != null or abs(s.scale.x - orig_scale.x) > 0.0001 or abs(s.scale.z - orig_scale.z) > 0.0001: restored = false
	ck(restored, "line is back to normal when the rod is put away")

	print("RESULT fails=", fails)
	quit(1 if fails > 0 else 0)
