## Overlay showing the dynasty's lineage, its Ages, echoes, heirlooms and journal. Modal: its
## backdrop keeps clicks off the screen behind it.
extends Control

const LessonOffer := preload("res://ui/play/lesson_offer.gd")
const Kit := preload("res://ui/play/ui_kit.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const UiSkin := preload("res://ui/play/ui_skin.gd")
const PanelSkin := preload("res://ui/play/panel_skin.gd")
const FamilyTreeView := preload("res://ui/play/family_tree_view.gd")
const RealmsPanel := preload("res://ui/play/realms_panel.gd")

var dynasty: GameDynasty
var on_change: Callable   # called after a title is put on or taken off, or a creature sold or freed (the screen behind redraws)
var _titles_box: VBoxContainer
var _creatures_box: VBoxContainer
var _subclass_box: VBoxContainer
var _factions_box: VBoxContainer
var _milestones_box: VBoxContainer = null
var _name_milestones: Callable = Callable()   # puts the count of waiting rewards on the tab
var _naming := 0   # the creature whose bloodline is being named (0: none)
var _sure := {}   # creature id -> "sell" or "free", asked once and waiting for the second tap


func _ready() -> void:
	var v := Kit.overlay(self, "Chronicle of House %s" % dynasty.dynasty_name)
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if UiSettings.touch():   # the tabs a fingertip tall, as the buttons are
		for st in ["tab_selected", "tab_unselected", "tab_hovered", "tab_disabled"]:
			var sb: StyleBox = tabs.get_theme_stylebox(st).duplicate()
			var line := tabs.get_theme_font("font").get_height(tabs.get_theme_font_size("font_size"))
			var pad := maxf(0.0, (UiSettings.tap_h(0.0) - line) * 0.5)
			sb.content_margin_top = pad
			sb.content_margin_bottom = pad
			tabs.add_theme_stylebox_override(st, sb)
	PanelSkin.tabs(self, tabs)   # wooden tabs, the open one lit in gold (in the skin's look)
	v.add_child(tabs)

	var lin := Kit.rich()
	lin.name = "Lineage"
	lin.text = _lineage_text()
	tabs.add_child(lin)
	if PanelSkin.on(self):   # drawn: parchment cards joined by ink lines
		var sc := ScrollContainer.new()
		sc.name = "Family Tree"
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		var view: VBoxContainer = FamilyTreeView.new()
		view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		view.build(GameFamilyTree.tree(dynasty))
		var pad := MarginContainer.new()
		pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for side in ["left", "right", "top", "bottom"]:
			pad.add_theme_constant_override("margin_" + side, 10)
		pad.add_child(view)
		sc.add_child(pad)
		tabs.add_child(sc)
	else:
		var tree := Kit.rich()
		tree.name = "Family Tree"
		tree.text = _tree_text()
		tabs.add_child(tree)


	tabs.add_child(_titles_tab())
	var stones := _milestones_tab()
	tabs.add_child(stones)
	_name_milestones = func():   # how many rewards wait, on the tab
		var n := GameAchievements.waiting(dynasty).size()
		tabs.set_tab_title(tabs.get_tab_idx_from_control(stones), GameAchievements.text("tab", {"n": n}) if n > 0 else "Milestones")
	_name_milestones.call()
	tabs.add_child(_factions_tab())
	tabs.add_child(_creatures_tab())
	tabs.add_child(_subclass_tab())
	if not GameFishing.caught(dynasty).is_empty() or GameFishing.rod_count(dynasty.heir) > 0:   # the angler's book, once there is a rod or a catch
		tabs.add_child(_fishing_tab())
	if PanelSkin.on(self):   # drawn: parchment cards with ribbon headings, inset figure rows and segmented bars
		tabs.add_child(_page("Statistics", _stats_page))
		tabs.add_child(_page("Ages", _ages_page))
	else:
		var stats := Kit.rich()
		stats.name = "Statistics"
		stats.text = _stats_text()
		tabs.add_child(stats)
		var ages := Kit.rich()
		ages.name = "Ages"
		ages.text = _ages_text()
		tabs.add_child(ages)
	var ech := Kit.rich()
	ech.name = "Echoes & Heirlooms"
	ech.text = _echo_text()
	tabs.add_child(ech)
	var jr := Kit.rich()
	jr.name = "Journal"
	jr.text = "\n".join(dynasty.journal.slice(maxi(0, dynasty.journal.size() - GameDynasty.JOURNAL_SAVED)))
	tabs.add_child(jr)


func _n(v: Variant) -> String:
	return GameText.num(int(v))


## The founder, a line for the heirs folded into the Ages, then the latest heirs in full.
func _lineage_text() -> String:
	var lines: Array = []
	if dynasty.history.is_empty():
		lines.append(Kit.quiet_bb("No ancestors have died yet."))
	for i in dynasty.history.size():
		lines.append(_record(dynasty.history[i]))
		var a := dynasty.ages
		if i == 0 and not a.summaries.is_empty():
			var span := {"from": _n(a.summaries[0]["from"]), "to": _n(a.summaries.back()["to"]), "heirs": _n(a.folded_heirs())}
			lines.append(Kit.quiet_bb("[i]%s[/i]") % GameAges.text("folded", span))
	if dynasty.heir != null and dynasty.state == "life":
		lines.append("[color=#e0b341][b]Gen %s  %s  (living)[/b][/color]" % [_n(dynasty.gen), dynasty.heir.full_name()])
	return "\n\n".join(lines)


func _record(r: Dictionary) -> String:
	var cname: String = "%s %s" % [GameData.races[r.get("race_id", "human")]["name"], GameData.classes[r["class_id"]]["name"]]
	var line := "[b]Gen %s[/b]  %s  (%s, level %s)  died aged %d: %s" % [_n(r["gen"]), r["name"], cname, _n(r["level"]), r["age"], r["cause"]]
	if not (r["parents"] as Array).is_empty():
		line += "\n      child of %s" % " & ".join(r["parents"])
	if (r["traits"] as Array).size() > 0:
		line += "\n      traits: %s" % ", ".join(r["traits"])
	if r["archetype"] != "":
		line += "\n      shaped by fate as a %s" % GameFate.archetype_name(r["archetype"])
	var won := GameTitles.clean_ids(r.get("titles", []))
	if not won.is_empty():
		line += "\n      titles: %s" % ", ".join(won.map(func(id): return str(GameTitles.def(id)["name"])))
	return line


## The tree, generation by generation: each heir with their parents, spouse, children, death, traits
## and the legacy echoes from their generation. Heirs folded into the Ages are counted, not named.
func _tree_text() -> String:
	var t := GameFamilyTree.tree(dynasty)
	var blocks: Array = []
	if int(t["folded"]) > 0:
		blocks.append(Kit.quiet_bb("[i]%s earlier heirs are told in the Ages tab.[/i]") % _n(t["folded"]))
	for entry in t["generations"]:
		var lines: Array = ["[b]Generation %s[/b]" % _n(entry["gen"])]
		for h in entry["heirs"]:
			lines.append(_tree_heir(h))
		blocks.append("\n".join(lines))
	if blocks.is_empty():
		blocks.append(Kit.quiet_bb("No family yet."))
	return "\n\n".join(blocks)


func _tree_heir(h: Dictionary) -> String:
	var cname := "%s %s" % [GameData.races[h["race_id"]]["name"], GameData.classes[h["class_id"]]["name"]]
	var fate := "living, level %s" % _n(h["level"]) if h["living"] else "died %s, level %s" % [h["cause"], _n(h["level"])]
	var head := "%s  (%s, %s)" % [h["name"], cname, fate]
	if h["living"]:
		head = "[color=#e0b341]%s[/color]" % head
	var out := "  " + head
	if not (h["parents"] as Array).is_empty():
		out += "\n      child of %s" % " & ".join(h["parents"])
	if str(h["spouse"]) != "":
		out += "\n      married to %s" % h["spouse"]
	if not (h["children"] as Array).is_empty():
		out += "\n      children: %s" % ", ".join(h["children"])
	if not (h["traits"] as Array).is_empty():
		out += "\n      traits: %s" % ", ".join(h["traits"])
	for e in h["echoes"]:
		out += "\n      legacy: %s" % e
	return out


## The dynasty's numbers (GameStats): heirs, causes of death, legends, the greatest heir and gold.
func _stats_text() -> String:
	var st := GameStats.summary(dynasty)
	var lines: Array = []
	lines.append("[b]Heirs[/b]  %s lived through %s generation%s, now in Age %s" % [_n(st["heirs"]), _n(st["generations"]), "" if int(st["generations"]) == 1 else "s", _n(st["age"])])
	var reached: Array = st["ages_reached"]
	lines.append("[b]Ages reached[/b]  %s" % ("Age %s" % _n(reached[0]) if reached.size() == 1 else "%s Ages, Age %s to Age %s" % [_n(reached.size()), _n(reached[0]), _n(reached[-1])]))
	if GameHardMode.any(dynasty):   # only a house founded with an option says so
		lines.append("")
		lines.append("[b]%s[/b]" % GameHardMode.text("stats_head"))
		for l in GameHardMode.lines(dynasty):
			lines.append(" - %s" % l)
	var seen := int(dynasty.flags.get(str(GameWorldEvents.setting("counter_flag")), 0))
	if seen > 0:   # only once the house has lived through one, so a new house's page is as it was
		lines.append("[b]The world[/b]  %s  The house has lived through %s great event%s." % [GameWorldEvents.describe(dynasty), _n(seen), "" if seen == 1 else "s"])
	lines.append("")
	var fests := GameFestival.annals(dynasty)
	if not fests.is_empty():   # (only a house that has won something at one)
		lines.append("[b]%s[/b]" % GameFestival.text("annals_head"))
		for l in fests:
			lines.append(" - %s" % l)
		lines.append("")
	lines.append("[b]Deaths by cause[/b]")
	if (st["causes"] as Array).is_empty():
		lines.append(Kit.quiet_bb("None yet."))
	for c in st["causes"]:
		lines.append(" - %s %s" % [_n(c[1]), c[0]])
	lines.append("")
	lines.append("[b]Legends slain[/b]  %s (%s kind%s)" % [_n(st["legends"]), _n(st["legend_kinds"]), "" if int(st["legend_kinds"]) == 1 else "s"])
	lines.append("")
	var best: Dictionary = st["best"]
	if best.is_empty():
		lines.append("[b]Greatest heir[/b]  %s" % Kit.quiet_bb("none yet"))
	else:
		lines.append("[b]Greatest heir[/b]  %s, %s %s, level %s (generation %s)" % [best["name"], GameData.races[best["race_id"]]["name"], GameData.classes[best["class_id"]]["name"], _n(best["level"]), _n(best["gen"])])
	lines.append("")
	lines.append("[b]Average gold at death, by Age[/b]")
	for a in st["gold_by_age"]:
		if int(a["known"]) == 0:
			lines.append(" - Age %s: not recorded" % _n(a["age"]))
		else:
			lines.append(" - Age %s: %s gold, from %s heir%s" % [_n(a["age"]), _n(a["average"]), _n(a["known"]), "" if int(a["known"]) == 1 else "s"])
	lines.append("")
	lines.append("[b]Gold of the heirs kept in full[/b]")
	for g in st["gold"]:
		lines.append(" - generation %s: %s gold" % [_n(g["gen"]), _n(g["gold"])])
	lines.append(Kit.quiet_bb("Heirs folded into the Ages keep their deaths and counts, but not their gold."))
	return "\n".join(lines)


## A scrolling page of cards for a skinned tab; `fill` puts the cards in the box it is given.
func _page(tab_name: String, fill: Callable) -> Control:
	var sc := ScrollContainer.new()
	sc.name = tab_name
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 8)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 12)
	pad.add_child(box)
	sc.add_child(pad)
	fill.call(box)
	return sc


