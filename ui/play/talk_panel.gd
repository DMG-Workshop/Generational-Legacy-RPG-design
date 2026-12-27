## A short conversation with a villager of the open world: what they said, and the few things the heir may ask (GameTalk.choices_of;
## the answers are GameTalk.reply). The screen only draws; the words and the rumours come from GameTalk. The world waits while it is open.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const QuestSign := preload("res://ui/play/quest_sign.gd")

var dynasty: GameDynasty
var who: Dictionary = {}
var first := ""                 # what they said when the heir used them
var on_say: Callable = Callable()   # called with each line, for the map's status line
var on_done: Callable = Callable()   # called when a choice did something to be kept (GameFamilyHome)
var key := ""                   # the words of `first` to show in bold, and where in it they stand (somebody with a quest: GameNpcQuests)
var key_at := -1
var on_wares: Callable = Callable()   # opens the shop of a keeper who spoke of a quest first
var on_later: Callable = Callable()   # called when the heir puts a quest off
var body: VBoxContainer
var _said: Label
var _rich: RichTextLabel       # the same words where some are bold: shown in place of _said then
var _told: Array = []           # what else the last answer came to
var _sure := false              # the heir has said once that they give a quest up
var _asked := {}


func _ready() -> void:
	var scroll := ScrollContainer.new()   # (a small window with large words scrolls to the last of the choices)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	Kit.overlay(self, str(who.get("job", ""))).add_child(scroll)
	body = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	scroll.add_child(body)
	_said = Kit.label("", 17)
	_said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_said)
	_rich = QuestSign.label(17)
	body.add_child(_rich)
	_say(first, key, key_at)
	_rebuild()


func _say(text: String, bold: String = "", at: int = -1) -> void:
	_said.text = text
	_said.visible = bold == ""
	_rich.text = QuestSign.bb(text, bold, at)
	_rich.visible = bold != ""


func _line(text: String, size: int, color: Color, nm: String) -> void:
	var l := Kit.label(text, size, color)
	l.name = nm
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.set_meta("choice", true)
	body.add_child(l)


func _choice(label: String, act: Callable) -> void:
	var b := Kit.button(label, act, Vector2(0, 44))
	b.set_meta("choice", true)
	body.add_child(b)


## What somebody's quest is about, and the heir's answers to it. True while they offer one, which "Not now" puts off.
func _quest() -> bool:
	for t in _told:
		_line(str(t), 14, Kit.good(), "Told")
	for l in GameNpcQuests.lines(dynasty, who):
		_line(str(l["text"]), 16 if l["tone"] == "said" else 14, {"pay": Kit.good(), "note": Kit.bad()}.get(l["tone"], Kit.TEXT), "Quest")
	for c in GameNpcQuests.choices(dynasty, who, _sure):
		var id := str(c["id"])
		_choice(str(c["label"]), func(): _ask(id))
	if GameNpcQuests.standing(dynasty, str(who.get("id", ""))).get("stage", "") != GameNpcQuests.OFFER:
		return false
	_choice(GameNpcQuests.choice("quest_later"), func():
		if on_later.is_valid():
			on_later.call()
		queue_free())
	return true


func _rebuild() -> void:
	for c in body.get_children():
		if c.has_meta("choice"):
			body.remove_child(c)
			c.queue_free()
	var offers := _quest()
	for line in GameTownMemory.person_lines(dynasty, who):   # what they remember of the family's deeds, in a few words
		var l := Kit.label(str(line), 14, Kit.dim())
		l.name = "Memory"
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.set_meta("choice", true)
		body.add_child(l)
	for c in GameTalk.choices_of(who) + GameTownMemory.talk_choices(dynasty, who) + GameUndeadWelcome.talk_choices(dynasty, who) + GameFamilyHome.choices(dynasty, who):   # a gate guard may take the toll for the dead
		var id := str(c["id"])
		if _asked.has(id):
			continue
		var b := Kit.button(str(c["label"]), func(): _ask(id), Vector2(0, 44))
		b.set_meta("choice", true)
		body.add_child(b)
	if on_wares.is_valid():
		_choice(GameNpcQuests.choice("quest_wares"), func():
			queue_free()
			on_wares.call())
	if not offers:   # ("Not now" is the way out of an offer)
		_choice(GameTalk.text("choice.bye"), func(): queue_free())


func _ask(id: String) -> void:
	_asked[id] = true
	_told = []
	_sure = id == "quest_drop"
	if id.begins_with("quest_"):
		_answer(GameNpcQuests.reply(dynasty, who, id))
		return
	var r := GameUndeadWelcome.talk_reply(dynasty, who) if id == "undead_pay" else (GameTownMemory.talk_reply(dynasty, who, id) if id.begins_with("memory_") else GameTalk.reply(dynasty, who, id, GameDay.hour(dynasty)))
	if r["ok"]:
		_say(str(r["bare"]))
		if on_say.is_valid():
			on_say.call(str(r["text"]))
	if bool(r.get("changed", false)) and on_done.is_valid():
		_asked.erase(id)   # (offered again as long as its own rules allow it)
		on_done.call()
		if dynasty.state != "life":
			return
	_rebuild()


## The answer to something said about a quest.
func _answer(r: Dictionary) -> void:
	if r["ok"]:
		_say(str(r["bare"]), str(r.get("key", "")), int(r.get("at", -1)))
		_told = r["lines"]
		if on_say.is_valid():
			on_say.call(str(r["text"]))
	if bool(r.get("changed", false)) and on_done.is_valid():
		on_done.call()
	_rebuild()
