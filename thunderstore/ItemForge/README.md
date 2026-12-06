# ItemForge

Add your own item actions, sounds, styled fishing rods and reels to WEBFISHING with a few lines of code. It sits on top of LureRefreshed. Players without the mod see a normal vanilla rod in your hand.

Includes a working example (the Lighthouse Rod mod, a separate download): red and white striped rod, glowing yellow tip, glowing white line, faint foghorn when a fish hooks.

Source and the same guide on GitHub: https://github.com/faytleingod499/ItemForge

This mod was coded with AI.

---

# Guide for mod makers

For mod makers who already know how to add an item with **LureRefreshed** (`Sulayre.Lure`). ItemForge sits on top of Lure and fills the gaps Lure leaves: writing what an action does, custom sounds, and rods that look and behave the way you want.

You still use Lure for everything it already does well (`add_content`, flags, saves). ItemForge adds these calls:

| Call | What it is for |
|---|---|
| `register_action` | Run **your own function** when an item is used, and get a ready-made `ctx` with the player and helpers |
| `register_sound` | Add a sound of your own that works over the network |
| `register_rod` | Make a Lure item a styled fishing rod: striped shaft, glowing tip, glowing line, event hooks |
| `register_reel` | Add a custom reel to the side of a rod, with a crank that spins while you reel in a fish |
| `register_item` | The same idea for any other tool, with a look-alike for players who don't have your mod |

This mod was coded with AI.

---

## 1. Setup (2 minutes)

1. In your mod's `manifest.json`, depend on both mods:

```json
"Dependencies": ["Sulayre.Lure", "ItemForge"]
```

2. In your Thunderstore `manifest.json`, depend on `TeamLure-LureRefreshed` and `EthersWolfPark-ItemForge` (check the current versions on Thunderstore).

3. In your `main.gd`, wait for both nodes, then use them:

```gdscript
extends Node

var Lure = null
var Forge = null

func _ready():
	var waited = 0
	while (Lure == null or Forge == null) and waited < 600:
		Lure = get_node_or_null("/root/SulayreLure")
		Forge = get_node_or_null("/root/ItemForge")
		if Lure == null or Forge == null:
			yield(get_tree(), "idle_frame")
			waited += 1
	if Lure == null or Forge == null:
		return
	# ...your register calls go here
```

Your mod's own node is `/root/<YourModId without dots>`, same as with plain Lure.

---

## 2. Actions with your own function

### The problem ItemForge solves

With plain Lure, `register_action` runs your function on **your own node**, with no information about who used the item. The game's own actions (like `_tambourine`) are methods **on the player node**: they use `self` to move the arms, change the face and play sounds. If you copy one into your mod, `self` is now your mod node and nothing works.

ItemForge fixes this by handing your function a `ctx` object that knows the player and has the same helpers built in.

### Step by step

**a) Register the action.** The function you give receives one argument: `ctx`.

```gdscript
Forge.register_action("MyMod", "ring", self, "_ring")
# optional 5th argument: a function to call when the button is released
# Forge.register_action("MyMod", "ring", self, "_ring", "_ring_released")
```

**b) Write the function.**

```gdscript
func _ring(ctx):
	ctx.sound("tambourine")          # a vanilla sound id, or one from register_sound
	ctx.face("strum")                # the game's face emotes
	ctx.bounce(0.14)                 # the little body bounce
	ctx.particle("music", Vector3(0, 1.4, 0))
```

**c) Point your item at it.** In the item's `.tres`, set the action to `<ModId>.<action_id>`:

```
action = "MyMod.ring"
release_action = ""              # or "MyMod.ring_release" if you gave a release function
action_params = [ ]               # arrives as ctx.params
```

Add the item with Lure as usual: `Lure.add_content("MyMod", "bell", "mod://bell.tres", [Lure.FLAGS.FREE_UNLOCK])`.

### What is in `ctx`

| Field | Meaning |
|---|---|
| `ctx.player` | The game's player node. Everything the game does to a player you can do here: `ctx.player.some_method()` |
| `ctx.item` | The held item dictionary (`id`, `ref`, `size`, `quality`, `tags`, `custom_name`) |
| `ctx.params` | The item's `action_params` array |
| `ctx.fish` | The caught fish `{id, size}` (only in the `on_catch` hook) |
| `ctx.is_local` | `true` when the player is you |
| `ctx.synced` | `true` in an action, `false` in a hook (see section 5) |

| Helper | What it does |
|---|---|
| `ctx.sound(id, pitch = 1.0, delay = 0.0)` | Play a sound by id |
| `ctx.face(emotion)` | Change the face (`"strum"`, `"angry"`, ...) |
| `ctx.bounce(amount = 0.14)` | Body bounce, about 0.05 (tiny) to 0.3 (big) |
| `ctx.particle(id, offset, is_global = false)` | Spawn a game particle |
| `ctx.position()` | The player's position |