## The Statistics tab as cards (same figures as `_stats_text`, which stays the plain version).
func _stats_page(page: VBoxContainer) -> void:
	var st := GameStats.summary(dynasty)
	var gens := int(st["generations"])
	var reached: Array = st["ages_reached"]
	var b := PanelSkin.section(self, page, "Heirs")
	b.add_child(PanelSkin.figure(self, "Heirs who lived", _n(st["heirs"])))
	b.add_child(PanelSkin.figure(self, "Generations", _n(gens)))
	b.add_child(PanelSkin.figure(self, "Now in Age", _n(st["age"])))
	b.add_child(PanelSkin.figure(self, "Ages reached", "Age %s" % _n(reached[0]) if reached.size() == 1 else "Age %s to %s" % [_n(reached[0]), _n(reached[-1])]))
	if GameHardMode.any(dynasty):
		var hb := PanelSkin.section(self, page, GameHardMode.text("stats_head"))
		for l in GameHardMode.lines(dynasty):
			hb.add_child(PanelSkin.note(str(l)))
	var seen := int(dynasty.flags.get(str(GameWorldEvents.setting("counter_flag")), 0))
	if seen > 0:
		var wb := PanelSkin.section(self, page, "The world")
		wb.add_child(PanelSkin.note("%s  The house has lived through %s great event%s." % [GameWorldEvents.describe(dynasty), _n(seen), "" if seen == 1 else "s"]))
	var fests := GameFestival.annals(dynasty)
	if not fests.is_empty():
		var fb := PanelSkin.section(self, page, GameFestival.text("annals_head"))
		if GameFestival.wins(dynasty) > 0:
			fb.add_child(PanelSkin.note(GameFestival.text("annals_wins", {"heir": dynasty.heir.name, "n": _n(GameFestival.wins(dynasty))})))
		for l in fests:
			fb.add_child(PanelSkin.note(str(l), true))
	var cb := PanelSkin.section(self, page, "Deaths by cause")
	var causes: Array = st["causes"]
	if causes.is_empty():
		cb.add_child(PanelSkin.note("None yet.", true))
	var top := 1
	for c in causes:
		top = maxi(top, int(c[1]))
	for c in causes:
		cb.add_child(PanelSkin.figure(self, str(c[0]).left(1).to_upper() + str(c[0]).substr(1), _n(c[1]), float(int(c[1])) / float(top)))
	var lb := PanelSkin.section(self, page, "Legends and the greatest heir")
	lb.add_child(PanelSkin.figure(self, "Legends slain", "%s (%s kind%s)" % [_n(st["legends"]), _n(st["legend_kinds"]), "" if int(st["legend_kinds"]) == 1 else "s"]))
	var best: Dictionary = st["best"]
	if best.is_empty():
		lb.add_child(PanelSkin.figure(self, "Greatest heir", "none yet"))
	else:
		lb.add_child(PanelSkin.figure(self, "Greatest heir: %s, %s %s (generation %s)" % [best["name"], GameData.races[best["race_id"]]["name"], GameData.classes[best["class_id"]]["name"], _n(best["gen"])], "level %s" % _n(best["level"])))
	var gb := PanelSkin.section(self, page, "Average gold at death, by Age")
	var top_gold := 1
	for a in st["gold_by_age"]:
		top_gold = maxi(top_gold, int(a["average"]))
	for a in st["gold_by_age"]:
		if int(a["known"]) == 0:
			gb.add_child(PanelSkin.figure(self, "Age %s" % _n(a["age"]), "not recorded"))
		else:
			gb.add_child(PanelSkin.figure(self, "Age %s, from %s heir%s" % [_n(a["age"]), _n(a["known"]), "" if int(a["known"]) == 1 else "s"], "%s gold" % _n(a["average"]), float(int(a["average"])) / float(top_gold)))
	var kb := PanelSkin.section(self, page, "Gold of the heirs kept in full")
	var top_kept := 1
	for g in st["gold"]:
		top_kept = maxi(top_kept, int(g["gold"]))
	for g in st["gold"]:
		kb.add_child(PanelSkin.figure(self, "Generation %s" % _n(g["gen"]), "%s gold" % _n(g["gold"]), float(int(g["gold"])) / float(top_kept)))
	kb.add_child(PanelSkin.note("Heirs folded into the Ages keep their deaths and counts, but not their gold.", true, 13))


