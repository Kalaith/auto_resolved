extends PanelContainer
## The compact queue under the clock: management's confidence, staff
## productivity and the open tickets, most urgent first. Tapping a ticket sends
## the player to the nearest place it can be fixed.
signal ticket_chosen(id: int)
signal patch_asked(id: int)
signal incident_asked

const Catalog = preload("res://scripts/core/catalog.gd")
const BuildingView = preload("res://scripts/world/building_view.gd")
const DispatchStrip = preload("res://scripts/ui/dispatch_strip.gd")

const ROWS: int = 6

var ui: RefCounted
## PATCH's one recommendation and latest news, above the tickets.
var dispatch: DispatchStrip
var _confidence: ProgressBar
var _confidence_text: Label
var _summary: Label
var _rows: VBoxContainer
var _more: Label
var _buttons: Array[Button] = []
var _asks: Array[Button] = []
var _ids: Array[int] = []


func build(kit: RefCounted) -> void:
	ui = kit
	add_theme_stylebox_override("panel", ui.panel_box(0.88, 10))
	custom_minimum_size = Vector2(380, 0)
	var column: VBoxContainer = ui.vbox(6)
	add_child(column)
	var top: HBoxContainer = ui.hbox(8)
	column.add_child(top)
	_confidence_text = ui.label("", 14)
	top.add_child(_confidence_text)
	_confidence = ui.meter(60.0, 100.0, 120.0)
	_confidence.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_confidence)
	dispatch = DispatchStrip.new()
	dispatch.build(ui)
	dispatch.delegate.connect(func(id: int) -> void: patch_asked.emit(id))
	dispatch.go.connect(func(id: int) -> void: ticket_chosen.emit(id))
	dispatch.incident_asked.connect(func() -> void: incident_asked.emit())
	column.add_child(dispatch)
	column.add_child(HSeparator.new())
	_summary = ui.label("", 13, ui.palette.muted)
	column.add_child(_summary)
	_rows = ui.vbox(3)
	column.add_child(_rows)
	for i in range(ROWS):
		var index: int = i
		var line: HBoxContainer = ui.hbox(3)
		_rows.add_child(line)
		var button: Button = ui.button("", func() -> void: _choose(index), false, 13)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size = Vector2(320, 34)
		button.focus_mode = Control.FOCUS_NONE
		button.clip_text = true
		line.add_child(button)
		_buttons.append(button)
		var ask: Button = ui.button("AI", func() -> void: _ask(index), false, 12)
		ask.custom_minimum_size = Vector2(38, 34)
		ask.focus_mode = Control.FOCUS_NONE
		ask.tooltip_text = "Ask PATCH about this ticket"
		line.add_child(ask)
		_asks.append(ask)
	_more = ui.label("", 12, ui.palette.muted)
	column.add_child(_more)


## `yours` is the ticket the player is fixing or walking to (-1 for none).
func show_office(office: RefCounted, yours: int = -1, delta: float = 0.0) -> void:
	dispatch.show_office(office, yours, delta)
	var metrics: RefCounted = office.metrics
	_confidence_text.text = "Confidence %d" % roundi(metrics.confidence)
	_confidence.value = metrics.confidence
	_confidence.add_theme_stylebox_override("fill", ui.box(ui.palette.level_color(metrics.confidence / 100.0), Color(0, 0, 0, 0), 4, 0))
	var tickets: Array = office.helpdesk.queue.by_urgency()
	var missing: int = _missing(office)
	var lost: String = "  (%d missing)" % missing if missing > 0 else ""
	_summary.text = "%d open%s   Staff working at %d%%" % [tickets.size(), lost, roundi(metrics.productivity * 100.0)]
	var now: float = office.clock.stamp()
	_ids.clear()
	for i in range(ROWS):
		var button: Button = _buttons[i]
		button.get_parent().visible = i < tickets.size()
		if i >= tickets.size():
			continue
		var ticket: RefCounted = tickets[i]
		_ids.append(ticket.id)
		button.text = _row_text(office, ticket, now)
		button.add_theme_color_override("font_color", _urgency_colour(ticket, now))
	_more.visible = tickets.size() > ROWS
	_more.text = "+%d more" % (tickets.size() - ROWS)


## Tickets an active incident deleted: the queue hides them, the work stays.
func _missing(office: RefCounted) -> int:
	var count: int = 0
	for item in office.patch_desk.active_incidents():
		for id in item.deleted_tickets:
			var ticket: RefCounted = office.helpdesk.queue.get_ticket(id)
			if ticket != null and ticket.status == "deleted":
				count += 1
	return count


func _row_text(office: RefCounted, ticket: RefCounted, now: float) -> String:
	var device: RefCounted = office.device(ticket.device_id)
	var where: String = BuildingView.floor_name(ticket.floor_index if device == null else device.floor_index)
	var left: float = ticket.minutes_left(now)
	var due: String = "LATE" if left < 0.0 else "due %dm" % int(left)
	var who: String = ""
	var reporter: RefCounted = office.employee(ticket.reporter)
	if reporter != null:
		who = " - " + reporter.name.get_slice(" ", 0)
	var state: String = " [fixing]" if ticket.status == "in_progress" else ""
	var effort: int = int(Catalog.issue(ticket.issue).manual.effort_minutes)
	return "#%d %s F%s%s  %s  fix %dm%s" % [ticket.id, str(Catalog.issue(ticket.issue).label), where, who, due, effort, state]


func _urgency_colour(ticket: RefCounted, now: float) -> Color:
	if ticket.is_overdue(now):
		return ui.palette.bad
	if ticket.minutes_left(now) < (ticket.deadline - ticket.created) * 0.35:
		return ui.palette.warn
	return ui.palette.text


func _choose(index: int) -> void:
	if index < _ids.size():
		ticket_chosen.emit(_ids[index])


func _ask(index: int) -> void:
	if index < _ids.size():
		patch_asked.emit(_ids[index])
