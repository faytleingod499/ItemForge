extends Node
# A minimal stand-in for LureRefreshed (the real Lure is not run in the sandbox): same names ItemForge and the example use.
const FLAGS = {"FREE_UNLOCK": "free_unlock", "LOCK_AFTER_SHOP_UPDATE": "lock"}
var actions = {}
func register_action(mod_id, action_id, node, fn):
	actions[mod_id + "." + action_id] = [node, fn]
func add_content(mod_id, resource_id, path, flags = []):
	var res = load(path.replace("mod://", "res://mods/" + mod_id + "/"))
	Globals.item_data[mod_id + "." + resource_id] = {"file": res}
