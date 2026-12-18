extends Node
## Headless UI checks: menu pages, inventory presets, agent selection and the settings tabs.
## godot --headless --path . --fixed-fps 60 res://tests/ui_test.tscn

var _failures := 0


func _ready() -> void:
	Game.save_enabled = false
	Settings.save_enabled = false
	Settings.reset_defaults()
	await _test_menu()
	print("RESULT: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(1 if _failures else 0)


func _check(condition: bool, text: String) -> void:
	print("  %s %s" % ["ok  " if condition else "FAIL", text])
	if not condition:
		_failures += 1


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _test_menu() -> void:
	print("main menu")
	var menu: Control = load(Game.MENU_SCENE).instantiate()
	add_child(menu)
	await _frames(3)
	_check(menu.NAV_TABS == ["PLAY", "INVENTORY", "AGENTS", "SETTINGS"], "menu has four pages %s" % str(menu.NAV_TABS))
	_check(menu._pages.size() == 4, "all menu pages are built")
	for i in 4:
		menu._select_tab(i)
		await _frames(1)
	_check(menu._active_tab == 3 and menu._pages[3].visible, "settings tab is shown")

	# Inventory: selecting a preset applies it and the edited fields sync back.
	print("inventory")
	var original_kit := Game.active_loadout
	Game.apply_loadout(0)
	menu._on_loadout_preset(1)
	await _frames(1)
	_check(Game.active_loadout == 1, "inventory preset button selects BRAVO")
	_check(menu._loadout_title.text.begins_with("KIT BRAVO"), "inventory header follows the preset (%s)" % menu._loadout_title.text)
	var expected_primary := Game.weapon(Game.primary).display_name
	_check(menu._primary_opt.get_item_text(menu._primary_opt.selected) == expected_primary, "primary selector follows the preset")
	_check(menu._preset_cards.size() == Game.LOADOUT_COUNT and menu._preset_cards[1].text.contains("[SPAWN]"), "inventory summary marks the spawn kit")
	menu._on_loadout_preset(original_kit)
	await _frames(1)

	# Agents: selecting a card updates the operator and the dossier.
	print("agents")
	menu._select_tab(2)
	await _frames(1)
	_check(menu._agent_card_styles.size() == Game.AGENTS.size(), "agent card grid built (%d cards)" % menu._agent_card_styles.size())
	menu._on_agent_selected(&"tempest")
	await _frames(1)
	_check(Game.agent_id == &"tempest" and Game.selected_agent().callsign == "Tempest", "agent card selects the operator")
	_check(menu._dossier_title.text == "TEMPEST" and menu._dossier_bio.text == Game.selected_agent().bio, "dossier shows the selected agent")
	_check(menu._deploy_summary.text.contains("TEMPEST"), "play page deployment summary follows the agent")
	menu._on_agent_selected(&"vanguard")
	await _frames(1)

	# Settings: seven tabs, gameplay tab holds the grenade preview controls.
	print("settings")
	menu._select_tab(3)
	await _frames(1)
	var settings_menu: SettingsMenu = menu._settings_menu
	_check(settings_menu.TABS == ["CROSSHAIR", "CAMERA", "GRAPHICS", "AUDIO", "CONTROLS", "GAMEPLAY", "HUD"], "settings has seven tabs")
	var gameplay_index := settings_menu.TABS.find("GAMEPLAY")
	settings_menu._select_tab(gameplay_index)
	await _frames(1)
	_check(settings_menu._sliders.has(&"grenade_preview_distance"), "gameplay tab exposes the preview distance slider")
	_check(is_equal_approx(settings_menu._sliders[&"grenade_preview_distance"].value, Settings.grenade_preview_distance), "preview slider shows the current value")
	Settings.set_value(&"grenade_preview_distance", 64.0)
	_check(is_equal_approx(Settings.grenade_preview_distance, 64.0), "preview distance setting applies")
	settings_menu._on_reset_tab_pressed()
	await _frames(1)
	_check(is_equal_approx(Settings.grenade_preview_distance, Settings.GRENADE_PREVIEW_DEFAULT), "reset tab restores the preview distance")
	_check(settings_menu._sliders.has(&"grenade_preview_distance"), "gameplay tab rebuilt after reset")
	_check(settings_menu._sliders.has(&"hit_stop") and settings_menu._sliders.has(&"vibrate_strength"), "gameplay tab exposes impact-feel sliders")
	_check(settings_menu._sliders.has(&"hit_feedback"), "gameplay tab exposes hit feedback slider")
	_check(settings_menu._toggles.has(&"vibrate") and settings_menu._toggles[&"vibrate"].button_pressed, "haptics toggle exists and defaults on")
	_check(settings_menu._toggles.has(&"low_health_heartbeat") and settings_menu._toggles[&"low_health_heartbeat"].button_pressed, "low-health heartbeat toggle exists and defaults on")
	var strength_slider: HSlider = settings_menu._sliders[&"vibrate_strength"]
	_check(strength_slider.editable, "haptics strength slider is active while haptics are on")
	settings_menu._toggles[&"vibrate"].button_pressed = false
	await _frames(1)
	_check(not Settings.vibrate and not strength_slider.editable, "turning haptics off disables the strength slider")
	settings_menu._toggles[&"vibrate"].button_pressed = true
	await _frames(1)
	_check(Settings.vibrate and strength_slider.editable, "turning haptics on re-enables the strength slider")
	Settings.set_value(&"hit_stop", 20)
	Settings.set_value(&"hit_feedback", 0.25)
	settings_menu._on_reset_tab_pressed()
	await _frames(1)
	_check(Settings.hit_stop == 100 and is_equal_approx(Settings.hit_feedback, 1.0), "reset tab restores hit-stop and hit feedback")
	for tab_index in settings_menu.TABS.size():
		settings_menu._select_tab(tab_index)
		await _frames(1)
	_check(settings_menu.TABS.size() == 7, "all seven settings tabs build")
	_check(Settings.save_enabled == false and Game.save_enabled == false, "tests keep saving disabled")

	# Map import: the file picker callback copies the map and selects it.
	print("map")
	menu._select_tab(0)
	await _frames(1)
	var pick_src := "user://_ui_pick.tmp"
	var dest := "user://maps/_ui_pick.bsp"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dest))
	var pick_bytes := FileAccess.get_file_as_bytes("res://assets/maps/css_killhouse.bsp")
	var writer := FileAccess.open(pick_src, FileAccess.WRITE)
	if writer != null:
		writer.store_buffer(pick_bytes)
		writer.close()
	menu._on_bsp_picked(true, PackedStringArray([pick_src]), 0)
	await _frames(1)
	_check(Game.map_id == dest and FileAccess.file_exists(dest), "picked .bsp is imported and selected")
	_check(menu._map_sub.text.begins_with("ADDED") and menu._map_sub.text.contains("_UI_PICK"), "map status confirms the import (%s)" % menu._map_sub.text)
	var selected_name: String = str(menu._map_option.get_item_text(menu._map_option.selected))
	_check(selected_name.contains("_UI_PICK"), "map picker selects the imported map (%s)" % selected_name)
	menu._on_bsp_picked(false, PackedStringArray(), 0)
	_check(menu._map_sub.text.contains("cancelled"), "cancelling the picker keeps the map")
	# The button opens the embedded fallback dialog when no native dialog exists.
	menu._on_add_bsp_pressed()
	await _frames(2)
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		_check(true, "native file dialog feature reported")
	else:
		_check(menu._fallback_dialog != null and is_instance_valid(menu._fallback_dialog), "picker opens the fallback file dialog")
		if menu._fallback_dialog != null and is_instance_valid(menu._fallback_dialog):
			menu._fallback_dialog.hide()
			await _frames(2)
	for path in [pick_src, dest]:
		var abs_path := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(abs_path):
			DirAccess.remove_absolute(abs_path)
	Game.map_id = "depot"
	menu._populate_maps()
	_check(menu._map_sub.text.begins_with("BUILT-IN"), "map list restores after removing the test map")

	menu.queue_free()
	await _frames(3)
