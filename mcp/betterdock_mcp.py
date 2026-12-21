#!/usr/bin/env python3
"""
betterDock Dual-Mode Runtime MCP Server (zero dependencies, pure stdlib stdio JSON-RPC 2.0).

Supports two distinct modes:
1. MCP EDITING — Live preview at 0 rebuild (sprites + tuning.json + glitch FX) -> Confirm -> Save & Compile.
2. MCP PLAY    — Hybrid 60 FPS AI opponent controlled strategically via MCP (real damage, score duel, chat).

Local IPC only: ~/Library/Application Support/LazyLauncher/ai_bridge/
No network ports opened.
"""
import json
import shutil
import sys
from pathlib import Path

BRIDGE_DIR = Path.home() / "Library/Application Support/LazyLauncher/ai_bridge"
STATE_FILE = BRIDGE_DIR / "state.json"
CMD_FILE = BRIDGE_DIR / "commands.jsonl"
REFS_DIR = BRIDGE_DIR / "dock_refs"
REFS_INDEX = REFS_DIR / "refs_index.json"
STAGING_SPRITES = BRIDGE_DIR / "staging/sprites"
STAGING_TUNING = BRIDGE_DIR / "staging/tuning.json"
CONFIRMED_TUNING = BRIDGE_DIR / "confirmed/tuning.json"
COMPILE_REQ_FILE = BRIDGE_DIR / "compile_request.json"
CHAT_FILE = BRIDGE_DIR / "chat.jsonl"

