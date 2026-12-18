extends Node
## Headless checks for models, hand placement, animation, sound and cleanup.
## godot --headless --path . --fixed-fps 60 res://tests/asset_test.tscn

var _failures := 0


func _ready() -> void:
	Game.save_enabled = false
	seed(7)
	await _test_soldier()
	await _test_view_model()
	_test_sounds()
	await _test_cleanup()
	print("RESULT: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(1 if _failures else 0)


func _check(condition: bool, text: String) -> void:
	print("  %s %s" % ["ok  " if condition else "FAIL", text])
	if not condition:
		_failures += 1


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _test_soldier() -> void:
	print("soldier")
	var parent := Node3D.new()
	add_child(parent)
	var holder := Node3D.new()
	parent.add_child(holder)
	var rig := SoldierRig.new()
	holder.add_child(rig)
	for data in Game.WEAPONS:
		rig.set_weapon(data)
		var worst := 0.0
		for motion: Array in [[Vector3.ZERO, false], [Vector3(0, 0, -4), false], [Vector3(4, 0, 0), false], [Vector3.ZERO, true]]:
			for i in 12:
				rig.update_motion(motion[0], 0.2, motion[1], true, 1.0 / 60.0)
				await get_tree().process_frame
			rig._ik.apply()
			worst = maxf(worst, rig._ik.error())
		_check(worst < 0.03, "%s: both hands on the gun (off by %.1f cm)" % [data.id, worst * 100.0])
	rig.die(Vector3(0, 1, 5))
	_check(rig.gun == null and rig._animation.current_animation == "Death01", "death drops the gun and plays the fall")
	parent.queue_free()
	await _frames(2)


func _test_view_model() -> void:
	print("first person")
	var camera := Camera3D.new()
	add_child(camera)
	var view := ViewModel.new()
	camera.add_child(view)
	for data in Game.WEAPONS:
		view.set_weapon(data, true)
		for i in 30:
			view.update(1.0 / 60.0, Vector2.ZERO, 0.0, true, false, true)
		var sight := view.gun.position + view.gun.basis * view.gun.sight_point
		var error := view._ik.error()
		_check(error < 0.02 and absf(sight.x) < 0.004 and absf(sight.y) < 0.004,
			"%s: hands %.1f cm, sight line %.1f mm" % [data.id, error * 100.0, Vector2(sight.x, sight.y).length() * 1000.0])
	camera.queue_free()
	await _frames(2)


func _test_sounds() -> void:
	print("sound")
	var missing: Array[String] = []
	for file in Sfx.NAMES:
		var stream := load(Sfx.FOLDER + file + ".ogg") as AudioStream
		if stream == null or stream.get_length() < 0.02:
			missing.append(file)
	_check(missing.is_empty(), "%d sound files load %s" % [Sfx.NAMES.size(), missing])


func _test_cleanup() -> void:
	print("cleanup")
	var counts: Array[int] = []
	for i in 4:
		Game.mode = Game.Mode.FREE_FOR_ALL
		Game.bot_count = 5
		var controller: MatchController = load(Game.MATCH_SCENE).instantiate()
		add_child(controller)
		await _frames(500)
		controller.queue_free()
		Sfx.stop_all()
		await _frames(10)
		counts.append(int(Performance.get_monitor(Performance.OBJECT_COUNT)))
	_check(counts[3] - counts[1] < 30, "matches do not leak objects %s" % [counts])
