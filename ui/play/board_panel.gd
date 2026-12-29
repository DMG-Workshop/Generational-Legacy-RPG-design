## Notice board: side quests offered here, and the house's quest log.
extends Control

const LessonOffer := preload("res://ui/play/lesson_offer.gd")
const Kit := preload("res://ui/play/ui_kit.gd")
const PanelSkin := preload("res://ui/play/panel_skin.gd")
const UiSkin := preload("res://ui/play/ui_skin.gd")

const NARROW := 800.0   # a window narrower than this (in the text's own pixels) shows its two lists one under the other

var dynasty: GameDynasty
var on_change: Callable   # call after anything that changes the dynasty; the life screen refreshes

var body: VBoxContainer
var confirm_abandon: String = ""   # quest id waiting for a second click on Abandon
var scrolls: Array = []            # the two column ScrollContainers, rebuilt with the board


func _ready() -> void:
	LessonOffer.offer.call_deferred(get_parent(), "board")
	var v := Kit.overlay(self, "Notice Board  -  %s" % GameQuests.place_name(dynasty.world.board_town()))
	body = VBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	v.add_child(body)
	_build([])


func _build(news: Array) -> void:
	var keep: Array = scrolls.map(func(sc): return sc.scroll_vertical)
	scrolls = []
	Kit.clear(body)
	var d := dynasty
	var qs := d.quests
	GameErrands.settle(d, news)   # what the stores hold toward a notice, counted as it now is
	var town := d.world.board_town()
	var max_active := int(GameData.bal("quest_max_active"))
	body.add_child(_wrap("Obligations %d / %d    Notices completed: %s (%d different)" % [qs.active.size(), max_active, GameText.num(qs.total_done()), qs.done.size()], 15, Kit.dim()))
	var days := GameFarLife.calendar_line(d, town)   # (a far town's market and festival, which no one can know who has come so far)
	if days != "":
		body.add_child(_wrap(days, 15, Kit.ACCENT))
	if not news.is_empty():
		var n := Kit.label("\n".join(news), 14, Kit.good())
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(n)
	var cols: Control
	if get_viewport_rect().size.x < NARROW:   # large text or a small window: one list under the other, scrolled as one
		cols = _scroll(body)
		cols.set_meta("one", true)
	else:
		cols = HBoxContainer.new()
		cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
		body.add_child(cols)
	cols.add_theme_constant_override("separation", 12)

	var posted := _column(cols, "Posted in %s" % GameQuests.place_name(town))
	var offers := qs.postings(d, town)
	if offers.is_empty():
		posted.add_child(_wrap("Nothing new on the board this generation. Notices go up as the years turn and the house's deeds become known.", 14, Kit.dim()))
	for q in offers:
		_offer_card(posted, q)

	var mine := _column(cols, "House obligations")
	if qs.active.is_empty():
		mine.add_child(_wrap("The house owes no one anything. Take down a notice to add it here; unfinished ones pass to the next heir.", 14, Kit.dim()))
	# Rewards claimable here first, then other finished ones, then the rest.
	var claim_here := func(e): return qs.is_complete(e) and _pays_here(GameQuests.def(e["id"]))
	for e in qs.active.filter(claim_here):
		_active_card(mine, e)
	for e in qs.active.filter(func(e): return qs.is_complete(e) and not claim_here.call(e)):
		_active_card(mine, e)
	for e in qs.active.filter(func(e): return not qs.is_complete(e)):
		_active_card(mine, e)
	if not qs.done.is_empty():
		mine.add_child(Kit.label("Completed", 16, Kit.ACCENT))
		var names: Array = qs.done.map(func(id): return GameNotices.log_name(id) + (" x%s" % GameText.num(qs.times_done(id)) if qs.times_done(id) > 1 else ""))
		mine.add_child(_wrap(", ".join(names), 13, Kit.dim()))
	_restore_scroll.call_deferred(keep)


## A rebuild must not jump the lists back to the top: the card the player just pressed stays put.
func _restore_scroll(keep: Array) -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	for i in mini(keep.size(), scrolls.size()):
		scrolls[i].scroll_vertical = keep[i]


