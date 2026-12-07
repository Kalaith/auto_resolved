extends VBoxContainer
## PATCH as dispatcher, at the top of the ticket queue: the one ticket it
## would take next (who, what it saves, the risk band) with Delegate or I'll
## go, what PATCH and the player are each on, and what PATCH last did. History
## opens the recent updates beneath. Delegate opens the usual proposal card;
## nothing runs without approval.
signal delegate(id: int)
signal go(id: int)
signal incident_asked

const PatchBrief = preload("res://scripts/sim/patch_brief.gd")
const Catalog = preload("res://scripts/core/catalog.gd")
const BuildingView = preload("res://scripts/world/building_view.gd")

const WIDTH: float = 360.0
const HISTORY_ROWS: int = 8
## Seconds between recommendation refreshes: the queue changes slowly.
const REFRESH: float = 0.5

var ui: RefCounted
var _offer: Label
var _detail: Label
var _offer_row: HBoxContainer
var _delegate: Button
var _go: Button
var _open_incident: Button
var _handling: Label
var _yours: Label
var _last: Label
var _history_button: Button
var _history: VBoxContainer
var _offer_id: int = -1
var _wait: float = 0.0


func build(kit: RefCounted) -> void:
	ui = kit
	add_theme_constant_override("separation", 3)
	var head: HBoxContainer = ui.hbox(6)
	add_child(head)
	head.add_child(ui.label("PATCH dispatch", 14, ui.palette.accent))
	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	_history_button = _small("History", func() -> void: _toggle_history())
	head.add_child(_history_button)
	_offer = _line(14, ui.palette.text)
	add_child(_offer)
	_detail = _line(12, ui.palette.muted)
	add_child(_detail)
	_offer_row = ui.hbox(6)
	add_child(_offer_row)
	_delegate = _small("Delegate to PATCH", func() -> void: _send(true), true)
	_go = _small("I'll go", func() -> void: _send(false))
	_offer_row.add_child(_delegate)
	_offer_row.add_child(_go)
	_open_incident = _small("Open the incident", func() -> void: incident_asked.emit(), true)
	_offer_row.add_child(_open_incident)
	_handling = _line(12, ui.palette.muted)
	add_child(_handling)
	_yours = _line(12, ui.palette.muted)
	add_child(_yours)
	_last = _line(13, ui.palette.text)
	add_child(_last)
	_history = ui.vbox(2)
	_history.visible = false
	add_child(_history)


## `yours` is the ticket the player is walking to or fixing (-1 for none).
func show_office(office: RefCounted, yours: int, delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = REFRESH
		_show_offer(office, yours)
	_handling.text = PatchBrief.handling(office)
	_yours.text = "You: " + _yours_text(office, yours)
	var feed: Array[Dictionary] = office.patch_desk.feed
	_last.visible = not feed.is_empty() and not (_open_incident.visible and feed[-1].tone == "bad")
	if _last.visible:
		_last.text = _feed_text(office, feed[-1])
		_last.add_theme_color_override("font_color", _tone(str(feed[-1].tone)))
	_history_button.disabled = feed.size() < 2
	if _history.visible:
		_fill_history(feed)


func _show_offer(office: RefCounted, yours: int) -> void:
	var active: Array = office.patch_desk.active_incidents()
	_open_incident.visible = not active.is_empty()
	if not active.is_empty():
		_show_incident(active)
		return
	var best: Dictionary = PatchBrief.recommend(office, yours)
	_offer_id = -1 if best.is_empty() else int(best.ticket.id)
	_offer_row.visible = not best.is_empty()
	_delegate.visible = true
	_go.visible = true
	_detail.visible = not best.is_empty()
	if best.is_empty():
		_offer.text = "Nothing in the queue PATCH can take on." if office.helpdesk.queue.open_count() > 0 else "Queue clear."
		_offer.add_theme_color_override("font_color", ui.palette.muted)
		return
	_offer.text = str(best.title)
	_offer.add_theme_color_override("font_color", ui.palette.text)
	_detail.text = str(best.detail)


## An open incident comes first: what it cost and the way to recover.
func _show_incident(active: Array) -> void:
	var newest: RefCounted = active[active.size() - 1]
	_offer_id = -1
	_offer_row.visible = true
	_delegate.visible = false
	_go.visible = false
	_detail.visible = true
	_offer.text = PatchBrief.incident(newest) + ("  (+%d more)" % (active.size() - 1) if active.size() > 1 else "")
	_offer.add_theme_color_override("font_color", ui.palette.bad)
	_detail.text = "Recover first: the work PATCH broke still counts against you."


func _yours_text(office: RefCounted, yours: int) -> String:
	var ticket: RefCounted = office.helpdesk.queue.get_ticket(yours) if yours >= 0 else null
	if ticket == null:
		for item in office.helpdesk.queue.open_tickets():
			if item.status == "in_progress":
				ticket = item
	if ticket == null:
		return "free"
	var device: RefCounted = office.device(ticket.device_id)
	var where: String = BuildingView.floor_name(ticket.floor_index if device == null else device.floor_index)
	return "#%d %s, F%s" % [ticket.id, str(Catalog.issue(ticket.issue).label).to_lower(), where]


func _feed_text(office: RefCounted, entry: Dictionary) -> String:
	var ago: int = maxi(0, roundi(office.clock.stamp() - float(entry.at)))
	var times: String = " (x%d)" % int(entry.times) if int(entry.times) > 1 else ""
	return "%s%s  %dm ago" % [entry.text, times, ago] if ago > 0 else "%s%s  just now" % [entry.text, times]


func _fill_history(feed: Array[Dictionary]) -> void:
	var want: int = mini(feed.size() - 1, HISTORY_ROWS)
	while _history.get_child_count() < want:
		_history.add_child(_line(12, ui.palette.muted))
	for i in range(_history.get_child_count()):
		var row: Label = _history.get_child(i)
		row.visible = i < want
		if not row.visible:
			continue
		var entry: Dictionary = feed[feed.size() - 2 - i]
		var times: String = " (x%d)" % int(entry.times) if int(entry.times) > 1 else ""
		row.text = "%s %s%s" % [_stamp(float(entry.at)), entry.text, times]
		row.add_theme_color_override("font_color", _tone(str(entry.tone)).darkened(0.15))


func _toggle_history() -> void:
	_history.visible = not _history.visible
	_history_button.text = "Hide" if _history.visible else "History"


func _send(to_patch: bool) -> void:
	if _offer_id < 0:
		return
	var id: int = _offer_id
	_wait = 0.0
	if to_patch:
		delegate.emit(id)
	else:
		go.emit(id)


func _stamp(at: float) -> String:
	var minute: int = int(fposmod(at, 1440.0))
	return "%02d:%02d" % [floori(minute / 60.0), minute % 60]


func _tone(tone: String) -> Color:
	return {"good": ui.palette.good, "warn": ui.palette.warn, "bad": ui.palette.bad}.get(tone, ui.palette.muted)


func _line(size: int, colour: Color) -> Label:
	var line: Label = ui.wrapped("", size, colour)
	line.custom_minimum_size.x = WIDTH
	return line


func _small(text: String, callback: Callable, primary: bool = false) -> Button:
	var button: Button = ui.button(text, callback, primary, 12)
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0, 30)
	return button
