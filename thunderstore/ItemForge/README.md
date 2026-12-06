# ItemForge

Add your own item actions, sounds and styled fishing rods to WEBFISHING with a few lines of code. It sits on top of LureRefreshed. Players without the mod see a normal vanilla rod in your hand.

## What it does

**For mod makers**
* Make your own fishing rods: striped or colored shafts, glowing tips, glowing fishing lines, and custom reels (including reels with a spinning crank).
* Give your items things to do: run your own action when an item is used, or react when a rod is equipped, cast, gets a bite or catches a fish.
* Add your own sounds that other players with the mod can hear too.
* Make other tools and items the same way, with a look-alike for players who don't have your mod.
* Works with the YAAM auto-fishing mod, so your rods can auto-cast like the normal ones.

**For players**
* An **Item Sound Volume** slider in the settings menu, next to Instrument Volume.
* An **Item Lights** On/Off switch in the settings menu, for turning off the little lights that rods and other held items give off.
* Other players' held items no longer flicker or rebuild every few seconds, which also gets rid of small frame-rate hiccups, even with normal items.
* Nothing breaks for people who don't have the mod. They just see a normal rod.

Includes a working example (the Lighthouse Rod mod, a separate download): red and white striped rod, glowing yellow tip, glowing white line, faint foghorn when a fish hooks.

Source and the same guide on GitHub: https://github.com/faytleingod499/ItemForge

This mod was coded with AI.

---

# Guide for mod makers

For mod makers who already know how to add an item with **LureRefreshed** (`Sulayre.Lure`). ItemForge sits on top of Lure and fills the gaps Lure leaves: writing what an action does, custom sounds, and rods that look and behave the way you want.

You still use Lure for everything it already does well (`add_content`, flags, saves). ItemForge adds four calls:

| Call | What it is for |
|---|---|
| `register_action` | Run **your own function** when an item is used, and get a ready-made `ctx` with the player and helpers |
| `register_sound` | Add a sound of your own that works over the network |
| `register_rod` | Make a Lure item a styled fishing rod: striped shaft, glowing tip, glowing line, event hooks |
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

`register_sound` returns the sound id. Options (all optional): `volume_db` (0), `unit_size` (3.0), `max_distance` (40), `bus` (default: ItemForge's own bus, see below), `pitch` (1.0). You can also pass an `AudioStream` you built in code instead of a path.

**Players get a volume slider.** ItemForge adds an "Item Sound Volume" slider to the game's settings menu (Main tab, under Instrument Volume). Every sound you register plays on an audio bus called `ItemForge` (which feeds the game's `SFX` bus, so Sound Effect Volume still applies too), so your sounds follow that slider automatically. You do not need to do anything. The setting is saved by ItemForge. Right under it is an "Item Lights" On/Off switch: Off hides every small light that held items carry (ItemForge rods and lights other mods add to held items, such as the Lightning Rod's). Lights can be costly in busy areas because each one makes the game draw nearby scenery again. If you set `bus` to something else yourself, that sound ignores the slider.

Sounds are 3D: they fade with distance from the player who made them. A faint ambient sound is a low `volume_db` such as `-24`.

**Players without ItemForge** hear nothing and get no error, because the game ignores sound ids it does not know.

---

## 4. Rods

### Step by step

**a) Make the item file.** Copy the game's simple rod item (see `source/mods/LighthouseRod/lighthouse_rod.tres` in this repo for a working copy). Change the name, description and icon. **Keep `action = "_cast_fishing_rod"`**: that is what makes it fish like a normal rod. Keep the vanilla scene (`basic_fishing_rod.tscn`): ItemForge paints it for you, so no 3D modeling is needed.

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
| `shaft` | `{"colors": [Color, Color], "bands": 9}` or a single `Color` | Paints the rod. Two colors make bands along the length; `bands` is how many |
| `fittings` | `Color` | Paints the rings and small parts |
| `reel` | `Color`, `false`, or `{"color", "scale", "metallic", "roughness", "mesh", "offset", "rotation"}` | The reel on the side of the rod (API 3, version 0.3.0). A `Color` paints the game's reel. `false` removes it. In the long form: `scale` resizes it (1.0 = vanilla), `metallic` and `roughness` change its finish, and `mesh` swaps in your own reel (a Mesh, or a path such as `"mod://reel.tres"`). Your mesh's origin sits at the middle of the game's reel, `offset` moves it and `rotation` turns it (degrees). Rod units: 1 unit is about 4 cm, the game's reel is about 4 units across with its axle along x. Without `reel`, the reel follows `fittings` as before |
| `reel` (parts) | `{"parts": {...}}` or an id from `register_reel` | A reel built from parts on the side of the rod, with a crank that spins while a fish is reeled in (API 4, version 0.4.0). See "Spinning reels" below |
| `tip` | `{"color", "energy", "range", "size", "pulse"}` | A glowing bead plus a real light at the end of the rod. `energy` = brightness, `range` = how far the light reaches, `size` = bead size, `pulse` = how fast it breathes (0 = steady) |
| `line` | `{"color", "glow", "width"}` | Restyles the fishing line while this rod is held. `glow` = how bright it shines, `width` = thickness multiplier (1.0 = vanilla) |
| `on_equip`, `on_unequip` | `[node, "method"]` | Called when the rod is picked up or put away |
| `on_cast` | `[node, "method"]` | Called when a cast starts |
| `on_bite` | `[node, "method"]` | Called when a fish bites and the struggle begins |
| `on_catch` | `[node, "method"]` | Called when a fish is caught (`ctx.fish` is set) |
| `fallback` | item id | What players without the mod see. Default `"fishing_rod_simple"` |

