extends SceneTree
## FURY_SAVE=<temp file> godot --path game -s tests/menu.gd -- <shot folder> [pad] : walks the whole menu with keys or a controller, starts a level, plays, and returns.
var dir := ""; var pad := false; var fails := 0
func _initialize() -> void:
	var a := OS.get_cmdline_user_args(); dir = a[0]; pad = a.size() > 1
	change_scene_to_file("res://menu.tscn"); run()
func wait(t: float) -> void: await create_timer(t).timeout
func snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [dir, n])
func event(what: String, down: bool) -> InputEvent:
	if pad:
		if what in ["left", "right"]:
			var m := InputEventJoypadMotion.new(); m.axis = JOY_AXIS_LEFT_X; m.axis_value = (1.0 if what == "right" else -1.0) if down else 0.0; return m
		var b := InputEventJoypadButton.new(); b.pressed = down
		b.button_index = { "up": JOY_BUTTON_DPAD_UP, "down": JOY_BUTTON_DPAD_DOWN, "ok": JOY_BUTTON_A, "jump": JOY_BUTTON_A, "back": JOY_BUTTON_B, "fire": JOY_BUTTON_X, "menu": JOY_BUTTON_BACK }[what]; return b
	var k := InputEventKey.new(); k.pressed = down
	k.keycode = { "up": KEY_UP, "down": KEY_DOWN, "left": KEY_LEFT, "right": KEY_RIGHT, "ok": KEY_ENTER, "jump": KEY_UP, "back": KEY_ESCAPE, "fire": KEY_SPACE, "menu": KEY_ESCAPE }[what]; k.physical_keycode = k.keycode; return k
func press(what: String, hold := 0.08) -> void:
	Input.parse_input_event(event(what, true)); await wait(hold)
	Input.parse_input_event(event(what, false)); await wait(0.12)
func check(name: String, ok: bool) -> void:
	print("ok   " if ok else "FAIL ", name); fails += 0 if ok else 1
func run() -> void:
	var g := root.get_node("Game")
	await wait(0.75); await snap("title_zoom"); await wait(1.4); await snap("title")
	check("starts on the title", current_scene.page == 0)
	await press("ok"); await wait(0.4); await snap("main")
	check("any button opens the menu", current_scene.page == 1); check("first run starts on New game", current_scene.sel == 4)
	await press("down"); await press("ok"); await wait(0.2)
	check("sounds page", current_scene.page == 3)
	await press("right"); check("sounds off", not g.sounds); await wait(0.4); await snap("sounds")
	await press("left"); check("sounds on", g.sounds); await press("back")
	check("back to menu", current_scene.page == 1)
	for i in 2: await press("down")
	await press("ok"); await press("left"); await wait(0.4); await snap("music"); check("classic music", current_scene.page == 4 and not g.fun_music)
	await press("right"); check("fun music", g.fun_music); await press("ok")
	await press("ok"); await wait(0.2); await snap("restart"); check("new game asks which", current_scene.page == 2)
	g.retro = true
	await wait(0.1); await snap("retro_restart"); await press("back"); await wait(0.1); await snap("retro_main"); await press("back"); await wait(0.1); await snap("retro_title"); await press("ok"); g.retro = false
	for i in 4: await press("up")
	check("wrapped or moved to a game", current_scene.sel == 0)
	await press("down"); await press("ok"); await wait(0.8)
	check("Game B starts the level", current_scene.name == "Level" and g.slot == 1); check("desert music", g._song == "desert"); check("hints match device", g.pad == pad)
	var lv := current_scene; await wait(0.5); await snap("level"); var x0: float = lv.sim.center().x
	Input.parse_input_event(event("right", true)); await wait(0.5)
	var y0: float = lv.sim.center().y; Input.parse_input_event(event("jump", true)); await wait(0.25); var y1: float = lv.sim.center().y; Input.parse_input_event(event("jump", false)); Input.parse_input_event(event("right", false))
	check("moves right", lv.sim.center().x > x0 + 15); check("jumps", y1 < y0 - 5)
	await wait(0.8); await press("fire", 0.2); check("fires", lv.sim.shots.size() > 0); await snap("shot")
	await press("menu"); await wait(0.4); check("back to the menu, not the title", current_scene.name == "Menu" and current_scene.page == 1); check("remembers Game B", current_scene.sel == 1)
	await snap("back"); print("FAILED %d" % fails if fails else "ALL PASSED"); quit(fails)