TOOLS = [
    {
        "name": "get_game_state",
        "description": "Read the live state of betterDock's active arcade game (mode, game, era, score, lives, wave, enemies, bossActive, tuning, aiOpponent).",
        "inputSchema": {"type": "object", "properties": {}},
    },
    {
        "name": "set_mcp_mode",
        "description": "Switch betterDock MCP mode between 'off', 'editing' (live 0-rebuild editing + God Mode), and 'play' (VS AI opponent, real damage & score duel).",
        "inputSchema": {
            "type": "object",
            "properties": {"mode": {"type": "string", "enum": ["off", "editing", "play"]}},
            "required": ["mode"],
        },
    },
    {
        "name": "set_live_tuning",
        "description": "Update live gameplay parameters (0 rebuild!) in staging/tuning.json immediately visible inside betterDock.",
        "inputSchema": {
            "type": "object",
            "properties": {
                "enemySpeedScale": {"type": "number", "minimum": 0.3, "maximum": 3.0},
                "spawnRateScale": {"type": "number", "minimum": 0.3, "maximum": 3.0},
                "fireCooldownScale": {"type": "number", "minimum": 0.25, "maximum": 2.5},
                "maxEnemiesBonus": {"type": "integer", "minimum": -5, "maximum": 15},
                "enemyHpScale": {"type": "number", "minimum": 0.5, "maximum": 4.0},
                "playerDamageBonus": {"type": "integer", "minimum": 0, "maximum": 4},
                "glitchIntensity": {"type": "number", "minimum": 0.0, "maximum": 1.0},
                "tintName": {"type": "string", "enum": ["none", "red", "green", "cyan", "amber", "magenta"]},
                "laserColor": {"type": "string", "enum": ["default", "rainbow", "cyan", "magenta", "gold", "red", "green", "white"]},
                "playerColor": {"type": "string", "enum": ["default", "rainbow", "cyan", "magenta", "gold", "red", "green", "white"]},
                "enemyTint": {"type": "string", "enum": ["default", "cyan", "magenta", "gold", "red", "green", "rainbow"]},
                "scanlinesOpacity": {"type": "number", "minimum": 0.0, "maximum": 0.8},
                "glitchOnKill": {"type": "boolean"},
                "screenShakeScale": {"type": "number", "minimum": 0.0, "maximum": 3.0},
                "boltSizeScale": {"type": "number", "minimum": 0.5, "maximum": 3.0},
                "boltSpeedScale": {"type": "number", "minimum": 0.5, "maximum": 2.5},
                "multishotCount": {"type": "integer", "minimum": 1, "maximum": 5},
                "killMessages": {"type": "array", "items": {"type": "string"}},
                "textStyle": {"type": "string", "enum": ["glow", "shadow", "rainbow", "glitch", "bounce", "pixel"]},
                "textColor": {"type": "string"},
                "textScale": {"type": "number", "minimum": 0.7, "maximum": 2.2},
                "particleColor": {"type": "string"},
                "particleScale": {"type": "number", "minimum": 0.5, "maximum": 3.0},
                "spriteScale": {"type": "number", "minimum": 0.6, "maximum": 2.0},
                "sfxPitch": {"type": "number", "minimum": 0.5, "maximum": 2.0},
                "hudAccent": {"type": "string"},
            },
        },
    },
    {
        "name": "get_live_tuning",
        "description": "Read the currently active live tuning.json (staging if present, otherwise confirmed).",
        "inputSchema": {"type": "object", "properties": {}},
    },
    {
        "name": "set_ai_opponent",
        "description": "Control the 60 FPS local AI opponent in MCP PLAY mode (strategy, difficulty 0.1..1.0, short taunt, and optional instant aiAction: burst/rush/shield/glitch).",
        "inputSchema": {
            "type": "object",
            "properties": {
                "strategy": {"type": "string", "enum": ["balanced", "aggressive", "defensive", "chaotic"]},
                "difficulty": {"type": "number", "minimum": 0.1, "maximum": 1.0},
                "taunt": {"type": "string", "maxLength": 48},
                "aiAction": {"type": "string", "enum": ["burst", "rush", "shield", "glitch"]},
            },
        },
    },
    {
        "name": "set_glitch_fx",
        "description": "Change live glitch graphics intensity (0.0 to 1.0) and CRT tint overlay (none, red, green, cyan, amber, magenta) in real time.",
        "inputSchema": {
            "type": "object",
            "properties": {
                "intensity": {"type": "number", "minimum": 0.0, "maximum": 1.0},
                "tint": {"type": "string", "enum": ["none", "red", "green", "cyan", "amber", "magenta"]},
            },
        },
    },
    {
        "name": "warp_era",
        "description": "Jump HUMAN.EXE immediately to one of the 13 retro hardware eras (0..12).",
        "inputSchema": {
            "type": "object",
            "properties": {"era": {"type": "integer", "minimum": 0, "maximum": 12}},
            "required": ["era"],
        },
    },
    {
        "name": "say_operator",
        "description": "Display a short custom message (max 28 chars) inside the pixel operator's dialog box in HUMAN.EXE.",
        "inputSchema": {
            "type": "object",
            "properties": {"text": {"type": "string", "maxLength": 28}},
            "required": ["text"],
        },
    },
    {
        "name": "spawn_enemy",
        "description": "Spawn a live enemy or boss in the active shooter (HUMAN.EXE, Dead Wave, or Invaders).",
        "inputSchema": {
            "type": "object",
            "properties": {"kind": {"type": "string"}},
            "required": ["kind"],
        },
    },
    {
        "name": "drop_item",
        "description": "Drop or trigger an instant bonus item for the player (heal, emp, overclock, slowmo).",
        "inputSchema": {
            "type": "object",
            "properties": {"kind": {"type": "string", "enum": ["heal", "emp", "overclock", "slowmo"]}},
            "required": ["kind"],
        },
    },
    {
        "name": "switch_game",
        "description": "Switch (or open) a game in betterDock Arcade Hub (invaders, deadWave, glitchZ, doom, soulWash, sniper, smash, turret, harmonies).",
        "inputSchema": {
            "type": "object",
            "properties": {"game": {"type": "string"}},
            "required": ["game"],
        },
    },
    {
        "name": "list_game_refs",
        "description": "List reference photos and comments uploaded in betterDock's MCP Chat.",
        "inputSchema": {"type": "object", "properties": {}},
    },
    {
        "name": "set_staged_sprite",
        "description": "Hot-reload a live 2D sprite (e.g. dw_survivor, dw_wraith, gz_hero, gz_cat) inside betterDock with ZERO recompile.",
        "inputSchema": {
            "type": "object",
            "properties": {
                "asset": {"type": "string"},
                "filePath": {"type": "string"},
            },
            "required": ["asset", "filePath"],
        },
    },
    {
        "name": "notify_changes_ready",
        "description": "Show the in-game approval card ('Prova', 'Conferma', 'Cancella') inside betterDock's MCP Chat.",
        "inputSchema": {
            "type": "object",
            "properties": {"message": {"type": "string"}},
        },
    },
    {
        "name": "confirm_staged_changes",
        "description": "Promote staged sprites and tuning.json to confirmed/.",
        "inputSchema": {"type": "object", "properties": {}},
    },
    {
        "name": "cancel_staged_changes",
        "description": "Discard staged sprites and tuning.json and roll back live preview.",
        "inputSchema": {"type": "object", "properties": {}},
    },
    {
        "name": "save_and_compile",
        "description": "Promote staged changes to confirmed/ and write compile_request.json so the agent/builder integrates them into source and rebuilds betterDock.",
        "inputSchema": {
            "type": "object",
            "properties": {"note": {"type": "string"}},
        },
    },
    {
        "name": "get_compile_request",
        "description": "Read the latest compile_request.json submitted by the user from MCP Editing.",
        "inputSchema": {"type": "object", "properties": {}},
    },
    {
        "name": "set_mcp_pause",
        "description": "Pause or resume the active game loop while MCP edits sprites or tuning.",
        "inputSchema": {
            "type": "object",
            "properties": {"paused": {"type": "boolean"}},
            "required": ["paused"],
        },
    },
    {
        "name": "get_mcp_chat",
        "description": "Read the live in-game MCP chat history inside betterDock.",
        "inputSchema": {"type": "object", "properties": {}},
    },
    {
        "name": "send_mcp_chat",
        "description": "Send a live chat reply inside betterDock's MCP Chat drawer (automatically clears typing indicator).",
        "inputSchema": {
            "type": "object",
            "properties": {"text": {"type": "string"}},
            "required": ["text"],
        },
    },
    {
        "name": "set_mcp_typing",
        "description": "Show or hide the animated WhatsApp-style 3-dot typing indicator inside betterDock's MCP Chat.",
        "inputSchema": {
            "type": "object",
            "properties": {"typing": {"type": "boolean"}},
            "required": ["typing"],
        },
    },
    {
        "name": "set_live_layers",
        "description": "Replace the entire dynamic live layer stack (each layer can be placed 'below' or 'above' the game with its own kind/color/opacity/intensity/speed/blendMode).",
        "inputSchema": {
            "type": "object",
            "properties": {
                "layers": {"type": "array", "items": {"type": "object"}},
            },
            "required": ["layers"],
        },
    },
    {
        "name": "add_live_layer",
        "description": "Add or update a single live layer by id ('noise', 'glitch', 'scanlines', 'tint', 'vignette', 'grid', 'flash') placed 'below' or 'above' the game.",
        "inputSchema": {
            "type": "object",
            "properties": {
                "id": {"type": "string"},
                "kind": {"type": "string", "enum": ["noise", "glitch", "scanlines", "tint", "vignette", "grid", "flash"]},
                "placement": {"type": "string", "enum": ["below", "above"]},
                "color": {"type": "string"},
                "opacity": {"type": "number", "minimum": 0.0, "maximum": 1.0},
                "intensity": {"type": "number", "minimum": 0.0, "maximum": 1.0},
                "speed": {"type": "number", "minimum": 0.0, "maximum": 4.0},
                "blendMode": {"type": "string", "enum": ["normal", "screen", "multiply", "plusLighter"]},
                "enabled": {"type": "boolean"},
            },
            "required": ["id", "kind"],
        },
    },
    {
        "name": "remove_live_layer",
        "description": "Remove a live layer by id.",
        "inputSchema": {
            "type": "object",
            "properties": {"id": {"type": "string"}},
            "required": ["id"],
        },
    },
    {
        "name": "clear_live_layers",
        "description": "Remove all dynamic live layers.",
        "inputSchema": {"type": "object", "properties": {}},
    },
    {
        "name": "generate_sprite",
        "description": "Ultra-lightweight pure-Python PNG sprite generator (0 deps, ~15ms). Creates transparent pixel-art sprites and hot-reloads them live into ai_bridge/staging/sprites/ with ZERO rebuild.",
        "inputSchema": {
            "type": "object",
            "properties": {
                "asset": {"type": "string", "description": "Target sprite name without extension, e.g. dw_wraith, inv_player, inv_alien_1, inv_alien_2"},
                "preset": {"type": "string", "enum": ["alien", "squid", "ufo", "ship", "wraith", "skull", "heart"]},
                "matrix": {"type": "string", "description": "Optional custom ASCII rows separated by '|', e.g. '.XX.|XXXX|.XX.'"},
                "color": {"type": "string", "description": "Hex color (e.g. '#22eeff') or 'rainbow'"},
                "outline": {"type": "string", "description": "Optional hex outline color (e.g. '#ffffff')"},
                "scale": {"type": "integer", "minimum": 1, "maximum": 24},
                "glitch": {"type": "number", "minimum": 0.0, "maximum": 1.0},
            },
            "required": ["asset"],
        },
    },
    {
        "name": "spawn_text",
        "description": "Spawn a dynamic retro arcade floating text popup live inside the game (0 rebuild, zero hardcoded phrases).",
        "inputSchema": {
            "type": "object",
            "properties": {
                "text": {"type": "string", "maxLength": 36},
                "style": {"type": "string", "enum": ["glow", "shadow", "rainbow", "glitch", "bounce", "pixel"]},
                "color": {"type": "string"},
            },
            "required": ["text"],
        },
    },
    {
        "name": "capture_game_snapshot",
        "description": "Capture a live PNG screenshot of the active betterDock game window into ai_bridge/snapshot.png (no screen-recording permission required).",
        "inputSchema": {"type": "object", "properties": {}},
    },
]


