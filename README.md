# Solara

A futuristic open-world game, built in Godot 4 (standard version, 4.3 or newer).

## Open it
1. Download or clone this repo.
2. Open Godot, click **Import**, and pick the `project.godot` file.
3. Press **Play** (F5).

## Controls
- Walking: **W/A/S/D** move, **Shift** run, **Space** jump, mouse to look
- **F** near the car to get in or out
- Driving: **W/S** gas and brake/reverse, **A/D** steer, **Space** handbrake
- **Esc** frees the mouse, click the window to grab it again
- **T** skip an hour, **F3** debug panel (time-of-day slider, pause, day length)

## Building the world by hand
- **Buildings:** in the Scene panel click **+**, search "Building", add it. Move it in the 3D view and change its size, colors, window bands and sign in the Inspector. Copy one with Ctrl+D.
- **Solarpunk look:** buildings are textured metal with moss, vines and roof gardens. Each Building has Wall Look, Moss Growth, Roof Garden, Vines and Conduits settings. Textures are free CC0 from Poly Haven (see `assets/textures/README.md`).
- **Starting area (scenes/main.tscn):** a terraced future-Greek hill town. Four stacked terraces joined by ramps, narrow lanes with houses and garden beds, a skybridge to a tower, a domed temple with a wind turbine on top, and a dense ring of cream stepped buildings around it. Neon only glows at night. Built by `scripts/hillside.gd` and `scripts/town_ring.gd`.
- **The old wide-street grid city** is kept in `scenes/grid_city.tscn` (with AI traffic and pedestrians) for later districts. Open it in Godot and press F6 to run it.
- **Grid city details:** a 4x4 grid of blocks. The middle four are hand-placed; `CityGenerator` fills the other lots with a varied skyline (change its Seed for a different city) and links tall neighbours with skybridges. An elevated `Monorail` loop with a moving train circles the middle blocks. Roads have dashed lanes, bike lanes and crosswalks.
- **Roof and shop extras:** each Building can have a wind turbine, solar roof panels and a neon sign with text (Signage Text).
- **Nature nodes:** `SolarTree`, `GrassPatch`, `Waterfall` and `Cable` can be added with Add Node.
- **Getting around the tall city:** kit pieces `Skybridge` (walkable, with a garden), `WalkwayRing` (a walkway around a tower) and `Ramp` link buildings at different heights. A ramp on the west side of the tall tower leads up to its walkway.
- **Building styles:** each Building has a Style (box, stepped, tower, shop, round).
- **Snap-together kit:** drag pieces from `scenes/kit/` (wall blocks, roof cap, balcony, tank, antenna, sign...) into the scene and stack them. Pieces snap to a grid; see the `KitDemo` building out past the shop at the east end of the road.
- **Your own or free models:** drop `.glb` files into `assets/imported/`. See the README in that folder.

## Roadmap
1. Workspace setup (done)
2. Neon city block (done)
3. Walk and drive (done)
4. Friendly editor tools: model import, hand-placed buildings, building kit (done), more to come
5. Painterly cartoon look, day-night cycle, solarpunk metal-and-nature city (done)

## New start scene (coastal)
The game now opens in `scenes/coastal_start.tscn`: a lawn by the sea with the first modular layered building,
real-time global illumination (SDFGI), ambient occlusion, reflections and light fog (Forward+ renderer; there is no hardware ray tracing in Godot).
The older hill town is still in `scenes/main.tscn` and the grid city in `scenes/grid_city.tscn`. Open one and press F6 to run it.

## First person, example buildings and the kit
- You now walk in first person (press V to switch to third person). The car is still driven from behind.
- Three example buildings sit on the lawn: a layered house (`layered_a`), a smooth round tower (`tower_a`) and a round dome house with a curved outside stair (`dome_house_a`).
- They are made by the Blender scripts in `tools/blender` (`modkit.py` square pieces, `roundkit.py` curved and domed pieces).
- Real models (rocks, gutters, pipes, planters, ferns, barrels) come from Poly Haven (CC0) in `assets/models/polyhaven`.
- Skywalks: buildings only carry invisible `SOCKET_...` snap points. Nothing is built on the walls.
