-- Switch to another desktop by pressing its button in Mission Control.
-- hs.spaces.gotoSpace does the same, but only looks for the buttons in the
-- Dock. macOS 27 moved them to WindowManager, so there it does nothing and
-- leaves Mission Control open (Hammerspoon 1.1.1).
local M = {}

local function child(el, id, displayID)
  for _, c in ipairs(el and el:attributeValue("AXChildren") or {}) do
    if c:attributeValue("AXIdentifier") == id
      and (not displayID or c:attributeValue("AXDisplayID") == displayID) then return c end
  end
end

-- The row of desktop buttons on a display, or nil when Mission Control is closed.
local function buttonList(displayID)
  local function root(bundle)
    local app = hs.application.applicationsForBundleID(bundle)[1]
    return app and hs.axuielement.applicationElement(app)
  end
  local display = child(root("com.apple.WindowManager"), "mc.display", displayID)   -- macOS 27
    or child(child(root("com.apple.dock"), "mc"), "mc.display", displayID)          -- earlier
  return child(child(display, "mc.spaces"), "mc.spaces.list")
end

-- Go to desktop (space ID) `target`. `sleep` must be the caller's coroutine
-- sleep. Returns true once there, or false and a reason.
function M.go(target, sleep)
  if hs.spaces.focusedSpace() == target then return true end
  local screen = hs.screen.find(hs.spaces.spaceDisplay(target) or "")
  if not screen then return false, "couldn't tell which display the desktop is on" end
  local id = screen:id()

  local function waitFor(secs, check)
    for _ = 1, math.ceil(secs / 0.1) do
      if check() then return true end
      sleep(0.1)
    end
    return check()
  end
  local function fail(why)
    if buttonList(id) then hs.spaces.toggleMissionControl() end
    return false, why
  end

  if not buttonList(id) then
    hs.spaces.toggleMissionControl()
    if not waitFor(3, function() return buttonList(id) ~= nil end) then
      return fail("Mission Control's desktop buttons weren't found")
    end
    sleep(0.4)  -- let the opening animation settle; earlier presses can be ignored
  end

  local list, spaces = buttonList(id), hs.spaces.spacesForScreen(screen) or {}
  local buttons = list and list:attributeValue("AXChildren") or {}
  local index
  for i, sp in ipairs(spaces) do if sp == target then index = i end end
  if not index or #buttons ~= #spaces then
    return fail(string.format("Mission Control shows %d desktops, expected %d", #buttons, #spaces))
  end
  buttons[index]:performAction("AXPress")
  if waitFor(3, function() return hs.spaces.activeSpaceOnScreen(screen) == target and not buttonList(id) end) then
    return true
  end
  return fail("the desktop didn't change")
end

return M
