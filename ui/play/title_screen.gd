## The title, the first screen of every launch: a card of the game played last with a big Continue, then New game, Saved games and the rest.
## New game opens the founding form and Saved games the slots. A game is never covered or deleted without being named first (TitleAsk), a new
## one goes into the first empty slot, and a deleted one can be brought back (GameSaves.set_aside). Rendering only: GameSaves moves the files.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const Clipboard := preload("res://ui/play/clipboard.gd")
const SaveCopies := preload("res://ui/play/save_copies.gd")
const FilePicker := preload("res://ui/play/file_picker.gd")
const HardModePanel := preload("res://ui/play/hard_mode_panel.gd")
const CreativeModePanel := preload("res://ui/play/creative_mode_panel.gd")
const UiSkin := preload("res://ui/play/ui_skin.gd")
const SkinScreen := preload("res://ui/play/skin_screen.gd")
const MenuKit := preload("res://ui/play/menu_kit.gd")
const ModsPanel := preload("res://ui/play/mods_panel.gd")
const AboutPanel := preload("res://ui/play/about_panel.gd")
const ChallengePanel := preload("res://ui/play/challenge_panel.gd")
const Backdrop3D := preload("res://ui/play/backdrop3d.gd")
const SavedWords := preload("res://ui/play/saved_words.gd")
const TitleAsk := preload("res://ui/play/title_ask.gd")

var app: Node
var name_edit: LineEdit
var class_pick: OptionButton
var race_pick: OptionButton
var race_desc: Label
var race_ids: Array = []
var bloodline_pick: OptionButton
var seed_edit: LineEdit
var sex_pick: OptionButton
var class_desc: Label
var bloodline_desc: Label
var class_ids: Array = []
var bloodline_ids: Array = []
var subclass_pick: OptionButton
var subclass_desc: Label
var subclass_ids: Array = [""]   # "" is none
var cont: Button   # the card's Continue, null with no game to go on with
var slot_box: VBoxContainer
var slot_note: Label
var confirm_row: HBoxContainer
var _pending: Callable = Callable()
var hard_opts: Dictionary = {}   # the founder's hard-mode choices (see GameHardMode), none by default
var hard_button: Button
var creative_opts: Dictionary = {}   # the founder's creative-mode switches (see GameCreative), none by default; never beside hard mode
var creative_button: Button
var challenge_button: Button
var page := "menu"          # "menu" (the main menu), "new" (the founding form) or "slots"
var title_label: Label
var sub_label: Label
var menu_box: VBoxContainer
var new_box: VBoxContainer   # the form, the slots and their buttons
var form_panel: Control
var slots_panel: Control
var begin_row: Control
var new_button: Button
var undo_button: Button     # beside "was deleted", null without it
var where_label: Label      # on the founding form: the slot the house will go into
var notice := ""            # something the menu has to say (a save that would not open)
var infos: Array = []       # what each slot holds (GameSaves.peek), slot 1 first, and the deleted game: read once for the whole page
var deleted: Dictionary = {}
var scroll: ScrollContainer   # the page's scroll: a question asked below the fold is scrolled into view
var backdrop: Control   # the 2.5D diorama behind the menu (Backdrop3D), null with the World view from above


