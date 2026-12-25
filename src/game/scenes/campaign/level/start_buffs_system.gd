class_name StartBuffsSystem
extends SimSystem

## Hands out a campaign level's buffs: at each serve every entry that is not running starts (so
## rally-scoped ones come back) and slot entries refill the slot. Built by `CampaignMatch`, first
## in the catalog, so a level's own rally theme wins over a random one. No state of its own.

## [buff id, player (-1 = everyone), event level, into the slot] in a fixed order.
var entries: Array = []


func on_serve(sys: BuffSystem) -> void:
	for entry: Array in entries:
		var id: int = entry[0]
		var player: int = entry[1]
		if bool(entry[3]):
			sys.give_to_slot(player, id)
			continue
		var kind := SimBuff.Target.GLOBAL if player < 0 else SimBuff.Target.PLAYER
		if sys.find_buff(id, kind, player) != null:
			continue
		var buff := sys.grant(id, kind, player, player, int(entry[2]))
		if buff == null:
			continue
		buff.left = -1
		sys.fire_buff(HookBinding.Hook.ACTIVATE, buff, player)
