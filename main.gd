## Entry point: launches the playable game (ui/play/game_app.gd).
extends Node

const GameApp := preload("res://ui/play/game_app.gd")


func _ready() -> void:
	print(GameVersion.line())   # the log's first line of the game's own says which build it is
	var app := GameApp.new()
	app.boot_in_world = true   # a saved house opens in the 2D open world, not on the title
	app.stage_opening = true
	add_child(app)
