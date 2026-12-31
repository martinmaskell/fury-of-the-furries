extends SceneTree
## FURY_SAVE=<temp file> FURY_NO_SCENES=1 godot --path game -s tests/pads.gd -- <shot folder> : which controller is which, the button pictures, and what shakes when.
var dir := ""; var fails := 0; var g: Node
func _initialize() -> void:
	dir = OS.get_cmdline_user_args()[0]; change_scene_to_file("res://menu.tscn"); run()
func wait(t: float) -> void: await create_timer(t).timeout
func snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/pads_%s.png" % [dir, n])
func press(b: int, hold := 0.08) -> void:
	for down: bool in [true, false]:
		var e := InputEventJoypadButton.new(); e.button_index = b; e.pressed = down; Input.parse_input_event(e); await wait(hold if down else 0.12)
func check(name: String, ok: bool) -> void:
	print("ok   " if ok else "FAIL ", name); fails += 0 if ok else 1
func shook(name: String, kind: String, amount := 0) -> void:
	g.buzz = Vector3.ZERO; current_scene._on_event(kind, current_scene.sim.center(), amount); check(name, g.buzz.z > 0)
func run() -> void:
	g = root.get_node("Game")
	for t: Array in [["XInput Gamepad", "", {}, "xbox"], ["Xbox Series Controller", "030000005e040000130b000000000000", { "vendor_id": "1118" }, "xbox"], ["USB Gamepad", "03000000790000000600000000000000", {}, "xbox"], ["", "", {}, "xbox"],
		["PS5 Controller", "", {}, "playstation"], ["Wireless Controller", "030000004c050000cc09000000000000", {}, "playstation"], ["Wireless Controller", "", { "vendor_id": 1356 }, "playstation"], ["DualSense", "", { "vendor_id": "1356" }, "playstation"],
		["Nintendo Switch Pro Controller", "", {}, "nintendo"], ["Pro Controller", "030000007e0500000920000000000000", {}, "nintendo"]]:
		check("%s %s is %s" % [t[0], t[1].substr(8, 4), t[3]], g.kind_of(t[0], t[1], t[2]) == t[3])
	await wait(0.6); g.pad = false; await press(JOY_BUTTON_A); await wait(0.4)
	check("a button press switches to controller hints", g.pad); check("menu open", current_scene.page == 1)
	for k: String in ["xbox", "playstation", "nintendo"]: g.pad_kind = k; await wait(0.1); await snap("menu_" + k)
	for i in 3: await press(JOY_BUTTON_DPAD_DOWN)
	g.buzz = Vector3.ZERO; await press(JOY_BUTTON_A); check("vibration off, no shake", not g.vibration and g.buzz == Vector3.ZERO)
	var c := ConfigFile.new(); c.load(g.SAVE); check("choice saved", c.get_value("settings", "vibration", true) == false)
	await snap("menu_off"); await press(JOY_BUTTON_A); check("vibration on, shakes to show it", g.vibration and g.buzz.z > 0)
	current_scene.sel = 0
	await press(JOY_BUTTON_A); await wait(1.0); check("level started", current_scene.name == "Level")
	var lv := current_scene
	lv.scenes.sign_text("Test"); await wait(1.5); await snap("sign"); check("sign shows the button", "nintendo_south" in lv.scenes.hint.text); await press(JOY_BUTTON_A); await wait(0.6)
	for k: String in ["xbox", "playstation", "nintendo"]: g.pad_kind = k; await wait(0.1); await snap("level_" + k)
	g.buzz = Vector3.ZERO; await wait(0.3); check("still when nothing happens", g.buzz == Vector3.ZERO)
	var e := InputEventJoypadButton.new(); e.button_index = JOY_BUTTON_X; e.pressed = true; Input.parse_input_event(e); await wait(0.25); var early: float = g.buzz.x
	await wait(0.35); check("charging builds up", g.buzz.x > early and early > 0 and g.buzz.y == 0.0)
	e = InputEventJoypadButton.new(); e.button_index = JOY_BUTTON_X; e.pressed = false; Input.parse_input_event(e); await wait(0.1); check("firing kicks", g.buzz.y > 0.3)
	shook("bite", "eat", 1); shook("rope catches", "hook"); shook("changing Furry", "switched"); shook("extra life", "life"); shook("explosion", "blast")
	for quiet: String in ["coin", "bounce", "thud"]: g.buzz = Vector3.ZERO; lv.coins = 0; lv._on_event(quiet, lv.sim.center(), 0); check("%s is quiet" % quiet, g.buzz == Vector3.ZERO)
	g.vibration = false; g.buzz = Vector3.ZERO; lv._on_event("blast", lv.sim.center(), 0); check("setting is obeyed", g.buzz == Vector3.ZERO); g.vibration = true
	var key := InputEventKey.new(); key.physical_keycode = KEY_DOWN; key.pressed = true; Input.parse_input_event(key); key = key.duplicate(); key.pressed = false; Input.parse_input_event(key)
	await wait(0.2); await snap("level_keys"); check("a key brings the keyboard hints back", not g.pad and "Space" in lv.hint.text)
	print("FAILED %d" % fails if fails else "ALL PASSED"); quit(fails)
