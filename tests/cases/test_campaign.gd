extends TestCase

## Campaign: levels as data, level → match, the level store, the menu button of the state. The
## shipped levels are edited all the time (in the game, from a phone), so apart from the first two
## tests everything here runs on levels of the tests' own (`_test_levels`).

const STORE := "res://src/game/scenes/campaign/store/campaign_store.tres"
const CATALOG := "res://src/game/scenes/game/volley_sim/buffs/buff_catalog.tres"
const LEVELS := "res://src/features/ai_opponent/ai_levels.tres"
const MODES := "res://src/common/menu_modes/menu_modes.tres"
const USER_DIR := "user://test_campaign"
## Another device.
const OTHER_DIR := "user://test_campaign_other"
## The longest message Telegram sends in one piece.
const MESSAGE_MAX := 4096
## Width of the game's screen at its narrowest (`project.godot`).
const DESIGN_WIDTH := 1600.0
## Points the bots play on every level, and the longest that may take, ticks.
const POINTS := 2
const MAX_TICKS := 60 * 240


func test_levels_are_named_like_their_files() -> void:
	var list := (load(STORE) as CampaignStore).builtin
	expect(not list.levels.is_empty(), "some levels ship")
	for level in list.levels:
		expect_eq(level.id, level.resource_path.get_file().get_basename(), "level id = file name")
		expect(not level.title.is_empty(), "%s: has a name" % level.id)
		expect(not level.enemies.is_empty(), "%s: has enemies" % level.id)
		expect(level.physics != null and level.arena != null and level.rules != null, "%s: has its configs" % level.id)


## Bots play the start of each level: cheap, and enough to see that its numbers work.
func test_every_level_is_playable() -> void:
	for level in (load(STORE) as CampaignStore).builtin.levels:
		var payload := CampaignMatch.payload(level, load(CATALOG), 0, 7)
		var setup: MatchSetup = payload["match_setup"]
		setup.rules.win_score = POINTS
		var sim := VolleySim.new()
		sim.reset(setup.to_sim_config(), payload["buff_catalog"])
		var ai := load(LEVELS) as AiLevelSet
		var bots: Array[AiOpponent] = []
		for i in setup.slots().size():
			bots.append(AiOpponent.new(i, ai.profile(5 if i == 0 else setup.slots()[i].bot_level)))
		var ticks := 0
		while not sim.is_match_over() and ticks < MAX_TICKS:
			var inputs: Array = []
			for i in bots.size():
				inputs.append(bots[i].decide(sim.state, sim.cfg["physics"], sim.cfg["arena"], sim.param("blob_radius", sim.state.players[i])))
			sim.step(inputs)
			ticks += 1
		expect(sim.is_match_over(), "%s: points get scored (%s in %d s)" % [level.id, sim.state.scores, ticks / 60])
		expect(sim.state.touch_serial > 0, "%s: the ball gets hit" % level.id)


func test_level_becomes_a_match() -> void:
	var game_catalog := load(CATALOG) as BuffCatalog
	game_catalog.ensure_built()
	var level := _level()
	level.enemies[0].size = 2.0
	level.enemies.append(LevelFighter.new())
	var giant := game_catalog.buff(10)
	var moon := game_catalog.buff(20)
	level.only_buffs = [giant]
	var own := giant.duplicate(true) as BuffDef
	own.duration_time = 99.0
	level.own_buffs = [own]
	level.start_buffs = [_start(moon, StartBuff.Who.ALL, StartBuff.How.ALWAYS), _start(giant, StartBuff.Who.HERO, StartBuff.How.SLOT)]
	var payload := CampaignMatch.payload(level, game_catalog, 1, 5)
	var setup: MatchSetup = payload["match_setup"]
	expect_eq(setup.slots().size(), 3, "the player and two enemies")
	expect_eq(setup.slots()[0].character_id, 1, "the menu's character plays")
	expect(setup.physics.resource_path.is_empty(), "the match has its own physics: the debug presets keep off")
	var sim := VolleySim.new()
	sim.reset(setup.to_sim_config(), payload["buff_catalog"])
	var normal := sim.base_param("blob_radius")
	expect(is_equal_approx(sim.param("blob_radius", sim.state.players[1]), normal * 2.0), "the first enemy is twice as big")
	expect(is_equal_approx(sim.param("blob_radius", sim.state.players[2]), normal), "the second one is normal")
	expect_eq(sim.state.players[0].slot, 10, "the pickup lies in the player's slot")
	expect_eq(sim.state.players[1].slot, -1, "and not in an enemy's")
	expect(sim.buffs.active_event() != null and sim.buffs.active_event().left == -1, "the moon lasts the whole match")
	expect(sim.param("gravity") < sim.base_param("gravity") or sim.buffs.active_event().age == 0, "and changes gravity")
	var catalog: BuffCatalog = payload["buff_catalog"]
	expect_eq(catalog.deck(BuffDef.Kind.PICKUP).size(), 1, "only the allowed pickup is drawn")
	expect_eq(catalog.deck(BuffDef.Kind.ENV).size(), 0, "no other event is drawn")
	expect_eq(catalog.buff(10).duration_time, 99.0, "the level's own numbers are used")
	expect(giant.duration_time != 99.0 and giant.weight > 0.0 and game_catalog.deck(BuffDef.Kind.ENV).size() > 0, "the game's catalog is untouched")


