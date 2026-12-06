extends Node
# One of these sits between Lure and your function. Lure calls fire(); we build the ctx and call your method.
var forge = null
var target = null
var method = ""

func fire(a = null, b = null, c = null, d = null, e = null, f = null):
	var params = []
	for v in [a, b, c, d, e, f]:
		if v != null:
			params.append(v)
	forge._run_action(target, method, params)
