extends SceneTree
## godot --headless --path game -s tests/flow.gd -- <part> <parts>     with FURY_NO_SCENES=1 and FURY_SAVE set
## Goes through every exit and every hidden door of every level and checks where it leads, and that side rooms lead back.
var lv: Node; var todo: Array[int] = []; var bad := 0; var tried := 0; var rooms := {}
func _initialize() -> void:
	var a := OS.get_cmdline_user_args(); var n := 0
	Engine.physics_ticks_per_second = 3000; Engine.max_physics_steps_per_frame = 100; seed(1)
	for f in DirAccess.get_files_at("res://data/levels"):
		if n % int(a[1]) == int(a[0]): todo.append(int(f.trim_prefix("level").trim_suffix(".bin")))
		n += 1
	lv = load("res://main.tscn").instantiate(); root.add_child(lv); run.call_deferred()
func wait(n: int) -> void: for i in n: await physics_frame
func fail(s: String) -> void: bad += 1; print("FLOW FAIL ", s)
func start(n: int) -> void:      # as if the player had just arrived
	lv.bonus_from.clear(); lv.bonus_done.clear(); lv.lives = 50; lv.life_won = false; lv.number = n; lv.spawn(); await physics_frame
func skip() -> void:      # presses a button on whatever picture is showing
	while lv.scenes.busy: lv.scenes._skip = true; lv.scenes._t += 0.5; await process_frame
func touch(e: Array) -> void:      # as near the middle as there is room for a Furry; blocks and enemies in the way are taken out
	for s in lv.sim.sprites: s.active = 0
	lv.sim.stamps.clear(); open = false
	for o: Vector2i in SPOTS:
		var p := Vector2i(e[0], e[1]) + o; var ok: bool = p.x > 8 and p.y > 8 and p.x < lv.W - 8
		for q in 9: ok = ok and not lv.sim.is_solid(p.x + (q % 3 - 1) * 6, p.y + (q / 3 - 1) * 6)
		if ok: lv.sim.place(p.x * 32, p.y * 32); open = true; break
	if not open: lv.sim.place(e[0] * 32, e[1] * 32)       # behind something that has to be broken or opened first
	if e[2] < 0: lv._check_hidden_exits()
var open := true
const SPOTS: Array[Vector2i] = [Vector2i(0, 0), Vector2i(0, -4), Vector2i(-4, 0), Vector2i(4, 0), Vector2i(0, 4), Vector2i(-4, -4), Vector2i(4, -4), Vector2i(-7, 0), Vector2i(7, 0), Vector2i(0, -7), Vector2i(0, 7), Vector2i(-7, -7), Vector2i(7, -7), Vector2i(-7, 7), Vector2i(7, 7)]
func ways(n: int, hidden: bool) -> Array: return LevelData.open(n).exits.filter(func(e: Array) -> bool: return (e[2] < 0) == hidden)
func run() -> void:
	await physics_frame
	for n in todo:
		var works := {}; var trouble := {}
		for e: Array in ways(n, false):                     # ordinary exits; often two points side by side, and one that works is enough
			tried += 1; await start(n); touch(e)
			var want: int = e[2] + 1
			if not LevelData.exists(want): fail("%d: exit to %d, which isn't there" % [n, want]); continue
			lv._goal = -1
			for k in 60: 
				await physics_frame
				if lv.sim.state != 0: break
			if lv.sim.state != GameSim.WON: trouble[want] = ("%d: exit at %d,%d gives state %d, now %d,%d in %d" % [n, e[0], e[1], lv.sim.state, lv.sim.cx, lv.sim.cy, lv.number]); continue
			works[want] = true
			for k in 400:
				await physics_frame; await skip()
				if lv.number != n: break
			if lv.number != want: fail("%d: exit leads to %d, not %d" % [n, lv.number, want])
			elif int(root.get_node("Game").levels[0]) == 0: fail("not saved")
		for w: int in trouble: if w not in works: fail(trouble[w])
		for e: Array in ways(n, true):                      # hidden doors
			tried += 1; await start(n); var to: int = (e[2] & 0x7fff) + 1
			if not LevelData.exists(to): fail("%d: door to %d, which isn't there" % [n, to]); continue
			if to == n: continue                              # the credits' door goes round and round
			var was: GameSim = lv.sim; var coins: int = lv.coins; touch(e); await wait(3)
			if lv.number != to: fail("%d: door at %d,%d didn't open, at %d" % [n, e[0], e[1], lv.number]); continue
			rooms[to] = true
			lv._back_from_bonus()
			if lv.number != n or lv.sim != was: fail("%d: didn't come back from %d" % [n, to]); continue
			if e[3] != -1 and Vector2i(lv.sim.cx, lv.sim.cy) != Vector2i(e[3] + 15, e[4] + 15): fail("%d: came back at %d,%d" % [n, lv.sim.cx, lv.sim.cy])
			await wait(12)
			if open and lv.sim.state == 0 and lv.number == n and lv.sim.is_solid(lv.sim.cx, lv.sim.cy): fail("%d: came back from %d inside a wall" % [n, to])
			if lv.number != n: fail("%d: fell straight back into %d" % [n, lv.number]); continue
			if lv.sim.state != 0: continue
			touch(e); await wait(3)
			if (lv.number == to) != (e[5] != 0): fail("%d: door to %d %s" % [n, to, "opened twice" if e[5] == 0 else "didn't open again"])
			if e[5]: 
				for k in 2: if not lv.bonus_from.is_empty(): lv._back_from_bonus()
	print("FLOW %s: %d exits and doors in %d levels, %d wrong" % ["OK" if bad == 0 else "FAIL", tried, todo.size(), bad]); quit()