func test_store_adds_copies_moves_and_deletes() -> void:
	var store := _store()
	var shipped := store.levels().size()
	var added := store.add()
	expect_eq(store.levels().back(), added, "a new level goes last")
	added.title = "Мой"
	added.own_configs()
	added.physics.gravity = 3.0
	added.enemies[0].look = BlobLook.new()
	store.save(added)
	var copied := store.copy(added)
	expect(copied.id != added.id, "a copy has its own id")
	copied.physics.gravity = 5.0
	copied.enemies[0].size = 2.0
	expect_eq(added.physics.gravity, 3.0, "a copy does not share its physics")
	expect_eq(added.enemies[0].size, 1.0, "nor its enemies")
	store.save(copied)
	store.move(copied, -1)
	var gone := store.levels()[0].id
	store.remove(store.levels()[0])
	expect_eq(store.selected_id, store.levels()[0].id, "the list stays where a level was deleted")

	var again := _reopened()
	expect_eq(again.levels().size(), shipped + 1, "two levels more, one less after a restart")
	expect(again.by_id(gone) == null, "a deleted built-in level stays deleted")
	expect_eq(again.levels().back().id, added.id, "the order is kept")
	expect_eq(again.by_id(added.id).title, "Мой", "the level is kept")
	expect_eq(again.by_id(added.id).physics.gravity, 3.0, "with its physics")
	expect_eq(again.by_id(copied.id).physics.gravity, 5.0, "and the copy with its own")
	again.restore()
	expect_eq(_reopened().levels().size(), shipped + 2, "restore brings the built-in one back and keeps own levels")
	expect(again.by_id(gone) != null, "the built-in level is back")
	_clean()


## The device saved its list when the game had fewer levels.
func test_new_levels_reach_an_old_save() -> void:
	var store := _store()
	var own := store.add()
	var shipped: Array[String] = []
	for level in store.builtin.levels:
		shipped.append(level.id)
	var known := shipped.slice(0, 5)
	var gone: String = known[3]
	var file := FileAccess.open(USER_DIR.path_join(CampaignStore.INDEX_FILE), FileAccess.WRITE)
	file.store_string(JSON.stringify({"order": [known[1], known[0], own.id, known[2], known[4]], "known": known}))
	file.close()

	var again := _reopened()
	var ids: Array[String] = []
	for level in again.levels():
		ids.append(level.id)
	expect_eq(ids.slice(0, 5), [known[1], known[0], own.id, known[2], known[4]], "the saved order comes first, with the player's own level")
	expect_eq(ids.slice(5), shipped.slice(5), "levels of the newer build go last")
	expect(not ids.has(gone), "a level deleted before stays deleted")
	_clean()


func test_store_survives_bad_files() -> void:
	var store := _store()
	var first := store.levels()[0]
	store.save(first)
	store.move(first, 1)
	var file := FileAccess.open(USER_DIR.path_join("index.json"), FileAccess.WRITE)
	file.store_string("[]")
	file.close()
	expect_eq(_reopened().levels().size(), store.levels().size(), "a broken index = the built-in order")
	_clean()


