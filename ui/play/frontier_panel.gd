## The Frontier (roadmap items 120-124): a boat, sailing and the islands, the dwarves' deep hold, floods and fires and the house's
## defences, roads and bridges between the towns, and the house's chart. It draws what GameFrontier reads and calls its actions; it
## computes nothing. A button that cannot be used now is disabled, with its reason as text under it.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")

var dynasty: GameDynasty
var on_change: Callable
var _body: VBoxContainer


func _ready() -> void:
	var v := Kit.overlay(self, GameFrontier.text("panel_title", {"house": dynasty.dynasty_name}))
	set_meta("modal", true)
	var scroll := ScrollContainer.new()
	scroll.name = "FrontierScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	scroll.add_child(_body)
	_build()


func _t(key: String, vals: Dictionary = {}) -> String:
	return GameFrontier.text(key, vals)


func _name(id: String) -> String:
	return str(GameWorld.place(id).get("name", id))


func _build() -> void:
	Kit.clear(_body)
	var d := dynasty
	if d.state != "life":
		_body.add_child(Kit.button("Close", func(): queue_free(), Vector2(0, 48)))
		return
	var data := GameFrontier.data()
	# 120 the sea
	_heading(_t("sea_heading"), _t("sea_tip"))
	_line(_t("intro"), true)
	var boat := GameFrontier.has_boat(d)
	_line(_t("boat_have") if boat else _t("boat_none"), not boat)
	if not boat:
		_button(_t("boat_buy", {"gold": GameText.num(GameFrontier.boat_price(d))}), func(): _act(GameFrontier.buy_boat(d)), GameFrontier.boat_error(d), "BuyBoat")
	else:
		var routes := GameFrontier.sea_routes(d)
		if routes.is_empty():
			_reason(_t("sail_coast"))
		for r in routes:
			var to := str(r["to"])
			_button(_t("sail_to", {"place": _name(to), "span": GameDynasty._span_text(float(r["years"]))}), func(): _act(GameFrontier.sail(d, to)), GameFrontier.sail_error(d, to), "Sail_" + to)
		for id in data["islands"]:
			var iid := str(id)
			var isle: Dictionary = data["islands"][iid]
			var span := GameDynasty._span_text(float(isle["years"]))
			_line(_t("isle_line", {"name": isle["name"], "about": isle["about"], "span": span, "n": GameText.num(GameFrontier.isle_visits(d, iid))}))
			_button(_t("isle_sail", {"name": isle["name"], "span": span}), func(): _act(GameFrontier.voyage(d, iid)), GameFrontier.voyage_error(d, iid), "Isle_" + iid)
	# 121 the deep hold
	_heading(_t("hold_heading"), _t("hold_tip"))
	var hold: Dictionary = data["hold"]
	if not GameFrontier.hold_open(d):
		_button(_t("hold_seek", {"name": hold["name"]}), func(): _act(GameFrontier.seek_hold(d)), GameFrontier.seek_error(d), "SeekHold")
	else:
		_line(_t("hold_line", {"name": hold["name"], "n": GameText.num(GameFrontier.standing(d)), "tier": GameFrontier.tier(d)["name"]}))
		var why := GameFrontier.trade_error(d)
		if why != "":
			_reason(why)
		else:
			for i in (hold["wares"] as Array).size():
				var wi: int = i
				var w: Dictionary = hold["wares"][wi]
				var price := GameFrontier.ware_price(d, wi)
				_button(_t("hold_buy", {"qty": GameText.num(int(w["qty"])), "material": GameMaterials.name_of(str(w["material"])).to_lower(), "gold": GameText.num(price)}), func(): _act(GameFrontier.buy_ware(d, wi)), "" if d.heir.gold >= price else _t("hold_gold"), "Ware%d" % wi)
			var any := false
			for m in hold["buys"]:
				var mid := str(m)
				if GameCraft.have(d, mid) <= 0:
					continue
				any = true
				_button(_t("hold_sell", {"qty": GameText.num(mini(int(hold["lot"]), GameCraft.have(d, mid))), "material": GameMaterials.name_of(mid).to_lower(), "gold": GameText.num(GameFrontier.sell_price(d, mid))}), func(): _act(GameFrontier.sell_goods(d, mid)), "", "Sell_" + mid)
			if not any:
				_reason(_t("hold_none_to_sell"))
	# 122 disasters
	_heading(_t("storm_heading"), _t("storm_tip"))
	var st := GameFrontier.strikes(d)
	if st.is_empty():
		_line(_t("storm_none"), true)
	for town in st:
		var kind: Dictionary = data["disasters"]["kinds"][st[town]["kind"]]
		_line(_t("storm_line", {"town": _name(str(town)), "kind": str(kind["name"]).capitalize(), "until": GameText.num(int(ceil(float(st[town]["until"]))) + 1),
			"pct": GameText.num(int(round((GameFrontier.strike_price(d, str(town)) - 1.0) * 100.0)))}))
	var here := d.world.location
	if here in GameFrontier.setting("towns"):
		var have: Array = GameFrontier.defences(d, here).map(func(x): return str(data["disasters"]["defences"][x]["name"]))
		_line(_t("defence_line", {"town": _name(here), "list": ", ".join(have) if not have.is_empty() else _t("defence_none")}))
	for id in data["disasters"]["defences"]:
		var did := str(id)
		var c := GameFrontier.defence_cost(d, did)
		_button(_t("defence_build", {"name": data["disasters"]["defences"][did]["name"], "town": _name(here), "cost": GameFrontier.cost_text(int(c["gold"]), c["materials"])}), func(): _act(GameFrontier.build_defence(d, did)), GameFrontier.defence_error(d, did), "Defence_" + did)
	# 123 roads
	_heading(_t("road_heading"), _t("road_tip"))
	for l in data["roads"]["links"]:
		var a := str(l["a"])
		var b := str(l["b"])
		var ready := GameFrontier.road_ready(d, a, b)
		var state := _t("road_state_none")
		if ready >= 0.0:
			state = _t("road_state_built", {"span": GameDynasty._span_text(float(l["years"]))}) if GameFrontier.road_built(d, a, b) else _t("road_state_building", {"year": GameText.num(int(ceil(ready)) + 1)})
		_line(_t("road_line", {"kind": str(l["kind"]).capitalize(), "a": _name(a), "b": _name(b), "state": state}), ready < 0.0)
		if ready < 0.0 and (here == a or here == b):
			var other := b if here == a else a
			var c2 := GameFrontier.road_cost(d, l)
			_button(_t("road_fund", {"kind": l["kind"], "b": _name(other), "cost": GameFrontier.cost_text(int(c2["gold"]), c2["materials"])}), func(): _act(GameFrontier.fund_road(d, a, b)), GameFrontier.fund_error(d, a, b), "Fund_" + GameFrontier.road_key(a, b).replace("|", "_"))
	for r in GameFrontier.roads_from(d, here):
		var to := str(r["to"])
		_button(_t("road_ride", {"kind": r["kind"], "b": _name(to), "span": GameDynasty._span_text(float(r["years"]))}), func(): _act(GameFrontier.ride(d, to)), GameFrontier.ride_error(d, to), "Ride_" + to)
	# 124 the chart
	_heading(_t("chart_heading"), _t("chart_tip"))
	var chart := GameFrontier.chart(d)
	if chart.is_empty():
		_line(_t("chart_none"), true)
	else:
		_line(_t("chart_saving", {"pct": GameText.num(int(round((1.0 - float(data["chart"]["travel_mult"])) * 100.0)))}), true)
	for id in chart:
		_line(_t("chart_line", {"place": _name(str(id)), "note": GameFrontier.chart_note(str(id))}))
	if here not in chart:
		_button(_t("chart_here", {"place": _name(here), "gold": GameText.num(GameFrontier.chart_price(d))}), func(): _act(GameFrontier.chart_place(d, here)), GameFrontier.chart_error(d, here), "ChartHere")
	if not GameFrontier.chart_sold(d):
		_button(_t("chart_sell", {"gold": GameText.num(GameFrontier.chart_value(d))}), func(): _act(GameFrontier.sell_chart(d)), GameFrontier.sell_chart_error(d), "SellChart")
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


func _wrapped(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l
