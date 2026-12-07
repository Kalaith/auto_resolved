extends RefCounted
## The short lines the dispatch strip shows beside the queue: what a PATCH
## run did ("Done - Jo back at work", "Incident - 13 tickets missing"), and the
## one ticket PATCH would take next with what it saves and risks. Reads the
## office and the desk; the desk keeps the lines in its feed.
const Catalog = preload("res://scripts/core/catalog.gd")
const Proposal = preload("res://scripts/sim/proposal.gd")
const BuildingPlan = preload("res://scripts/sim/building_plan.gd")
const PatchEffects = preload("res://scripts/sim/patch_effects.gd")


## What a clean run did, in a few words.
static func success(office: RefCounted, proposal: RefCounted, fixed: int, origin: String) -> String:
	var action: Dictionary = proposal.action()
	var prefix: String = "Auto: " if origin == "automation" else ("Repeat: " if origin == "repeat" else "")
	if proposal.scope == "ticket":
		var ticket: RefCounted = office.helpdesk.queue.get_ticket(proposal.ticket_id)
		var person: RefCounted = office.employee(ticket.reporter) if ticket != null else null
		if fixed > 0 and person != null:
			return "%sDone - %s back at work" % [prefix, _first(person)]
		return "%sDone - %s" % [prefix, str(action.label).to_lower()]
	var where: String = "" if proposal.scope == "building" else " F%s" % BuildingPlan.floor_name(proposal.floor_index)
	if not _resolves(action):
		return "%s%s%s - done" % [prefix, action.label, where]
	if fixed == 0:
		return "%s%s%s - no matching tickets" % [prefix, action.label, where]
	return "%s%s%s - %d ticket%s cleared" % [prefix, action.label, where, fixed, "" if fixed == 1 else "s"]


static func near_miss(backfire_id: String) -> String:
	return "Near miss - a guardrail stopped it trying to %s" % Catalog.say("backfire.%s.label" % backfire_id)


## What an incident cost, counted from what it touched.
static func incident(item: RefCounted) -> String:
	if not item.deleted_tickets.is_empty():
		return "Incident - %d tickets missing" % item.deleted_tickets.size()
	if not item.closed_tickets.is_empty():
		return "Incident - %d tickets closed, not fixed" % item.closed_tickets.size()
	if not item.opened_tickets.is_empty():
		return "Incident - %d new tickets" % item.opened_tickets.size()
	return "Incident - PATCH managed to %s" % Catalog.say("backfire.%s.label" % item.backfire_id)


static func recovered(office: RefCounted, item: RefCounted, recovery_label: String) -> String:
	var cost: int = roundi(office.clock.stamp() - item.created)
	return "Recovered - %s (the incident cost %dm)" % [recovery_label.to_lower(), cost]


## The one open ticket PATCH would take next: the lowest risk, then the most
## urgent, skipping what the player or PATCH is already on. Empty if none.
## {ticket, proposal, title, detail}.
static func recommend(office: RefCounted, skip_id: int) -> Dictionary:
	var best: Dictionary = {}
	var busy: Array[int] = handling_ids(office)
	for ticket in office.helpdesk.queue.by_urgency():
		if ticket.id == skip_id or ticket.status == "in_progress" or busy.has(ticket.id):
			continue
		var proposal: RefCounted = _ticket_proposal(office, ticket)
		if proposal == null:
			continue
		if best.is_empty() or proposal.shown_risk < best.proposal.shown_risk - 0.001:
			best = {"ticket": ticket, "proposal": proposal}
	if best.is_empty():
		return best
	best.title = _title(office, best.ticket, best.proposal)
	best.detail = _detail(office, best.ticket, best.proposal)
	return best


## Tickets PATCH has queued a checked run for.
static func handling_ids(office: RefCounted) -> Array[int]:
	var result: Array[int] = []
	for item in office.patch_desk.pending:
		if item.kind == "run" and int(item.proposal.ticket_id) >= 0:
			result.append(int(item.proposal.ticket_id))
	return result


## What PATCH is doing right now: checked runs waiting, automations on.
static func handling(office: RefCounted) -> String:
	var parts: Array[String] = []
	for id in handling_ids(office):
		parts.append("checking #%d" % id)
	var on: int = 0
	var paused: int = 0
	for automation in office.patch_desk.automations:
		if automation.enabled:
			on += 1
		elif automation.paused_by == "incident":
			paused += 1
	if on > 0:
		parts.append("%d automation%s on" % [on, "" if on == 1 else "s"])
	if paused > 0:
		parts.append("%d paused by an incident" % paused)
	return "PATCH: " + (", ".join(parts) if not parts.is_empty() else "waiting for work")


static func _ticket_proposal(office: RefCounted, ticket: RefCounted) -> RefCounted:
	for id in Catalog.action_ids:
		var action: Dictionary = Catalog.action(id)
		if action.kind == "one_off" and action.intents.has(ticket.issue) and office.patch.can_propose(id):
			var proposal := Proposal.new()
			proposal.action_id = id
			proposal.scope = "ticket"
			proposal.ticket_id = ticket.id
			proposal.floor_index = PatchEffects.ticket_floor(office, ticket)
			proposal.refresh(office)
			return proposal
	return null


static func _title(office: RefCounted, ticket: RefCounted, proposal: RefCounted) -> String:
	var person: RefCounted = office.employee(ticket.reporter)
	var who: String = " for " + _first(person) if person != null else ""
	return "#%d %s%s?" % [ticket.id, str(proposal.action().label), who]


## "1 person - saves a 25m fix + the trip - Low (2-6%)".
static func _detail(office: RefCounted, ticket: RefCounted, proposal: RefCounted) -> String:
	var reach: int = office.patch_desk.scope_devices(office, proposal).size()
	var people: String = "1 person" if reach <= 1 else "%d desks" % reach
	var effort: int = roundi(office.helpdesk.fix_effort(ticket))
	var trip: bool = true
	for id in office.helpdesk.fix_places(office, ticket):
		var place: RefCounted = office.device(id)
		if place != null and place.kind == "it_desk":
			trip = false
	var saves: String = "saves a %dm fix%s" % [effort, " + the trip" if trip else ""]
	return "%s - %s - %s" % [people, saves, proposal.risk_text(office)]


static func _resolves(action: Dictionary) -> bool:
	for effect in action.success:
		if effect.do == "resolve_ticket" or effect.do == "resolve_open":
			return true
	return false


static func _first(person: RefCounted) -> String:
	return str(person.name).get_slice(" ", 0)