func _ready() -> void:
	SkinScreen.apply(self)
	backdrop = Backdrop3D.attach(self, "title")   # with the World view at 2.5D: the home town turning on its hill behind the menu
	var room := UiSettings.room(self)
	var narrow := room.x < 1140.0
	scroll = ScrollContainer.new()   # large text on a short screen scrolls the form
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(minf(1080.0, room.x - 40.0), 0)
	box.add_theme_constant_override("separation", 10)
	center.add_child(box)

	var title := Kit.label(GameProduct.title(), 44 if not narrow else 34, Kit.ACCENT)
	title_label = title
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(SkinScreen.ribbon(title, 44 if not narrow else 30))
	var sub := Kit.label(GameProduct.text("title_sub"), 16, Kit.dim())
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub_label = sub
	box.add_child(sub)
	if app.closed_badly:   # the last session ended without warning: offer a report, once
		var crow := HBoxContainer.new()
		crow.add_theme_constant_override("separation", 8)
		box.add_child(crow)
		var cl := Kit.label("The game did not close properly last time. Your save is as it was.", 14, Kit.bad())
		cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		crow.add_child(cl)
		if backdrop != null:
			backdrop.add_strip(cl)
		crow.add_child(Kit.button("Report a problem", func(): app.open_report(), Vector2(170, 36)))
		crow.add_child(Kit.button("Dismiss", func():
			app.closed_badly = false
			crow.queue_free(), Vector2(100, 36)))
	_read_saves()
	menu_box = VBoxContainer.new()
	menu_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(menu_box)
	new_box = VBoxContainer.new()
	new_box.add_theme_constant_override("separation", 10)
	box.add_child(new_box)

	var p := Kit.panel()
	form_panel = p
	new_box.add_child(p)
	# Side by side when there is room; one above the other on a narrow screen.
	var cols: BoxContainer = VBoxContainer.new() if narrow else HBoxContainer.new()
	cols.add_theme_constant_override("separation", 24 if not narrow else 12)
	p.add_child(cols)
	var form := _column(cols)
	var form2 := _column(cols)

	form.add_child(Kit.label("Founder name (blank = random)"))
	name_edit = LineEdit.new()
	name_edit.placeholder_text = "Theron"
	name_edit.custom_minimum_size.y = UiSettings.tap_h(0)
	form.add_child(name_edit)

	form.add_child(Kit.label("Sex"))
	sex_pick = OptionButton.new()
	sex_pick.custom_minimum_size.y = UiSettings.tap_h(0)
	sex_pick.add_item("Male")
	sex_pick.add_item("Female")
	form.add_child(sex_pick)

	form.add_child(Kit.label("Class"))
	class_pick = OptionButton.new()
	class_pick.custom_minimum_size.y = UiSettings.tap_h(0)
	class_ids = GameData.starting_ids(GameData.classes)
	for id in class_ids:
		class_pick.add_item(GameData.classes[id]["name"])
	class_pick.item_selected.connect(func(_i): _refresh())
	form.add_child(class_pick)
	class_desc = Kit.label("", 14, Kit.dim())
	class_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	form.add_child(class_desc)
	hard_button = Kit.button("", _open_hard, Vector2(0, 0))
	hard_button.custom_minimum_size.y = UiSettings.tap_h(0)
	hard_button.clip_text = true
	form.add_child(hard_button)
	creative_button = Kit.button("", _open_creative, Vector2(0, 0))
	creative_button.name = "Creative"
	creative_button.custom_minimum_size.y = UiSettings.tap_h(0)
	creative_button.clip_text = true
	form.add_child(creative_button)
	challenge_button = Kit.button(GameLegacyPlay.text("challenge_form_button"), _open_challenges, Vector2(0, 0))   # roadmap 125
	challenge_button.name = "Challenges"
	challenge_button.custom_minimum_size.y = UiSettings.tap_h(0)
	challenge_button.clip_text = true
	challenge_button.tooltip_text = GameLegacyPlay.text("challenge_about")
	form.add_child(challenge_button)

	form2.add_child(Kit.label("Race"))
	race_pick = OptionButton.new()
	race_pick.custom_minimum_size.y = UiSettings.tap_h(0)
	race_ids = GameData.starting_ids(GameData.races)
	for id in race_ids:
		race_pick.add_item(GameData.races[id]["name"])
	race_pick.selected = maxi(0, race_ids.find("human"))
	race_pick.item_selected.connect(func(_i): _refresh())
	form2.add_child(race_pick)
	race_desc = Kit.label("", 14, Kit.dim())
	race_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	form2.add_child(race_desc)

	form2.add_child(Kit.label("Founding bloodline"))
	bloodline_pick = OptionButton.new()
	bloodline_pick.custom_minimum_size.y = UiSettings.tap_h(0)
	bloodline_ids = GameData.traits_in(["bloodline"])
	for id in bloodline_ids:
		bloodline_pick.add_item(GameData.trait_name(id))
	bloodline_pick.item_selected.connect(func(_i): _refresh())
	form2.add_child(bloodline_pick)
	bloodline_desc = Kit.label("", 14, Kit.dim())
	bloodline_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	form2.add_child(bloodline_desc)

	form2.add_child(Kit.label("Subclass (optional)"))
	subclass_pick = OptionButton.new()
	subclass_pick.custom_minimum_size.y = UiSettings.tap_h(0)
	subclass_pick.add_item("None")
	for s in GameSubclass.defs():
		subclass_ids.append(str(s["id"]))
		subclass_pick.add_item(str(s["name"]))
	subclass_pick.item_selected.connect(func(_i): _refresh())
	form2.add_child(subclass_pick)
	subclass_desc = Kit.label("", 14, Kit.dim())
	subclass_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	form2.add_child(subclass_desc)

	var seed_label := Kit.label("Seed (blank = random; same seed + same choices = same dynasty)")
	seed_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	form2.add_child(seed_label)
	seed_edit = LineEdit.new()
	seed_edit.custom_minimum_size.y = UiSettings.tap_h(0)
	seed_edit.placeholder_text = "e.g. 42"
	form2.add_child(seed_edit)

	var sp := Kit.panel()
	slots_panel = sp
	new_box.add_child(sp)
	slot_box = VBoxContainer.new()
	slot_box.add_theme_constant_override("separation", 6)
	sp.add_child(slot_box)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	begin_row = buttons
	new_box.add_child(buttons)
	new_box.move_child(buttons, 1)   # Begin sits right under the form
	var begin := Kit.button("Begin Dynasty", _start, Vector2(0, 48))
	begin.set_meta("skin_on", UiSkin.screen_active(begin))   # the crimson plank: the one to press
	begin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(begin)
	where_label = Kit.label("", 14, Kit.dim())
	where_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	where_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	new_box.add_child(where_label)
	new_box.move_child(where_label, 2)
	var back_row := HBoxContainer.new()
	new_box.add_child(back_row)
	var back_b := Kit.button("Back", func(): back(), Vector2(160, 44))
	back_b.name = "Back"
	back_row.add_child(back_b)
	_refresh()
	_build_menu()
	_build_slots()
	_show_page("menu")
	if backdrop != null:   # the text that sits on the sky gets a dark strip under it, so it reads over the diorama
		backdrop.add_strip(sub_label)
		backdrop.add_strip(where_label)


