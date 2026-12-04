## The War Room (roadmap items 80 and 100-107): the house's ageing curve, the party's formation, cunning legends, scouting, duels, a siege,
## the bounty board, the arena and weapon mastery. It draws what GameMartial reads and calls its actions; it computes nothing. A fight it
## starts goes to the battle screen through on_change. A button that cannot be used now is disabled, with its reason as text under it.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")

var dynasty: GameDynasty
var on_change: Callable
var _body: VBoxContainer


func _ready() -> void:
	var v := Kit.overlay(self, GameMartial.text("panel_title", {"house": dynasty.dynasty_name}))
	set_meta("modal", true)
	var scroll := ScrollContainer.new()
	scroll.name = "WarScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	scroll.add_child(_body)
	_build()


func _flag(key: String) -> bool:
	return typeof(dynasty.saga.get(key)) == TYPE_BOOL and bool(dynasty.saga[key])


func _build() -> void:
	Kit.clear(_body)
	var d := dynasty
	if d.state != "life":
		_body.add_child(Kit.button("Close", func(): queue_free(), Vector2(0, 48)))
		return
	# 80 the ageing curve
	var ageing := _flag("ageing")
	_heading(GameMartial.text("ageing_heading"), GameMartial.text("ageing_on"))
	_line(GameMartial.text("ageing_on") if ageing else GameMartial.text("ageing_off"), not ageing)
	if ageing:
		_line(GameMartial.text("ageing_now", {"heir": d.heir.name, "stage": GameMartial.stage(d.heir)["name"]}))
	_button(GameMartial.text("ageing_switch_off" if ageing else "ageing_switch_on"), func(): GameMartial.set_ageing(d, not ageing); _act({"ok": true}), "", "Ageing")
	# 100 formation
	_heading(GameMartial.text("formation_heading"))
	var f := GameMartial.formation(d)
	_line(GameMartial.text("formation_none") if f.is_empty() else GameMartial.text("formation_is", {"name": f["name"], "say": f["say"]}), f.is_empty())
	var row := _flow("Formations")
	for id in GameMartial.data()["formations"]:
		var fid := str(id)
		var def: Dictionary = GameMartial.data()["formations"][fid]
		var b := Kit.button(GameMartial.text("formation_pick", {"name": def["name"]}), func(): d._say(GameMartial.set_formation(d, fid)); _act({"ok": true}), Vector2(0, 44))
		b.tooltip_text = str(def["say"])
		b.disabled = str(d.saga.get("formation", "")) == fid
		row.add_child(b)
	if not f.is_empty():
		row.add_child(Kit.button(GameMartial.text("formation_clear"), func(): d._say(GameMartial.set_formation(d, "")); _act({"ok": true}), Vector2(0, 44)))
	# 101 cunning legends
	var cunning := _flag("cunning")
	_heading(GameMartial.text("cunning_heading"))
	_line(GameMartial.text("cunning_on") if cunning else GameMartial.text("cunning_off"), not cunning)
	_button(GameMartial.text("cunning_switch_off" if cunning else "cunning_switch_on"), func(): GameMartial.set_cunning(d, not cunning); _act({"ok": true}), "", "Cunning")
	# 102 scouting
	var scouting := _flag("scouting")
	_heading(GameMartial.text("scout_heading"))
	_line(GameMartial.text("scout_on", {"heir": d.heir.name, "pct": GameText.num(int(round(GameMartial.scout_chance(d.heir) * 100.0)))}) if scouting else GameMartial.text("scout_off"), not scouting)
	_button(GameMartial.text("scout_switch_off" if scouting else "scout_switch_on"), func(): GameMartial.set_scouting(d, not scouting); _act({"ok": true}), "", "Scouting")
	# 103 duels
	_heading(GameMartial.text("duel_heading"))
	_line(GameMartial.text("duel_about"), true)
	for rule in GameMartial.data()["duels"]["rules"]:
		var rid := str(rule)
		var rdef: Dictionary = GameMartial.data()["duels"]["rules"][rid]
		_button(GameMartial.text("duel_challenge", {"rule": rdef["name"], "foe": GameMartial.duellist(d), "gold": GameText.num(GameMartial.stake(d, rid))}), func(): _act(GameMartial.duel(d, rid)), GameMartial.duel_error(d, rid))
	# 104 siege
	_heading(GameMartial.text("siege_heading"))
	var s := GameMartial.siege(d)
	if s.is_empty():
		var why := GameMartial.siege_why_not(d, int(floor(d.world.year)))   # a new house, an heir who has faced one, a quiet after one
		_line(why if why != "" else GameMartial.text("siege_none", {"n": GameText.num(int(GameMartial.data()["sieges"]["min_house"]))}), true)
	else:
		_line(GameMartial.text("siege_line", {"n": GameText.num(int(s["foes"]))}))
		_button(GameMartial.text("siege_fight"), func(): _act(GameMartial.defend(d)), "", "Defend")
		_button(GameMartial.text("siege_pay", {"gold": GameText.num(GameMartial.pay_cost(d))}), func(): _act(GameMartial.pay_off(d)), "")
	# 105 bounties
	_heading(GameMartial.text("bounty_heading"))
	for bt in GameMartial.bounties(d):
		var bi := int(bt["i"])
		_line(GameMartial.text("bounty_line", {"name": bt["name"], "foe": d._creature_name(str(bt["foe"])), "pct": GameText.num(int(round(float(bt["mult"]) * 100.0))), "gold": GameText.num(int(bt["gold"]))}))
		_button(GameMartial.text("bounty_take", {"name": bt["name"]}), func(): _act(GameMartial.take_bounty(d, bi)), GameMartial.text("bounty_done") if bool(bt["done"]) else "", "Bounty%d" % bi)
	# 106 the arena
	_heading(GameMartial.text("arena_heading"))
	var tiers := int(GameMartial.data()["arena"]["tiers"])
	var arena: Variant = d.saga.get("arena", {})
	var champion: bool = typeof(arena) == TYPE_DICTIONARY and arena.has("champion")
	_line(GameMartial.text("arena_line", {"tier": GameText.num(GameMartial.arena_tier(d)), "max": GameText.num(tiers), "champion": GameMartial.text("arena_champion") if champion else ""}))
	_button(GameMartial.text("arena_fight", {"tier": GameText.num(mini(GameMartial.arena_tier(d) + 1, tiers))}), func(): _act(GameMartial.fight_arena(d)), GameMartial.arena_error(d), "Arena")
	# 107 weapon mastery
	_heading(GameMartial.text("mastery_heading"))
	var m := GameMartial.mastery(d)
	if m.is_empty():
		_line(GameMartial.text("mastery_none"), true)
	for k in m:
		_line(GameMartial.text("mastery_line", {"kind": str(k).capitalize(), "n": GameText.num(int(m[k])), "max": GameText.num(int(GameMartial.data()["mastery"]["max"])),
			"pct": GameText.num(int(round(float(m[k]) * float(GameMartial.data()["mastery"]["per_point"]) * 100.0)))}))
	_body.add_child(Kit.button("Close", func(): queue_free(), Vector2(0, 48)))