func test_level_travels_as_a_message() -> void:
	var catalog := load(CATALOG) as BuffCatalog
	catalog.ensure_built()
	var phone := _store()
	var made := phone.add()
	expect(made.id != phone.add().id, "levels made in the same second have their own ids")
	made.title = "Горка"
	made.own_configs()
	made.physics.gravity = 3.0
	made.enemies[0].look = BlobLook.new()
	made.enemies[0].look.color = Color.RED
	made.only_buffs = [catalog.buff(10)]
	made.own_buffs = [catalog.buff(20).duplicate(true)]
	made.own_buffs[0].duration_time = 99.0
	var message := phone.message_of(made)

	var computer := _reopened(OTHER_DIR)
	var shipped := computer.levels().size()
	var found := LevelMessage.read("Привет!\n%s\nи ещё текст" % message)
	expect_eq(found.size(), 1, "the level is found inside a longer text")
	computer.put(found[0])
	computer = _reopened(OTHER_DIR)
	var came: CampaignLevel = computer.levels().back()
	expect_eq(computer.levels().size(), shipped + 1, "it joins the list")
	expect_eq([came.id, came.title, came.physics.gravity], [made.id, "Горка", 3.0], "with its id, name and numbers")
	expect_eq(came.enemies[0].look.color, Color.RED, "with its enemies")
	expect(came.only_buffs[0] == catalog.buff(10), "a buff of the game stays the game's own")
	expect_eq(came.own_buffs[0].duration_time, 99.0, "a buff with numbers of its own keeps them")

	computer.move(came, -1)
	made.physics.gravity = 5.0
	computer.put(LevelMessage.read(phone.message_of(made))[0])
	expect_eq(computer.levels().size(), shipped + 1, "sent again, it is not doubled")
	expect_eq(computer.levels()[shipped - 1].physics.gravity, 5.0, "it is replaced where it stood")

	phone = _reopened()
	phone.builtin.levels.append(came)
	expect_eq(phone.levels().filter(func(level: CampaignLevel) -> bool: return level.id == made.id).size(), 1, "back on the phone with the next build, it is not doubled either")
	_clean()


func test_message_gets_through_a_messenger() -> void:
	var store := _store()
	for level in (load(STORE) as CampaignStore).builtin.levels:
		var length := store.message_of(level).length()
		expect(length < MESSAGE_MAX, "%s: one message is enough (%d letters)" % [level.id, length])
	var first := store.message_of(store.levels()[0])
	var second := store.message_of(store.levels()[1])
	expect_eq(LevelMessage.read(first + "\n\nЯ, [23.12.2026 10:00]\n" + second).size(), 2, "two messages copied together")
	var wrapped := first.insert(first.length() - 40, "\r\n").insert(first.length() - 90, "\n")
	expect_eq(LevelMessage.read(wrapped).size(), 1, "a wrapped line is fine")
	expect_eq(LevelMessage.read(first.left(first.length() - 30)).size(), 0, "a message without its end is not a level")
	expect_eq(LevelMessage.read("просто текст [goofy-level:]").size(), 0, "nor is any other text")
	_clean()


## Loading a resource file runs the scripts inside it.
func test_message_brings_no_scripts() -> void:
	var store := _store()
	store.save(store.by_id("king"))
	var good := FileAccess.get_file_as_string(USER_DIR.path_join("king.tres"))
	expect_eq(LevelMessage.read(LevelMessage.write("", good)).size(), 1, "a level is accepted")
	var link := good.substr(good.find("[ext_resource"), good.find("\n", good.find("[ext_resource")) - good.find("[ext_resource"))
	for bad: String in [
		good.replace("[resource]", "[sub_resource type=\"GDScript\" id=\"x\"]\nscript/source = \"extends Resource\"\n\n[resource]"),
		good.replace("[resource]", "[ sub_resource id=\"x\" type=\"GDScript\"]\n\n[resource]"),
		good.replace("[resource]", "[resource]\nscript = Object(GDScript,\"script/source\":\"extends Resource\")"),
		good.replace(link, link.replace("res://", "user://")),
		good.replace("id = \"king\"", "id = \"../king\""),
	]:
		expect(bad != good, "the text is changed")
		expect_eq(LevelMessage.read(LevelMessage.write("", bad)).size(), 0, "anything but data and links to the game is refused")
	_clean()


