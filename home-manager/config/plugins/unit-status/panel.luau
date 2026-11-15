--!nonstrict
-- Unit Status: render `systemctl status <unit>` in a Noctalia panel.
-- Refreshes on open and on the Refresh button; no background polling.

local unit = noctalia.getConfig("unit")
if type(unit) ~= "string" or unit == "" then
	unit = "sshd.service"
end

local state = "…"
local body = "Opening " .. unit .. "…"
local busy = false
local isOpen = false

local function stateColor()
	if state == "active" then
		return "primary"
	end
	if state == "failed" then
		return "error"
	end
	return "on_surface_variant"
end

local function render()
	if not isOpen then
		return
	end
	panel.render(ui.column({ gap = 10, padding = 14, flexGrow = 1 }, {
		ui.row({ gap = 8, align = "center" }, {
			ui.glyph({ name = "terminal-2", color = "primary" }),
			ui.label({ text = unit, fontWeight = "bold", flexGrow = 1 }),
			ui.label({ text = state, fontSize = 12, color = stateColor() }),
			ui.button({
				text = "Refresh",
				glyph = "refresh",
				variant = "ghost",
				controlSize = "sm",
				enabled = not busy,
				onClick = "onRefresh",
			}),
		}),
		ui.scroll({ flexGrow = 1, gap = 4 }, {
			ui.label({ text = body, fontSize = 12, fontFamily = "monospace" }),
		}),
		ui.label({
			text = "systemctl status " .. unit .. " --no-pager --lines=6",
			fontSize = 10,
			color = "on_surface_variant",
		}),
	}))
end

function onRefresh()
	if busy then
		return
	end
	busy = true
	body = "Refreshing " .. unit .. "…"
	render()

	noctalia.runAsync({ "systemctl", "is-active", unit }, function(res)
		local value = res.stdout or ""
		state = value:gsub("%s+$", "")
		if state == "" then
			state = "unknown"
		end
		render()
	end)

	noctalia.runAsync({ "systemctl", "status", unit, "--no-pager", "--lines=6" }, function(res)
		local out = res.stdout or ""
		if res.stderr and res.stderr ~= "" then
			out = out .. (out ~= "" and "\n" or "") .. res.stderr
		end
		body = out ~= "" and out or "(no output)"
		busy = false
		render()
	end)
end

function onOpen(_context)
	isOpen = true
	onRefresh()
end

function onClose()
	isOpen = false
	busy = false
end
