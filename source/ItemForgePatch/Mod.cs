using GDWeave;
using GDWeave.Godot;
using GDWeave.Godot.Variants;
using GDWeave.Modding;
using Serilog;

namespace ItemForgePatch;

/// <summary>
/// The one game patch ItemForge needs.
///
/// When you hold an item, the game tells every other player about it with
/// SteamNetwork._send_actor_action(id, "_update_held_item", [held_item_dictionary]).
/// Players who don't have your modded item would not know what to draw. This patch adds one line at the top of that
/// function so ItemForge can swap a modded item for a normal vanilla stand-in (plus a tiny marker that other ItemForge
/// users can read) before it is sent:
///
///     func _send_actor_action(id, action, params = [], all = true, channel = CHANNELS.ACTOR_ACTION):
///         if has_node("/root/ItemForge"): params = get_node("/root/ItemForge")._wire(action, params)
///         ...original body...
///
/// A second, equally small patch (HeldItemPatch below) stops the game from rebuilding other players' held items every few
/// seconds when nothing about them changed.
///
/// If ItemForge is not loaded, the line does nothing. If the game changes this function, the patch logs a warning
/// and leaves the script alone (modded items then show as nothing to players without the mod).
/// </summary>
public class Mod : IMod {
    public Mod(IModInterface modInterface) {
        modInterface.RegisterScriptMod(new WirePatch(modInterface.Logger));
        modInterface.RegisterScriptMod(new HeldItemPatch(modInterface.Logger));
    }

    public void Dispose() { }
}

public class WirePatch(ILogger logger) : IScriptMod {
    private const string Target = "_send_actor_action";

    public bool ShouldRun(string path) => path.Replace('\\', '/').Contains("/Singletons/SteamNetwork.gd");

    public IEnumerable<Token> Modify(string path, IEnumerable<Token> tokens) {
        var all = tokens.ToList();
        var output = new List<Token>(all.Count + 32);
        var patched = 0;

        var i = 0;
        while (i < all.Count) {
            if (!(all[i].Type == TokenType.PrFunction
                  && i + 1 < all.Count
                  && all[i + 1] is IdentifierToken { Name: Target })) {
                output.Add(all[i]);
                i++;
                continue;
            }

            // walk the signature: find its closing ")" and then the ":" and the newline that opens the body
            var depth = 0;
            var end = -1;
            for (var j = i + 2; j < all.Count; j++) {
                var type = all[j].Type;
                if (type is TokenType.ParenthesisOpen or TokenType.BracketOpen or TokenType.CurlyBracketOpen) {
                    depth++;
                } else if (type is TokenType.ParenthesisClose or TokenType.BracketClose or TokenType.CurlyBracketClose) {
                    depth--;
                } else if (type == TokenType.Colon && depth == 0) {
                    // the body starts at the first newline after the colon
                    if (j + 1 < all.Count && all[j + 1].Type == TokenType.Newline) end = j + 1;
                    break;
                }
            }

            if (end < 0) {
                output.Add(all[i]);
                i++;
                continue;
            }

            for (var j = i; j <= end; j++) output.Add(all[j]);
            output.AddRange(WireLine(all[end]));
            i = end + 1;
            patched++;
        }

        if (patched > 0) {
            logger.Information("[ItemForge] patched {Target} in {Path} so modded held items look like a normal rod to players without the mod", Target, path);
        } else {
            logger.Warning("[ItemForge] could not find {Target} in {Path}: the game changed, so players without ItemForge will NOT see a default rod", Target, path);
        }

        return output;
    }

    // if has_node("/root/ItemForge"): params = get_node("/root/ItemForge")._wire(action, params)
    // (the signature's own newline already sits just before this; the original first body line follows the last newline)
    private static IEnumerable<Token> WireLine(Token bodyNewline) {
        yield return new Token(TokenType.CfIf);
        yield return new IdentifierToken("has_node");
        yield return new Token(TokenType.ParenthesisOpen);
        yield return new ConstantToken(new StringVariant("/root/ItemForge"));
        yield return new Token(TokenType.ParenthesisClose);
        yield return new Token(TokenType.Colon);
        yield return new IdentifierToken("params");
        yield return new Token(TokenType.OpAssign);
        yield return new IdentifierToken("get_node");
        yield return new Token(TokenType.ParenthesisOpen);
        yield return new ConstantToken(new StringVariant("/root/ItemForge"));
        yield return new Token(TokenType.ParenthesisClose);
        yield return new Token(TokenType.Period);
        yield return new IdentifierToken("_wire");
        yield return new Token(TokenType.ParenthesisOpen);
        yield return new IdentifierToken("action");
        yield return new Token(TokenType.Comma);
        yield return new IdentifierToken("params");
        yield return new Token(TokenType.ParenthesisClose);
        // same indentation as the original body so the next original line stays in the function
        yield return new Token(TokenType.Newline, bodyNewline.AssociatedData);
    }
}

