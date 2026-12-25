class_name BuffBlockTypes
extends Resource

## Every block class the buff editor may create or switch to (effects, placements, motions,
## selectors, modifiers, hook bindings, event levels and their numbers). Grouped by base class at runtime. A new block script =
## a line here (a test checks that every block file is listed).

@export var scripts: Array[Script] = []


## [[class name, Script], ...] of the listed classes that extend `base_class` (or are it).
func of_base(base_class: String) -> Array:
	var out: Array = []
	for script in scripts:
		if script != null and _extends(script, base_class):
			out.append([script.get_global_name(), script])
	return out


static func _extends(script: Script, base_class: String) -> bool:
	var s := script
	while s != null:
		if s.get_global_name() == base_class:
			return true
		s = s.get_base_script()
	return false
