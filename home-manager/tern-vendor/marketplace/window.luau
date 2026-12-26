--!nonstrict
-- Window half: the command that opens the marketplace block and a small
-- widget-bar entry that jumps to it.

local KIND = "marketplace.market"
local BLOCK_TITLE = "Plugin Marketplace"
local PAGE_URL = "https://github.com/theblazehen/awesome-tern"

local function open_marketplace(cx)
	for _, pane in cx.session:panes() do
		if type(pane.title) == "string" and string.sub(pane.title, 1, #BLOCK_TITLE) == BLOCK_TITLE then
			cx.layout:focus(pane.pane)
			return
		end
	end
	local pane = cx:new_block(KIND, nil, "tab")
	if pane == nil then
		cx:toast("error", "Plugin Marketplace unavailable", "Make sure the marketplace plugin is loaded on this host")
	end
end

tern.command({
	id = "open",
	title = "Open Plugin Marketplace",
	description = "Browse Awesome Tern and search, install, and manage Tern plugins",
	group = "Plugin Marketplace",
	icon = "cart",
	run = open_marketplace,
})

local function summary()
	local ok, s = pcall(tern.kv.get, "summary")
	if ok and type(s) == "table" then
		return s
	end
	return {}
end

local function summary_key(s)
	return table.concat({
		tostring(s.catalogCount or 0),
		tostring(s.installedCount or 0),
		tostring(s.updatedAt or 0),
	}, "|")
end

local last_key = ""

local function widget_view()
	local s = summary()
	local catalog_count = tonumber(s.catalogCount) or 0
	local installed_count = tonumber(s.installedCount) or 0
	local rows: { any } = {}
	if catalog_count > 0 then
		table.insert(rows, {
			id = "counts",
			label = "Catalog",
			text = catalog_count .. " entries · " .. installed_count .. " installed",
		})
	else
		table.insert(rows, {
			id = "counts",
			label = "Catalog",
			text = "Fetch the Awesome Tern catalog on first open",
		})
	end
	table.insert(rows, {
		id = "source",
		label = "Source",
		text = "Awesome Tern community catalog",
		href = PAGE_URL,
	})
	table.insert(rows, {
		id = "open",
		text = "Search, install, update, and uninstall Tern plugins",
		actions = { { id = "open", label = "Open Marketplace" } },
	})
	return {
		text = if catalog_count > 0 then "Marketplace " .. catalog_count else "Marketplace",
		icon = "cart",
		title = "Plugin Marketplace",
		command = "plugin.marketplace.open",
		card = rows,
	}
end

tern.chrome.widget("market", {
	name = "Plugin Marketplace",
	description = "Open the Awesome Tern plugin marketplace",
	icon = "cart",
	styles = { "text" },
	render = function(_pane)
		return widget_view()
	end,
})

tern.on("widget_action", function(ev, cx)
	if ev.widget == "market" and (ev.act == "open" or ev.row == "open") then
		open_marketplace(cx)
		return true
	end
	return nil
end)

local function refresh_if_changed()
	local key = summary_key(summary())
	if key ~= last_key then
		last_key = key
		tern.chrome.refresh()
	end
end

last_key = summary_key(summary())

local function tick()
	refresh_if_changed()
	tern.timer(5000, tick)
end

tern.timer(5000, tick)
tern.on("window_start", function()
	refresh_if_changed()
end)
tern.on("focus", function()
	refresh_if_changed()
end)