## A titled, scrolling column; returns the list to fill.
func _column(parent: Control, title: String) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_stretch_ratio = 1.0
	col.add_theme_constant_override("separation", 6)
	parent.add_child(col)
	col.add_child(Kit.label(title, 18, Kit.ACCENT))
	if parent.has_meta("one"):
		col.add_theme_constant_override("separation", 8)
		return col
	return _scroll(col)


## A list that scrolls up and down in what room `parent` leaves it.
func _scroll(parent: Control) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	scrolls.append(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)
	return list


func _wrap(text: String, size: int, color: Color) -> Label:
	var l := Kit.label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


## Card frame with the quest's name and kind; returns the inner box.
func _card(list: VBoxContainer, q: Dictionary) -> VBoxContainer:
	var p := PanelSkin.row(self)
	list.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	p.add_child(v)
	var row := HBoxContainer.new()
	v.add_child(row)
	var t := Kit.label(q["name"], 17, Kit.ACCENT)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(t)
	if q.has("chain"):
		row.add_child(Kit.label("Story", 13, Color("#c58fe8")))
	elif GameErrands.is_errand(q):
		row.add_child(Kit.label("Errand", 13, Kit.dim()))
	elif q.get("repeatable", false):
		row.add_child(Kit.label("Bounty", 13, Kit.dim()))
	return v


func _offer_card(list: VBoxContainer, q: Dictionary) -> void:
	var d := dynasty
	var v := _card(list, q)
	v.add_child(Kit.label("Posted by %s" % q.get("poster", "the town"), 13, Kit.dim()))
	v.add_child(_wrap(q.get("text", ""), 14, Kit.TEXT))
	v.add_child(_wrap("Task: %s" % GameQuests.objective_text(q), 14, Kit.TEXT))
	if GameErrands.is_errand(q):
		v.add_child(_wrap(GameErrands.text("limit", {"n": int(q["objective"]["years"])}), 14, Kit.TEXT))
	v.add_child(_wrap("Reward: %s" % GameQuests.reward_text(d, q), 14, Kit.good()))
	var rival := GameRivals.quest_note(d, str(q["id"]))   # a rival house may be after the same notice
	if rival != "":
		v.add_child(_wrap(rival, 13, Kit.dim()))
	var row := HFlowContainer.new()   # the reason wraps under the button on a narrow card
	row.add_theme_constant_override("h_separation", 10)
	v.add_child(row)
	var id: String = q["id"]
	var why := d.quests.accept_block(d, id)
	var b := PanelSkin.button(self, "Accept", func(): _act(d.quests.accept(d, id)), Vector2(110, 32))
	b.disabled = why != ""
	row.add_child(b)
	if why != "":
		var l := Kit.label(why, 13, Kit.bad())
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(l)


