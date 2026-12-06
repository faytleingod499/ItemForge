# ItemForge

An easy layer on top of **LureRefreshed** for WEBFISHING mod makers. Write your own item actions, add custom sounds, and make styled fishing rods and reels (colours, glowing tip, glowing line, a crank that spins, event hooks) with a few lines each. Players without the mod see a normal vanilla rod in your hand.

* **Guide:** [docs/GUIDE.md](docs/GUIDE.md) (assumes you already know how to use Lure)
![The Lighthouse Rod at night](docs/images/lighthouse-rod-night.png)

* **Working example:** [source/mods/LighthouseRod](source/mods/LighthouseRod): a red and white lighthouse rod, with a glowing yellow tip, a glowing white line and a faint foghorn when a fish first hooks.

```gdscript
Forge.register_action("MyMod", "ring", self, "_ring")      # your function gets a ctx (player, item, helpers)
var horn = Forge.register_sound("MyMod", "horn", "mod://horn.ogg", {"volume_db": -8.0})
Forge.register_rod("MyMod", "my_rod", {"shaft": {"colors": [Color.red, Color.white], "bands": 9},
	"tip": {"color": Color(1, 0.85, 0.2)}, "line": {"color": Color.white, "glow": 2.0},
	"on_bite": [self, "_on_bite"]})
```

## Layout

| Path | What |
|---|---|
| `source/mods/ItemForge` | The GDScript API (`main.gd`, `context.gd`, `action_relay.gd`, `forge_fx.gd`) |
| `source/ItemForgePatch` | The small C# GDWeave patch (built by GitHub Actions) |
| `source/mods/LighthouseRod` | The example mod |
| `tests/` | Tests that run the framework inside the decompiled game scenes (`tests/run.sh`) |
| `build.sh` | Builds the `.pck` files and the LighthouseRod zip |
| `.github/workflows/build.yml` | Builds the C# patch and the ItemForge zip; saves it in `releases/` |

## Status

Version 0.2.0. Checked in a test copy of the game's player scene with a stand-in for Lure (41 checks pass, rod looks rendered and reviewed). **Not yet played in the real game with the real Lure, and not yet tested between two real players.** The C# patch is compiled for the first time by GitHub Actions.

MIT licence. This mod was coded with AI.
