--!nonstrict
-- Birdtray unread count: the runProcessOnChange hook writes an integer to
-- ~/.local/state/noctalia/birdtray-unread; the bar shows it until it is zero.

local STATE_FILE = "/home/inti/.local/state/noctalia/birdtray-unread"

local function unreadCount()
  if not noctalia.fileExists(STATE_FILE) then
    return 0
  end
  local raw = noctalia.readFile(STATE_FILE)
  if raw == nil then
    return 0
  end
  local count = tonumber(noctalia.string.trim(tostring(raw)))
  if count == nil or count < 1 then
    return 0
  end
  return math.floor(count)
end

local function render()
  local count = unreadCount()
  barWidget.setGlyph("mail")
  barWidget.setText(count > 0 and tostring(count) or "")
end

function update()
  noctalia.setUpdateInterval(5000)
  render()
end

function onClick()
  noctalia.runAsync("birdtray --toggle-tb")
end

update()
