# Solara

A solarpunk coastal city in a painterly storybook style, built in Godot 4 (standard version, 4.3 or newer).
The look: ancient sandstone castle structures blended with smooth concrete dome buildings, lots of greenery, soft painted light.

## Open it
1. Download or clone this repo.
2. Open Godot, click **Import**, and pick the `project.godot` file.
3. Press **Play** (F5) to open the look-dev scene, or open any scene below and press **F6**.

## Scenes
| Scene | What it is |
| --- | --- |
| `scenes/look_dev.tscn` | The visual target: a hazy gorge ledge and a sunny meadow with a lake and mountains. Keys 1-5 jump between views. |
| `scenes/landscape_proto.tscn` | Playable coastal hillside city prototype with harbour, rivers and roads. |
| `scenes/coastal_start.tscn` | Earlier start scene with the first Blender-built layered building. |

## Controls
- Walking: **W/A/S/D** move, **Shift** run, **Space** jump, mouse to look
- **F** near the car to get in or out, **V** toggles third person
- Driving: **W/S** gas and brake/reverse, **A/D** steer, **Space** handbrake
- **Esc** frees the mouse, click the window to grab it again
- **T** skip an hour, **F3** debug panel (time-of-day slider, pause, day length)
- **P** switches the painterly filter on and off
- In the look-dev scenes: **WASD** fly, **Q/E** down/up, **Shift** faster

## Layout
- `scripts/` game and look code (`painterly_post.gd` is the brush-stroke filter, `painted_sky.gd` the clouds, `toon.gd` shared materials)
- `shaders/` water, foliage, grass and wall surface shaders
- `assets/textures/` Poly Haven CC0 textures, `assets/models/` Blender-built and Poly Haven CC0 models
- `tools/blender/` Python scripts that build the building kits; `tools/mockups/` concept mockups

Free CC0 models and textures come from Poly Haven. Your own `.glb` models go in `assets/imported/`.

## Magic gameplay (default scene)
`scenes/magic_dev.tscn` is a first-person magic prototype in the look-dev world: six spells that work as both weapons and tools (Firebolt, Frost, Spark, Stone, Gale Step, Mend), mana, a Magic level that grows as you cast, mossling enemies, and three beacons by the lake to light. Controls: WASD, Shift, Space, mouse; 1-6 or wheel to pick a spell, left click to cast, T for dusk. Code is in `scripts/magic_game.gd`.

## Water system (`WaterBody`)

Add a `WaterBody` node (scripts/water/water_body.gd) wherever you want water. Give it a `size` and a height; it
works out the rest by itself:

| Size (area) | Becomes | Look and motion |
|---|---|---|
| up to 60 m² | Puddle | thin and clear, ground visible, wet darkening, no waves |
| up to 400 m x 400 m | Lake | natural freshwater colour, mild wind waves, calm lapping at the shore |
| larger | Ocean | Caribbean colours, swell that steepens and breaks on the shore, runs up and drains back, chop and whitecaps offshore |

It measures the ground under itself (a node in the group `water_ground` with `ground_height_at(Vector2)`, or physics
colliders) and re-measures when the ground changes, when you resize it (the `size` property or the scale gizmo) or
move it. Tick `locked` to freeze the baked data once the world is done. `scenes/water_dev.tscn` shows all three.