func test_list_takes_in_shared_levels() -> void:
	var phone := _store()
	var made := phone.add()
	made.title = "Горка"
	var message := phone.message_of(made)
	var list := (load("res://src/game/scenes/campaign/levels/campaign_levels.tscn") as PackedScene).instantiate()
	list.store = _reopened(OTHER_DIR)
	tree.root.add_child(list)
	list.initialize({})
	expect(not list.paste_button.visible, "levels are taken in where the project is, not on a phone")
	var shipped: int = list.store.levels().size()
	list._paste("что-то другое")
	expect(list.status_label.text.begins_with("Скопируй"), "no level in the clipboard: the player is told")
	list._paste(message)
	expect_eq(list.cards.get_child_count(), shipped + 1, "a new level gets its card at once")
	expect_eq(list.status_label.text, "Вставлено: «Горка»", "and is named")
	made.title = "Горка 2"
	list._paste(phone.message_of(made))
	expect(list.confirm.visible, "a level that is here is replaced only after a question")
	expect_eq(list.store.levels().back().title, "Горка", "until then nothing changes")
	list.confirm_yes.pressed.emit()
	expect_eq(list.store.levels().back().title, "Горка 2", "«Да» replaces it")
	expect_eq(list.cards.get_child_count(), shipped + 1, "in place")
	list.deinit()
	list.queue_free()
	_clean()


func test_editor_shares_the_level() -> void:
	var editor := _editor("king")
	var sent: Array[Dictionary] = []
	var hear := func(data: Dictionary) -> void: sent.append(data)
	editor.root_events.ev_share_text.connect(hear)
	editor._level.title = "Новый король"
	editor._touch()
	editor.share_button.pressed.emit()
	editor.root_events.ev_share_text.disconnect(hear)
	expect_eq(sent.size(), 1, "the platform is asked to share")
	expect_eq(sent[0]["title"], "Новый король", "by the level's name")
	expect_eq(LevelMessage.read(sent[0]["text"])[0].title, "Новый король", "the last edit is in the message")
	expect_eq(editor.status_label.text, "Скопировано", "and the message is in the clipboard")
	_close(editor)


func test_button_lives_with_the_state() -> void:
	var modes := load(MODES) as MenuModes
	var menu := (load("res://src/game/scenes/menu/menu.tscn") as PackedScene).instantiate()
	tree.root.add_child(menu)
	menu.initialize({})
	expect_eq(menu.modes_box.get_child_count(), 0, "no campaign state, no button")
	var campaign := (load("res://src/game/scenes/campaign/campaign.tscn") as PackedScene).instantiate()
	tree.root.add_child(campaign)
	campaign.initialize({})
	expect_eq(menu.modes_box.get_child_count(), 1, "the state brings its button")
	campaign.deinit()
	expect_eq(menu.modes_box.get_child_count(), 0, "and takes it away")
	menu.deinit()
	menu.queue_free()
	campaign.queue_free()


func test_list_is_three_in_a_row() -> void:
	var list := (load("res://src/game/scenes/campaign/levels/campaign_levels.tscn") as PackedScene).instantiate()
	list.store = _store()
	list.store.selected_id = "test_7"
	tree.root.add_child(list)
	list.initialize({})
	expect_eq(list.cards.columns, 3, "three levels in a row")
	expect_eq(list.cards.get_child_count(), list.store.levels().size(), "every level has a card")
	expect_eq(list.scroll.horizontal_scroll_mode, ScrollContainer.SCROLL_MODE_DISABLED, "the list scrolls down, not sideways")
	expect(list.get_combined_minimum_size().x <= DESIGN_WIDTH, "three cards with edit buttons fit the narrowest screen (%d px)" % list.get_combined_minimum_size().x)
	for k in 5:
		await tree.process_frame
	var place: int = list.store.levels().find(list.store.selected())
	var card: Control = list.cards.get_child(place)
	expect(place >= 3 and list.scroll.scroll_vertical > 0, "the level opened last is below the first row")
	expect(list.scroll.get_global_rect().grow(1.0).encloses(card.get_global_rect()), "and the list has scrolled to it (%s in %s)" % [card.get_global_rect(), list.scroll.get_global_rect()])
	list.deinit()
	list.queue_free()
	_clean()


