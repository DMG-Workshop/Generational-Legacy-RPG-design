## Where a small floating thing (the Report button, the advisor's offer card) may sit without covering a control: the rects of the
## buttons that show on the screen now (cut to what their clipping parents let show) and the first of some candidate rects that
## overlaps none of them. Also whether a panel that waits for an answer is open. Rendering only: nothing is kept or computed for play.
extends RefCounted


## The on-screen rects (canvas units) of every visible button under `root`, except those under `skip` nodes.
static func button_rects(root: Node, skip: Array = []) -> Array:
	var out: Array = []
	_walk(root, skip, Rect2(), false, out)
	return out


static func _walk(n: Node, skip: Array, clip: Rect2, clipped: bool, out: Array) -> void:
	if n in skip:
		return
	if n is CanvasItem and not (n as CanvasItem).visible:
		return
	if n is Window or n is CanvasLayer:
		return   # another canvas: its own coordinates
	if n is Control:
		var c := n as Control
		if c.is_queued_for_deletion():
			return
		var r := c.get_global_rect()
		if c is BaseButton or c.has_meta("keep_clear"):
			var shown := r.intersection(clip) if clipped else r
			if shown.has_area():
				out.append(shown)
		if c.clip_contents:
			clip = r.intersection(clip) if clipped else r
			clipped = true
			if not clip.has_area():
				return
	for ch in n.get_children():
		_walk(ch, skip, clip, clipped, out)


## The index of the first candidate rect that overlaps none of `obstacles`, or -1.
static func first_free(candidates: Array, obstacles: Array) -> int:
	for i in candidates.size():
		var free := true
		for o in obstacles:
			if (candidates[i] as Rect2).intersects(o as Rect2):
				free = false
				break
		if free:
			return i
	return -1


## Whether something that waits for an answer is up under `root`: a panel marked modal, a closable panel or overlay that is not one of
## the panes that stay up (status, nearby, journal), or an open popup.
static func modal_open(root: Node, skip: Array = []) -> bool:
	for c in root.get_children():
		if c in skip or c.is_queued_for_deletion():
			continue
		if c is Window:
			if (c as Window).visible and c is Popup:
				return true
			continue
		if not (c is Control) or not (c as Control).visible:
			continue
		if c.has_meta("modal") or (c.has_meta("back_close") and not c.has_meta("pane_hud")):
			return true
		var s: Script = c.get_script()
		if s != null and (s.resource_path.ends_with("menu_panel.gd") or s.resource_path.ends_with("pause_panel.gd") or s.resource_path.ends_with("report_panel.gd")):
			return true
		if modal_open(c, skip):
			return true
	return false