## The Ages tab as cards: one per Age, with its heirs, greatest heir, legends and the dead (a bar for each cause).
func _ages_page(page: VBoxContainer) -> void:
	var d := dynasty
	var rows := d.ages.age_rows(d)
	for row in rows:
		var g: Dictionary = row["greatest"]
		var b := PanelSkin.section(self, page, "Age %s" % _n(row["age"]))
		b.add_child(PanelSkin.figure(self, "Generations %s to %s" % [_n(row["from"]), _n(row["to"])], "%s heir%s" % [_n(row["heirs"]), "" if int(row["heirs"]) == 1 else "s"]))
		b.add_child(PanelSkin.figure(self, "Greatest: %s, %s %s (generation %s)" % [g["name"], GameData.races[g["race_id"]]["name"], GameData.classes[g["class_id"]]["name"], _n(g["gen"])], "level %s" % _n(g["level"])))
		var legends: Array = (row["legends"] as Array).map(func(l): return "%s (%s, generation %s)" % [d._creature_name(l["id"]), l["by"], _n(l["gen"])])
		b.add_child(PanelSkin.figure(self, "Legends slain: %s" % (", ".join(legends) if not legends.is_empty() else "none"), "%s" % _n(legends.size())))
		var causes: Dictionary = row["causes"]
		var keys := causes.keys()
		keys.sort_custom(func(x, y): return int(causes[x]) > int(causes[y]) or (int(causes[x]) == int(causes[y]) and str(x) < str(y)))
		var top := 1
		for k in keys:
			top = maxi(top, int(causes[k]))
		for k in keys:
			b.add_child(PanelSkin.figure(self, "Deaths %s%s" % ["of " if k == "old age" else "", k], _n(causes[k]), float(int(causes[k])) / float(top)))
	if d.state == "life" and (rows.is_empty() or int(rows.back()["age"]) < d.age_number()):
		var nb := PanelSkin.section(self, page, "Age %s" % _n(d.age_number()))
		nb.add_child(PanelSkin.note("Begun in generation %s." % _n(d.gen - d.era_gen() + 1)))
	if page.get_child_count() == 0:
		page.add_child(PanelSkin.note("No Age has been told yet.", true))
	page.add_child(PanelSkin.note("An Age lasts %s generations. Legends rise again when a new one begins." % _n(GameAges.age_length()), true, 13))


## One entry per Age lived through: its heirs, the greatest of them, the legends slain, the dead.
func _ages_text() -> String:
	var d := dynasty
	var lines: Array = []
	var rows := d.ages.age_rows(d)
	for row in rows:
		var g: Dictionary = row["greatest"]
		var entry := "[b]Age %s[/b]  generations %s-%s  -  %s heir%s" % [_n(row["age"]), _n(row["from"]), _n(row["to"]), _n(row["heirs"]), "" if int(row["heirs"]) == 1 else "s"]
		entry += "\n      Greatest: %s, %s %s, level %s (generation %s)" % [g["name"], GameData.races[g["race_id"]]["name"], GameData.classes[g["class_id"]]["name"], _n(g["level"]), _n(g["gen"])]
		var legends: Array = (row["legends"] as Array).map(func(l): return "%s (%s, generation %s)" % [d._creature_name(l["id"]), l["by"], _n(l["gen"])])
		entry += "\n      Legends slain: %s" % (", ".join(legends) if not legends.is_empty() else "none")
		entry += "\n      Deaths: %s" % _causes(row["causes"])
		lines.append(entry)
	if d.state == "life" and (rows.is_empty() or int(rows.back()["age"]) < d.age_number()):
		lines.append("[color=#e0b341][b]Age %s[/b]  begun in generation %s[/color]" % [_n(d.age_number()), _n(d.gen - d.era_gen() + 1)])
	if lines.is_empty():
		lines.append(Kit.quiet_bb("No Age has been told yet."))
	lines.append(Kit.quiet_bb("An Age lasts %s generations. Legends rise again when a new one begins.") % _n(GameAges.age_length()))
	return "\n\n".join(lines)