func test_editor_shows_who_is_edited() -> void:
	var editor := _editor("king")
	var preview: LevelPreview = editor.preview
	expect_eq(preview.name_label.text, "Король", "the first enemy is shown at once")
	editor._open_tab(editor.Tab.FIGHTERS)
	expect_eq(editor.fighters.tiles.get_child_count(), 2, "a tile for the player and one for the enemy")
	editor.fighters.pick(0)
	expect_eq(preview.name_label.text, CampaignMatch.HERO_NAME, "the player's blob is shown when picked")
	var normal := _blob(preview).radius_px
	var hero := LevelFighter.new()
	hero.size = 0.5
	hero.look = BlobLook.new()
	hero.look.own_color = true
	hero.look.color = Color.RED
	editor._level.hero = hero
	editor._touch()
	expect_eq(_blob(preview).radius_px, preview.stage.blob_radius_px * 0.5, "its size is shown after an edit")
	expect(_blob(preview).radius_px < normal, "smaller than the menu's blob, shown while the level set none")
	expect_eq(_blob(preview).body_color(), Color.RED, "and its color")
	editor.fighters.add_button.pressed.emit()
	expect_eq(editor._level.enemies.size(), 2, "«+» adds an enemy")
	expect_eq(editor.fighters.index(), 2, "and picks it")
	expect_eq(preview.name_label.text, editor._level.enemies[1].name, "and shows it")
	editor.inspector._move("enemies", 1, 0)
	expect_eq(editor._level.enemies.size(), 1, "✕ deletes it")
	expect_eq(preview.name_label.text, "Король", "the one before it is shown then")
	_close(editor)


func test_editor_draws_the_court_to_scale() -> void:
	var editor := _editor("king")
	var court: CourtPreview = editor.preview.court
	var sim: VolleySim = court._sim
	expect_eq(sim.player_count(), 2, "both blobs stand on the court")
	expect(is_equal_approx(sim.param("blob_radius", sim.state.players[1]), sim.param("blob_radius", sim.state.players[0]) * 1.8), "the king is as big as in the match")
	court._process(0.0)
	expect_eq(court.net_mark.label.text, "2,4 м", "the net's height is written on it")
	expect_eq(court.width_mark.label.text, "12,4 м", "and the court's width")
	editor._level.arena.net_height = 4.0
	editor._level.start_buffs = [_start(editor.buff_catalog.buff(23), StartBuff.Who.ALL, StartBuff.How.ALWAYS)] as Array[StartBuff]
	editor._touch()
	editor.preview.court_timer.timeout.emit()
	court._process(0.0)
	expect_eq(court.net_mark.label.text, "4 м", "an edit is shown")
	expect(absf(sim.param("view_angle")) > 90.0, "the start buff has turned the court")
	expect(sim.state.tick <= 1 and sim.state.phase != VolleySim.Phase.PLAY, "nothing plays there")
	_close(editor)


func test_buffs_are_picked_by_picture() -> void:
	var editor := _editor("gang")
	editor._open_tab(editor.Tab.BUFFS)
	var picker: BuffPicker = editor.buff_picker
	var pickup: BuffRefRow
	for row in editor.inspector.get_children():
		if row is BuffRefRow:
			pickup = row
	expect_eq(pickup.title_label.text, "Гигант", "an allowed buff is a row with its name")
	expect(pickup.badge.orb.visible and pickup.badge.letter_label.text == "Г", "and its picture")
	pickup.open_button.pressed.emit()
	expect(picker.visible, "a tap opens the window")
	_tile(picker, "Портал").pressed.emit()
	expect_eq(editor._level.only_buffs.size(), 2, "a tapped buff joins the list")
	expect(picker.visible, "the window stays for the next one")
	_tile(picker, "Гигант").pressed.emit()
	expect_eq(editor._level.only_buffs.size(), 1, "tapped again, it leaves")
	picker.close_button.pressed.emit()
	editor.own_buff_row.open_button.pressed.emit()
	expect(_tile(picker, "Взрыв") != null, "own numbers: even the self-destruct")
	_tile(picker, "Луна").pressed.emit()
	expect(not picker.visible, "one buff picked: the window closes")
	expect_eq(editor.own_buff_row.title_label.text, "Луна", "and the box is about it")
	_close(editor)


