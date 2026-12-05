class_name ParamLimit
extends Resource

## Safety range of one knob after all buffs stacked (radius never above 1.5 m, net never above
## the ceiling).

@export var param: String = ""
@export var min_value: float = -1000000.0
@export var max_value: float = 1000000.0
