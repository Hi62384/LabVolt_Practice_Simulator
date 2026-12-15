# Campus plaza
The ground-level branch starts at the east side of the main hall between M102 and M104 (Z=10–13). P101 is the existing Campus Store (electronics, study supplies and player trading); P102 is Harbor Outfitters. P103–P108 are furnished, walkable basic storefronts. These six interiors provide physical retail space and displays, not new purchase, rent, work or NPC business systems. The cafeteria and food venues stay in their existing dining hall. Workshop component stations remain workshop tools. M207/M208 are retained as flexible upper-floor shells.

## Required automated verification
After importing the Godot 4.5.1 Mono project and building C#, use isolated user data:
- `--headless --path . --script res://tests/campus/world/test_plaza_layout.gd` (PLAZA_LAYOUT, 0 failures)
- `--headless --path . --script res://tests/campus/world/world_tests.gd` (WORLD_TESTS, 0 failures)
- `tests/menu_startup/run_menu_routes.py` with the real local Wrangler relay as documented in `tests/menu_startup/HANDOFF.md`. The real Main scene test checks all relocated retail interactions and both Singleplayer and Host Game Play routes.

## Interactive visual verification
Start at the campus entrance, turn right at the signed plaza passage after the workshop, walk through the concourse and inspect all eight store fronts. Check lighting, readable signs, the planter seating, display stocks, collision, doors, store transactions, the floor map and navigation to/from the upper classrooms. Join a Host Game with a second peer and walk into both existing shops; confirm replicated positions. The world render fixture includes five extra plaza views; it does not mount gameplay-only retail interiors, so inspect those in Main. Do not mark complete without the human visual pass.

P109 Harbor Home is the full furniture showroom, reached through the signed east annex between P101 and P102. Its 36-product catalog supports saved purchases; see `tests/campus/furniture_store/test_store.gd` for the purchase, placement and counter regression.