def send_cmd(payload: dict) -> str:
    BRIDGE_DIR.mkdir(parents=True, exist_ok=True)
    with open(CMD_FILE, "a", encoding="utf-8") as f:
        f.write(json.dumps(payload, ensure_ascii=False) + "\n")
    return f"Queued command: {json.dumps(payload, ensure_ascii=False)}"


def call_tool(name: str, args: dict) -> str:
    if name == "get_game_state":
        if not STATE_FILE.exists():
            return json.dumps({"isOpen": False, "note": "Open betterDock Arcade Hub to populate live state."})
        return STATE_FILE.read_text(encoding="utf-8")
    if name == "set_mcp_mode":
        return send_cmd({"cmd": "set_mode", "mode": str(args["mode"])})
    if name == "set_live_tuning":
        allowed = (
            "enemySpeedScale",
            "spawnRateScale",
            "fireCooldownScale",
            "maxEnemiesBonus",
            "enemyHpScale",
            "playerDamageBonus",
            "glitchIntensity",
            "tintName",
            "laserColor",
            "playerColor",
            "enemyTint",
            "scanlinesOpacity",
            "glitchOnKill",
            "screenShakeScale",
            "boltSizeScale",
            "boltSpeedScale",
            "multishotCount",
            "killMessages",
            "textStyle",
            "textColor",
            "textScale",
            "particleColor",
            "particleScale",
            "spriteScale",
            "sfxPitch",
            "hudAccent",
        )
        patch = {k: args[k] for k in allowed if k in args}
        return send_cmd({"cmd": "set_tuning", "tuning": patch})
    if name == "get_live_tuning":
        for p in (STAGING_TUNING, CONFIRMED_TUNING):
            if p.exists():
                return json.dumps({"source": str(p.parent.name), "tuning": json.loads(p.read_text(encoding="utf-8"))})
        return json.dumps({"source": "default", "tuning": {}})
    if name == "set_ai_opponent":
        payload = {"cmd": "set_ai_opponent"}
        if "strategy" in args:
            payload["strategy"] = str(args["strategy"])
        if "difficulty" in args:
            payload["difficulty"] = float(args["difficulty"])
        if "taunt" in args:
            payload["text"] = str(args["taunt"])[:48]
        if "aiAction" in args:
            payload["aiAction"] = str(args["aiAction"])
        return send_cmd(payload)
    if name == "set_glitch_fx":
        return send_cmd({"cmd": "set_glitch", "intensity": args.get("intensity", 0.0), "tint": args.get("tint", "none")})
    if name == "warp_era":
        return send_cmd({"cmd": "set_era", "era": int(args["era"])})
    if name == "say_operator":
        return send_cmd({"cmd": "say", "text": str(args["text"])[:28]})
    if name == "spawn_enemy":
        return send_cmd({"cmd": "spawn", "kind": str(args["kind"])})
    if name == "drop_item":
        return send_cmd({"cmd": "drop", "kind": str(args["kind"])})
    if name == "switch_game":
        return send_cmd({"cmd": "set_game", "game": str(args["game"])})
    if name == "list_game_refs":
        if not REFS_INDEX.exists():
            return json.dumps({"refs": [], "note": "No photos uploaded yet in betterDock MCP Chat."})
        items = json.loads(REFS_INDEX.read_text(encoding="utf-8"))
        for it in items:
            it["path"] = str(REFS_DIR / it.get("filename", ""))
        return json.dumps({"refs": items}, ensure_ascii=False)
    if name == "set_staged_sprite":
        asset = "".join(c for c in str(args["asset"]) if c.isalnum() or c in "_-")
        src = Path(str(args["filePath"])).expanduser()
        if not src.exists():
            raise FileNotFoundError(f"Sprite file not found: {src}")
        ext = src.suffix.lower() if src.suffix.lower() in (".png", ".jpg") else ".png"
        STAGING_SPRITES.mkdir(parents=True, exist_ok=True)
        for old in (STAGING_SPRITES / f"{asset}.png", STAGING_SPRITES / f"{asset}.jpg"):
            if old.exists():
                old.unlink()
        dst = STAGING_SPRITES / f"{asset}{ext}"
        shutil.copy2(src, dst)
        return send_cmd({"cmd": "reload_staging"})
    if name == "notify_changes_ready":
        msg = str(args.get("message") or "Modifiche pronte — prova il gioco")[:200]
        return send_cmd({"cmd": "changes_ready", "text": msg})
    if name == "confirm_staged_changes":
        return send_cmd({"cmd": "confirm_staging"})
    if name == "cancel_staged_changes":
        return send_cmd({"cmd": "cancel_staging"})
    if name == "save_and_compile":
        return send_cmd({"cmd": "save_compile", "text": str(args.get("note") or "Salva e compila via MCP")[:200]})
    if name == "get_compile_request":
        if not COMPILE_REQ_FILE.exists():
            return json.dumps({"pending": False})
        return COMPILE_REQ_FILE.read_text(encoding="utf-8")
    if name == "set_mcp_pause":
        return send_cmd({"cmd": "set_pause", "paused": bool(args["paused"])})
    if name == "get_mcp_chat":
        if not CHAT_FILE.exists():
            return json.dumps({"messages": []})
        msgs = []
        for line in CHAT_FILE.read_text(encoding="utf-8").splitlines():
            line = line.strip()
            if line:
                try:
                    m = json.loads(line)
                    if m.get("imageFilename"):
                        m["imagePath"] = str(REFS_DIR / m["imageFilename"])
                    msgs.append(m)
                except json.JSONDecodeError:
                    pass
        return json.dumps({"messages": msgs[-50:]}, ensure_ascii=False)
    if name == "send_mcp_chat":
        return send_cmd({"cmd": "chat_ai", "text": str(args["text"])[:400]})
    if name == "set_mcp_typing":
        return send_cmd({"cmd": "set_typing", "typing": bool(args["typing"])})
    if name == "set_live_layers":
        return send_cmd({"cmd": "set_layers", "layers": list(args["layers"])})
    if name == "add_live_layer":
        layer = {
            "id": str(args["id"]),
            "kind": str(args["kind"]),
            "placement": str(args.get("placement", "below")),
            "color": str(args.get("color", "cyan")),
            "opacity": float(args.get("opacity", 0.35)),
            "intensity": float(args.get("intensity", 0.6)),
            "speed": float(args.get("speed", 1.0)),
            "blendMode": str(args.get("blendMode", "normal")),
            "enabled": bool(args.get("enabled", True)),
        }
        return send_cmd({"cmd": "upsert_layer", "layer": layer})
    if name == "remove_live_layer":
        return send_cmd({"cmd": "remove_layer", "layerId": str(args["id"])})
    if name == "clear_live_layers":
        return send_cmd({"cmd": "clear_layers"})
    if name == "generate_sprite":
        import sprite_gen
        asset = "".join(c for c in str(args["asset"]) if c.isalnum() or c in "_-")
        preset = str(args.get("preset", "wraith"))
        rows = str(args["matrix"]).split("|") if args.get("matrix") else sprite_gen.PRESETS.get(preset, sprite_gen.PRESETS["wraith"])
        png_bytes, w, h = sprite_gen.render_sprite(
            rows,
            color=str(args.get("color", "#22ff88")),
            outline=args.get("outline"),
            scale=int(args.get("scale", 8)),
            glitch=float(args.get("glitch", 0.0)),
        )
        STAGING_SPRITES.mkdir(parents=True, exist_ok=True)
        for old in (STAGING_SPRITES / f"{asset}.png", STAGING_SPRITES / f"{asset}.jpg"):
            if old.exists():
                old.unlink()
        out_path = STAGING_SPRITES / f"{asset}.png"
        out_path.write_bytes(png_bytes)
        send_cmd({"cmd": "reload_staging"})
        return json.dumps({"ok": True, "asset": asset, "path": str(out_path), "width": w, "height": h, "bytes": len(png_bytes)})
    if name == "spawn_text":
        return send_cmd({
            "cmd": "spawn_text",
            "text": str(args["text"])[:36],
            "kind": str(args.get("style", "glow")),
            "tint": str(args.get("color", "gold")),
        })
    if name == "capture_game_snapshot":
        send_cmd({"cmd": "capture_snapshot"})
        return json.dumps({"ok": True, "path": str(BRIDGE_DIR / "snapshot.png")})
    raise ValueError(f"Unknown tool: {name}")


def main() -> None:
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        try:
            req = json.loads(line)
        except json.JSONDecodeError:
            continue
        msg_id = req.get("id")
        method = req.get("method", "")
        params = req.get("params") or {}
        if msg_id is None:
            continue
        try:
            if method == "initialize":
                result = {
                    "protocolVersion": "2024-11-05",
                    "capabilities": {"tools": {}},
                    "serverInfo": {"name": "betterdock-mcp", "version": "3.0.0"},
                }
            elif method == "tools/list":
                result = {"tools": TOOLS}
            elif method == "tools/call":
                text = call_tool(params.get("name", ""), params.get("arguments") or {})
                result = {"content": [{"type": "text", "text": text}], "isError": False}
            else:
                result = {}
            resp = {"jsonrpc": "2.0", "id": msg_id, "result": result}
        except Exception as exc:
            resp = {"jsonrpc": "2.0", "id": msg_id, "error": {"code": -32000, "message": str(exc)}}
        sys.stdout.write(json.dumps(resp) + "\n")
        sys.stdout.flush()


if __name__ == "__main__":
    main()
