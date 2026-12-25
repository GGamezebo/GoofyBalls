class_name BuffRefRow
extends ResourceInspectorRef

## A buff picked in the level editor: its picture and name on a button that opens `BuffPicker`.

@export var badge: BuffBadge
@export var title_label: Label


func show_value(value: Resource) -> void:
	var def := value as BuffDef
	badge.show_buff(def)
	title_label.text = def.title if def != null else "Выбрать"
