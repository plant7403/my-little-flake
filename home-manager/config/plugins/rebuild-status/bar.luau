--!nonstrict
-- nixos-rebuild-agent status: reads /run/nixos-rebuild-agent/phase (key=value).

local PHASE_FILE = "/run/nixos-rebuild-agent/phase"

local function readPhase()
	if not noctalia.fileExists(PHASE_FILE) then
		return "idle", "0", "no rebuild since boot"
	end
	local raw = noctalia.readFile(PHASE_FILE)
	if raw == nil then
		return "idle", "0", ""
	end
	local line = noctalia.string.trim(tostring(raw))
	if line == "" then
		return "idle", "0", ""
	end
	local phase = string.match(line, "phase=(%S+)") or "idle"
	local pct = string.match(line, "pct=(%S+)") or "0"
	local detail = string.match(line, "detail=(.*)$") or ""
	return phase, pct, detail
end

local function glyphFor(phase)
	if phase == "done" then
		return "circle-check"
	end
	if phase == "failed" then
		return "alert-circle"
	end
	if phase == "idle" then
		return "hammer"
	end
	return "loader-2"
end

local function colorFor(phase)
	if phase == "done" then
		return "primary"
	end
	if phase == "failed" then
		return "error"
	end
	if phase == "idle" then
		return "on_surface_variant"
	end
	return "primary"
end

local function labelFor(phase, pct)
	if phase == "idle" or phase == "done" then
		return ""
	end
	if phase == "failed" then
		return "fail"
	end
	if pct ~= "" and pct ~= "0" then
		return pct .. "%"
	end
	return phase
end

local function render()
	local phase, pct, detail = readPhase()
	barWidget.setGlyph(glyphFor(phase))
	barWidget.setGlyphColor(colorFor(phase))
	barWidget.setText(labelFor(phase, pct))
	local tip = "nixos-rebuild-agent: " .. phase
	if pct ~= "" and pct ~= "0" then
		tip = tip .. " " .. pct .. "%"
	end
	if detail ~= "" then
		tip = tip .. "\n" .. detail
	end
	barWidget.setTooltip(tip)
end

function update()
	noctalia.setUpdateInterval(5000)
	render()
end

update()
