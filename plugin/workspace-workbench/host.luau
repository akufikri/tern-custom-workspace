--!strict
-- Workspace Workbench host half: Notes and Git Tracker blocks.

local ui = tern.ui

local function project_slug(root: string): string
	local name = string.match(root, "([^/]+)/*$") or root
	return string.lower(name)
end

local function kv_key(root: string, name: string): string
	return name .. ":" .. project_slug(root)
end
local STATUSES = { "backlog", "doing", "review", "done" }
local STATUS_LABEL: { [string]: string } = {
	backlog = "Backlog",
	doing = "Doing",
	review = "Review",
	done = "Done",
}
local STATUS_TONE: { [string]: string } = {
	backlog = "neutral",
	doing = "accent",
	review = "info",
	done = "success",
}
local PRIORITIES = { "low", "med", "high" }
local PRIO_LABEL: { [string]: string } = { low = "Low", med = "Med", high = "High" }
local PRIO_TONE: { [string]: string } = { low = "neutral", med = "warning", high = "error" }

local function trim(s: string?): string
	return (string.gsub(s or "", "^%s*(.-)%s*$", "%1"))
end

local function now_ms(): number
	return os.time() * 1000
end

local function fmt_time(ms: number?): string
	if not ms or ms <= 0 then
		return ""
	end
	return os.date("%m-%d %H:%M", math.floor(ms / 1000))
end

local function append_tail(s: string, text: string): string
	local len = utf8.len(s)
	if not len or len == 0 then
		return text
	end
	return s .. text
end

local function drop_last(s: string): string
	local len = utf8.len(s)
	if not len or len == 0 then
		return ""
	end
	local start = utf8.offset(s, len)
	if not start then
		return ""
	end
	return string.sub(s, 1, start - 1)
end

local function status_items(): { { id: string, label: string } }
	local out: { { id: string, label: string } } = {}
	for _, s in ipairs(STATUSES) do
		table.insert(out, { id = s, label = STATUS_LABEL[s] })
	end
	return out
end

local function priority_items(): { { id: string, label: string } }
	local out: { { id: string, label: string } } = {}
	for _, p in ipairs(PRIORITIES) do
		table.insert(out, { id = p, label = PRIO_LABEL[p] })
	end
	return out
end

-- ---------------- Notes ----------------

type Note = {
	id: string,
	title: string,
	body: string,
	status: string,
	priority: string,
	tag: string,
	updated: number,
}

type Draft = {
	id: string?,
	title: string,
	body: string,
	status: string,
	priority: string,
	tag: string,
}

type NotesState = {
	root: string,
	notes: { Note },
	view: string,
	selected: string?,
	modal: string?,
	editing: boolean,
	draft: Draft?,
	field: string?,
	seq: number,
}

local function new_draft(): Draft
	return { id = nil, title = "", body = "", status = "backlog", priority = "med", tag = "" }
end