/// <summary>
/// The game re-sends every player's held item every few seconds, and the receiving player.gd _update_held_item(new) is meant to
/// ignore it when nothing changed ("held_item == new"). In Godot 3 comparing two Dictionaries compares identity, so a freshly
/// received copy is never equal and the whole held item (scene, rod, effects) is destroyed and built again each time.
/// This adds ONE line at the very top of that function:
///
///     func _update_held_item(new):
///         if has_node("/root/ItemForge") and get_node("/root/ItemForge")._same_held(self, new): return
///         ...original body...
///
/// ItemForge answers true only when the item has exactly the same contents as the one already held and its scene is still
/// alive. It does not touch any other part of player.gd.
/// </summary>
public class HeldItemPatch(ILogger logger) : IScriptMod {
    private const string Target = "_update_held_item";

    public bool ShouldRun(string path) {
        var p = path.Replace('\\', '/');
        return p.EndsWith("/Entities/Player/player.gd") || p.EndsWith("/Entities/Player/player.gdc");
    }

    public IEnumerable<Token> Modify(string path, IEnumerable<Token> tokens) {
        var all = tokens.ToList();
        var output = new List<Token>(all.Count + 32);
        var patched = 0;

        var i = 0;
        while (i < all.Count) {
            if (!(all[i].Type == TokenType.PrFunction
                  && i + 1 < all.Count
                  && all[i + 1] is IdentifierToken { Name: Target })) {
                output.Add(all[i]);
                i++;
                continue;
            }

            var depth = 0;
            var end = -1;
            for (var j = i + 2; j < all.Count; j++) {
                var type = all[j].Type;
                if (type is TokenType.ParenthesisOpen or TokenType.BracketOpen or TokenType.CurlyBracketOpen) {
                    depth++;
                } else if (type is TokenType.ParenthesisClose or TokenType.BracketClose or TokenType.CurlyBracketClose) {
                    depth--;
                } else if (type == TokenType.Colon && depth == 0) {
                    if (j + 1 < all.Count && all[j + 1].Type == TokenType.Newline) end = j + 1;
                    break;
                }
            }

            // the parameter name (the game calls it "new"): the first identifier inside the parentheses
            string? param = null;
            for (var j = i + 2; j < all.Count && j < i + 8; j++) {
                if (all[j] is IdentifierToken id) { param = id.Name; break; }
            }

            if (end < 0 || param == null) {
                output.Add(all[i]);
                i++;
                continue;
            }

            for (var j = i; j <= end; j++) output.Add(all[j]);
            output.AddRange(SkipLine(all[end], param));
            i = end + 1;
            patched++;
        }

        if (patched > 0) {
            logger.Information("[ItemForge] patched {Target} in {Path} so unchanged held items are not rebuilt every few seconds", Target, path);
        } else {
            logger.Warning("[ItemForge] could not find {Target} in {Path}: held items will keep being rebuilt every few seconds (harmless)", Target, path);
        }

        return output;
    }

    // if has_node("/root/ItemForge") and get_node("/root/ItemForge")._same_held(self, <param>): return
    private static IEnumerable<Token> SkipLine(Token bodyNewline, string param) {
        yield return new Token(TokenType.CfIf);
        yield return new IdentifierToken("has_node");
        yield return new Token(TokenType.ParenthesisOpen);
        yield return new ConstantToken(new StringVariant("/root/ItemForge"));
        yield return new Token(TokenType.ParenthesisClose);
        yield return new Token(TokenType.OpAnd);
        yield return new IdentifierToken("get_node");
        yield return new Token(TokenType.ParenthesisOpen);
        yield return new ConstantToken(new StringVariant("/root/ItemForge"));
        yield return new Token(TokenType.ParenthesisClose);
        yield return new Token(TokenType.Period);
        yield return new IdentifierToken("_same_held");
        yield return new Token(TokenType.ParenthesisOpen);
        yield return new Token(TokenType.Self);
        yield return new Token(TokenType.Comma);
        yield return new IdentifierToken(param);
        yield return new Token(TokenType.ParenthesisClose);
        yield return new Token(TokenType.Colon);
        yield return new Token(TokenType.CfReturn);
        yield return new Token(TokenType.Newline, bodyNewline.AssociatedData);
    }
}
