--!strict
-- Workspace Workbench window half: per-project Notes/Git tabs and worker status colors.

local NOTES_KIND = "workspace-workbench.notes"
local GIT_KIND = "workspace-workbench.git"
local STATUS_COLOR: { [string]: TabColor } = {
	WORKING = "blue",
	IDLE = "teal",
	FINISHED = "green",
	ERROR = "red",
}

local function home_dir(): string
	return tern.getenv("HOME") or ""
end

local function config_dir(): string
	return home_dir() .. "/.config/tern-work"
end

local function load_projects()
	local projects = {}
	local ok, raw = pcall(tern.fs.read, config_dir() .. "/projects.json")
	if not ok or not raw or raw == "" then
		return projects
	end
	local ok_decode, data = pcall(tern.json.decode, raw)
	if not ok_decode or type(data) ~= "table" or type(data.projects) ~= "table" then
		return projects
	end
	for _, p in ipairs(data.projects) do
		if type(p) == "table" and type(p.root) == "string" and p.root ~= "" then
			table.insert(projects, {
				root = p.root,
				slug = tostring(p.slug or p.name or p.root),
				label = tostring(p.name or p.slug or p.root),
			})
		end
	end
	return projects
end

local function under_root(cwd: string?, root: string): boolean
	if not cwd or cwd == "" then
		return false
	end
	if cwd == root then
		return true
	end
	return string.sub(cwd, 1, #root + 1) == root .. "/"
end

local function current_session_id(cx: WindowCx): number?
	for _, s in ipairs(cx.session:sessions()) do
		if s.current then
			return s.id
		end
	end
	return nil
end

local function current_panes(cx: WindowCx)
	local sid = current_session_id(cx)
	local tab_ids: { [number]: boolean } = {}
	for _, tab in ipairs(cx.session:tabs()) do
		if sid == nil or tab.session == sid then
			tab_ids[tab.id] = true
		end
	end
	local out = {}
	for _, pane in ipairs(cx.session:panes()) do
		if sid == nil or tab_ids[pane.tab] then
			table.insert(out, pane)
		end
	end
	return out
end

local function workspace_for(cx: WindowCx, projects)
	local best = nil
	local best_len = 0
	for _, pane in ipairs(current_panes(cx)) do
		for _, project in ipairs(projects) do
			if under_root(pane.cwd, project.root) and #project.root > best_len then
				best = project
				best_len = #project.root
			end
		end
	end
	return best
end

local function worker_status_file(slug: string): string
	return config_dir() .. "/state/" .. slug .. "/workers.json"
end

local function apply_worker_status(cx: WindowCx)
	local projects = load_projects()
	local tabs = cx.session:tabs()
	for _, project in ipairs(projects) do
		local ok, raw = pcall(tern.fs.read, worker_status_file(project.slug))
		if ok and raw and raw ~= "" then
			local ok_decode, data = pcall(tern.json.decode, raw)
			if ok_decode and type(data) == "table" then
				for _, info in pairs(data) do
					if type(info) == "table" then
						local status = tostring(info.status or "")
						local base = tostring(info.tab or "")
						local color = STATUS_COLOR[status]
						if base ~= "" and color then
							local want = base .. " · " .. status
							for _, tab in ipairs(tabs) do
								local name = tab.name or tab.title or ""
								local prefix_dot = base .. " ·"
								if name == base or string.sub(name, 1, #prefix_dot) == prefix_dot or string.sub(name, 1, #base + 1) == base .. " " then
									if name ~= want then
										pcall(function()
											cx.layout:name_tab(tab.id, want)
										end)
									end
									if tab.color ~= color then
										pcall(function()
											cx.layout:color_tab(tab.id, color)
										end)
									end
								end
							end
						end
					end
				end
			end
		end
	end
end

local function find_title(cx: WindowCx, title: string): number?
	for _, pane in ipairs(current_panes(cx)) do
		if pane.title == title then
			return pane.pane
		end
	end
	return nil
end

local function open_block(cx: WindowCx, kind: string, title: string, root: string, how: How)
	local existing = find_title(cx, title)
	if existing then
		cx.layout:focus(existing)
		return
	end
	local pane = cx:new_block(kind, { root }, how)
	if not pane then
		cx:toast("error", title .. " is not loaded on this host")
	end
end

local function ensure_workspace(cx: WindowCx)
	local projects = load_projects()
	local project = workspace_for(cx, projects)
	if not project then
		return
	end
	if not find_title(cx, "Notes") then
		cx.layout:tab({
			name = "Notes",
			cwd = project.root,
			launch = { block = NOTES_KIND, args = { project.root } },
		})
	end
	if not find_title(cx, "Git Tracker") then
		cx.layout:tab({
			name = "Git Tracker",
			cwd = project.root,
			launch = { block = GIT_KIND, args = { project.root } },
		})
	end
end

tern.command({
	id = "notes",
	title = "Open Notes",
	icon = "file",
	run = function(cx: WindowCx)
		local project = workspace_for(cx, load_projects())
		if not project then
			cx:toast("error", "No workspace session selected")
			return
		end
		open_block(cx, NOTES_KIND, "Notes", project.root, "tab")
	end,
})

tern.command({
	id = "git",
	title = "Open Git Tracker",
	icon = "merge",
	run = function(cx: WindowCx)
		local project = workspace_for(cx, load_projects())
		if not project then
			cx:toast("error", "No workspace session selected")
			return
		end
		open_block(cx, GIT_KIND, "Git Tracker", project.root, "tab")
	end,
})

local poll_started = false
local function schedule_poll(cx: WindowCx)
	tern.timer(500, function(next_cx)
		if next_cx then
			apply_worker_status(next_cx)
			ensure_workspace(next_cx)
			schedule_poll(next_cx)
		end
	end)
end

local function ensure_polling(cx: WindowCx)
	apply_worker_status(cx)
	ensure_workspace(cx)
	if poll_started then
		return
	end
	poll_started = true
	schedule_poll(cx)
end

tern.on("window_start", function(cx: WindowCx)
	ensure_polling(cx)
end)

tern.timer(150, function(cx)
	if cx then
		ensure_polling(cx)
	end
end)