## "1,034 of old age, 50 slain in battle", most common first.
func _causes(causes: Dictionary) -> String:
	var keys := causes.keys()
	keys.sort_custom(func(a, b): return int(causes[a]) > int(causes[b]) or (int(causes[a]) == int(causes[b]) and str(a) < str(b)))
	return ", ".join(keys.map(func(k): return "%s %s%s" % [_n(causes[k]), "of " if k == "old age" else "", k]))


func _echo_text() -> String:
	var lines: Array = ["[b]Legacy Echoes[/b] (fade 15% each generation, compound when repeated)"]
	if dynasty.echoes.is_empty():
		lines.append(Kit.quiet_bb("None yet. Slay legends, live well, or fail spectacularly."))
	for e in dynasty.echoes:
		lines.append(" - " + dynasty.describe_echo(e))
	lines.append("")
	lines.append("[b]Heirlooms[/b] (+%d%% power to all heirs)" % int(round(dynasty.heirloom_bonus() * 100.0)))
	if dynasty.heirlooms.is_empty():
		lines.append(Kit.quiet_bb("None. Slay a Legend to claim one."))
	for h in dynasty.heirlooms:
		lines.append(" - %s (taken from %s, generation %s)" % [h["name"], h["boss"], _n(h["gen"])])
	return "\n".join(lines)


## The Titles tab: the heir's and the house's earned titles, each with a button to wear it, and below them the titles
## not yet earned, with how each is earned.
func _titles_tab() -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "Titles"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_titles_box = VBoxContainer.new()
	_titles_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_titles_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_titles_box)
	_fill_titles()
	return scroll


func _fill_titles() -> void:
	Kit.clear(_titles_box)
	var alive := dynasty.state == "life"
	var worn := GameTitles.worn(dynasty) if dynasty.heir != null else ""
	var head := Kit.label("Wearing: %s" % (GameTitles.display_name(dynasty) if worn != "" else "no title") if dynasty.heir != null else "", 16, Kit.ACCENT)
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_titles_box.add_child(head)
	var note := Kit.label("A title is earned, never bought. The heir wears one at a time after their name. A personal title ends with its heir (it stays in the lineage); a house title stays with the house.", 14, Kit.dim())
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_titles_box.add_child(note)
	if worn != "" and alive:
		_titles_box.add_child(Kit.button("Take off the title", func(): _wear(""), Vector2(0, 0)))
	var mine: Array = GameTitles.earned(dynasty) if dynasty.heir != null else []
	_titles_box.add_child(Kit.label("Earned (%d)" % mine.size(), 18, Kit.ACCENT))
	if mine.is_empty():
		_titles_box.add_child(Kit.label("None yet.", 14, Kit.dim()))
	for id in mine:
		_title_row(GameTitles.def(id), true, id == worn, alive)
	var later: Array = GameTitles.defs().filter(func(t): return str(t["id"]) not in mine)
	_titles_box.add_child(Kit.label("Not yet earned (%d)" % later.size(), 18, Kit.dim()))
	for t in later:
		_title_row(t, false, false, false)


func _title_row(t: Dictionary, got: bool, on: bool, can_wear: bool) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_titles_box.add_child(row)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text)
	var kind := "house" if str(t.get("kind", "personal")) == "house" else "personal"
	var title := Kit.label("%s  (%s)" % [str(t["name"]), kind], 16, Kit.ACCENT if got else Kit.dim())
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(title)
	var about := str(t["about"])
	var perk := GameTitles.perk_text(t)
	if perk != "":
		about += "  Worn: %s." % perk
	var line := Kit.label(about, 14, Kit.TEXT if got else Kit.dim())
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(line)
	if got:
		var b := Kit.button("Worn" if on else "Wear", func(): _wear(str(t["id"])), Vector2(96, 0))
		b.disabled = on or not can_wear
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(b)


## The Milestones tab: what the house has reached (who reached it and when), then what it has not, with how far
## along each is. Text and numbers are GameAchievements'; this only draws them.
func _milestones_tab() -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "Milestones"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	scroll.add_child(box)
	_milestones_box = box
	_fill_milestones()
	return scroll


func _fill_milestones() -> void:
	var box := _milestones_box
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	var note := Kit.label("A milestone belongs to the whole house and is kept for good once reached. Each has a reward to take once, and some bring a house title.", 14, Kit.dim())
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(note)
	var ids: Array = GameAchievements.defs().map(func(a): return str(a["id"]))
	var done: Array = ids.filter(func(id): return GameAchievements.reached(dynasty, id))
	box.add_child(Kit.label("Reached (%d of %d)" % [done.size(), ids.size()], 18, Kit.ACCENT))
	var due := GameAchievements.waiting(dynasty)
	if due.size() > 1:
		var all := Kit.button(GameAchievements.text("btn_all", {"n": due.size()}), func(): _take_rewards(due), Vector2(150, 0))
		all.name = "TakeAll"
		all.disabled = GameAchievements.why_not_take(dynasty, str(due[0])) != ""
		all.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		box.add_child(all)
	if done.is_empty():
		box.add_child(Kit.label("None yet.", 14, Kit.dim()))
	for id in due + done.filter(func(x): return x not in due):   # what waits to be taken first
		_milestone_row(box, id)
	box.add_child(Kit.label("Still ahead (%d)" % (ids.size() - done.size()), 18, Kit.dim()))
	for id in ids:
		if id not in done:
			_milestone_row(box, id)


func _milestone_row(box: VBoxContainer, id: String) -> void:
	var m := GameAchievements.describe(dynasty, id)
	var title_id := str(GameAchievements.def(id).get("title", ""))
	var head := str(m["name"])
	if title_id != "":
		head += "  (title: %s)" % str(GameTitles.def(title_id)["name"])
	var title := Kit.label(head, 16, Kit.ACCENT if m["done"] else Kit.dim())
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(title)
	var line := Kit.label("%s  %s" % [str(m["about"]), str(m["line"])], 14, Kit.TEXT if m["done"] else Kit.dim())
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(line)
	var why := GameAchievements.why_not_take(dynasty, id)
	var taken: bool = m["done"] and dynasty.achievements[id].get("taken", false)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	var prize := Kit.label(GameAchievements.text("reward", {"list": GameAchievements.reward_text(dynasty, id)}) if not taken else GameAchievements.text("already"), 14, Kit.ACCENT if m["done"] and not taken else Kit.dim())
	prize.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prize.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prize.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(prize)
	if m["done"] and not taken:
		var b := Kit.button(GameAchievements.text("btn_take"), func(): _take_rewards([id]), Vector2(110, 0))
		b.name = "Take_" + id
		b.disabled = why != ""
		b.tooltip_text = why
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(b)


