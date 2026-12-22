extends IScene

## Main menu context (concept/ui-home): hero blob, yellow launch block — «Против AI»,
## «С другом», and «Вдвоём на одном ПК» (only where PlatformCaps allows). Starts local battles with
## `root_events.ev_start_game({"match_setup": ...})`; the friend-room flow lives in FriendWindow.
## Character pick: ◀ ▶ around the hero blob, its name and passive below; the hero takes that
## character's look. The pick lives in the shared `character_choice` (also the online pick);
## opponents (bot, P2 on the same screen) get a random character per match.
## Bot difficulty: ‹ › under «Против AI»; only that mode uses it.

@export var root_events: RootEvents
@export var platform_caps: PlatformCaps
@export var vs_ai_setup: MatchSetup
@export var local_2p_setup: MatchSetup
@export var log_settings: LogSettings
@export var vs_ai_button: Button
@export var local_2p_button: Button
@export var friend_window: FriendWindow
@export var hero_blob: BlobView
@export var palette: TeamPalette
## Idle hop of the hero blob.
@export var hero_idle: BlobIdleConfig
@export var hero_radius_px: float = 120.0
@export var characters: CharacterList
## Each character's look for the hero blob.
@export var blob_jellies: BlobJellySet
## What the player picked (shared with the friend room).
@export var character_choice: CharacterChoice
@export var prev_character_button: Button
@export var next_character_button: Button
@export var character_name: Label
@export var character_hint: Label
## TEMPORARY «Бафы» switch (off = plain volleyball), shared with the friend room.
@export var buffs_switch: BuffsSwitch
@export var buffs_toggle: CheckButton
## Bot difficulty of «Против AI»: the levels there are and the picked one.
@export var ai_levels: AiLevelSet
@export var bot_level_choice: BotLevelChoice
@export var prev_level_button: Button
@export var next_level_button: Button
@export var level_label: Label

var _listener := EventListener.new()
var _log: LogChannel
var _hop: BlobIdle
var _hero_base := Vector2.ZERO


func initialize(_data: Dictionary) -> void:
	_log = LogChannel.new("menu", log_settings)
	_listener.add(vs_ai_button.pressed, _start_vs_ai)
	_listener.add(local_2p_button.pressed, _start_local.bind(local_2p_setup))
	_listener.add(platform_caps.changed, _refresh_caps)
	_listener.add(prev_character_button.pressed, _step_character.bind(-1))
	_listener.add(next_character_button.pressed, _step_character.bind(1))
	_listener.add(prev_level_button.pressed, _step_level.bind(-1))
	_listener.add(next_level_button.pressed, _step_level.bind(1))
	bot_level_choice.level = ai_levels.resolve(bot_level_choice.level)
	_show_level()
	buffs_toggle.set_pressed_no_signal(buffs_switch.on)
	_listener.add(buffs_toggle.toggled, _set_buffs)
	_refresh_caps()
	friend_window.initialize()
	_hop = BlobIdle.new(hero_idle)
	_show_character()
	hero_blob.name_label.visible = false
	_hero_base = hero_blob.position
	vs_ai_button.grab_focus()
	_log.info("open", {"local_2p": platform_caps.local_multiplayer})


func deinit() -> void:
	friend_window.deinit()
	_listener.deinit()
	super.deinit()


func _process(delta: float) -> void:
	if _hop == null:
		return
	_hop.advance(delta)
	hero_blob.apply(_hero_base - Vector2(0.0, _hop.height), _hop.speed, _hop.grounded,
		_hero_base.y + hero_radius_px, hero_blob.get_global_mouse_position(), delta)


func _refresh_caps() -> void:
	local_2p_button.visible = platform_caps.local_multiplayer


func _step_character(step: int) -> void:
	character_choice.p1 = characters.step_id(character_choice.p1, step)
	_show_character()
	_log.info("character_pick", {"character": character_choice.p1})


func _step_level(step: int) -> void:
	bot_level_choice.level = clampi(bot_level_choice.level + step, 1, ai_levels.count())
	_show_level()
	_log.info("bot_level_pick", {"level": bot_level_choice.level})


func _show_level() -> void:
	level_label.text = "Сложность %d" % bot_level_choice.level
	prev_level_button.disabled = bot_level_choice.level <= 1
	next_level_button.disabled = bot_level_choice.level >= ai_levels.count()


func _set_buffs(on: bool) -> void:
	buffs_switch.on = on
	_log.info("buffs_switch", {"on": on})


func _show_character() -> void:
	var character := characters.by_id(character_choice.p1)
	character_name.text = character.title if character != null else ""
	character_hint.text = character.hint if character != null else ""
	var jelly := blob_jellies.for_character(character_choice.p1) if blob_jellies != null else null
	hero_blob.setup(palette.color(0), hero_radius_px, "", false, jelly)


func _start_vs_ai() -> void:
	var match_setup := vs_ai_setup.duplicate(true) as MatchSetup
	for slot in match_setup.slots():
		if slot.is_bot:
			slot.bot_level = bot_level_choice.level
	_start_local(match_setup)


func _start_local(template: MatchSetup) -> void:
	var match_setup := template.duplicate(true) as MatchSetup
	match_setup.match_seed = randi()
	BuffsSwitch.apply(match_setup, buffs_switch.on)
	var picks: Array = []
	for slot in match_setup.slots():
		slot.character_id = character_choice.p1 if slot.local_input == &"p1" else characters.random_id()
		picks.append(slot.character_id)
	_log.info("start_local", {"humans": match_setup.local_human_count(), "characters": picks,
		"buffs": buffs_switch.on})
	root_events.ev_start_game.emit({"match_setup": match_setup})