local function load_notes(root: string): ({ Note }, string, number)
	local notes: { Note } = {}
	local raw = tern.kv.get(kv_key(root, "notes"))
	if type(raw) == "table" then
		for _, n in ipairs(raw) do
			if type(n) == "table" then
				local updated = tonumber(n.updated) or now_ms()
				if updated < 1000000000000 then
					updated = now_ms()
				end
				table.insert(notes, {
					id = tostring(n.id or now_ms()),
					title = tostring(n.title or ""),
					body = tostring(n.body or ""),
					status = tostring(n.status or "backlog"),
					priority = tostring(n.priority or "med"),
					tag = tostring(n.tag or ""),
					updated = updated,
				})
			end
		end
	end
	local view = tern.kv.get(kv_key(root, "view"))
	if view ~= "table" and view ~= "kanban" then
		view = "table"
	end
	local seq = tonumber(tern.kv.get(kv_key(root, "seq"))) or (#notes + 1)
	return notes, view, seq
end

local function persist(state: NotesState)
	local arr = {}
	for _, n in ipairs(state.notes) do
		table.insert(arr, {
			id = n.id,
			title = n.title,
			body = n.body,
			status = n.status,
			priority = n.priority,
			tag = n.tag,
			updated = n.updated,
		})
	end
	tern.kv.set(kv_key(state.root, "notes"), tern.json.array(arr))
	tern.kv.set(kv_key(state.root, "view"), state.view)
	tern.kv.set(kv_key(state.root, "seq"), state.seq)
end

local function find_note(state: NotesState, id: string?): (Note?, number?)
	if not id then
		return nil, nil
	end
	for i, n in ipairs(state.notes) do
		if n.id == id then
			return n, i
		end
	end
	return nil, nil
end

local function note_from_item(state: NotesState, item: string?): (Note?, number?)
	if not item then
		return nil, nil
	end
	local best_note, best_idx = nil, nil
	for i, n in ipairs(state.notes) do
		if item == n.id or string.sub(item, -#n.id - 1) == "." .. n.id then
			if not best_note or #n.id > #best_note.id then
				best_note, best_idx = n, i
			end
		end
	end
	return best_note, best_idx
end

local function start_new(state: NotesState)
	state.modal = nil
	state.editing = true
	state.draft = new_draft()
	state.field = "title"
end

local function start_edit(state: NotesState, id: string?)
	local n = find_note(state, id)
	if not n then
		return
	end
	state.selected = n.id
	state.modal = nil
	state.editing = true
	state.field = "title"
	state.draft = {
		id = n.id,
		title = n.title,
		body = n.body,
		status = n.status,
		priority = n.priority,
		tag = n.tag,
	}
end

local function save_note(state: NotesState, cx: BlockCx)
	local d = state.draft
	if not d then
		return
	end
	local title = trim(d.title)
	if title == "" then
		title = "Untitled"
	end
	local now = now_ms()
	if d.id then
		local n = find_note(state, d.id)
		if n then
			n.title, n.body, n.status, n.priority, n.tag, n.updated = title, d.body, d.status, d.priority, trim(d.tag), now
		end
		state.selected = d.id
	else
		state.seq += 1
		local id = "n" .. tostring(now) .. "-" .. tostring(state.seq)
		local note: Note = {
			id = id,
			title = title,
			body = d.body,
			status = d.status,
			priority = d.priority,
			tag = trim(d.tag),
			updated = now,
		}
		table.insert(state.notes, 1, note)
		state.selected = id
	end
	persist(state)
	state.modal = nil
	state.editing = false
	state.draft = nil
	state.field = nil
	cx:toast("success", d.id and "Note updated" or "Note created")
end

local function delete_note(state: NotesState, id: string?, cx: BlockCx)
	local note, idx = find_note(state, id)
	if not note or not idx then
		return
	end
	table.remove(state.notes, idx)
	if state.selected == note.id then
		state.selected = state.notes[1] and state.notes[1].id or nil
	end
	if state.modal == note.id then
		state.modal = nil
	end
	if state.editing and state.draft and state.draft.id == note.id then
		state.editing = false
		state.draft = nil
		state.field = nil
	end
	persist(state)
	cx:toast("info", "Note deleted")
end

local function notes_header(state: NotesState): Node
	local title = "Notes"
	local n = #state.notes
	local meta = ui.text({ ui.span(tostring(n) .. (n == 1 and " note" or " notes"), "muted") })

	local controls: { Node } = {}
	if not state.editing then
		table.insert(controls, ui.node("tabs", {
			key = "view",
			variant = "segmented",
			active = state.view,
			items = {
				{ id = "table", label = "Table" },
				{ id = "kanban", label = "Kanban" },
			},
		}))
		table.insert(controls, ui.button("New", {
			icon = "plus",
			variant = "primary",
			actions = { click = "new" },
			keys = { "n" },
		}))
	end

	return ui.node("row", {
		key = "header",
		role = "workspace-workbench.header",
		gap = "md",
		align = "center",
		justify = "between",
	}, {
		ui.node("row", { key = "heading", gap = "sm", align = "baseline" }, {
			ui.text({ ui.span(title, "title") }),
			meta,
		}),
		ui.node("row", { key = "controls", gap = "sm", align = "center" }, controls),
	})
end

local function note_form(state: NotesState, d: Draft): Node
	local title_input = ui.node("input", {
		key = "title",
		text = d.title,
		placeholder = "Short summary",
		role = "workspace-workbench.note-title",
		aria = "Note title",
	})
	local body_input = ui.node("editor", {
		key = "body",
		text = d.body,
		placeholder = "Write the note",
		maxLines = 8,
		variant = "field",
		role = "workspace-workbench.note-body",
		aria = "Note body",
	})
	local tag_input = ui.node("input", {
		key = "tag",
		text = d.tag,
		placeholder = "e.g. backend",
		role = "workspace-workbench.note-tag",
		aria = "Note tag",
	})

	local actions: { Node } = {
		ui.button("Save", {
			variant = "primary",
			icon = "check",
			actions = { click = "save" },
			keys = { "cmd+enter" },
		}),
		ui.button("Cancel", {
			variant = "quiet",
			actions = { click = "cancel" },
			keys = { "esc" },
		}),
	}
	if d.id then
		table.insert(actions, ui.node("spacer", { grow = 1 }))
		table.insert(actions, ui.button("Delete", {
			variant = "danger",
			icon = "trash",
			actions = { click = "delete=" .. d.id },
		}))
	else
		table.insert(actions, ui.node("spacer", { grow = 1 }))
	end

	return ui.node("card", {
		key = "form",
		head = d.id and "Edit note" or "New note",
		icon = "note",
		role = "workspace-workbench.form",
	}, {
		ui.node("field", { key = "f-title", label = "Title", required = true }, { title_input }),
		ui.node("field", { key = "f-body", label = "Body", hint = "Markdown supported" }, { body_input }),
		ui.node("row", { key = "meta-fields", gap = "lg", align = "start", wrap = true }, {
			ui.node("field", { key = "f-status", label = "Status", grow = 1, min = { w = "18ch" } }, {
				ui.node("tabs", {
					key = "form-status",
					variant = "segmented",
					active = d.status,
					items = status_items(),
				}),
			}),
			ui.node("field", { key = "f-priority", label = "Priority", grow = 1, min = { w = "18ch" } }, {
				ui.node("tabs", {
					key = "form-priority",
					variant = "segmented",
					active = d.priority,
					items = priority_items(),
				}),
			}),
			ui.node("field", { key = "f-tag", label = "Tag", grow = 1, min = { w = "18ch" } }, { tag_input }),
		}),
		ui.node("row", { key = "actions", gap = "sm", align = "center" }, actions),
	})
end

local function notes_table(state: NotesState): Node
	local cols = {
		{ id = "title", head = "Title", grow = 1, priority = 4 },
		{ id = "status", head = "Status", priority = 3 },
		{ id = "priority", head = "Priority", priority = 2 },
		{ id = "tag", head = "Tag", priority = 1 },
		{ id = "updated", head = "Updated", priority = 1 },
		{ id = "remove", head = "", priority = 4 },
	}
	local rows: { TableRow } = {}
	for _, n in ipairs(state.notes) do
		table.insert(rows, {
			id = n.id,
			cells = {
				n.title,
				{ badge = { text = STATUS_LABEL[n.status] or n.status, tone = STATUS_TONE[n.status] } },
				{ badge = { text = PRIO_LABEL[n.priority] or n.priority, tone = PRIO_TONE[n.priority] } },
				n.tag ~= "" and ("#" .. n.tag) or "",
				fmt_time(n.updated),
				{ button = { text = "", icon = "trash", act = "delete", variant = "quiet" } },
			},
			menu = { "edit", "delete" },
		})
	end
	return ui.table(cols, rows, {
		selectable = true,
		selected = state.selected,
	})
end

local function notes_board(state: NotesState): Node
	local board_cols: { Node } = {}
	for _, s in ipairs(STATUSES) do
		local cards: { Node } = {}
		local count = 0
		for _, n in ipairs(state.notes) do
			if n.status == s then
				count += 1
				local tags: { Node } = {
					ui.badge(PRIO_LABEL[n.priority] or n.priority, PRIO_TONE[n.priority] or "neutral"),
				}
				if n.tag ~= "" then
					table.insert(tags, ui.text({ ui.span("#" .. n.tag, "muted") }))
				end
				table.insert(tags, ui.node("spacer", { grow = 1 }))
				table.insert(tags, ui.button("", {
					icon = "trash",
					variant = "quiet",
					size = "sm",
					title = "Remove note",
					actions = { click = "delete=" .. n.id },
				}))
				table.insert(cards, ui.card(n.title, {
					ui.node("row", { key = "tags", gap = "sm", align = "center", wrap = true }, tags),
				}, {
					key = n.id,
					role = "workspace-workbench.note-card",
					selected = state.selected == n.id,
					actions = {
						click = "open=" .. n.id,
						dblclick = "edit=" .. n.id,
					},
				}))
			end
		end
		if count == 0 then
			table.insert(cards, ui.text({ ui.span("No notes", "muted") }))
		end
		table.insert(board_cols, ui.node("col", {
			key = "col-" .. s,
			role = "workspace-workbench.column",
			grow = 1,
			min = { w = "18ch" },
			gap = "sm",
		}, {
			ui.node("row", {
				key = "col-head-" .. s,
				role = "workspace-workbench.column-head",
				gap = "sm",
				align = "baseline",
			}, {
				ui.text({
					ui.span(STATUS_LABEL[s], "strong"),
					ui.span("  " .. tostring(count), "muted"),
				}),
			}),
			ui.node("col", {
				key = "cards-" .. s,
				role = "workspace-workbench.cards",
				gap = "sm",
				drag = "move",
				drop = "move",
			}, cards),
		}))
	end
	return ui.node("row", {
		key = "board",
		role = "workspace-workbench.board",
		gap = "md",
		align = "start",
		wrap = true,
	}, board_cols)
end

local function note_modal(sel: Note, root: string): Node
	local action_row: { Node } = {
		ui.button("Edit", {
			icon = "pen",
			actions = { click = "edit=" .. sel.id },
		}),
		ui.button("Delete", {
			icon = "trash",
			variant = "danger",
			actions = { click = "delete=" .. sel.id },
		}),
		ui.node("spacer", { grow = 1 }),
		ui.button("Close", {
			variant = "primary",
			actions = { click = "close-modal" },
			keys = { "esc" },
		}),
	}

	local body: Node
	if sel.body ~= "" then
		body = ui.md(sel.body, { cwd = root, run = false })
	else
		body = ui.text({ ui.span("No body yet", "muted") })
	end

	local tag_row: { Node } = {
		ui.badge(PRIO_LABEL[sel.priority] or sel.priority, PRIO_TONE[sel.priority] or "neutral"),
	}
	if sel.tag ~= "" then
		table.insert(tag_row, ui.badge("#" .. sel.tag, "neutral"))
	end

	return ui.node("overlay", {
		key = "note-modal",
		modal = true,
		size = "md",
		icon = "note",
		head = sel.title,
		meta = fmt_time(sel.updated),
		role = "workspace-workbench.note-modal",
		actions = { outside = "close-modal" },
	}, {
		ui.node("row", { key = "tags", gap = "sm", align = "center", wrap = true }, tag_row),
		body,
		ui.node("row", { key = "status-row", gap = "md", align = "center" }, {
			ui.text({ ui.span("Status", "muted") }),
			ui.node("tabs", {
				key = "modal-status",
				variant = "segmented",
				active = sel.status,
				items = status_items(),
			}),
		}),
		ui.node("row", { key = "modal-actions", gap = "sm", align = "center" }, action_row),
	})
end

local function notes_dock(state: NotesState): Node
	if state.editing then
		return ui.node("row", { key = "dock", gap = "md", justify = "between", align = "center" }, {
			ui.text({
				ui.span("cmd+enter", "key"),
				ui.span(" save  ", "muted"),
				ui.span("esc", "key"),
				ui.span(" cancel  ", "muted"),
				ui.span("tab", "key"),
				ui.span(" next field", "muted"),
			}),
			ui.text({ ui.span("Editing " .. (state.draft and state.draft.id and "note" or "new note"), "muted") }),
		})
	end
	if #state.notes == 0 then
		return ui.node("row", { key = "dock", gap = "md", justify = "between", align = "center" }, {
			ui.text({
				ui.span("n", "key"),
				ui.span(" new  ", "muted"),
				ui.span("t", "key"),
				ui.span(" table  ", "muted"),
				ui.span("b", "key"),
				ui.span(" kanban", "muted"),
			}),
			ui.text({ ui.span("0 notes", "muted") }),
		})
	end
	return ui.node("row", { key = "dock", gap = "md", justify = "between", align = "center" }, {
		ui.text({
			ui.span("n", "key"),
			ui.span(" new  ", "muted"),
			ui.span("e", "key"),
			ui.span(" edit  ", "muted"),
			ui.span("d", "key"),
			ui.span(" delete  ", "muted"),
			ui.span("t", "key"),
			ui.span(" table  ", "muted"),
			ui.span("b", "key"),
			ui.span(" kanban", "muted"),
		}),
		ui.text({
			ui.span(tostring(#state.notes) .. (#state.notes == 1 and " note · " or " notes · ") .. state.view, "muted"),
		}),
	})
end

local function notes_view(state: NotesState, _cx: BlockCx)
	local page_children: { Node } = { notes_header(state) }
	local dock: Node

	if state.editing then
		table.insert(page_children, note_form(state, state.draft or new_draft()))
		dock = notes_dock(state)
	elseif #state.notes == 0 then
		table.insert(page_children, ui.node("empty", {
			key = "empty",
			variant = "center",
			icon = "note",
			title = "No notes yet",
			text = "Capture decisions, follow-ups and snippets for this workspace",
		}, {
			ui.button("New note", {
				variant = "primary",
				icon = "plus",
				actions = { click = "new" },
				keys = { "n" },
			}),
		}))
		dock = notes_dock(state)
	else
		local left: Node
		if state.view == "table" then
			left = notes_table(state)
		else
			left = notes_board(state)
		end
		table.insert(page_children, left)
		dock = notes_dock(state)
	end

	local layer: Node? = nil
	local modal = find_note(state, state.modal)
	if modal and not state.editing then
		layer = ui.col({ note_modal(modal, state.root) })
	end

	return {
		main = ui.node("col", { key = "page", role = "workspace-workbench.page", gap = "lg" }, page_children),
		dock = dock,
		layer = layer,
	}
end

local function cycle_select(state: NotesState, step: number)
	if #state.notes == 0 then
		return
	end
	local idx = 0
	for i, n in ipairs(state.notes) do
		if n.id == state.selected then
			idx = i
			break
		end
	end
	if idx == 0 then
		idx = step > 0 and 1 or #state.notes
	else
		idx = ((idx - 1 + step) % #state.notes) + 1
	end
	state.selected = state.notes[idx].id
end

local notes_def: BlockDef<NotesState> = {
	init = function(cx, args, _saved)
		local root = args[1] or cx.cwd or tern.getenv("WORK_ROOT") or "."
		local notes, view, seq = load_notes(root)
		return {
			root = root,
			notes = notes,
			view = view,
			selected = notes[1] and notes[1].id or nil,
			modal = nil,
			editing = false,
			draft = nil,
			field = nil,
			seq = seq,
		}
	end,
	title = function(_state)
		return "Notes"
	end,
	view = notes_view,
	key = function(state, key, cx)
		if state.modal and not state.editing then
			if key.name == "escape" then
				state.modal = nil
				return true
			elseif key.name == "e" then
				start_edit(state, state.modal)
				return true
			elseif key.name == "d" then
				delete_note(state, state.modal, cx)
				return true
			end
			return false
		end
		if state.editing then
			if key.meta and key.name == "enter" then
				save_note(state, cx)
				return true
			elseif key.name == "escape" then
				state.editing = false
				state.draft = nil
				state.field = nil
				return true
			elseif key.name == "tab" then
				local order = { "title", "body", "tag" }
				local idx = 1
				for i, f in ipairs(order) do
					if state.field == f then
						idx = i
					end
				end
				state.field = order[(idx % #order) + 1]
				return true
			elseif key.name == "backspace" then
				local f = state.field or "title"
				if f == "title" and state.draft then
					state.draft.title = drop_last(state.draft.title)
				elseif f == "body" and state.draft then
					state.draft.body = drop_last(state.draft.body)
				elseif f == "tag" and state.draft then
					state.draft.tag = drop_last(state.draft.tag)
				end
				return true
			elseif key.name == "enter" then
				if state.field == "body" and state.draft then
					state.draft.body = append_tail(state.draft.body, "\n")
				elseif state.field == "title" then
					state.field = "body"
				elseif state.field == "tag" then
					state.field = "title"
				end
				return true
			end
			if state.draft and key.text and #key.text > 0 and not key.ctrl and not key.alt and not key.meta then
				local f = state.field
				if f == "title" then
					state.draft.title = append_tail(state.draft.title, key.text)
				elseif f == "body" then
					state.draft.body = append_tail(state.draft.body, key.text)
				elseif f == "tag" then
					state.draft.tag = append_tail(state.draft.tag, key.text)
				end
				return true
			end
			return false
		end

		if key.name == "n" then
			start_new(state)
			return true
		elseif key.name == "t" then
			state.view = "table"
			persist(state)
			return true
		elseif key.name == "b" then
			state.view = "kanban"
			persist(state)
			return true
		elseif key.name == "e" and state.selected then
			start_edit(state, state.selected)
			return true
		elseif key.name == "d" and state.selected then
			delete_note(state, state.selected, cx)
			return true
		elseif key.name == "enter" and state.selected then
			start_edit(state, state.selected)
			return true
		elseif key.name == "down" or key.name == "j" then
			cycle_select(state, 1)
			return true
		elseif key.name == "up" or key.name == "k" then
			cycle_select(state, -1)
			return true
		end
		return false
	end,
	event = function(state, ev, cx)
		if ev.ev == "focus" then
			local field = string.match(ev.id or "", "%.([%w_]+)$")
			if field == "title" or field == "body" or field == "tag" then
				state.field = field
			end
			return
		elseif ev.ev == "select" then
			local id = ev.id or ""
			if string.match(id, "%.view$") then
				if ev.item == "table" or ev.item == "kanban" then
					state.view = ev.item
					persist(state)
				end
			elseif string.match(id, "%.form%-status$") then
				if state.draft and ev.item and STATUS_LABEL[ev.item] then
					state.draft.status = ev.item
				end
			elseif string.match(id, "%.form%-priority$") then
				if state.draft and ev.item and PRIO_LABEL[ev.item] then
					state.draft.priority = ev.item
				end
			elseif string.match(id, "%.modal%-status$") then
				local n = find_note(state, state.modal)
				if n and ev.item and STATUS_LABEL[ev.item] then
					n.status = ev.item
					n.updated = now_ms()
					persist(state)
				end
			elseif ev.item then
				local n = find_note(state, ev.item)
				if n then
					state.selected = n.id
					state.modal = n.id
				end
			end
			return
		elseif ev.ev == "activate" then
			if ev.item then
				start_edit(state, ev.item)
			end
			return
		end
		if ev.ev ~= "action" then
			return
		end
		local act = ev.act
		if act == "new" then
			start_new(state)
		elseif act == "save" then
			save_note(state, cx)
		elseif act == "cancel" then
			state.editing = false
			state.draft = nil
			state.field = nil
		elseif act == "open" then
			state.selected = ev.value
			state.modal = ev.value
		elseif act == "close-modal" then
			state.modal = nil
		elseif act == "edit" then
			start_edit(state, ev.value or ev.item)
		elseif act == "delete" then
			local target = ev.value or ev.item
			if state.modal == target then
				state.modal = nil
			end
			delete_note(state, target, cx)
		elseif act == "move" then
			local status = string.match(ev.id or "", "cards%-(%w+)$")
			local note, old_idx = note_from_item(state, ev.item)
			if note and status and STATUS_LABEL[status] then
				if old_idx then
					table.remove(state.notes, old_idx)
				end
				note.status = status
				note.updated = now_ms()
				local positions: { number } = {}
				for i, item in ipairs(state.notes) do
					if item.status == status then
						table.insert(positions, i)
					end
				end
				local drop_index
				if ev.value == "before" then
					drop_index = 0
				elseif ev.value == "after" then
					drop_index = #positions
				else
					drop_index = tonumber(ev.value) or #positions
				end
				local insert_at
				if #positions == 0 then
					insert_at = #state.notes + 1
				elseif drop_index < #positions then
					insert_at = positions[drop_index + 1]
				else
					insert_at = positions[#positions] + 1
				end
				table.insert(state.notes, insert_at, note)
				state.selected = note.id
				persist(state)
			end
		end
	end,
	font = "sans",
}

tern.block.define("notes", notes_def)

-- ---------------- Git Tracker ----------------

type RepoFile = { code: string, path: string }
type Commit = { hash: string, subject: string, author: string, when: string }

type Repo = {
	name: string,
	path: string,
	branch: string,
	dirty: number,
	ahead: number,
	behind: number,
	has_upstream: boolean,
	upstream: string,
	hash: string,
	subject: string,
	author: string,
	when: string,
	remote: string,
	files: { RepoFile },
	commits: { Commit },
}

type GitState = {
	cx: BlockCx,
	root: string,
	repos: { Repo },
	loading: boolean,
	selected: string?,
	updated: number?,
	error: string?,
	timer: TimerHandle?,
}

local running: { [number]: GitState } = {}

local GIT_SCRIPT = [[
p="$1"
b=$(git -C "$p" rev-parse --abbrev-ref HEAD 2>/dev/null || true)
d=$(git -C "$p" status --porcelain 2>/dev/null)
n=$(printf '%s\n' "$d" | sed '/^$/d' | wc -l | tr -d ' ')
ab=$(git -C "$p" rev-list --left-right --count @{upstream}...HEAD 2>/dev/null || true)
up=$(git -C "$p" rev-parse --abbrev-ref --symbolic-full-name @{upstream} 2>/dev/null || true)
l=$(git -C "$p" log -1 --format='%h%x09%s%x09%an%x09%ar' 2>/dev/null || true)
r=$(git -C "$p" remote get-url origin 2>/dev/null || true)
printf '@BRANCH\t%s\n' "$b"
printf '@DIRTY\t%s\n' "$n"
printf '@AB\t%s\n' "$ab"
printf '@UPSTREAM\t%s\n' "$up"
printf '@LAST\t%s\n' "$l"
printf '@REMOTE\t%s\n' "$r"
printf '@FILES\n%s\n' "$d"
printf '@COMMITS\n'
git -C "$p" log -8 --format='%h%x09%s%x09%an%x09%ar' 2>/dev/null || true
printf '@END\n'
]]

local function split_tab(s: string): { string }
	local out: { string } = {}
	for part in string.gmatch(s .. "\t", "([^\t]*)\t") do
		table.insert(out, part)
	end
	return out
end

local function parse_git(out: string): ({ [string]: string }, { RepoFile }, { Commit })
	local info: { [string]: string } = {}
	local files: { RepoFile } = {}
	local commits: { Commit } = {}
	local mode = "head"
	for line in string.gmatch(out or "", "[^\r\n]+") do
		if line == "@FILES" then
			mode = "files"
		elseif line == "@COMMITS" then
			mode = "commits"
		elseif line == "@END" then
			mode = "end"
		elseif mode == "head" then
			local k, v = string.match(line, "^@([%u_]+)\t?(.*)$")
			if k then
				info[k] = v or ""
			end
		elseif mode == "files" then
			if #line > 0 then
				local code = trim(string.sub(line, 1, 2))
				table.insert(files, { code = code, path = string.sub(line, 4) })
			end
		elseif mode == "commits" then
			local parts = split_tab(line)
			if parts[1] and parts[1] ~= "" then
				table.insert(commits, {
					hash = parts[1],
					subject = parts[2] or "",
					author = parts[3] or "",
					when = parts[4] or "",
				})
			end
		end
	end
	return info, files, commits
end

local function git_running(pane: number): boolean
	for _, p in tern.pane.list() do
		if p.pane == pane then
			return true
		end
	end
	return false
end

local function git_retired(state: GitState): boolean
	if running[state.cx.pane] ~= state or not git_running(state.cx.pane) then
		if running[state.cx.pane] == state then
			running[state.cx.pane] = nil
		end
		if state.timer then
			state.timer:cancel()
			state.timer = nil
		end
		return true
	end
	return false
end

local git_refresh: (GitState) -> ()

local function git_schedule(state: GitState)
	if state.timer then
		state.timer:cancel()
		state.timer = nil
	end
	if git_retired(state) then
		return
	end
	state.timer = tern.timer(30000, function()
		state.timer = nil
		if git_retired(state) then
			return
		end
		git_refresh(state)
	end)
end

git_refresh = function(state: GitState)
	if git_retired(state) or state.loading then
		return
	end
	if state.timer then
		state.timer:cancel()
		state.timer = nil
	end
	state.loading = true
	state.error = nil
	state.cx:render()

	local ok_list, entries = pcall(tern.fs.list, state.root)
	if not ok_list then
		state.loading = false
		state.error = tostring(entries)
		state.cx:render()
		return
	end

	local metas: { { name: string, path: string } } = {}
	for _, name in ipairs(entries) do
		if string.sub(name, 1, 1) ~= "." then
			local path = state.root .. "/" .. name
			local ok_exists, has_git = pcall(tern.fs.exists, path .. "/.git")
			if ok_exists and has_git then
				table.insert(metas, { name = name, path = path })
			end
		end
	end

	local collected: { Repo } = {}
	local index = 0
	local function next_repo()
		if git_retired(state) then
			return
		end
		index += 1
		local meta = metas[index]
		if not meta then
			table.sort(collected, function(a, b)
				return string.lower(a.name) < string.lower(b.name)
			end)
			state.repos = collected
			state.loading = false
			state.updated = now_ms()
			state.cx:render()
			git_schedule(state)
			return
		end
		local started = pcall(tern.process.run, { "sh", "-c", GIT_SCRIPT, "sh", meta.path }, {
			timeout_ms = 8000,
			env = { GIT_OPTIONAL_LOCKS = "0" },
		}, function(result: ProcessResult)
			if git_retired(state) then
				return
			end
			local info, files, commits = parse_git(result.stdout or "")
			local ab = split_tab(info.AB or "")
			local last = split_tab(info.LAST or "")
			local repo: Repo = {
				name = meta.name,
				path = meta.path,
				branch = (info.BRANCH and info.BRANCH ~= "") and info.BRANCH or "?",
				dirty = tonumber(info.DIRTY) or 0,
				ahead = tonumber(ab[2]) or 0,
				behind = tonumber(ab[1]) or 0,
				has_upstream = #ab >= 2 and ab[1] ~= "",
				upstream = info.UPSTREAM or "",
				hash = last[1] or "",
				subject = last[2] or "",
				author = last[3] or "",
				when = last[4] or "",
				remote = info.REMOTE or "",
				files = files,
				commits = commits,
			}
			table.insert(collected, repo)
			state.cx:render()
			next_repo()
		end)
		if not started then
			next_repo()
		end
	end
	next_repo()
end

local function git_header(state: GitState): Node
	local dirty_repos = 0
	local ahead, behind = 0, 0
	for _, r in ipairs(state.repos) do
		if r.dirty > 0 then
			dirty_repos += 1
		end
		ahead += r.ahead
		behind += r.behind
	end
	local summary = tostring(#state.repos) .. " repositories · " .. tostring(dirty_repos) .. " with changes"
	if ahead > 0 or behind > 0 then
		summary = summary .. " · +" .. tostring(ahead) .. " ahead · -" .. tostring(behind) .. " behind"
	end
	local header_right: { Node } = {}
	if state.loading then
		table.insert(header_right, ui.node("spinner", { style = "dots", label = { ui.span("Scanning", "muted") } }))
	end
	table.insert(header_right, ui.button("Refresh", {
		icon = "repeat",
		actions = { click = "refresh" },
		keys = { "r" },
	}))

	return ui.node("row", {
		key = "header",
		role = "workspace-workbench.header",
		gap = "md",
		align = "center",
		justify = "between",
	}, {
		ui.node("col", { key = "heading", gap = "xs" }, {
			ui.text({ ui.span("Git Tracker", "title") }),
			ui.text({
				ui.span(state.root, "muted"),
				"  ",
				ui.span(summary, "muted"),
			}),
		}),
		ui.node("row", { key = "controls", gap = "sm", align = "center" }, header_right),
	})
end

local function git_table(state: GitState): Node
	local cols = {
		{ id = "repo", head = "Project", grow = 1, priority = 4 },
		{ id = "branch", head = "Branch", mono = true, priority = 3 },
		{ id = "status", head = "Status", priority = 3 },
		{ id = "commit", head = "Last commit", grow = 2, priority = 2 },
		{ id = "author", head = "Author", priority = 1 },
	}
	local rows: { TableRow } = {}
	for _, r in ipairs(state.repos) do
		table.insert(rows, {
			id = r.path,
			cells = {
				r.name,
				r.branch,
				{
					text = r.dirty > 0 and (tostring(r.dirty) .. " changed") or "Clean",
					dot = r.dirty > 0 and "warning" or "success",
				},
				{ ui.span(r.hash .. " ", "mono muted"), r.subject },
				r.author .. (r.when ~= "" and (" · " .. r.when) or ""),
			},
			title = r.remote ~= "" and r.remote or r.path,
		})
	end
	return ui.node("col", { key = "table-pane", gap = "sm", grow = 1 }, {
		ui.table(cols, rows, {
			selectable = true,
			selected = state.selected,
			empty = { ui.span("No repositories found", "muted") },
		}),
	})
end

local function git_detail(state: GitState, repo: Repo?): Node
	if not repo then
		return ui.node("empty", {
			key = "repo-empty",
			variant = "inline",
			icon = "folder",
			title = "No repository selected",
			text = "Pick a repository to inspect changes and commits",
		})
	end

	local kv_items: { { any } } = {
		{ ui.span("Branch", "muted"), ui.span(repo.branch, "mono") },
	}
	if repo.upstream ~= "" then
		local sync = tostring(repo.ahead) .. " ahead · " .. tostring(repo.behind) .. " behind"
		table.insert(kv_items, { ui.span("Upstream", "muted"), { ui.span(repo.upstream, "mono"), ui.span("  " .. sync, "muted") } })
	else
		table.insert(kv_items, { ui.span("Upstream", "muted"), ui.span("No upstream", "muted") })
	end
	if repo.remote ~= "" then
		table.insert(kv_items, { ui.span("Remote", "muted"), ui.span(repo.remote, "muted") })
	end
	table.insert(kv_items, { ui.span("Path", "muted"), ui.span(repo.path, "path") })

	local body_children: { Node } = {
		ui.node("row", { key = "detail-actions", gap = "sm", align = "center" }, {
			ui.button("Copy path", {
				icon = "copy",
				size = "sm",
				actions = { click = "copy-path" },
			}),
			ui.node("spacer", { grow = 1 }),
			ui.text({ ui.span(repo.dirty > 0 and (tostring(repo.dirty) .. " changed") or "Clean", repo.dirty > 0 and "warning" or "success") }),
		}),
		ui.kv(kv_items),
		ui.rule("Changes · " .. tostring(#repo.files)),
	}

	if #repo.files == 0 then
		table.insert(body_children, ui.text({ ui.span("Working tree clean", "success") }))
	else
		local change_lines: { Node } = {}
		local limit = math.min(#repo.files, 20)
		for i = 1, limit do
			local f = repo.files[i]
			table.insert(change_lines, ui.node("text", {
				key = "change-" .. tostring(i),
				role = "workspace-workbench.change-line",
				spans = {
					ui.span(f.code ~= "" and f.code or "?", "mono muted"),
					"  ",
					ui.span(f.path, "path"),
				},
			}))
		end
		if #repo.files > limit then
			table.insert(change_lines, ui.text({
				ui.span("+ " .. tostring(#repo.files - limit) .. " more files", "muted"),
			}))
		end
		table.insert(body_children, ui.node("col", {
			key = "changes",
			role = "workspace-workbench.change-list",
			gap = "xs",
		}, change_lines))
	end

	table.insert(body_children, ui.rule("Recent commits"))
	if #repo.commits == 0 then
		table.insert(body_children, ui.text({ ui.span("No commits yet", "muted") }))
	else
		local items: { Item } = {}
		for _, c in ipairs(repo.commits) do
			table.insert(items, {
				label = c.subject,
				detail = c.author .. " · " .. c.when,
				value = c.hash,
				icon = "commit",
			})
		end
		table.insert(body_children, ui.list(items))
	end

	return ui.node("card", {
		key = "repo-detail",
		head = repo.name,
		meta = repo.branch,
		icon = "folder",
		role = "workspace-workbench.repo-detail",
	}, body_children)
end

local function git_view(state: GitState, _cx: BlockCx)
	local page: { Node } = { git_header(state) }

	if state.error then
		table.insert(page, ui.node("card", {
			key = "error",
			head = "Scan failed",
			icon = "warn",
			tone = "error",
		}, {
			ui.text({ ui.span(state.error, "error") }),
		}))
	elseif #state.repos == 0 then
		table.insert(page, ui.node("empty", {
			key = "empty",
			variant = "center",
			icon = "folder",
			title = state.loading and "Scanning repositories" or "No repositories found",
			text = state.loading and "Reading git status and recent commits" or "No git worktrees directly under " .. state.root,
		}, state.loading and {} or {
			ui.button("Refresh", { icon = "repeat", actions = { click = "refresh" } }),
		}))
	else
		local selected: Repo? = nil
		for _, r in ipairs(state.repos) do
			if r.path == state.selected then
				selected = r
				break
			end
		end
		table.insert(page, ui.node("split", {
			key = "body",
			variant = "hairline",
			sizes = { 0.64, 0.36 },
			min = "26ch",
		}, {
			git_table(state),
			git_detail(state, selected),
		}))
	end

	return {
		main = ui.node("col", { key = "page", role = "workspace-workbench.page", gap = "lg" }, page),
		dock = ui.node("row", {
			key = "dock",
			gap = "md",
			justify = "between",
			align = "center",
		}, {
			ui.text({
				ui.span("r", "key"),
				ui.span(" refresh  ", "muted"),
				ui.span("up", "key"),
				ui.span("/", "muted"),
				ui.span("down", "key"),
				ui.span(" select  ", "muted"),
				ui.span("double-click", "key"),
				ui.span(" copy path", "muted"),
			}),
			ui.text({ ui.span(state.updated and ("updated " .. fmt_time(state.updated)) or "scanning", "muted") }),
		}),
	}
end

local git_def: BlockDef<GitState> = {
	init = function(cx, args, saved)
		local saved_state = type(saved) == "table" and saved or {}
		local root = args[1] or cx.cwd or tern.getenv("WORK_ROOT") or "."
		local state: GitState = {
			cx = cx,
			root = root,
			repos = {},
			loading = false,
			selected = saved_state.selected,
			updated = nil,
			error = nil,
			timer = nil,
		}
		running[cx.pane] = state
		git_refresh(state)
		return state
	end,
	title = function(_state)
		return "Git Tracker"
	end,
	view = git_view,
	key = function(state, key, cx)
		if key.name == "r" then
			git_refresh(state)
			return true
		elseif key.name == "down" or key.name == "j" then
			if #state.repos == 0 then
				return true
			end
			local idx = 0
			for i, r in ipairs(state.repos) do
				if r.path == state.selected then
					idx = i
					break
				end
			end
			idx = math.min(idx + 1, #state.repos)
			state.selected = state.repos[idx].path
			return true
		elseif key.name == "up" or key.name == "k" then
			if #state.repos == 0 then
				return true
			end
			local idx = #state.repos + 1
			for i, r in ipairs(state.repos) do
				if r.path == state.selected then
					idx = i
					break
				end
			end
			idx = math.max(idx - 1, 1)
			state.selected = state.repos[idx].path
			return true
		elseif key.name == "enter" then
			if state.selected then
				cx:copy(state.selected)
				cx:toast("success", "Path copied", state.selected)
			end
			return true
		end
		return false
	end,
	event = function(state, ev, cx)
		if ev.ev == "select" then
			if ev.item then
				state.selected = ev.item
			end
			return
		elseif ev.ev == "activate" then
			if ev.item then
				state.selected = ev.item
				cx:copy(ev.item)
				cx:toast("success", "Path copied", ev.item)
			end
			return
		end
		if ev.ev ~= "action" then
			return
		end
		if ev.act == "refresh" then
			git_refresh(state)
			return
		end
		if ev.act == "copy-path" then
			for _, r in ipairs(state.repos) do
				if r.path == state.selected then
					cx:copy(r.path)
					cx:toast("success", "Path copied", r.path)
					return
				end
			end
		end
	end,
	save = function(state)
		return { selected = state.selected }
	end,
	font = "sans",
}

tern.block.define("git", git_def)