func _active_card(list: VBoxContainer, e: Dictionary) -> void:
	var d := dynasty
	var qs := d.quests
	var id: String = e["id"]
	var q := GameQuests.def(id)
	var v := _card(list, q)
	var complete := qs.is_complete(e)
	var goal := GameQuests.goal(q)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	var task := _wrap(GameQuests.objective_text(q), 14, Kit.TEXT)
	row.add_child(task)
	if GameQuests.kind(q) in ["kill", "gather"]:
		var pb := Kit.bar(Kit.good() if complete else Kit.ACCENT, goal, int(e["progress"]), Vector2(120, 14))
		if PanelSkin.on(self):   # the segmented gold bar of the skin (full, and the count beside it, when the task is done)
			UiSkin.dress_bar(pb, "load")
			pb.custom_minimum_size.x = 140.0
		pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(pb)
		row.add_child(Kit.label("%d / %d" % [int(e["progress"]), goal], 14))
	var by := "Taken up by %s in generation %s, from the board in %s." % [e["by"], GameText.num(int(e["gen"])), GameQuests.place_name(q["giver"])]
	if q.has("npc"):   # (promised to one of the townspeople: GameNpcQuests)
		by = GameNpcQuests.line(d, q, "board_by", {"by": e["by"], "gen": GameText.num(int(e["gen"]))})
	v.add_child(_wrap(by, 13, Kit.dim()))
	var left := GameErrands.time_line(d, e)
	if left != "":
		v.add_child(_wrap("%s: %s." % [left, GameErrands.state_line(q, e)], 13, Kit.bad() if GameErrands.years_left(d, e) < 1 else Kit.TEXT))
	v.add_child(_wrap("Reward: %s" % GameQuests.reward_text(d, q), 14, Kit.good()))
	var here := _pays_here(q)
	var buttons := HFlowContainer.new()
	buttons.add_theme_constant_override("h_separation", 10)
	buttons.add_theme_constant_override("v_separation", 6)
	v.add_child(buttons)
	if complete:
		var turn := PanelSkin.button(self, "Turn in", func(): _turn_in(id), Vector2(110, 32))
		turn.disabled = not here
		buttons.add_child(turn)
	if GameErrands.is_errand(q) and (complete and not here or not complete and GameQuests.kind(q) not in ["gather", "kill"]):
		buttons.add_child(PanelSkin.button(self, "Pin on map", func(): _pin(id), Vector2(120, 32)))
	if confirm_abandon == id:
		buttons.add_child(PanelSkin.button(self, "Really abandon", func(): _abandon(id), Vector2(150, 32)))
		buttons.add_child(PanelSkin.button(self, "Keep it", func(): confirm_abandon = ""; _build([]), Vector2(100, 32)))
	else:
		buttons.add_child(PanelSkin.button(self, "Abandon", func(): confirm_abandon = id; _build([]), Vector2(110, 32)))
	var state := ""
	if complete:
		state = "Done. Claim the reward here." if here else "Done. Report to the board in %s." % GameQuests.place_name(GameQuests.pay_town(q))
	if complete and q.has("npc"):
		state = GameNpcQuests.line(d, q, "board_done" if GameNpcQuests.found_still(d, q) else ("board_pays" if here else "quest_done_board"))
	if confirm_abandon == id and not complete and GameTownMemory.abandon_line(d, id) != "":
		v.add_child(_wrap(GameTownMemory.abandon_line(d, id), 13, Kit.bad()))
	var s := Kit.label(state, 13, Kit.good())
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	buttons.add_child(s)


## Whether this town's board pays for a quest. What a townsperson asked they pay themselves, unless they can no longer be found.
func _pays_here(q: Dictionary) -> bool:
	return dynasty.world.board_town() == GameQuests.pay_town(q) and not (q.has("npc") and GameNpcQuests.found_still(dynasty, q))


## Turning a notice in: when a rival house was also after it, the win over them pays a little more (GameRivals.beat_quest).
func _turn_in(id: String) -> void:
	var was_active := dynasty.quests.is_active(id)
	var msgs: Array = dynasty.quests.turn_in(dynasty, id)
	if was_active and not dynasty.quests.is_active(id) and GameNpcQuests.npc_of(id) == "":   # it was paid
		var extra := GameRivals.beat_quest(dynasty, id)
		if extra != "":
			msgs.append(extra)
	_act(msgs)


## Pins on the map where an errand leads now: the town that pays or waits, or the place someone is held.
func _pin(id: String) -> void:
	var at := GameQuestRoad.pin(dynasty, id)
	_act([] if at == "" else ["Pinned on the map: %s." % at])


func _abandon(id: String) -> void:
	confirm_abandon = ""
	_act(dynasty.quests.abandon(dynasty, id))


func _act(msgs: Array) -> void:
	_build(msgs)
	if on_change.is_valid():
		on_change.call()


## Lines for the life screen's right-hand panel.
static func summary_lines(d: GameDynasty) -> Array:
	var out: Array = []
	for e in d.quests.active:
		var q := GameQuests.def(e["id"])
		var giver := GameQuests.place_name(GameQuests.pay_town(q))
		if d.quests.is_complete(e):
			out.append(GameNpcQuests.line(d, q, "quest_done") if q.has("npc") and GameNpcQuests.found_still(d, q) else "%s: done, report to %s" % [q["name"], giver])
			continue
		match GameQuests.kind(q):
			"kill":
				out.append("%s %d/%d (%s)" % [q["name"], int(e["progress"]), GameQuests.goal(q), giver])
			"visit":
				out.append("%s: go to %s (%s)" % [q["name"], GameQuests.place_name(q["objective"]["target"]), giver])
			"deliver", "escort", "gather", "rescue":
				out.append("%s: %s. %s" % [q["name"], GameErrands.state_line(q, e), GameErrands.time_line(d, e)])
			_:
				out.append("%s: waiting (%s)" % [q["name"], giver])
	return out