func _take_rewards(ids: Array) -> void:
	for id in ids:
		GameAchievements.take(dynasty, str(id))
	GameTitles.announce(dynasty)   # (gold and levels can earn a title or another milestone)
	if on_change.is_valid():
		on_change.call()
	_fill_milestones()
	_name_milestones.call()


## The Factions tab: how each faction holds the heir, what it remembers of the house, and the gift it offers once
## in an heir's life. Standings and text are GameFactions'; this draws them and calls take.
func _factions_tab() -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "Factions"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_factions_box = VBoxContainer.new()
	_factions_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_factions_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_factions_box)
	_fill_factions()
	return scroll


func _fill_factions() -> void:
	Kit.clear(_factions_box)
	var note := Kit.label("The factions judge an heir by their ancestors: what the line was, did and died of, fading with the generations, and by the heir's own deeds. A faction that holds an heir well honours them once, in a town.", 14, Kit.dim())
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_factions_box.add_child(note)
	for id in GameFactions.ids():
		var f := GameFactions.describe(dynasty, id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_factions_box.add_child(row)
		var text := VBoxContainer.new()
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		var colour: Color = Kit.good() if int(f["standing"]) > 0 else (Kit.bad() if int(f["standing"]) < 0 else Kit.dim())
		var head := Kit.label("%s: %s" % [str(f["name"]), str(f["line"])], 16, colour)
		head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_child(head)
		var about := str(f["remembers"])
		var why := str(f["why_not"])
		if str(f["gift"]) != "":
			about += "  Gift: %s." % str(f["gift"])
		if why != "" and (str(f["gift"]) != "" or id in dynasty.heir.boons if dynasty.heir != null else false):
			about += "  " + why
		var line := Kit.label(about, 14, Kit.TEXT)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_child(line)
		if str(f["gift"]) != "" or (dynasty.heir != null and id in dynasty.heir.boons):
			var b := Kit.button("Honoured" if dynasty.heir != null and id in dynasty.heir.boons else "Accept", func(): _take_gift(id), Vector2(110, 0))
			b.disabled = why != ""
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(b)


func _take_gift(id: String) -> void:
	if not GameFactions.take(dynasty, id)["ok"]:
		return
	GameTitles.announce(dynasty)
	if on_change.is_valid():
		on_change.call()
	_fill_factions()


## The Creatures tab: the eggs and young the family keeps (see GameRoster), each with Sell and Set free. Each of
## those takes a second tap to be sure (a creature sold or freed is gone).
func _creatures_tab() -> Control:
	if not dynasty.roster.is_empty():
		LessonOffer.offer.call_deferred(get_parent(), "mount")   # riding a creature of the ranch
	var scroll := ScrollContainer.new()
	scroll.name = "Creatures"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_creatures_box = VBoxContainer.new()
	_creatures_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_creatures_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_creatures_box)
	_fill_creatures()
	return scroll