# ---------------------------------------------------------------- helpers

func _act(res: Dictionary) -> void:
	if on_change.is_valid():
		on_change.call()
	if not is_inside_tree() or is_queued_for_deletion():
		return
	_build()
	if not bool(res.get("ok", false)) and str(res.get("message", "")) != "":
		_body.add_child(_wrapped(Kit.label(str(res["message"]), 14, Kit.bad())))


func _button(t: String, f: Callable, why: String, node_name: String = "") -> void:
	var b := Kit.button(t, f, Vector2(0, 44))
	if node_name != "":
		b.name = node_name
	b.disabled = why != ""
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(b)
	if why != "":
		_reason(why)


func _heading(t: String, tip: String = "") -> void:
	var l := Kit.label(t, 18, Kit.ACCENT)
	if tip != "":
		l.tooltip_text = tip
		l.mouse_filter = Control.MOUSE_FILTER_STOP
	_body.add_child(l)


func _line(t: String, dim: bool = false) -> void:
	_body.add_child(_wrapped(Kit.label(t, 15, Kit.dim() if dim else Kit.TEXT)))


func _reason(t: String) -> void:
	_body.add_child(_wrapped(Kit.label(t, 13, Kit.dim())))


func _flow(node_name: String) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.name = node_name
	f.add_theme_constant_override("h_separation", 8)
	f.add_theme_constant_override("v_separation", 8)
	_body.add_child(f)
	return f


func _wrapped(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l