Each hook function receives `ctx`:

```gdscript
func _on_bite(ctx):
	ctx.sound(foghorn)
```

### A full example

`source/mods/LighthouseRod/` is a complete working mod: a red-and-white lighthouse rod with a pulsing yellow light on the end, a glowing white line, and a faint foghorn when a fish hooks. It is about 40 lines. Copy it and change the names.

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

How it works: when you hold a modded item, the game's "I am holding this" message is changed on its way out. The modded item is swapped for the vanilla look-alike and a tiny hidden tag is added to its name. ItemForge users read the tag and restyle the item; everyone else just sees the vanilla one. This swap is the main small C# patch that comes with ItemForge. A second one-line patch (0.6.0) stops the game from tearing down and rebuilding other players' held items every few seconds when nothing about them changed (the game's own check for that never works). It only skips when the item is identical and its scene is still alive, and it does nothing else.

**Custom reels (API 3, version 0.3.0).** The reel is part of the rod model, so a rod that only repaints the shaft keeps the game's gray reel. Add a `reel` key to change it:

```gdscript
"reel": Color(0.85, 0.1, 0.1),                                  # red reel
"reel": {"color": Color(0.1, 0.2, 0.9), "scale": 1.3, "metallic": 0.6},   # bigger, shiny blue
"reel": {"mesh": "mod://my_reel.tres", "offset": Vector3(0, 0, -0.5)},   # your own model
"reel": false,                                                  # no reel at all
```

It is drawn on every ItemForge client for every player holding the rod, like the rest of the look (players without the mod see a normal rod). The shared game model is never changed, only the copy this rod uses. If your mod hides the whole rod model and draws its own look (as MagicRods does), the reel goes with it: copy the reel triangles first, as `lightning_fx.gd` in MagicRods does, or let ItemForge paint the rod and skip hiding it.

**Spinning reels (API 4, version 0.4.0).** Instead of repainting the game's reel you can replace it with a built-in reel (housing, two end plates, a spool of line and a crank with a knob) mounted on the side of the rod. The crank turns while the player is reeling in a fish. Make it once with `register_reel` and give it to as many rods as you like, or write it straight into the rod as `"reel": {"parts": {...}}`.

```gdscript
var id = Forge.register_reel("MyMod", "silver", {
	"side": "out",                          # "out" (away from the body), "in", "under" (where the game's reel is) or "top"
	"size": 1.0,                            # 1.0 is about the size of the game's reel
	"body": Color(0.85, 0.85, 0.9),         # housing
	"plates": Color(0.75, 0.1, 0.1),        # the two end plates
	"handle": Color(0.12, 0.12, 0.14),      # crank arm
	"knob": Color(1, 0.85, 0.2),            # crank knob
	"glow": 2.0,                            # knob brightness (0 = none)
	"light": {"color": Color(1, 0.85, 0.2), "energy": 0.6, "range": 0.6},
})
Forge.register_rod("MyMod", "my_rod", {"reel": id})        # id is "MyMod.silver"
```

More keys: `angle` (degrees, instead of `side`), `offset` (a number: slide along the rod, plus is toward the tip), `thread` (color of the line on the spool), `plates_glow` (`true`), `spin` (crank speed, default 12), and `scene` (`"mod://my_reel.tscn"`, your own model: origin on the rod, sticking out along -z, axle along x, and a node called `Crank` that ItemForge spins). Players without ItemForge see a normal rod and reel.

**Sending a small setting with the item (API 2, version 0.2.0).** If other players should see something that is *your choice* (say, the color the owner picked), give the rod a `wire_data` function. It returns a short string, and that string rides along in the hidden tag:

```gdscript
Forge.register_rod("MyMod", "my_rod", {"wire_data": [self, "_my_data"]})

func _my_data():
    return "ff8800"            # up to 16 characters: letters, digits, _ and -  (anything else is dropped)

# on the screen of another ItemForge player:
var text = Forge.forge_data_of(player.held_item)    # "ff8800"; "" when there is nothing (or you hold the item yourself)
```

The game re-sends the item every few seconds, so a changed string reaches others by itself. Call `Forge.refresh_held(player)` (no argument = yourself) right after a change to send it at once. Players without ItemForge never see the data. Keep the string short and treat what you read as untrusted input (check it before you use it).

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
| Other players' rods flash or hitch every few seconds | Check the GDWeave log for `[ItemForge] patched _update_held_item`. If it says it could not find the function, the game was updated and ItemForge needs an update (the rods still work, they are just rebuilt every few seconds like in the vanilla game) |
| Friends without the mod see nothing in your hand | The ItemForge patch did not run. Check the GDWeave log for `[ItemForge] patched _send_actor_action`. If it says it could not find the function, the game was updated and ItemForge needs an update |
| Your action does nothing | The item's `action` is not `ModId.action_id`, or the function name has a typo (ItemForge prints which one) |
| No sound | The `.ogg` path is wrong (use `mod://file.ogg`), or the volume is too low or `max_distance` too short |

---

## 9. Known limits (version 0.4.0)

* Rods are painted vanilla rods. A completely new 3D rod model is not supported yet.
* Custom line color and glow are only seen by players who have ItemForge.
* This version was built and checked in a test copy of the game's player scene with a stand-in for Lure. It has not yet been played in the real game with the real Lure, or tested between two real players.
* The C# part is built by GitHub Actions and has not been compiled by its author's tools before the first build.
