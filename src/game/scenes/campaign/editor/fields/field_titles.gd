class_name FieldTitles
extends Resource

## Names of config fields in the level editor. Physics, court and rules show only the fields named
## here until «Все поля» is on.

@export var titles: Dictionary[String, String] = {}
## What a field with nothing in it is called.
@export var empty_titles: Dictionary[String, String] = {}
