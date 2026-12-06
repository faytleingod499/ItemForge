extends SceneTree
var n = 0
func _initialize():
	ProjectSettings.load_resource_pack(OS.get_environment("IF_PCK"))
	var forge = Node.new(); forge.set_script(load("res://mods/ItemForge/main.gd")); forge.name = "ItemForge"; root.add_child(forge)
func _idle(delta):
	n += 1
	var m = root.get_node_or_null("OptionsMenu")
	if n == 20 and m:
		m._open(); m._open_tab(0)
	if n == 60 and m:
		m.find_node("ScrollContainer", true, false).scroll_vertical = 330
	if n == 100:
		root.get_texture().get_data().save_png(OS.get_environment("OUT") + "menu.png")
		print("saved menu ", m != null)
		quit()
	return false