The helpers pick the right version for you: in an action the effect is sent to every player, in a hook it stays on your own screen. If you want to do something the helpers don't cover, use `ctx.player` directly (and read how the game's own `_tambourine` does it).

---

## 3. Sounds

```gdscript
var bell = Forge.register_sound("MyMod", "bell", "mod://bell.ogg", {"volume_db": -6.0, "max_distance": 30.0})
# later: ctx.sound(bell)
```

`register_sound` returns the sound id. Options (all optional): `volume_db` (0), `unit_size` (3.0), `max_distance` (40), `bus` ("SFX"), `pitch` (1.0). You can also pass an `AudioStream` you built in code instead of a path.

Sounds are 3D: they fade with distance from the player who made them. A faint ambient sound is a low `volume_db` such as `-24`.

**Players without ItemForge** hear nothing and get no error, because the game ignores sound ids it does not know.

---

## 4. Rods

### Step by step

**a) Make the item file.** Copy the game's simple rod item (see `source/mods/LighthouseRod/lighthouse_rod.tres` in this repo for a working copy). Change the name, description and icon. **Keep `action = "_cast_fishing_rod"`**: that is what makes it fish like a normal rod. Keep the vanilla scene (`basic_fishing_rod.tscn`): ItemForge paints it for you, so no 3D modelling is needed.

**b) Add it with Lure.**

```gdscript
Lure.add_content("MyMod", "my_rod", "mod://my_rod.tres", [Lure.FLAGS.FREE_UNLOCK])
```

**c) Style it.**

```gdscript
Forge.register_rod("MyMod", "my_rod", {
	"shaft": {"colors": [Color(0.8, 0.1, 0.1), Color(1, 1, 1)], "bands": 9},
	"fittings": Color(1, 1, 1),
	"tip": {"color": Color(1, 0.85, 0.2), "energy": 1.4, "range": 3.5, "size": 0.03, "pulse": 0.45},
	"line": {"color": Color(1, 1, 1), "glow": 2.0},
	"on_bite": [self, "_on_bite"],
})
```

Every key is optional. Leave one out and that part stays vanilla.

### The `def` dictionary

| Key | Value | Effect |
|---|---|---|
| `shaft` | `{"colors": [Color, Color], "bands": 9}` or a single `Color` | Paints the rod. Two colours make bands along the length; `bands` is how many |
| `fittings` | `Color` | Paints the rings and small parts |
| `tip` | `{"color", "energy", "range", "size", "pulse"}` | A glowing bead plus a real light at the end of the rod. `energy` = brightness, `range` = how far the light reaches, `size` = bead size, `pulse` = how fast it breathes (0 = steady) |
| `line` | `{"color", "glow", "width"}` | Restyles the fishing line while this rod is held. `glow` = how bright it shines, `width` = thickness multiplier (1.0 = vanilla) |
| `on_equip`, `on_unequip` | `[node, "method"]` | Called when the rod is picked up or put away |
| `on_cast` | `[node, "method"]` | Called when a cast starts |
| `on_bite` | `[node, "method"]` | Called when a fish bites and the struggle begins |
| `on_catch` | `[node, "method"]` | Called when a fish is caught (`ctx.fish` is set) |
| `reel` | reel id or a reel definition | Puts a custom reel on the side of the rod (section 4b) |
| `fallback` | item id | What players without the mod see. Default `"fishing_rod_simple"` |

Each hook function receives `ctx`:

```gdscript
func _on_bite(ctx):
	ctx.sound(foghorn)
```

### A full example

`source/mods/LighthouseRod/` is a complete working mod: a red-and-white lighthouse rod with a pulsing yellow light on the end, a glowing white line, and a faint foghorn when a fish hooks. It is about 40 lines. Copy it and change the names.

---

## 4b. Reels

A reel sits on the side of the rod, replaces the vanilla reel (which is hidden), and its crank turns while the player is reeling in a fish. You make a reel once with `register_reel` and give it to as many rods as you like. A reel is part of a rod's look, so it is shown to every player who has ItemForge, and players without it just see the normal vanilla rod.

```gdscript
Forge.register_reel("MyMod", "silver", {
	"side": "out",                         # which side of the rod
	"size": 1.0,                           # 1.0 is about the size of the vanilla reel
	"body": Color(0.85, 0.85, 0.9),        # the housing
	"plates": Color(0.75, 0.1, 0.1),       # the two end plates
	"handle": Color(0.12, 0.12, 0.14),     # the crank arm
	"knob": Color(1, 0.85, 0.2),           # the crank knob
	"glow": 2.0,                           # the knob glows (0 = no glow)
	"light": {"color": Color(1, 0.85, 0.2), "energy": 0.6, "range": 0.6},   # a small light on the knob
})

Forge.register_rod("MyMod", "my_rod", {
	"reel": "MyMod.silver",                # the id register_reel returned
	# ...the rest of the rod...
})
```