func test_editor_shows_every_tab() -> void:
	var editor := _editor("king")
	for tab in editor.tab_buttons.size():
		editor.tab_buttons[tab].pressed.emit()
		expect(editor.inspector.get_child_count() > 0, "tab %d has fields" % tab)
	for row in editor.inspector.get_children():
		expect(not (row is FieldRow) or row.name_label.text != "own_buffs", "own buffs are not a plain list")
	editor.own_buff_button.pressed.emit()
	expect_eq(editor._level.own_buffs.size(), 1, "the level gets its own version of the buff")
	editor.own_buff_button.pressed.emit()
	expect_eq(editor._level.own_buffs.size(), 0, "and gives it back")
	editor._open_tab(editor.Tab.PHYSICS)
	var preset: PhysicsPreset = editor.presets.presets["fast"].physics
	editor.preset_pick.select(editor._preset_names.find("fast"))
	editor.preset_button.pressed.emit()
	expect_eq(editor._level.physics.gravity, preset.gravity, "physics taken from a preset")
	expect(editor._level.physics != preset, "as a copy")
	editor.deinit()
	editor.queue_free()
	expect_eq(_reopened().by_id(editor._level.id).physics.gravity, preset.gravity, "closing the editor saves")
	_clean()


## The level editor on a level of a fresh store.
func _editor(level_id: String) -> Node:
	var editor := (load("res://src/game/scenes/campaign/editor/campaign_editor.tscn") as PackedScene).instantiate()
	editor.store = _store()
	editor.store.selected_id = level_id
	tree.root.add_child(editor)
	editor.initialize({})
	return editor


func _close(editor: Node) -> void:
	editor.deinit()
	editor.queue_free()
	_clean()


## The blob in the editor's close-up.
func _blob(preview: LevelPreview) -> BlobView:
	for child in preview.stage.get_children():
		if child is BlobView:
			return child
	return null


func _tile(picker: BuffPicker, title: String) -> BuffTile:
	for tile: BuffTile in picker.tiles.get_children():
		if tile.title_label.text == title:
			return tile
	return null


func _level() -> CampaignLevel:
	return (load(STORE) as CampaignStore).template.duplicate(true) as CampaignLevel


## Ships instead of the real levels: a big king alone, a gang with one buff allowed, plain ones.
func _test_levels() -> CampaignLevelList:
	var catalog := load(CATALOG) as BuffCatalog
	catalog.ensure_built()
	var list := CampaignLevelList.new()
	for id: String in ["king", "gang", "test_3", "test_4", "test_5", "test_6", "test_7", "test_8"]:
		var level := _level()
		level.id = id
		level.title = id
		level.own_configs()
		level.arena.net_height = 2.4
		level.arena.half_width = 6.2
		list.levels.append(level)
	list.levels[0].enemies[0].name = "Король"
	list.levels[0].enemies[0].size = 1.8
	list.levels[1].only_buffs = [catalog.buff(10)]
	return list


func _start(def: BuffDef, who: int, how: int) -> StartBuff:
	var start := StartBuff.new()
	start.buff = def
	start.who = who
	start.how = how
	return start


func _store() -> CampaignStore:
	_clean()
	return _reopened()


## Another run of the game over the same files; never the project's own.
func _reopened(dir: String = USER_DIR) -> CampaignStore:
	var store := (load(STORE) as CampaignStore).duplicate() as CampaignStore
	store.builtin = _test_levels()
	store.use_project = false
	store.user_dir = dir
	return store


func _clean() -> void:
	for dir: String in [USER_DIR, OTHER_DIR]:
		if DirAccess.dir_exists_absolute(dir):
			for file in DirAccess.get_files_at(dir):
				DirAccess.remove_absolute(dir.path_join(file))
			DirAccess.remove_absolute(dir)