func _fill_creatures() -> void:
	var box := _creatures_box
	Kit.clear(box)
	var alive := dynasty.state == "life"
	box.add_child(Kit.label(GameFinding.text("kept", {"n": dynasty.roster.size(), "cap": GameRoster.cap(dynasty)}), 18, Kit.ACCENT))
	var note := Kit.label(GameFinding.text("note", {}), 14, Kit.dim())
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(note)
	if not dynasty.roster.is_empty():
		box.add_child(Kit.label(GameRanch.text("keep", {"gold": GameText.num(GameRanch.keep_total(dynasty))}), 14, Kit.TEXT))
		var pairs := GameBreeding.pairs(dynasty).size()
		if pairs > 0:
			box.add_child(Kit.label(GameBreeding.text("pairs", {"n": str(pairs)}), 14, Kit.TEXT))
		var work := GameRanch.yearly_work(dynasty)
		var cut := GameRanch.guard_cut(dynasty)
		var parts: Array = []
		if float(work["gold"]) > 0.0:
			parts.append(GameRanch.text("work_income_head", {"gold": GameText.num(int(round(float(work["gold"]))))}))
		if cut > 0.0:
			parts.append(GameRanch.text("guard_head", {"cut": str(int(round(cut * 100.0)))}))
		if not parts.is_empty():
			var wl := Kit.label(" ".join(parts), 14, Kit.good())
			wl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(wl)
		if dynasty.roster.any(func(k): return _can_go(k)):   # creatures that may fight beside the party (GameCreatureAllies)
			var gl := Kit.label(GameCreatureAllies.text("going", {"n": GameCreatureAllies.following(dynasty).size(), "cap": GameCreatureAllies.cap(dynasty)}), 14, Kit.TEXT)
			gl.name = "Going"
			box.add_child(gl)
	if alive and GameRealms.in_play(dynasty):   # once a gate is open or a creature lives away (before that, a house's tab is as it was)
		var rb := PanelSkin.button(self, GameRealms.text("panel_button"), func(): _realms(), Vector2(0, 44))
		rb.name = "Realms"
		box.add_child(rb)
	if dynasty.roster.is_empty():
		var none := Kit.label(GameFinding.text("empty", {}), 15, Kit.TEXT)
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(none)
	for e in dynasty.roster:
		var d := GameRoster.describe(e, dynasty)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var text := VBoxContainer.new()
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		var t := Kit.label("%s  (%s)" % [d["name"], d["stage"]], 16, Kit.ACCENT)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_child(t)
		var l := Kit.label(d["line"], 14, Kit.TEXT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_child(l)
		if GameRealms.where(e) != GameRealms.home():   # kept in another realm: where, and at what pace
			var rl := Kit.label(GameRealms.where_line(e), 13, Kit.dim())
			rl.name = "LivesIn"
			rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			text.add_child(rl)
		var id := int(e["id"])
		var price := GameText.num(GameRanch.sell_price(e, dynasty))
		var btns := VBoxContainer.new()
		btns.add_theme_constant_override("separation", 6)
		btns.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(btns)
		if _can_go(e):   # into fights beside the party, or back home (GameCreatureAllies)
			var goes: bool = bool(e.get("follows", false))
			var gline := GameCreatureAllies.status_line(dynasty, e)
			if gline != "":
				var sl := Kit.label(gline, 13, Kit.good() if GameCreatureAllies.why_not(dynasty, e) == "" and not GameCreatureAllies.resting(dynasty, e) else Kit.dim())
				sl.name = "Fights_%d" % id
				sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				text.add_child(sl)
			if goes or GameCreatureAllies.xp_of(e) > 0:   # how far it has grown from the fights it joined
				var ll := Kit.label(GameCreatureAllies.level_text(e), 13, Kit.TEXT)
				ll.name = "Level_%d" % id
				ll.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				text.add_child(ll)
			if goes:   # its standing order: its own way, or attack, guard, hold back (never an Auto switch)
				var ob := HFlowContainer.new()
				ob.name = "Orders_%d" % id
				ob.add_theme_constant_override("h_separation", 6)
				ob.add_theme_constant_override("v_separation", 4)
				var cur := GameCreatureAllies.order_of(e)
				for oid in [""] + GameCreatureAllies.ORDER_IDS:
					var o := str(oid)
					var obtn := PanelSkin.button(self, GameCreatureAllies.order_name(o), func(): _order(id, o), Vector2(0, 40))
					obtn.name = "Order_%d_%s" % [id, o if o != "" else "own"]
					obtn.disabled = not alive or o == cur
					obtn.tooltip_text = GameCreatureAllies.order_tip(e, o)
					ob.add_child(obtn)
				text.add_child(ob)
			var gwhy := GameCreatureAllies.follow_why(dynasty, id, not goes)
			var gb := PanelSkin.button(self, GameCreatureAllies.text("follow_off" if goes else "follow_on"), func(): _follow(id, not goes), Vector2(190, 0))
			gb.name = "Follow_%d" % id
			gb.disabled = not alive or gwhy != ""
			gb.tooltip_text = gwhy
			btns.add_child(gb)
		if GameBreeding.can_set(e) or e.get("breeding", false):
			var on: bool = e.get("breeding", false)
			var bb := PanelSkin.button(self, GameBreeding.text("breed_on" if on else "breed_off", {}), func(): _breed(id, not on), Vector2(190, 0))
			bb.disabled = not alive
			btns.add_child(bb)
		var mates := GameBreeding.mates(dynasty, e)
		if not mates.is_empty():
			btns.add_child(_mate_pick(e, mates, alive))
		if GameBreeding.can_name_line(e):
			if _naming == id and alive:
				text.add_child(_line_name_form(e))
			else:
				var nb := PanelSkin.button(self, GameBreeding.text("name_line", {}), func(): _name_line(id), Vector2(190, 0))
				nb.name = "NameLine_%d" % id
				nb.disabled = not alive
				btns.add_child(nb)
		if GameMount.is_mount(str(e["species"])):   # a mount can be ridden (needs a saddle in the pack): carries more, walks faster, a drake flies
			var riding: bool = bool(e.get("mounted", false)) and GameMount.why_not(e) == ""
			var why := "" if riding else GameMount.ride_why(dynasty, id)
			var rb := PanelSkin.button(self, GameMount.text("dismount") if riding else GameMount.text("ride", {"carry": GameMount.carry_of(e)}), func(): _ride(id, not riding), Vector2(190, 0))
			rb.disabled = not alive or why != ""
			btns.add_child(rb)
			if why != "" and not riding:
				var wl := Kit.label(why, 13, Kit.dim())
				wl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				text.add_child(wl)
			var rider := GameMount.rider_of(dynasty, e)   # or a companion of the party rides it (a saddle for each rider)
			if rider != "":
				var cname := str(dynasty.party.member(rider).get("name", rider))
				text.add_child(Kit.label(GameMount.text("lent_to", {"c": cname}), 13, Kit.dim()))
				var ub := PanelSkin.button(self, GameMount.text("unlend", {"c": cname}), func(): _lend(id, rider, false), Vector2(190, 0))
				ub.disabled = not alive
				btns.add_child(ub)
			elif not riding and GameMount.why_not(e) == "":   # (a creature too young or unhappy to carry anyone offers no one a ride)
				for m in dynasty.party.members:
					var cid := str(m["id"])
					var lb := PanelSkin.button(self, GameMount.text("lend", {"c": str(m.get("name", cid))}), func(): _lend(id, cid, true), Vector2(190, 0))
					var lwhy := GameMount.lend_why(dynasty, id, cid)
					lb.disabled = not alive or lwhy != ""
					lb.tooltip_text = lwhy
					btns.add_child(lb)
		var acts: Array = ["sell", "free"]
		if GameFarm.slaughter_value(e) > 0:
			acts.insert(1, "slaughter")   # a farm animal that is past its egg can be slaughtered for meat and hide
		for act in acts:
			var sure: bool = _sure.get(id, "") == act
			var label: String
			if act == "slaughter":
				label = GameFarm.text(("sure_" if sure else "") + "slaughter", {"gold": GameText.num(GameFarm.slaughter_value(e))})
			else:
				label = GameRanch.text(("sure_" if sure else "") + act, {"gold": price})
			var b := PanelSkin.button(self, label, func(): _creature_action(id, act), Vector2(190, 0))
			b.disabled = not alive
			btns.add_child(b)
		if PanelSkin.on(self):   # an inset slot round the row (added once it is full, so its text is dressed in one go)
			var slot := PanelSkin.row(self)
			slot.add_child(row)
			box.add_child(slot)
		else:
			box.add_child(row)
	_fill_undead(box, alive)
	_fill_market(box, alive)


## The dead a necromancer raised (GameRaiseDead), below the kept creatures: each with the years it has left and Release (a
## second tap to be sure). Shown once there is one, or while the heir is a necromancer (for any other house, nothing).
func _fill_undead(box: VBoxContainer, alive: bool) -> void:
	if dynasty.undead.is_empty() and not GameRaiseDead.is_necromancer(dynasty.heir):
		return
	var cap := GameRaiseDead.cap(dynasty)
	var head := Kit.label(GameRaiseDead.text("head", {"n": dynasty.undead.size(), "cap": cap}) if cap > 0 else GameRaiseDead.text("head_none"), 18, Kit.ACCENT)
	head.name = "RaisedHead"
	box.add_child(head)
	var note := Kit.label(GameRaiseDead.text("note"), 14, Kit.dim())
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(note)
	if dynasty.undead.is_empty():
		box.add_child(Kit.label(GameRaiseDead.text("none"), 15, Kit.TEXT))
	for e in dynasty.undead:
		var id := int(e["id"])
		var row := HBoxContainer.new()
		row.name = "Undead_%d" % id
		row.add_theme_constant_override("separation", 10)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var text := VBoxContainer.new()
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		text.add_child(Kit.label(str(e.get("name", "")), 16, Kit.ACCENT))
		var l := Kit.label(GameRaiseDead.row_line(dynasty, e), 14, Kit.TEXT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_child(l)
		if GameUndeadWelcome.here(dynasty) != "":   # a town's gate: where this one stands (GameUndeadWelcome)
			var town := str(GameWorld.place(str(dynasty.world.location)).get("name", ""))
			var gl := Kit.label(GameUndeadWelcome.text("waiting" if bool(e.get("waiting", false)) else "inside", {"town": town}), 14, Kit.dim())
			gl.name = "Gate_%d" % id
			text.add_child(gl)
		var key := "undead_%d" % id
		var sure: bool = _sure.get(key, "") == "release"
		var b := PanelSkin.button(self, GameRaiseDead.text("sure_release" if sure else "release"), func(): _release_undead(id), Vector2(190, 0))
		b.name = "Release_%d" % id
		b.disabled = not alive or dynasty.battle != null
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(b)
		if PanelSkin.on(self):
			var slot := PanelSkin.row(self)
			slot.add_child(row)
			box.add_child(slot)
		else:
			box.add_child(row)
	_fill_gate(box, alive)


## The town gate's say on the dead (GameUndeadWelcome): Pay the fee while some wait outside a toll gate, Send the dead out while some are in.
func _fill_gate(box: VBoxContainer, alive: bool) -> void:
	if dynasty.undead.is_empty() or GameUndeadWelcome.here(dynasty) == "":
		return
	var row := HBoxContainer.new()
	row.name = "UndeadGate"
	row.add_theme_constant_override("separation", 10)
	if GameUndeadWelcome.here(dynasty) == "toll" and not GameUndeadWelcome.waiting(dynasty).is_empty():
		var pay := PanelSkin.button(self, GameUndeadWelcome.text("pay_button", {"fee": GameUndeadWelcome.fee(dynasty)}), func(): _gate_do(true), Vector2(0, 0))
		pay.name = "PayGate"
		pay.tooltip_text = GameUndeadWelcome.text("pay_tip")
		pay.disabled = not alive or GameUndeadWelcome.pay_why(dynasty) != ""
		row.add_child(pay)
	if GameUndeadWelcome.wait_why(dynasty) == "":
		var out := PanelSkin.button(self, GameUndeadWelcome.text("wait_button"), func(): _gate_do(false), Vector2(0, 0))
		out.name = "SendOut"
		out.tooltip_text = GameUndeadWelcome.text("wait_tip")
		out.disabled = not alive
		row.add_child(out)
	if row.get_child_count() > 0:
		box.add_child(row)
	else:
		row.free()


func _gate_do(pay: bool) -> void:
	var line := GameUndeadWelcome.pay(dynasty) if pay else GameUndeadWelcome.leave_outside(dynasty)
	if line != "" and on_change.is_valid():
		on_change.call()
	_fill_creatures()


## First tap asks again; the second lets the servant fall still for good.
func _release_undead(id: int) -> void:
	var key := "undead_%d" % id
	if _sure.get(key, "") != "release":
		_sure[key] = "release"
		_fill_creatures()
		return
	_sure.erase(key)
	if GameRaiseDead.release(dynasty, id) != "" and on_change.is_valid():
		on_change.call()
	_fill_creatures()


## The Fishing tab: the Angler level and every species in the book with how many were caught and the biggest of each (GameFishing.book).
func _fishing_tab() -> Control:
	if PanelSkin.on(self):
		return _page("Fishing", func(page: VBoxContainer):
			page.add_child(PanelSkin.note(GameFishing.book_head(dynasty)))
			var b := PanelSkin.section(self, page, "Species")
			for r in GameFishing.book(dynasty):
				b.add_child(PanelSkin.figure(self, GameFishing.book_line(r), "", -1.0, Kit.TEXT if r["caught"] else Kit.dim())))
	var rich := Kit.rich()
	rich.name = "Fishing"
	var lines: Array = [GameFishing.book_head(dynasty), ""]
	for r in GameFishing.book(dynasty):
		lines.append(GameFishing.book_line(r))
	rich.text = "\n".join(lines)
	return rich


## The Subclass tab: the heir's calling, what its perks do, and the others they could take (for gold).
func _subclass_tab() -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "Subclass"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_subclass_box = VBoxContainer.new()
	_subclass_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_subclass_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_subclass_box)
	_fill_subclass()
	return scroll


func _fill_subclass() -> void:
	var box := _subclass_box
	Kit.clear(box)
	var h := dynasty.heir
	if h == null:
		return
	var current := h.subclass
	var head := GameSubclass.text("none") if current == "" else GameSubclass.text("current", {
		"name": GameSubclass.name_of(current), "how": GameSubclass.text("how_founded" if h.subclass_founded else "how_taken")})
	box.add_child(Kit.label(head, 18, Kit.ACCENT))
	if current != "":
		for l in GameSubclass.perk_lines(h, current, h.subclass_founded):
			box.add_child(Kit.label(l, 14, Kit.good()))
		box.add_child(Kit.label(GameSubclass.text("works_head", {"name": GameSubclass.name_of(current)}), 16, Kit.ACCENT))
		for w in GameSubclass.works(current):
			var line := Kit.label(GameSubclass.work_line(dynasty, str(w)), 14, Kit.TEXT)
			line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(line)
		var where := Kit.label(GameSubclass.text("works_where"), 14, Kit.dim())
		where.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(where)
	for s in GameSubclass.defs():
		var id := str(s["id"])
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 4)
		box.add_child(col)
		col.add_child(Kit.label(str(s["name"]), 16, Kit.ACCENT if id == current else Kit.TEXT))
		var about := Kit.label(str(s["about"]), 14, Kit.dim())
		about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(about)
		if id != current:
			var perks := Kit.label("  ".join(GameSubclass.perk_lines(h, id, false)), 13, Kit.dim())
			perks.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			col.add_child(perks)
			var price := GameText.num(GameSubclass.cost(dynasty, id))
			var why := GameSubclass.why_not(dynasty, id)
			var b := Kit.button(GameSubclass.text("change" if current != "" else "take", {"name": str(s["name"]), "a_name": GameText.a_an(str(s["name"])), "gold": price}), func(): _take_subclass(id), Vector2(0, 0))
			b.disabled = why != ""
			col.add_child(b)
			if why != "":
				var reason := Kit.label(why, 14, Kit.dim())
				reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				col.add_child(reason)