You can also write the reel straight inside the rod: `"reel": {"side": "out", "body": Color(...)}`.

| Key | Value | Effect |
|---|---|---|
| `side` | `"out"` (default), `"in"`, `"under"`, `"top"` | `out` is the side away from the player's body, `in` is towards the body, `under` is where the vanilla reel sits |
| `angle` | degrees | Any angle around the rod instead of `side` (0 = under, 90 = out, -90 = in, 180 = top) |
| `size` | number | 1.0 is about vanilla size |
| `offset` | number | Slide the reel along the rod (rod units; plus is towards the tip) |
| `body`, `plates`, `handle`, `knob`, `thread` | `Color` | The parts: housing, end plates, crank arm, crank knob, the line wound on the spool |
| `glow` | number | How brightly the knob shines |
| `plates_glow` | `true` | The end plates glow too |
| `light` | `{"color", "energy", "range"}` | A real light on the knob (`range` in metres) |
| `spin` | number | How fast the crank turns while reeling (default 12) |
| `scene` | `"mod://my_reel.tscn"` | Your own model instead of the built-in parts (see below) |
| `hide_vanilla` | `false` | Keep the vanilla reel as well |

**Your own reel model.** If you model a reel in Blender, export it as a scene (`.tscn`) and set `"scene"`. Build it like this: its origin is on the rod, the reel sticks out along **-z** (away from the rod), and the axle runs along **x**. If the scene has a node called `Crank`, ItemForge spins it around its own x axis while the player reels in a fish. `scene` paths with `mod://` work in `register_reel`; in a reel written inside a rod, pass a `res://` path.

---

## 5. Other items: `register_item`

For a tool that is not a rod:

```gdscript
Forge.register_item("MyMod", "bell", "tambourine", {
	"on_equip": [self, "_on_equip"],
})
```

The third argument is the **vanilla look-alike**: what players without your mod see in your hand. Players with ItemForge see your real item.

---

## 6. What other players see

| Other player has... | They see / hear |
|---|---|
| ItemForge | Your styled rod, glowing tip and line, and your sounds |
| No ItemForge | A normal vanilla rod (`fishing_rod_simple`, or your `fallback`) and no custom sounds. No error, no missing item |

How it works: when you hold a modded item, the game's "I am holding this" message is changed on its way out. The modded item is swapped for the vanilla look-alike and a tiny hidden tag is added to its name. ItemForge users read the tag and restyle the item; everyone else just sees the vanilla one. This swap is the one small C# patch that comes with ItemForge.

**Who runs what:**

* **Actions** run only for the player who used the item. Effects that go through `ctx` helpers (sound, face, particles) are sent to everyone.
* **Hooks** (`on_cast`, `on_catch`, ...) run on **every** ItemForge client, for **every** player holding the rod. Anything you do in a hook is local to that client, so don't change game state there (don't give items or money). Sound and light are fine.

---

## 7. Checklist for your own rod

1. Copied the rod item, kept `action = "_cast_fishing_rod"`
2. `Lure.add_content(...)` with the `.tres`
3. `Forge.register_rod(...)` with the same item id
4. Sounds registered with `register_sound`
5. `Dependencies` in both manifests include ItemForge
6. Add "This mod was coded with AI." to your README if AI helped you

---

## 8. Troubleshooting

| Symptom | Likely cause |
|---|---|
| `[ItemForge] register_action: Lure is not ready yet` | Call it after waiting for both nodes (section 1) |
| Rod looks vanilla for you | The item id in `register_rod` does not match the id in `Lure.add_content`. The pair `"MyMod"` + `"my_rod"` must be identical in both |
| Friends without the mod see nothing in your hand | The ItemForge patch did not run. Check the GDWeave log for `[ItemForge] patched _send_actor_action`. If it says it could not find the function, the game was updated and ItemForge needs an update |
| Your action does nothing | The item's `action` is not `ModId.action_id`, or the function name has a typo (ItemForge prints which one) |
| No sound | The `.ogg` path is wrong (use `mod://file.ogg`), or the volume is too low or `max_distance` too short |

---

## 9. Known limits (version 0.2.0)

* Rods are painted vanilla rods. A completely new 3D rod model is not supported yet.
* A reel belongs to a rod's look. It is not a separate inventory item that players can swap onto any rod.
* Custom line colour and glow are only seen by players who have ItemForge.
* This version was built and checked in a test copy of the game's player scene with a stand-in for Lure. It has not yet been played in the real game with the real Lure, or tested between two real players.
* The C# part is built by GitHub Actions and has not been compiled by its author's tools before the first build.
