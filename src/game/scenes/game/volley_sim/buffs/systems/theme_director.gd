class_name ThemeDirector
extends SimSystem

## Rally themes: at each serve, with `theme_chance`, one is drawn from the theme deck by
## `BuffDef.weight` and runs for everyone until the rally ends (themes are `rally_scoped`). It
## grows while the rally lasts (time or touches, see `ModifierDef`) up to its own cap. Numbers:
## `RuleSet` (`themes_enabled`, `theme_chance`). No state of its own beyond the buff.


func on_serve(sys: BuffSystem) -> void:
	var sim := sys.sim
	if not sim.param_b("themes_enabled") or sys.active_theme() != null:
		return
	if float(sys.rng(1000)) >= sim.param("theme_chance") * 1000.0:
		return
	var def_id := sys.draw(BuffDef.Kind.THEME)
	if def_id >= 0:
		sys.start_event(def_id)
