## A short conversation with a villager of the open world: what they said, and the few things the heir may ask (GameTalk.choices_of;
## the answers are GameTalk.reply). The screen only draws; the words and the rumours come from GameTalk. The world waits while it is open.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")

var dynasty: GameDynasty
var who: Dictionary = {}
var first := ""                 # what they said when the heir used them
var on_say: Callable = Callable()   # called with each line, for the map's status line
var on_done: Callable = Callable()   # called when a choice did something to be kept (GameFamilyHome)
var body: VBoxContainer
var _said: Label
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
	_said = Kit.label(first, 17)
	_said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_said)
	_rebuild()


func _rebuild() -> void:
	for c in body.get_children():
		if c.has_meta("choice"):
			body.remove_child(c)
			c.queue_free()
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
	var bye := Kit.button(GameTalk.text("choice.bye"), func(): queue_free(), Vector2(0, 44))
	bye.set_meta("choice", true)
	body.add_child(bye)


func _ask(id: String) -> void:
	_asked[id] = true
	var r := GameUndeadWelcome.talk_reply(dynasty, who) if id == "undead_pay" else (GameTownMemory.talk_reply(dynasty, who, id) if id.begins_with("memory_") else GameTalk.reply(dynasty, who, id, GameDay.hour(dynasty)))
	if r["ok"]:
		_said.text = str(r["bare"])
		if on_say.is_valid():
			on_say.call(str(r["text"]))
	if bool(r.get("changed", false)) and on_done.is_valid():
		_asked.erase(id)   # (offered again as long as its own rules allow it)
		on_done.call()
		if dynasty.state != "life":
			return
	_rebuild()