func _column(parent: Control) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.custom_minimum_size = Vector2(minf(500.0, UiSettings.room(self).x - 80.0), 0)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(col)
	return col


func _refresh() -> void:
	var c: Dictionary = GameData.classes[class_ids[class_pick.selected]]
	var cid: String = class_ids[class_pick.selected]
	var hybrids: Array = []
	for id in GameData.classes:
		var parents: Array = GameData.classes[id].get("parents", [])
		if cid in parents:
			var other: String = parents[1] if parents[0] == cid else parents[0]
			hybrids.append("%s (with a %s)" % [GameData.classes[id]["name"], GameData.classes[other]["name"]])
	class_desc.text = "%s  Skills: %s." % [c["description"], GameSkills.plan_text(cid)]
	if not hybrids.is_empty():
		class_desc.text += "\nChildren with another class may become: %s." % ", ".join(hybrids)
	var r: Dictionary = GameData.races[race_ids[race_pick.selected]]
	race_desc.text = "%s  Lives ~%d years, adult at %d.  %s" % [r["description"], int(r["lifespan"]), int(r["start_age"]), "  ".join(r.get("traits", []).map(func(t): return "%s: %s" % [GameData.trait_name(t), GameData.trait_def(t).get("description", "")]))]
	hard_button.text = GameHardMode.text("button", {"summary": GameHardMode.summary(hard_opts)})
	if not hard_opts.is_empty():
		creative_opts = {}   # hard mode chosen: a creative house cannot also be a hard-mode one
	creative_button.text = GameCreative.text("button", {"summary": GameCreative.summary(creative_opts)})
	bloodline_desc.text = GameData.trait_def(bloodline_ids[bloodline_pick.selected]).get("description", "")
	var sid: String = subclass_ids[subclass_pick.selected]
	subclass_desc.text = "Anyone can take one later. One chosen now is stronger." if sid == "" else "%s  %s" % [str(GameSubclass.def(sid)["about"]), "  ".join(GameSubclass.perk_lines(null, sid, true))]


## What the slots hold, read once for everything the page shows of them.
func _read_saves() -> void:
	infos = []
	for n in range(1, GameSaves.slots() + 1):
		infos.append(GameSaves.peek(n))
	deleted = GameSaves.deleted()


func _info(slot: int) -> Dictionary:
	return infos[slot - 1]


