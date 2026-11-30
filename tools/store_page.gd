## Writes docs/STORE.md from data/ui/product.json (GameProduct.store_markdown), so the store text lives in one place.
## Run: godot --headless --path . -s res://tools/store_page.gd          (rewrites the file)
##      godot --headless --path . -s res://tools/store_page.gd -- check  (exit 1 if docs/STORE.md is out of date)
extends SceneTree

const OUT := "res://docs/STORE.md"


func _init() -> void:
	var text := GameProduct.store_markdown()
	if "check" in OS.get_cmdline_user_args():
		var have := FileAccess.get_file_as_string(OUT)
		if have != text:
			print("docs/STORE.md is out of date: run tools/store_page.gd")
			quit(1)
			return
		print("docs/STORE.md is up to date")
		quit(0)
		return
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string(text)
	f.close()
	print("wrote ", OUT)
	quit(0)