func _take_subclass(id: String) -> void:
	if GameSubclass.take(dynasty, id) != "" and on_change.is_valid():
		on_change.call()
	_fill_subclass()


## The market: young farm stock to buy, in a town. One line says why it cannot be used when it cannot.
func _fill_market(box: VBoxContainer, alive: bool) -> void:
	box.add_child(Kit.label(GameFarm.text("market_head"), 18, Kit.ACCENT))
	var note := Kit.label(GameFarm.text("market_note"), 14, Kit.dim())
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(note)
	var shown_why := ""
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	for species in GameFarm.market_species():
		var why := GameFarm.why_not_buy(dynasty, str(species))
		var b := PanelSkin.button(self, GameFarm.text("buy", {"young": GameFarm.young_name(str(species)), "gold": GameText.num(GameFarm.price(str(species)))}) + " - " + GameCombat.creature_def(str(species)).get("name", species), func(): _buy(str(species)), Vector2(0, 0))
		b.disabled = not alive or why != ""
		row.add_child(b)
		if why != "" and shown_why == "" and alive and (why == GameFarm.text("not_in_town") or why == GameFarm.text("no_room")):
			shown_why = why
	if shown_why != "":
		var reason := Kit.label(shown_why, 14, Kit.dim())
		reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(reason)