## The game the card shows and Continue goes on with: the one played last that can be read, the slot in use before another of the same
## second; {} without one.
func last_game() -> Dictionary:
	var best := {}
	for i in infos:
		if i["valid"] and (best.is_empty() or int(i["saved"]) > int(best["saved"]) or (int(i["saved"]) == int(best["saved"]) and int(i["slot"]) == app.slot)):
			best = i
	return best


func _first_empty() -> int:
	for i in infos:
		if not i["exists"]:
			return int(i["slot"])
	return 0


## Everything the page says of the saved games, again after one of them changed.
func _saves_changed() -> void:
	_read_saves()
	_build_menu()
	_build_slots()
	if app.has_method("look_ahead"):
		app.look_ahead(page == "new")   # (the world that comes next may be another)
	_take_focus()


## Saved games: a row per slot to pick from, each with its Continue and Delete; the deleted game, if one is kept; then Copy backup, Restore
## backup and the files for the picked slot. A slot with a house in it asks before it is written over.
func _build_slots() -> void:
	Kit.clear(slot_box)
	var any: bool = deleted["exists"] or infos.any(func(i): return i["exists"])
	var head := Kit.label(SavedWords.text("slots_about" if any else "slots_none"), 14, Kit.dim())
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	slot_box.add_child(head)
	for info in infos:
		var n := int(info["slot"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		slot_box.add_child(row)
		var b := Kit.button(("> " if n == app.slot else "") + SavedWords.slot_line(info), _pick.bind(n), Vector2(0, 0))
		b.name = "Slot_%d" % n
		b.custom_minimum_size.y = UiSettings.tap_h(0)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = SavedWords.slot_line(info)
		b.set_meta("skin_on", UiSkin.screen_active(b) and n == app.slot)
		row.add_child(b)
		if info["valid"]:
			var go := Kit.button(SavedWords.text("continue"), _continue.bind(n), Vector2(110, 0))
			go.name = "Continue_%d" % n
			go.custom_minimum_size.y = UiSettings.tap_h(0)
			row.add_child(go)
		if info["exists"]:
			var away := Control.new()   # (Delete stands off from the rest)
			away.custom_minimum_size.x = 16.0
			row.add_child(away)
			row.add_child(_delete_button(n))
		if info["valid"]:
			var more := Kit.label("%s %s" % [SavedWords.state_line(info), SavedWords.played_line(info)], 13, Kit.dim())
			more.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			slot_box.add_child(more)
	if deleted["exists"]:
		var kept := HBoxContainer.new()
		kept.add_theme_constant_override("separation", 8)
		slot_box.add_child(kept)
		var kl := Kit.label(SavedWords.text("kept_about" if deleted["valid"] else "kept_damaged", SavedWords.vals(deleted)), 14, Kit.TEXT)
		kl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		kl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		kept.add_child(kl)
		var back_b := Kit.button(SavedWords.text("undo" if app.just_deleted else "restore"), _undo_delete, Vector2(0, 0))
		back_b.name = "RestoreDeleted"
		back_b.custom_minimum_size.y = UiSettings.tap_h(0)
		kept.add_child(back_b)
	slot_box.add_child(HSeparator.new())
	var acts := HBoxContainer.new()
	acts.add_theme_constant_override("separation", 8)
	slot_box.add_child(acts)
	var here := _info(app.slot)
	var no_export := GameSaves.why_no_export(app.slot)     # an iron-man house: no backups out, nothing restored over it
	var no_restore := GameSaves.why_no_restore(app.slot) if no_export != "" else ""   # (the same houses: the files are not read again for a plain one)
	var copy := Kit.button("Copy backup", _copy_backup, Vector2(0, 0))
	copy.custom_minimum_size.y = UiSettings.tap_h(0)
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.disabled = not here["valid"] or no_export != ""
	acts.add_child(copy)
	var restore := Kit.button("Restore backup", func(): _ask_if_full(_restore_backup, "Restore the backup over this slot's house?"), Vector2(0, 0))
	restore.custom_minimum_size.y = UiSettings.tap_h(0)
	restore.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	restore.disabled = no_restore != ""
	acts.add_child(restore)
	var files := HBoxContainer.new()
	files.add_theme_constant_override("separation", 8)
	slot_box.add_child(files)
	var export := Kit.button("Export to file", _export_file, Vector2(0, 0))
	export.custom_minimum_size.y = UiSettings.tap_h(0)
	export.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	export.disabled = not here["valid"] or no_export != ""
	files.add_child(export)
	var import := Kit.button("Import from file", func(): _ask_if_full(_import_file, "Import the file over this slot's house?"), Vector2(0, 0))
	import.custom_minimum_size.y = UiSettings.tap_h(0)
	import.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	import.disabled = no_restore != ""
	files.add_child(import)
	confirm_row = HBoxContainer.new()
	confirm_row.add_theme_constant_override("separation", 8)
	confirm_row.visible = false
	slot_box.add_child(confirm_row)
	slot_note = Kit.label("", 14, Kit.dim())
	slot_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	slot_box.add_child(slot_note)
	if SaveCopies.on():
		slot_note.text = SaveCopies.line()
	if no_export != "":   # the reason the backup buttons are shut, as text
		slot_note.text = "%s %s" % [no_export, no_restore]
	where_label.text = SavedWords.text("new_goes", {"slot": _first_empty()}) if _first_empty() > 0 else SavedWords.text("new_full")


func _pick(n: int) -> void:
	app.use_slot(n)
	_read_saves()
	_build_slots()


func _say(text: String) -> void:
	slot_note.text = text


## Runs `act` at once when the picked slot is empty; otherwise shows "question" with Yes and No first.
func _ask_if_full(act: Callable, question: String) -> void:
	if not GameSaves.peek(app.slot)["exists"]:
		act.call()
		return
	_pending = act
	Kit.clear(confirm_row)
	var q := Kit.label(question, 14, Kit.bad())
	q.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	q.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	confirm_row.add_child(q)
	var yes := Kit.button("Yes", _confirmed, Vector2(0, 0))
	yes.custom_minimum_size.y = UiSettings.tap_h(0)
	confirm_row.add_child(yes)
	var no := Kit.button("No", func(): confirm_row.visible = false, Vector2(0, 0))
	no.custom_minimum_size.y = UiSettings.tap_h(0)
	confirm_row.add_child(no)
	confirm_row.visible = true
	_show_confirm.call_deferred()


## The question is at the foot of the page: on a short or large-text screen the key that raised it is far above, so scroll to it.
func _show_confirm() -> void:
	if scroll != null and is_instance_valid(confirm_row) and confirm_row.is_visible_in_tree():
		await get_tree().process_frame   # (after the new row has been laid out)
		if scroll != null and is_instance_valid(confirm_row) and confirm_row.is_visible_in_tree():
			scroll.ensure_control_visible(confirm_row)


func _confirmed() -> void:
	var act := _pending
	_pending = Callable()
	confirm_row.visible = false
	if act.is_valid():
		act.call()


func _copy_backup() -> void:
	var text := GameSaves.export_text(app.slot)
	if text.is_empty():
		var why := GameSaves.why_no_export(app.slot)
		_say(why if why != "" else "Nothing in this slot can be copied.")
		return
	Clipboard.set_text(text)
	_say("Backup copied (%d characters). Paste it into a note to keep it." % text.length())


func _export_file() -> void:
	var slot: int = app.slot
	FilePicker.save("Save the house to a file", GameSaves.file_name(slot), func(path: String):
		if path == "":
			_say("Nothing was saved.")
			return
		var r := GameSaves.export_file(slot, path)
		_say("Saved to %s." % path if r["ok"] else r["error"] + " Copy backup works too."))


func _import_file() -> void:
	FilePicker.open("Choose a save file", func(path: String):
		if path == "":
			_say("No save file was chosen. Put a .%s file in %s, or use Restore backup." % [FilePicker.EXT, FilePicker.fallback_dir()] if not FilePicker.fake and not FilePicker.native() else "No save file was chosen.")
			return
		_restore(GameSaves.import_file(path)))


func _restore_backup() -> void:
	_restore(GameSaves.import_text(Clipboard.get_text()))


## Writes a read backup or file into the picked slot, or says why it cannot.
func _restore(r: Dictionary) -> void:
	if not r["ok"]:
		_say(r["error"])
		return
	var why := GameSaves.restore_into(app.slot, r["json"])
	if why != "":
		_say(why)
		return
	_saves_changed()
	_say("Restored House %s, generation %d, into slot %d." % [r["house"], r["gen"], app.slot])


# ---------------------------------------------------------------- continue, delete, undo

func _continue(slot: int) -> void:
	app.use_slot(slot)
	var busy: bool = app.ahead != null and app.ahead.busy()   # (then it goes on by itself once the shores are made)
	app.continue_game(UiSettings.open_world_first())
	if app.current == self and not busy:   # it looked whole and was not
		notice = SavedWords.text("not_opened")
		_saves_changed()
		_say(notice)


func _delete_button(slot: int) -> Button:
	var b := Kit.button(SavedWords.text("delete"), func(): _ask_delete(slot), Vector2(90, 0))
	b.name = "Delete_%d" % slot
	b.custom_minimum_size.y = UiSettings.tap_h(0)
	return b


## Asks over the page. The focus goes back to what raised the question when the answer is the safe one.
func _ask(title: String, question: String, keep: String, yes: String, on_yes: Callable, choices: Array = []) -> Control:
	var from := get_viewport().gui_get_focus_owner()
	var a := TitleAsk.new()
	a.title = title
	a.question = question
	a.keep = keep
	a.yes = yes
	a.choices = choices
	a.on_yes = on_yes
	a.on_keep = func():
		if is_instance_valid(from) and from.is_visible_in_tree():
			from.grab_focus(UiSettings.touch())
	add_child(a)
	return a


## Delete always asks, naming what would be lost.
func _ask_delete(slot: int) -> Control:
	return _ask(SavedWords.text("delete_title"), SavedWords.lost("delete_ask", "delete_damaged", _info(slot), deleted),
		SavedWords.text("keep"), SavedWords.text("delete_yes"), _delete.bind(slot))


func _delete(slot: int) -> void:
	var was := _info(slot)
	var done := GameSaves.set_aside(slot)
	app.just_deleted = done
	notice = "" if done else SavedWords.text("not_deleted")
	_saves_changed()
	_say(SavedWords.text("deleted" if was["valid"] else "deleted_damaged", SavedWords.vals(was)) if done else notice)


## Brings the deleted game back: where it was, or into an empty slot; with every slot in use, asks whether the two change places.
func _undo_delete() -> void:
	var to := GameSaves.back_to()
	if to < 1:
		_saves_changed()
		return
	if not _info(to)["exists"]:
		_bring_back(to)
		return
	_ask(SavedWords.text("swap_title"), SavedWords.text("swap_ask", {"slot": to, "there": SavedWords.name_of(_info(to)), "back": SavedWords.name_of(deleted)}),
		SavedWords.text("swap_no"), SavedWords.text("swap_yes"), _bring_back.bind(to))


func _bring_back(to: int) -> void:
	var was := deleted
	var done := GameSaves.bring_back(to)
	app.just_deleted = false
	notice = "" if done else SavedWords.text("not_restored")
	if done:
		app.use_slot(to)
	_saves_changed()
	var vals := SavedWords.vals(was)
	vals["slot"] = to
	_say(SavedWords.text("restored" if was["valid"] else "restored_damaged", vals) if done else notice)


# ---------------------------------------------------------------- a new game

func _start() -> void:
	_find_room(_begin)


## A new house goes into the first empty slot; with every slot in use, asks which game makes room, then once more by name. The one that does
## is moved aside like a deleted one.
func _find_room(begin: Callable) -> void:
	_read_saves()
	var free := _first_empty()
	if free > 0:
		app.use_slot(free)
		begin.call()
		return
	var rows: Array = infos.map(func(i): return [int(i["slot"]), SavedWords.slot_line(i), "%s %s" % [SavedWords.state_line(i), SavedWords.played_line(i)] if i["valid"] else ""])
	_ask(SavedWords.text("replace_title"), SavedWords.text("replace_about"), "Back", SavedWords.text("replace"), func(slot: int):
		_ask(SavedWords.text("replace_title"), SavedWords.lost("replace_ask", "replace_damaged", _info(slot), deleted),
			SavedWords.text("keep"), SavedWords.text("replace_yes"), func():
				if not GameSaves.set_aside(slot):
					where_label.text = SavedWords.text("not_deleted")
					return
				app.use_slot(slot)
				begin.call()), rows)


func _begin() -> void:
	var s := seed_edit.text.strip_edges()
	var seed_value: int = int(s) if s.is_valid_int() else app.next_seed()
	app.new_game(name_edit.text.strip_edges(), class_ids[class_pick.selected], bloodline_ids[bloodline_pick.selected], seed_value, race_ids[race_pick.selected], GameSex.SEXES[sex_pick.selected], subclass_ids[subclass_pick.selected], hard_opts, UiSettings.open_world_first(), {}, creative_opts)


## Today's and this week's challenges (GameLegacyPlay, roadmap 125): the panel's Begin founds a house with the form's founder and
## the challenge's seed and rules, in a slot found as for any new game.
func _open_challenges() -> ChallengePanel:
	var p := ChallengePanel.new()
	p.on_begin = func(c: Dictionary): _find_room(func(): _begin_challenge(c))
	add_child(p)
	return p


func _begin_challenge(c: Dictionary) -> void:
	app.new_game(name_edit.text.strip_edges(), class_ids[class_pick.selected], bloodline_ids[bloodline_pick.selected], int(c["seed"]), race_ids[race_pick.selected], GameSex.SEXES[sex_pick.selected], subclass_ids[subclass_pick.selected], hard_opts, UiSettings.open_world_first(), {"challenge": c})


## The founder's hard-mode choices: a small panel over the title; the button says what is chosen.
func _open_hard() -> void:
	var p := HardModePanel.new()
	p.opts = hard_opts
	p.on_change = func(o: Dictionary):
		hard_opts = o
		_refresh()
	add_child(p)


## The founder's creative-mode switches: a small panel over the title; the button says what is chosen. Shut beside hard mode.
func _open_creative() -> Control:
	var p := CreativeModePanel.new()
	p.opts = creative_opts
	p.hard = hard_opts
	p.on_change = func(o: Dictionary):
		creative_opts = o
		_refresh()
	add_child(p)
	return p


# ---------------------------------------------------------------- the main menu

## The main menu: the card of the game played last with Continue, then New game, Saved games and the rest in two columns. What each row does
## is in data/ui/menus.json (its hint is the tooltip). Side by side on a short, wide screen (a phone on its side), so all of it shows.
func _build_menu() -> void:
	Kit.clear(menu_box)
	cont = null
	undo_button = null
	var room := UiSettings.room(self)
	var card := _card()
	var side := card != null and room.y < 600.0 and room.x >= 700.0
	menu_box.custom_minimum_size.x = minf(980.0 if side else 560.0, room.x - 48.0)
	menu_box.add_theme_constant_override("separation", 8)
	if app.just_deleted and deleted["exists"]:
		_strip(SavedWords.text("deleted" if deleted["valid"] else "deleted_damaged", SavedWords.vals(deleted)), true)
	if notice != "":
		_strip(notice, false)
	var halves: BoxContainer = HBoxContainer.new() if side else VBoxContainer.new()
	halves.add_theme_constant_override("separation", 12 if side else 8)
	menu_box.add_child(halves)
	if card != null:
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		halves.add_child(card)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	halves.add_child(list)
	var rest := GridContainer.new()
	rest.columns = 2
	rest.add_theme_constant_override("h_separation", 8)
	rest.add_theme_constant_override("v_separation", 8)
	for r in MenuKit.rows("main"):
		var id := str(r["id"])
		if id == "quit" and UiSettings.is_mobile():
			continue   # phones leave an app from the system, not from a button
		if id == "continue":
			continue   # (on the card)
		var big := id in ["new", "slots"]
		var b := Kit.button(str(r["label"]), func(): _main_do(id), Vector2(0, 46 if big else 40))
		b.tooltip_text = str(r.get("hint", ""))
		b.name = "Main_" + id
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if id == "new":
			new_button = b
			b.set_meta("skin_on", cont == null and UiSkin.screen_active(b))   # the crimson plank: the one to press
		(list if big else rest).add_child(b)
	list.add_child(rest)
	if cont != null:
		cont.focus_neighbor_bottom = cont.get_path_to(new_button)   # (never Delete, which stands over it)


## The card: the game played last and Continue, or why a saved game cannot be read; null with nothing saved.
func _card() -> Control:
	var info := last_game()
	var broken: Array = infos.filter(func(i): return i["exists"] and not i["valid"])
	if info.is_empty() and broken.is_empty():
		return null
	var p := Kit.panel()
	p.name = "LastGame"
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	v.add_child(top)
	var name_l := Kit.label(SavedWords.text("house", info) if not info.is_empty() else SavedWords.text("damaged_title"), 22, Kit.ACCENT)
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_l)
	var del := _delete_button(int((info if not info.is_empty() else broken[0])["slot"]))
	del.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top.add_child(del)
	if info.is_empty():
		v.add_child(_card_line(SavedWords.text("newer" if str(broken[0]["why"]) == "newer" else "damaged", SavedWords.vals(broken[0])), Kit.bad()))
		broken.pop_front()
	else:
		v.add_child(_card_line(SavedWords.text("heir", SavedWords.vals(info)), Kit.TEXT))
		v.add_child(_card_line(SavedWords.state_line(info), Kit.TEXT))
		v.add_child(_card_line(SavedWords.played_line(info), Kit.bad() if info["restorable"] else Kit.dim()))
	for i in broken:
		v.add_child(_card_line(SavedWords.text("damaged_too", SavedWords.vals(i)), Kit.bad()))
	if not info.is_empty():
		var gap := Control.new()   # (room for the ring round Continue)
		gap.custom_minimum_size.y = 4.0
		v.add_child(gap)
		cont = Kit.button(MenuKit.label_of("main", "continue"), func(): _main_do("continue"), Vector2(0, 56))
		cont.name = "Main_continue"
		cont.tooltip_text = MenuKit.hint_of("main", "continue")
		cont.add_theme_font_size_override("font_size", 20)
		cont.set_meta("skin_on", UiSkin.screen_active(cont))   # the crimson plank: the one to press
		v.add_child(cont)
	return p


func _card_line(words: String, color: Color) -> Label:
	var l := Kit.label(words, 15, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


## A line over the menu, with Undo beside it when it tells of a deleted game.
func _strip(words: String, undo: bool) -> void:
	var p := Kit.panel()
	menu_box.add_child(p)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	p.add_child(row)
	var l := _card_line(words, Kit.TEXT if undo else Kit.bad())
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)
	if undo:
		undo_button = Kit.button(SavedWords.text("undo"), _undo_delete, Vector2(110, 40))
		undo_button.name = "Undo"
		row.add_child(undo_button)


## What Enter and the pad's A press on the main menu before anything is moved to: Undo while a game has just been deleted, else Continue,
## else New game. null on the other pages (their first button).
func focus_first() -> Control:
	if page != "menu":
		return null
	if undo_button != null:
		return undo_button
	return cont if cont != null else new_button


## Puts the focus there, unless something is open over the title. Its ring is not shown on a touch screen, where nothing but a pad or a
## keyboard would use it.
func _take_focus() -> void:
	var b := focus_first()
	if b == null or not is_inside_tree() or get_children().any(func(c): return c.has_meta("modal") and not c.is_queued_for_deletion()):
		return
	b.set_meta("focus_ready", true)   # (PadFocus: the first press uses it instead of only showing where it is)
	b.grab_focus(UiSettings.touch())


func _main_do(id: String) -> void:
	match id:
		"continue":
			_continue(int(last_game()["slot"]))
		"new":
			_show_page("new")
		"slots":
			_show_page("slots")
		"options":
			app.open_menu()
		"controls":
			app.open_controls()
		"lessons":
			var lp: Control = load("res://ui/play/lesson_panel.gd").new()
			add_child(lp)
		"about":
			add_child(AboutPanel.new())
		"mods":
			var mp := ModsPanel.new()
			mp.app = app
			add_child(mp)
		"quit":
			get_tree().quit()


## Shows one page of the title: the main menu, the founding form or the saved games. The page is the screen's title.
func _show_page(id: String) -> void:
	page = id
	var titles: Dictionary = MenuKit.data()["main"]["titles"]
	title_label.text = GameProduct.title() if id == "menu" else str(titles.get(id, titles["menu"]))
	sub_label.visible = id == "menu"
	menu_box.visible = id == "menu"
	new_box.visible = id != "menu"
	form_panel.visible = id == "new"
	begin_row.visible = id == "new"
	where_label.visible = id == "new"
	slots_panel.visible = id == "slots"
	if app != null and app.has_method("look_ahead"):
		app.look_ahead(id == "new")   # (the world that comes next is worked out meanwhile)
	if app != null and app.pad != null and app.pad.on:
		app.pad.refocus.call_deferred()
	elif id == "menu":
		_take_focus()


## Back steps from the form or the slots to the main menu (Escape, the pad's B, Android's back); on the main menu it does nothing.
func back() -> bool:
	if page == "menu" or app._top_closable(self) != null:   # (what is open over the page closes first)
		return false
	_show_page("menu")
	return true
