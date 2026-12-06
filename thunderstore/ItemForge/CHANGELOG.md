# Changelog

## 0.6.1
* New **Item Lights** On/Off setting in the settings menu, under Item Sound Volume. Off hides the small lights held items carry (including ones other mods add, like the Lightning Rod's tip light). In busy areas each light makes the game redraw nearby scenery, which can cost a lot of frame rate. Saved with the volume setting.

## 0.6.0
* **Held items are no longer rebuilt every few seconds.** The game re-sends what every player holds every few seconds and is supposed to ignore it when nothing changed, but its check never works (Godot compares the two copies as different objects), so every held item, including every other player's rod, was destroyed and built again each time. A one-line C# patch to `player.gd` `_update_held_item` now skips the rebuild when the item is identical and its scene is still alive. This removes the periodic hitch and the flicker, and helps vanilla items too. It does not overlap with Calico (Calico only skips cosmetics and caught-item updates, and a held-item physics step).
* Log line to look for: `[ItemForge] patched _update_held_item`.

## 0.5.2
* Less work every time the game rebuilds another player's rod (it does that every few seconds): the striped-shaft shader, the shaft's size and the split reel mesh are now made once and reused instead of rebuilt each time.
* ItemForge now writes a line like "[ItemForge] slow restyle of a held rod: 6.2 ms" to the log whenever it spends more than 4 ms on something (at most 25 lines per session), to help track down frame-rate problems.

## 0.5.1
* American English spelling in the guide, messages and comments (color, gray, center). No functional change.

## 0.5.0
* New "Item Sound Volume" slider in the game's settings menu (Main tab, under Instrument Volume). It controls every sound registered with `register_sound`, such as the Lighthouse Rod foghorn and the Magic Rods thunder crack. 0 to 200 percent, saved between sessions. Sounds play on a new audio bus "ItemForge" that feeds the game's SFX bus.

## 0.4.3
* Fix: the plain look-alike item (for example the plain rod) could show for a moment when another player took out an ItemForge item. The look is now put on before the first frame.

## 0.4.2
* Fix: when the game rebuilt a held rod (it does this every few seconds for other players), the plain rod and its plain reel could show for one frame before the ItemForge look and reel were put on. The look is now applied right before the frame is drawn.

## 0.4.1
* Fix: the YAAM auto-fishing mod did not auto-cast ItemForge rods (YAAM only recognizes item ids that start with "fishing_rod"; a registered rod's id is "<mod>.<item>"). ItemForge now casts for its rods itself when YAAM's Autocast is on, using YAAM's own rules (Autocast setting, bait). Auto-reel and auto-mash already worked.

## 0.4.0
* **API 4: spinning reels.** `register_reel(mod, id, def)` and `"reel": {"parts": {...}}` on a rod: a built-in reel on the side of the rod (out, in, under, top or any angle) with colors, glow, a light and a crank that spins while a fish is reeled in; or your own scene with a `Crank` node. The game's reel is hidden.
* Fix: restyling an item could leave the old look behind.
* Nothing changes for mods that do not use it. The C# part is the same as 0.1.0.

## 0.3.0
* **API 3: custom reels.** `register_rod` takes a `"reel"` key: a color, `false` for no reel, or `{color, scale, metallic, roughness, mesh, offset, rotation}` to resize, repaint or replace the reel with your own mesh. See the guide.
* Nothing changes for mods that do not use it. The C# part is the same as 0.1.0.

## 0.2.0
* **API 2:** a rod can now send a short setting to other ItemForge players with `"wire_data": [node, "method"]` in `register_rod`; read it with `Forge.forge_data_of(held_item)`. `Forge.refresh_held(player)` sends your held item again at once. (Used by MagicRods to show each player's chosen color.)
* Nothing changes for mods that do not use it. The C# part is the same as 0.1.0.

## 0.1.0
* First release: `register_action` (with ctx), `register_sound`, `register_rod`, `register_item`.
* Players without the mod see a vanilla rod (small C# patch).