func _buy(species: String) -> void:
	if GameFarm.buy(dynasty, species) != "" and on_change.is_valid():
		on_change.call()
	_fill_creatures()


## Whether the Creatures tab offers a kept creature to go into fights: one that can fight, or one already sent along.
func _can_go(e: Dictionary) -> bool:
	return bool(e.get("follows", false)) or GameCreatureAllies.why_not(dynasty, e) == ""


## Sends the creature into fights beside the party (or, with `on` false, keeps it at home), tells the screen behind, and redraws the tab.
func _follow(id: int, on: bool) -> void:
	var line := GameCreatureAllies.set_follow(dynasty, id, on)
	if line != "" and on_change.is_valid():
		on_change.call()
	_fill_creatures()


## Gives the creature its standing order ("" its own way), tells the screen behind, and redraws the tab.
func _order(id: int, order: String) -> void:
	var line := GameCreatureAllies.set_order(dynasty, id, order)
	if line != "" and on_change.is_valid():
		on_change.call()
	_fill_creatures()


## Mounts the creature (or, with `on` false, climbs down), tells the screen behind, and redraws the tab.
func _ride(id: int, on: bool) -> void:
	var line := GameMount.ride(dynasty, id) if on else GameMount.dismount(dynasty)
	if line != "" and on_change.is_valid():
		on_change.call()
	_fill_creatures()


## Gives a companion the creature to ride (or, with `on` false, takes it back), tells the screen behind, and redraws the tab.
func _lend(id: int, cid: String, on: bool) -> void:
	var line := GameMount.lend(dynasty, id, cid) if on else GameMount.unlend(dynasty, cid)
	if line != "" and on_change.is_valid():
		on_change.call()
	_fill_creatures()


## The Realms screen opens over the Chronicle (a pane of its own when the Chronicle is one, as the house's panels do); a creature
## sent across tells the screen behind and redraws this tab.
func _realms() -> void:
	var panel: Control = RealmsPanel.new()
	panel.dynasty = dynasty
	panel.on_change = func():
		if on_change.is_valid():
			on_change.call()
		if is_inside_tree() and not is_queued_for_deletion():
			_fill_creatures()
	if has_meta("pane"):
		panel.set_meta("pane", panel.get_script().resource_path.get_file().get_basename())
	get_parent().add_child(panel)


## Sets a creature to breed or to rest, and redraws the tab.
func _breed(id: int, on: bool) -> void:
	if GameBreeding.set_breeding(dynasty, id, on) and on_change.is_valid():
		on_change.call()
	_fill_creatures()


## Which creature this one breeds with: any (the ranch's pick), or one the player chooses.
func _mate_pick(e: Dictionary, mates: Array, alive: bool) -> OptionButton:
	var id := int(e["id"])
	var pick := OptionButton.new()
	pick.name = "Mate_%d" % id
	pick.custom_minimum_size = Vector2(190, UiSettings.tap_h(38))
	pick.fit_to_longest_item = false
	pick.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	pick.add_item(GameBreeding.text("mate_any", {}), 0)
	var chosen := GameBreeding.mate_of(dynasty, e)
	for o in mates:
		pick.add_item(GameBreeding.text("mate_with", {"name": str(o["name"])}), int(o["id"]))
		if not chosen.is_empty() and int(o["id"]) == int(chosen["id"]):
			pick.select(pick.item_count - 1)
	pick.disabled = not alive
	pick.item_selected.connect(func(i: int): _mate(id, pick.get_item_id(i)))
	PanelSkin.option(self, pick)
	return pick


func _mate(id: int, mate_id: int) -> void:
	if GameBreeding.set_mate(dynasty, id, mate_id) and on_change.is_valid():
		on_change.call()
	_fill_creatures.call_deferred()   # (deferred: the dropdown that called is among what is redrawn)


## The box to type a bloodline's name in, with Save and Cancel.
func _line_name_form(e: Dictionary) -> Control:
	var id := int(e["id"])
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 4)
	var box := LineEdit.new()
	box.name = "LineName_%d" % id
	box.text = str(e.get("line_name", ""))
	box.placeholder_text = GameBreeding.text("name_hint", {})
	box.max_length = int(GameBreeding.setting("line_name_max"))
	box.custom_minimum_size = Vector2(300, UiSettings.tap_h(38))
	box.text_submitted.connect(func(t: String): _save_line_name(id, t))
	if PanelSkin.on(self):
		UiSkin.dress_field(box)
	row.add_child(box)
	var save := PanelSkin.button(self, GameBreeding.text("name_save", {}), func(): _save_line_name(id, box.text), Vector2(0, 38))
	save.name = "SaveLineName_%d" % id
	row.add_child(save)
	row.add_child(PanelSkin.button(self, GameBreeding.text("name_cancel", {}), func(): _name_line(0), Vector2(0, 38)))
	_show_box.call_deferred(box)
	return row


## Puts the caret in the naming box and scrolls to it (the button that opened it may be well below, in a tall row).
func _show_box(box: LineEdit) -> void:
	if not box.is_inside_tree():
		return
	box.grab_focus()
	await box.get_tree().process_frame   # (laid out first)
	if is_instance_valid(box) and box.is_inside_tree():
		var scroll := _creatures_box.get_parent() as ScrollContainer
		if scroll != null:
			scroll.ensure_control_visible(box)


## Opens (or, with 0, shuts) the naming box, and redraws the tab.
func _name_line(id: int) -> void:
	_naming = id
	_fill_creatures.call_deferred()


func _save_line_name(id: int, chosen: String) -> void:
	_naming = 0
	if GameBreeding.set_line_name(dynasty, id, chosen) and on_change.is_valid():
		on_change.call()
	_fill_creatures.call_deferred()


## First tap asks again; the second does it. A tap on the other button changes what is being asked.
func _creature_action(id: int, act: String) -> void:
	if _sure.get(id, "") != act:
		_sure[id] = act
		_fill_creatures()
		return
	_sure.erase(id)
	var line: String
	match act:
		"sell":
			line = GameRanch.sell(dynasty, id)
		"slaughter":
			line = GameFarm.slaughter(dynasty, id)
		_:
			line = GameRanch.release(dynasty, id)
	if line != "" and on_change.is_valid():
		on_change.call()
	_fill_creatures()


## Puts a title on (or, with "", takes it off), tells the screen behind, and draws the tab again.
func _wear(id: String) -> void:
	if id == "":
		GameTitles.unwear(dynasty)
	elif not GameTitles.wear(dynasty, id):
		return
	if on_change.is_valid():
		on_change.call()
	_fill_titles()
