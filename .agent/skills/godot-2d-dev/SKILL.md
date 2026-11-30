---
name: godot-2d-dev
description: Build 2D games in Godot 4 using GDScript and godot-ai MCP tools. Use whenever creating or editing 2D scenes, maps, player controllers, enemy AI, tilemaps, scripts, or project folders in a Godot 4 project.
---

# Godot 2D Development (GDScript + MCP)

Standard workflow for building 2D games in Godot 4 with GDScript while prioritizing live editor manipulation through `godot-ai` MCP tools.

## When to Use

- Creating 2D scenes, arenas, maps, characters, enemies, projectiles, or UI overlays
- Writing, attaching, or debugging GDScript (`.gd`) files for 2D gameplay
- Structuring project folders, collision layers, navigation regions, or spawn systems

## Project Folder Structure

Organize all new assets and files under these directories:

- `res://scenes/` - All `.tscn` scene files (subfolders like `maps/`, `entities/`, `ui/` as the project grows)
- `res://scripts/` - All `.gd` scripts mirroring scene names (e.g., `player.gd` for `player.tscn`)
- `res://assets/` - Sprites, tilesets, audio, and fonts (e.g., `sprites/`, `audio/`)
- `res://autoload/` - Global singleton scripts (e.g., game state, audio manager)

## Core Workflow

1. **Inspect First via MCP:** Use `godot-ai` MCP tools to inspect the current project structure, open scenes, and existing nodes before making changes.
2. **Outline the Hierarchy:** Present a clear, step-by-step node hierarchy and file plan before or alongside creation so the user can follow how nodes connect.
3. **Build Live with `godot-ai` MCP:** Always prioritize `godot-ai` MCP tools to create scenes, add nodes, set properties, assign collision shapes, and attach scripts directly inside the live Godot editor instead of manually hand-writing raw `.tscn` text.
4. **Greybox Before Art:** When sprites or tilesets are not yet provided, build functional layouts using `ColorRect` or `Polygon2D` placeholders paired with real `CollisionShape2D` nodes and `Label` markers so gameplay can be tested right away.
5. **Write Typed GDScript Step-by-Step:** Generate clean Godot 4 GDScript with static typing (`var speed: float = 250.0`), `@export` variables for easy tuning in the Inspector, `@onready` node references, and Godot 4 signal syntax (`signal_name.connect(...)`).
6. **Validate and Save:** Save the scene via MCP, verify scripts parse cleanly without errors, and confirm the scene opens in the Godot editor.

## Modern Godot 4 2D Node Standards

Use current Godot 4.3+ nodes and avoid deprecated Godot 3/early-4 patterns:

- **Maps & Tiles:** Use `TileMapLayer` (never the deprecated `TileMap` node).
- **Movable Characters & Enemies:** Use `CharacterBody2D` with `velocity` and `move_and_slide()` (never `KinematicBody2D`).
- **Static Walls & Cover:** Use `StaticBody2D` with `CollisionShape2D`.
- **Triggers, Hitboxes, & Pickups:** Use `Area2D` with `body_entered` / `area_entered` signals.
- **Pathfinding:** Use `NavigationRegion2D` for walkable areas and `NavigationAgent2D` on enemy nodes.
- **Spawn & Anchor Points:** Use `Marker2D` for player spawns, enemy spawners, and weapon muzzle points.
- **Lighting & Mood:** Use `CanvasModulate` paired with `PointLight2D` for night or indoor lighting effects.

## Gotchas

- **MCP Connection Check:** If `godot-ai` MCP tools fail or do not respond, stop and tell the user to check that the Godot editor is open with a green `Server connected` status in the Godot AI dock.
- **Avoid Raw `.tscn` Edits:** Hand-editing `.tscn` files can break `uid://` references, sub-resource IDs, or signal bindings. Always use `godot-ai` MCP tools for scene edits whenever available.
- **Keep Scripts Modular:** Put reusable mechanics (health, shooting, movement) into focused scripts or child nodes instead of cramming all game logic into one main scene script.
- **Signal Safety:** Connect signals in code inside `_ready()` or via MCP tools, and double-check node paths before renaming nodes.