class_name LevelMessage
extends RefCounted

## A level as a chat message and back: how a level made on a phone gets to the computer. The
## message carries the level's `.tres` packed into letters: about 2 000 characters (Telegram cuts a
## message at 4 096), and any messenger passes it on unchanged.

const _TEXT := "Goofy Ball, уровень «%s». Скопируй это сообщение и нажми «Вставить уровень» в Sandbox на компьютере.\n[goofy-level:%s]"
const _CODE := "\\[goofy-level:([A-Za-z0-9+/=\\s]+)\\]"
## A link of a level file: always to a file of the game.
const _LINK := "\\[ext_resource type=\"\\w+\"( uid=\"uid://\\w+\")? path=\"res://[^\"]+\" id=\"[^\"]+\"\\]"
## No level comes close to this size unpacked.
const _MAX_BYTES := 1 << 20
const _TEMP_FILE := "user://level_message.tres"


## `config` = the level's file.
static func write(title: String, config: String) -> String:
	return _TEXT % [title, Marshalls.raw_to_base64(config.to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))]


## Every level found in the text (several messages may be copied at once). A broken one is left out.
static func read(text: String) -> Array[CampaignLevel]:
	var out: Array[CampaignLevel] = []
	for found in RegEx.create_from_string(_CODE).search_all(text):
		var level := _level(_unpack(found.get_string(1)))
		if level != null:
			out.append(level)
	return out


static func _unpack(code: String) -> String:
	var letters := code.remove_chars(" \t\r\n") # a mail program may have wrapped the line
	if letters.length() % 4 != 0:
		return ""
	return Marshalls.base64_to_raw(letters).decompress_dynamic(_MAX_BYTES, FileAccess.COMPRESSION_GZIP).get_string_from_utf8()


static func _level(config: String) -> CampaignLevel:
	if config.is_empty() or not _is_only_data(config):
		return null
	var file := FileAccess.open(_TEMP_FILE, FileAccess.WRITE)
	if file == null:
		return null
	file.store_string(config)
	file.close()
	var level := ResourceLoader.load(_TEMP_FILE, "", ResourceLoader.CACHE_MODE_IGNORE) as CampaignLevel
	DirAccess.remove_absolute(_TEMP_FILE)
	if level == null or not level.id.is_valid_ascii_identifier(): # the id becomes a file name
		return null
	return level.duplicate(true) as CampaignLevel


## A resource file can carry a script that runs as soon as it is loaded, and a message comes from a
## chat: only plain values and links to the game's own files get through.
static func _is_only_data(config: String) -> bool:
	return not config.contains("Object(") \
		and config.count("sub_resource") == config.count("[sub_resource type=\"Resource\" ") \
		and config.count("ext_resource") == RegEx.create_from_string(_LINK).search_all(config).size()
