local _, ns = ...

-- Target Finder's window (search and the find list) and its floating button.

local module = ns.finder
local MAX_TARGETS = 5
local LIST_ROWS = 10
local SEARCH_LIMIT = 40
local ROW_HEIGHT = 20
local WIDTH = 280

local MARKERS = {
  { key = 0, name = "No marker" },
  { key = 1, name = "Star" },
  { key = 2, name = "Circle" },
  { key = 3, name = "Diamond" },
  { key = 4, name = "Triangle" },
  { key = 5, name = "Moon" },
  { key = 6, name = "Square" },
  { key = 7, name = "Cross" },
  { key = 8, name = "Skull" },
}

local function Label(parent, text, template)
  local fs = parent:CreateFontString(nil, "ARTWORK", template or "GameFontHighlight")
  fs:SetText(text)
  fs:SetJustifyH("LEFT")
  return fs
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------

local window = CreateFrame("Frame", "CrazyJackUtilsFinderWindow", UIParent, "BasicFrameTemplateWithInset")
window:SetSize(WIDTH, 627) -- room at the foot for the Targeting and Display groups
window:SetPoint("CENTER")
window:SetMovable(true)
window:SetClampedToScreen(true)
window:EnableMouse(true)
window:RegisterForDrag("LeftButton")
window:Hide()

Label(window, "Target Finder", "GameFontNormal"):SetPoint("TOP", 0, -5)
Label(window, "Type a mob's name and press Enter", "GameFontDisableSmall"):SetPoint("TOPLEFT", 16, -32)

local search = CreateFrame("EditBox", nil, window, "InputBoxTemplate")
search:SetSize(WIDTH - 40, 20)
search:SetPoint("TOPLEFT", 22, -46)
search:SetAutoFocus(false)

Label(window, "Finding", "GameFontNormal"):SetPoint("TOPLEFT", 16, -76)
local emptyNote = Label(window, "Nothing yet.", "GameFontDisable")
emptyNote:SetPoint("TOPLEFT", 16, -96)

local targetRows = {}
for i = 1, MAX_TARGETS do
  local row = CreateFrame("Frame", nil, window)
  row:SetSize(WIDTH - 32, ROW_HEIGHT)
  row:SetPoint("TOPLEFT", 16, -94 - (i - 1) * ROW_HEIGHT)
  row.text = Label(row, "")
  row.text:SetPoint("LEFT")
  row.text:SetPoint("RIGHT", -96, 0) -- room for the map, the arrows, the magnifying glass and the remove button
  row.text:SetWordWrap(false)
  -- Up and down: where the mob comes in the order the macro tries them.
  row.arrows = {}
  for index, arrow in ipairs({ { "Up", -1, -62 }, { "Down", 1, -46 } }) do
    local move = CreateFrame("Button", nil, row)
    move:SetSize(16, 16)
    move:SetPoint("RIGHT", arrow[3], 0)
    move:SetNormalTexture("Interface\\Buttons\\Arrow-" .. arrow[1] .. "-Up")
    move:SetPushedTexture("Interface\\Buttons\\Arrow-" .. arrow[1] .. "-Down")
    move:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    move:SetScript("OnClick", function() module:Move(row.name, arrow[2]) end)
    move:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine(arrow[2] < 0 and "Try this mob sooner" or "Try this mob later")
      GameTooltip:Show()
    end)
    move:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.arrows[index] = move
  end
  -- Opens the world map where this mob spawns.
  local map = CreateFrame("Button", nil, row)
  map:SetSize(16, 16)
  map:SetPoint("RIGHT", -78, 0)
  local mapIcon = map:CreateTexture(nil, "ARTWORK")
  mapIcon:SetSize(14, 14)
  mapIcon:SetPoint("CENTER")
  mapIcon:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
  mapIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92) -- trims the icon's border
  map:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
  map:SetScript("OnClick", function() module:ShowOnMap(row.name) end)
  map:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Show on the map")
    GameTooltip:AddLine("Opens the map where this mob is known to spawn. The pins are spawn points, "
      .. "not the mob itself. Click again to clear them. Needs QuestieDB.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  map:SetScript("OnLeave", function() GameTooltip:Hide() end)
  local remove = CreateFrame("Button", nil, row, "UIPanelCloseButton")
  remove:SetSize(22, 22)
  remove:SetPoint("RIGHT")
  remove:SetScript("OnClick", function() module:Remove(row.name) end)
  targetRows[i] = row
end

-- A magnifying glass beside each mob that targets just that one. Targeting needs a secure
-- button, and a window holding secure buttons couldn't be opened, closed or dragged in
-- combat. So these belong to the screen, not the window: they're laid over the rows, and
-- put away for the length of a fight.
local findButtons = {}
for i = 1, MAX_TARGETS do
  local find = CreateFrame("Button", "CrazyJackUtilsFinderRowButton" .. i, UIParent, "SecureActionButtonTemplate")
  find:SetSize(ROW_HEIGHT, ROW_HEIGHT)
  find:SetFrameStrata("DIALOG")
  find:RegisterForClicks("AnyUp", "AnyDown")
  -- Runs a macro of its own, written for this mob as the click lands.
  find:SetAttribute("type1", "macro")
  find:SetAttribute("macro", module.SOLO_MACRO_NAME)
  find:SetScript("PreClick", function(self) module:Solo(self.name) end)
  local icon = find:CreateTexture(nil, "ARTWORK")
  icon:SetSize(14, 14)
  icon:SetPoint("CENTER")
  icon:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
  find:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
  find:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Target " .. (self.name or "this mob"))
    GameTooltip:AddLine("Targets only this one, whatever else is on your list.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  find:SetScript("OnLeave", function() GameTooltip:Hide() end)
  find:Hide()
  findButtons[i] = find
end

-- Lays the magnifying glasses over their rows, or hides them. Secure buttons can't be
-- touched in combat, so this does nothing then; they come back when the fight ends.
local function PlaceFindButtons(hide)
  if InCombatLockdown() then return end
  for i, find in ipairs(findButtons) do
    local row = targetRows[i]
    local name = not hide and window:IsShown() and row.name
    local right, top = row:GetRight(), row:GetTop()
    if name and right and top then
      find.name = name
      find:ClearAllPoints()
      find:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", right - 24, top)
      find:Show()
    else
      find:Hide()
    end
  end
end

function module.OnCombat()
  PlaceFindButtons(true)
  if module.HideMenu then module.HideMenu() end
end

window:SetScript("OnDragStart", function(self)
  PlaceFindButtons(true)
  self:StartMoving()
end)
window:SetScript("OnDragStop", function(self)
  self:StopMovingOrSizing()
  PlaceFindButtons()
end)
window:SetScript("OnHide", function() PlaceFindButtons(true) end)

local overflowNote = Label(window, "", "GameFontDisableSmall")
overflowNote:SetPoint("TOPLEFT", 16, -96 - MAX_TARGETS * ROW_HEIGHT)

-- The list under the find list: your quests and recently seen mobs as sections that
-- open and close, or the search results while something is typed. Scrolls with the wheel.
local listTop = -116 - MAX_TARGETS * ROW_HEIGHT
local listTitle = Label(window, "", "GameFontNormal")
listTitle:SetPoint("TOPLEFT", 16, listTop)
local listHint = Label(window, "", "GameFontDisableSmall") -- on its own line under the title
listHint:SetPoint("TOPLEFT", 16, listTop - 16)
listHint:SetWidth(WIDTH - 32)
listHint:SetWordWrap(false)

local list = CreateFrame("Frame", nil, window)
list:SetSize(WIDTH - 32, LIST_ROWS * ROW_HEIGHT)
list:SetPoint("TOPLEFT", 16, listTop - 32)
list:EnableMouseWheel(true)

local entries, offset = {}, 0
local RefreshList

local listRows = {}
for i = 1, LIST_ROWS do
  local row = CreateFrame("Button", nil, list)
  row:SetSize(WIDTH - 32, ROW_HEIGHT)
  row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
  row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
  row.note = Label(row, "", "GameFontDisableSmall")
  row.note:SetPoint("RIGHT", -2, 0)
  row.text = Label(row, "")
  row.text:SetWordWrap(false)
  row:SetScript("OnClick", function()
    local entry = row.entry
    if entry.kind == "header" then
      if IsShiftKeyDown() and #entry.names > 0 then
        module:SetTargets(entry.names)
      else
        module.db.expanded[entry.key] = not entry.open
        RefreshList()
      end
    elseif IsShiftKeyDown() then
      module:Add(entry.name)
    elseif entry.service then
      module:FindNearest(entry.service) -- also says how far and which way
    else
      module:SetTargets({ entry.name })
      search:SetText("")
      search:ClearFocus()
    end
  end)
  -- Says what a click and a shift-click do, since one replaces the list and the other adds.
  function row.ShowTip()
    local entry = row.entry
    if not entry then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if entry.kind == "header" then
      GameTooltip:AddLine(entry.title)
      GameTooltip:AddLine("Click: " .. (entry.open and "close" or "open"), 1, 1, 1)
      if #entry.names > 0 then
        GameTooltip:AddLine("Shift-click: find all of its mobs, replacing your list", 1, 1, 1)
      end
    else
      GameTooltip:AddLine(entry.label or entry.name)
      if entry.listed then GameTooltip:AddLine("Already on your find list.", 0.6, 0.6, 0.6) end
      GameTooltip:AddLine(entry.service and "Click: find the nearest one, replacing your list"
        or "Click: find only this mob, replacing your list", 1, 1, 1)
      GameTooltip:AddLine("Shift-click: add it to your list", 1, 1, 1)
    end
    GameTooltip:Show()
  end
  row:SetScript("OnEnter", row.ShowTip)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  listRows[i] = row
end

local moreNote = Label(window, "", "GameFontDisableSmall")
moreNote:SetPoint("TOPLEFT", list, "BOTTOMLEFT", 0, -2)
local listEmpty = Label(window, "", "GameFontDisable")
listEmpty:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -2)
listEmpty:SetWidth(WIDTH - 32)

function RefreshList()
  local query = search:GetText()
  local searching = query:match("%S") ~= nil
  entries = module:Browse(query, module.db.expanded, SEARCH_LIMIT)
  offset = math.max(0, math.min(offset, #entries - LIST_ROWS))
  for i, row in ipairs(listRows) do
    local entry = entries[i + offset]
    row.entry = entry
    row:SetShown(entry ~= nil)
    if entry then
      local header = entry.kind == "header"
      row.text:ClearAllPoints()
      row.text:SetPoint("LEFT", (header and 2 or 14) + (entry.level or 0) * 12, 0)
      row.text:SetPoint("RIGHT", row.note, "LEFT", -4, 0)
      if header then
        row.text:SetText(("|cffffd100%s %s|r"):format(entry.open and "-" or "+", entry.title))
        row.note:SetText(entry.count)
      else
        local text = entry.label or entry.name
        row.text:SetText(entry.listed and "|cff888888" .. text .. "|r" or text)
        row.note:SetText(entry.listed and "finding" or entry.note or "")
      end
    end
    -- The row under the cursor may now hold something else (scrolled, opened, clicked).
    if GameTooltip:IsOwned(row) then
      if entry then row.ShowTip() else GameTooltip:Hide() end
    end
  end
  local below = #entries - offset - LIST_ROWS
  moreNote:SetText(below > 0 and ("%d more - scroll down"):format(below) or "")
  listTitle:SetText(searching and "Search results" or "Pick from")
  listHint:SetText(searching and "Click to find, shift-click to add."
    or "Click a mob. Shift-click a quest: all its mobs.") -- search results have no level

  local state = module:DatabaseState()
  local hint = "No known mob matches. Enter uses the name anyway."
  if state == "loading" then
    hint = "Loading mob names..."
  elseif not searching then
    hint = "Your quests' mobs, and mobs you see, appear here."
  elseif state == "missing" then
    hint = "No mob you've seen matches. Enter uses the name anyway.\n\nInstall the QuestieDB addon to search every mob."
  end
  listEmpty:SetText(#entries == 0 and hint or "")
end

list:SetScript("OnMouseWheel", function(_, delta)
  offset = offset - delta * 3
  RefreshList()
end)

-- The settings at the foot of the window, in headed groups: Targeting (the marker and how
-- the macro picks a mob) and Display (what's drawn outside the window). Three checkboxes in
-- one row ran past the window's edge, and a group gives later settings somewhere to go.
-- Bottom offsets, from the top of the Targeting group down to the buttons under Display:
Label(window, "Targeting", "GameFontNormal"):SetPoint("BOTTOMLEFT", 16, 128)
local MARKER_ROW = 106
local CHECK_ROWS = { targeting = 80, display = 36 }
Label(window, "Display", "GameFontNormal"):SetPoint("BOTTOMLEFT", 16, 62)

-- Within a group's row each box sits after the previous one's label, so the row fits
-- whatever width the font gives the labels.
local lastCheckLabel = {}
local function Checkbox(row, text, title, tooltip, onClick)
  local box = CreateFrame("CheckButton", nil, window, "UICheckButtonTemplate")
  box:SetSize(24, 24)
  if lastCheckLabel[row] then
    box:SetPoint("LEFT", lastCheckLabel[row], "RIGHT", 4, -1)
  else
    box:SetPoint("BOTTOMLEFT", 12, CHECK_ROWS[row])
  end
  local label = Label(box, text, "GameFontHighlightSmall")
  label:SetPoint("LEFT", box, "RIGHT", 0, 1)
  lastCheckLabel[row] = label
  box:SetScript("OnClick", function(self) onClick(self:GetChecked() and true or false) end)
  box:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(title)
    GameTooltip:AddLine(tooltip, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  box:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return box
end

local allowDead = Checkbox("targeting", "Dead mobs", "Include dead mobs",
  "The macro targets corpses too, for skinning or looting.", function(checked)
    module.db.allowDead = checked
    module:Changed()
  end)

local unmarkTagged = Checkbox("targeting", "Unmark tagged", "Unmark tagged mobs",
  "When the mob found is tagged by another player, the marker is taken back off it. "
    .. "The macro can't skip tagged mobs.", function(checked)
    module.db.unmarkTagged = checked
  end)

local showPins = Checkbox("display", "Minimap", "Spawn points on the minimap",
  "Shows where the mobs on your list are known to spawn, with the marker you picked. Needs QuestieDB.",
  function(checked)
    module.db.minimapPins = checked
    module.UpdateUI()
  end)

-- The raid marker the macro puts on the mob it finds: one icon each, the chosen one lit.
Label(window, "Mark with"):SetPoint("BOTTOMLEFT", 16, MARKER_ROW + 3)
local markerButtons = {}
for i = 0, 8 do
  local pick = CreateFrame("Button", nil, window)
  pick:SetSize(18, 18)
  pick:SetPoint("BOTTOMLEFT", 80 + (i == 0 and 0 or 6 + i * 18), MARKER_ROW)
  if i == 0 then
    pick.text = Label(pick, "-", "GameFontHighlightLarge") -- no marker
    pick.text:SetPoint("CENTER")
  else
    pick.icon = pick:CreateTexture(nil, "ARTWORK")
    pick.icon:SetAllPoints()
    pick.icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. i)
  end
  pick:SetScript("OnClick", function()
    module.db.marker = i
    module:Changed()
  end)
  pick:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(MARKERS[i + 1].name)
    GameTooltip:Show()
  end)
  pick:SetScript("OnLeave", function() GameTooltip:Hide() end)
  markerButtons[i] = pick
end

local macroButton = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
macroButton:SetSize(110, 22)
macroButton:SetPoint("BOTTOMLEFT", 14, 10)
macroButton:SetText("Pick up macro")
macroButton:SetScript("OnClick", function()
  if InCombatLockdown() then
    ns.Print("can't pick up the macro in combat")
    return
  end
  module:Sync(true)
  PickupMacro(module.MACRO_NAME)
end)
macroButton:SetScript("OnEnter", function(self)
  GameTooltip:SetOwner(self, "ANCHOR_TOP")
  GameTooltip:AddLine(module.MACRO_NAME .. " macro")
  GameTooltip:AddLine("Click, then drop it on an action bar. It always targets the mobs listed here.", 1, 1, 1, true)
  GameTooltip:Show()
end)
macroButton:SetScript("OnLeave", function() GameTooltip:Hide() end)

local clearButton = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
clearButton:SetSize(70, 22)
clearButton:SetPoint("BOTTOMRIGHT", -14, 10)
clearButton:SetText("Clear")
clearButton:SetScript("OnClick", function() module:SetTargets({}) end)

-- Sends the list to your target if it's a player, else to your party or raid.
local shareButton = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
shareButton:SetSize(60, 22)
shareButton:SetPoint("BOTTOMLEFT", 130, 10)
shareButton:SetText("Share")
shareButton:SetScript("OnClick", function() ns.Safe("share find list", module.ShareWithTarget, module) end)
shareButton:SetScript("OnEnter", function(self)
  GameTooltip:SetOwner(self, "ANCHOR_TOP")
  GameTooltip:AddLine("Share your find list")
  GameTooltip:AddLine("Sends it to your target if that's a player, otherwise to your party or raid. "
    .. "They're asked before anything changes: replace theirs or add to it. "
    .. "/tf share <player> picks someone by name.", 1, 1, 1, true)
  GameTooltip:Show()
end)
shareButton:SetScript("OnLeave", function() GameTooltip:Hide() end)

-- Asked when another player shares their find list. Nothing changes unless you accept.
StaticPopupDialogs["CRAZYJACKUTILS_FIND_SHARE"] = {
  text = "%s",
  button1 = "Replace mine",
  button2 = DECLINE,
  button3 = "Add to mine",
  OnAccept = function() ns.Safe("accept shared list", module.AcceptShare, module) end,
  OnAlt = function() ns.Safe("add shared list", module.AcceptShare, module, true) end,
  OnCancel = function() ns.Safe("decline shared list", module.DeclineShare, module) end, -- also on timeout
  timeout = 60,
  whileDead = true,
  hideOnEscape = true,
}

function module.ShowOffer(sender, names)
  StaticPopup_Show("CRAZYJACKUTILS_FIND_SHARE",
    ("%s wants to share their find list with you:\n\n%s\n\nReplace yours with it, or add them to yours?")
      :format(sender, table.concat(names, ", ")))
end

local function RefreshWindow()
  local db = module.db
  local _, used = module:MacroText()
  for i, row in ipairs(targetRows) do
    local name = db.targets[i]
    row.name = name
    row:SetShown(name ~= nil)
    if name then
      row.text:SetText(i > used and "|cff888888" .. name .. "|r" or name)
      -- Dimmed where there's nowhere to move to.
      row.arrows[1]:SetAlpha(i > 1 and 1 or 0.25)
      row.arrows[2]:SetAlpha(i < #db.targets and 1 or 0.25)
    end
  end
  emptyNote:SetShown(#db.targets == 0)
  overflowNote:SetText(used < #db.targets
    and ("Only the first %d fit in the macro."):format(used) or "")

  PlaceFindButtons()
  RefreshList()
  allowDead:SetChecked(db.allowDead)
  unmarkTagged:SetChecked(db.unmarkTagged)
  showPins:SetChecked(db.minimapPins)
  for i, pick in pairs(markerButtons) do pick:SetAlpha(i == db.marker and 1 or 0.3) end
end

window:SetScript("OnShow", function()
  module:LoadDatabase()
  RefreshWindow()
  -- The rows have no position until the window has been drawn once.
  C_Timer.After(0, function() PlaceFindButtons() end)
end)
search:SetScript("OnTextChanged", function()
  offset = 0
  RefreshWindow()
end)
search:SetScript("OnEscapePressed", search.ClearFocus)
search:SetScript("OnEnterPressed", function(self)
  local text = self:GetText()
  if text:match("%S") then
    if IsShiftKeyDown() then module:Add(text) else module:SetTargets({ text }) end
  end
  self:SetText("")
  self:ClearFocus()
end)

function module.ToggleWindow()
  window:SetShown(not window:IsShown())
end

---------------------------------------------------------------------------
-- Floating button: runs the macro, so it must be a secure button, and secure
-- buttons can't be shown, hidden or moved in combat.
---------------------------------------------------------------------------

local button = CreateFrame("Button", "CrazyJackUtilsFinderButton", UIParent,
  "SecureActionButtonTemplate,UIPanelButtonTemplate")
button:SetSize(150, 24)
button:SetPoint("CENTER", 0, -160)
button:SetMovable(true)
button:SetClampedToScreen(true)
button:RegisterForDrag("LeftButton")
-- Both, so it works whichever way "cast on key down" is set.
button:RegisterForClicks("AnyUp", "AnyDown")
button:SetAttribute("type1", "macro")
button:SetAttribute("macro", module.MACRO_NAME)
-- Not an action the game knows, so a shift-click targets nothing and PostClick opens the menu.
button:SetAttribute("shift-type1", "helper")
button:Hide()

-- The shift-click menu: find the nearest vendor, trainer and so on, and target it in the
-- same click. Only a secure button can target, so this is a panel of them and not one of
-- the game's menus. Each one finds its service as the click lands (which rewrites the
-- macro) and then runs the macro.
local MENU_ROW, MENU_COLUMN = 18, 124
local helperMenu = CreateFrame("Frame", "CrazyJackUtilsFinderMenu", UIParent)
helperMenu:SetFrameStrata("DIALOG")
helperMenu:SetClampedToScreen(true)
helperMenu:Hide()
local menuBack = helperMenu:CreateTexture(nil, "BACKGROUND")
menuBack:SetAllPoints()
menuBack:SetColorTexture(0, 0, 0, 0.9)

-- Behind the menu, covering the screen: a click anywhere else closes it.
local menuCatcher = CreateFrame("Button", nil, UIParent)
menuCatcher:SetAllPoints()
menuCatcher:SetFrameStrata("HIGH")
menuCatcher:RegisterForClicks("AnyUp")
menuCatcher:Hide()

local function HideHelperMenu()
  menuCatcher:Hide()
  if not InCombatLockdown() then helperMenu:Hide() end -- it holds secure buttons
end
menuCatcher:SetScript("OnClick", HideHelperMenu)

-- One column per service group, left to right, each headed by its title.
local MENU_GROUPS = {
  { "service", "Find the nearest" },
  { "vendor", "Vendor type" },
  { "profession", "Profession trainer" },
}

do
  local counts, columns = {}, {} -- rows so far in each group's column, and its column number
  for i, group in ipairs(MENU_GROUPS) do
    counts[group[1]], columns[group[1]] = 0, i - 1
    local title = Label(helperMenu, group[2], "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", 8 + (i - 1) * MENU_COLUMN, -8)
  end
  for _, service in ipairs(module.SERVICES) do
    local row = counts[service.group] + 1
    counts[service.group] = row
    local pick = CreateFrame("Button", nil, helperMenu, "SecureActionButtonTemplate")
    pick:SetSize(MENU_COLUMN - 8, MENU_ROW)
    pick:SetPoint("TOPLEFT", 6 + columns[service.group] * MENU_COLUMN, -8 - row * MENU_ROW)
    pick:RegisterForClicks("AnyUp", "AnyDown")
    pick:SetAttribute("type1", "macro")
    pick:SetAttribute("macro", module.MACRO_NAME)
    pick:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    Label(pick, service.name):SetPoint("LEFT", 4, 0)
    -- On the way down, so the macro is ready whichever half of the click the game acts on.
    pick:SetScript("PreClick", function(_, _, down)
      if down then module:FindNearest(service.key) end
    end)
    pick:SetScript("PostClick", function(_, _, down)
      if not down then HideHelperMenu() end
    end)
  end
  local tallest = 0
  for _, rows in pairs(counts) do tallest = math.max(tallest, rows) end
  helperMenu:SetSize(MENU_COLUMN * #MENU_GROUPS + 8, 16 + (tallest + 1) * MENU_ROW)
end

-- In combat the panel can't be shown, so there it's one of the game's menus: it finds
-- the service but can't target it for you.
local function ShowPlainMenu(owner)
  if not (MenuUtil and MenuUtil.CreateContextMenu) then
    module.ToggleWindow()
    return
  end
  MenuUtil.CreateContextMenu(owner, function(_, root)
    root:CreateTitle("Find the nearest")
    local submenus = {} -- [group] = its submenu, made when its first service comes up
    for _, service in ipairs(module.SERVICES) do
      local function find() module:FindNearest(service.key) end
      if service.group == "service" then
        root:CreateButton(service.name, find)
      else
        local group = service.group
        if not submenus[group] then
          submenus[group] = root:CreateButton(group == "vendor" and "Vendor type" or "Profession trainer")
        end
        submenus[group]:CreateButton(service.name, find)
      end
    end
  end)
end

module.HideMenu = HideHelperMenu

local function ShowHelperMenu(owner)
  if InCombatLockdown() then
    ShowPlainMenu(owner)
    return
  end
  if helperMenu:IsShown() then
    HideHelperMenu()
    return
  end
  module:LoadDatabase() -- so the NPC list is ready by the time you pick
  helperMenu:ClearAllPoints()
  helperMenu:SetPoint("BOTTOMLEFT", owner, "TOPLEFT", 0, 4)
  menuCatcher:Show()
  helperMenu:Show()
end

button:SetScript("PostClick", function(self, mouseButton, down)
  if down then return end
  if mouseButton == "RightButton" then
    module.ToggleWindow()
  elseif mouseButton == "LeftButton" and IsShiftKeyDown() then
    ShowHelperMenu(self)
  elseif mouseButton == "LeftButton" and #module.db.targets == 0
    and (GetMacroIndexByName(module.MACRO_NAME) or 0) == 0 then
    -- Nothing to find and no macro yet. (An existing macro opens the window itself.)
    module.ToggleWindow()
  end
end)
button:SetScript("OnDragStart", function(self)
  if IsShiftKeyDown() and not InCombatLockdown() then self:StartMoving() end
end)
button:SetScript("OnDragStop", function(self)
  self:StopMovingOrSizing()
  local point, _, relativePoint, x, y = self:GetPoint()
  module.db.buttonPoint = { point, relativePoint, x, y }
end)
button:SetScript("OnEnter", function(self)
  GameTooltip:SetOwner(self, "ANCHOR_TOP")
  GameTooltip:AddLine("Target Finder")
  local targets = module.db.targets
  for _, name in ipairs(targets) do GameTooltip:AddLine(name, 1, 1, 1) end
  if #targets == 0 then GameTooltip:AddLine("Nothing to find yet.", 1, 1, 1) end
  GameTooltip:AddLine(#targets > 0 and "Click: target  Right-click: edit" or "Click: pick a mob", 0.6, 0.6, 0.6)
  GameTooltip:AddLine("Shift-click: nearest vendor, trainer...  Shift-drag: move", 0.6, 0.6, 0.6)
  GameTooltip:Show()
end)
button:SetScript("OnLeave", function() GameTooltip:Hide() end)

---------------------------------------------------------------------------
-- Target frame: a Find button on it, and entries in its right-click menu.
---------------------------------------------------------------------------

local targetButton
if TargetFrame then
  -- A child of the target frame, so it comes and goes with it, and disappears if a
  -- unit frame addon hides Blizzard's.
  targetButton = CreateFrame("Button", "CrazyJackUtilsFinderTargetButton", TargetFrame, "UIPanelButtonTemplate")
  targetButton:SetSize(64, 20)
  targetButton:SetPoint("BOTTOMLEFT", TargetFrame, "TOPLEFT", 24, -14)
  targetButton:Hide()
  targetButton:SetScript("OnClick", function() module:UseUnit("target", IsShiftKeyDown()) end)
  targetButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Target Finder")
    GameTooltip:AddLine("Click: find only this mob", 1, 1, 1)
    GameTooltip:AddLine("Shift-click: add it to your find list", 1, 1, 1)
    GameTooltip:Show()
  end)
  targetButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function UpdateTargetButton()
  if not targetButton then return end
  local show = module.active and module.db.targetButton and module:CanFind("target")
  targetButton:SetShown(show)
  if show then
    local onList = module:TooltipText(UnitName("target")) ~= nil
    targetButton:SetText(onList and "Finding" or "Find")
    targetButton:SetEnabled(not onList)
  end
end

if Menu and Menu.ModifyMenu then
  Menu.ModifyMenu("MENU_UNIT_TARGET", function(_, root)
    ns.Safe("finder target menu", function()
      if not (module.active and module.db.targetMenu and module:CanFind("target")) then return end
      root:CreateDivider()
      root:CreateTitle("CrazyJackUtils")
      root:CreateButton("Find this mob", function() module:UseUnit("target") end)
      root:CreateButton("Add to find list", function() module:UseUnit("target", true) end)
    end)
  end)
end

---------------------------------------------------------------------------
-- Mob tooltips: a line on mobs that are on the find list. Only ever adds a line,
-- so it sits alongside whatever other addons add.
---------------------------------------------------------------------------

local function AddTooltipLine(tooltip)
  if tooltip ~= GameTooltip or not module.active or not module.db.tooltip then return end
  local text = module:TooltipText(UnitName("mouseover"))
  if text then tooltip:AddLine(text, 0.2, 0.8, 1) end
end

-- Other addons share this hook, and in instances the game withholds unit names. Whatever
-- goes wrong here is skipped, never raised into the tooltip.
local function OnUnitTooltip(tooltip)
  ns.Safe("finder tooltip", AddTooltipLine, tooltip)
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
  TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, OnUnitTooltip)
else
  GameTooltip:HookScript("OnTooltipSetUnit", OnUnitTooltip) -- older clients
end

---------------------------------------------------------------------------
-- Minimap pins: where the mobs on the find list are known to spawn, drawn with the raid
-- marker the macro uses. Addons can't see where a mob actually is.
---------------------------------------------------------------------------

local MAX_PINS = 30
local PIN_INTERVAL = 0.1 -- seconds between redraws
-- Yards from the centre of the minimap to its edge at each zoom level, outdoors.
local ZOOM_YARDS = { [0] = 233.3, 200, 166.7, 133.3, 100, 66.7 }

local pinFrame = CreateFrame("Frame", nil, Minimap)
pinFrame:SetAllPoints()
pinFrame:SetFrameLevel(Minimap:GetFrameLevel() + 5)
pinFrame:Hide()
local pins = {}

local function UpdatePins()
  local view = ns.Plain(C_Minimap and C_Minimap.GetViewRadius and C_Minimap.GetViewRadius())
  if type(view) ~= "number" or view <= 0 then view = ZOOM_YARDS[Minimap:GetZoom()] or ZOOM_YARDS[0] end
  local facing = GetCVar("rotateMinimap") == "1" and ns.Plain(GetPlayerFacing()) or nil
  if type(facing) ~= "number" then facing = nil end
  local radius = Minimap:GetWidth() / 2 - 4
  local marker = module.db.marker
  local found = module:MinimapPins(view, facing, MAX_PINS)
  for i, pin in ipairs(found) do
    local texture = pins[i] or pinFrame:CreateTexture(nil, "OVERLAY")
    pins[i] = texture
    if marker > 0 then
      texture:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. marker)
      texture:SetVertexColor(1, 1, 1)
      texture:SetSize(pin.edge and 12 or 14, pin.edge and 12 or 14)
    else
      texture:SetColorTexture(1, 0.82, 0) -- no marker chosen: a gold dot
      texture:SetSize(5, 5)
    end
    texture:SetAlpha(pin.edge and 0.7 or 1)
    texture:ClearAllPoints()
    texture:SetPoint("CENTER", Minimap, "CENTER", pin.x * radius, pin.y * radius)
    texture:Show()
  end
  for i = #found + 1, #pins do pins[i]:Hide() end
end

local sinceUpdate = 0
pinFrame:SetScript("OnUpdate", function(_, elapsed)
  sinceUpdate = sinceUpdate + elapsed
  if sinceUpdate < PIN_INTERVAL then return end
  sinceUpdate = 0
  ns.Safe("finder minimap pins", UpdatePins)
end)

function module.InitUI()
  local saved = module.db.buttonPoint
  if type(saved) == "table" and saved[1] then
    button:ClearAllPoints()
    button:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
  end
end

-- World map pins: the spawn points of the mob whose map button was clicked, drawn on the
-- map's canvas so they move and scale with it. Only on the map they belong to.
local MAX_MAP_PINS = 200
local mapPinFrame, mapPins = nil, {}

-- The game's own map pin, the one it draws for a waypoint. Not every client has it, so
-- this is the first of these it knows, or false: then the pins are the raid marker.
local PIN_ATLASES = { "Waypoint-MapPin-Untracked", "Waypoint-MapPin-Tracked" }
local pinAtlas
local function PinAtlas()
  if pinAtlas ~= nil then return pinAtlas end
  pinAtlas = false
  local info = C_Texture and C_Texture.GetAtlasInfo
  for _, atlas in ipairs(PIN_ATLASES) do
    local ok, found = pcall(info or error, atlas)
    if ok and found then
      pinAtlas = atlas
      break
    end
  end
  return pinAtlas
end

local UpdateMapPins

-- A pin is a frame so it can have a tooltip and take a shift-click. Clicks are passed on
-- to the map underneath as well, where the client allows, so pins don't get in its way.
local function PassClicks(pin)
  if pin.passes or InCombatLockdown() or not pin.SetPropagateMouseClicks then return end
  pin.passes = pcall(pin.SetPropagateMouseClicks, pin, true)
end

local function NewMapPin(index)
  local pin = CreateFrame("Frame", nil, mapPinFrame)
  pin.texture = pin:CreateTexture(nil, "OVERLAY")
  pin.texture:SetAllPoints()
  pin:EnableMouse(true)
  pin:SetScript("OnEnter", function(self)
    local shown = module.mapPins
    local spot = shown and shown.spots[index]
    if not spot then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(shown.name)
    GameTooltip:AddLine(("Known spawn point at %.1f, %.1f"):format(spot.x * 100, spot.y * 100), 1, 1, 1)
    if #shown.spots > 1 then
      GameTooltip:AddLine(("One of %d here. It may not be at this one."):format(#shown.spots), 1, 1, 1)
    end
    GameTooltip:AddLine("Shift-click: remove this pin", 0.6, 0.6, 0.6)
    GameTooltip:AddLine("Shift-right-click: remove them all", 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end)
  pin:SetScript("OnLeave", function() GameTooltip:Hide() end)
  pin:SetScript("OnMouseUp", function(_, mouseButton)
    if not IsShiftKeyDown() then return end
    GameTooltip:Hide()
    module:RemoveMapPin(mouseButton ~= "RightButton" and index or nil)
  end)
  return pin
end

function UpdateMapPins()
  local shown = module.active and module.mapPins
  local canvas = WorldMapFrame and WorldMapFrame.GetCanvas and WorldMapFrame:GetCanvas()
  if not canvas then return end
  if not mapPinFrame then
    if not shown then return end
    mapPinFrame = CreateFrame("Frame", nil, canvas)
    mapPinFrame:SetAllPoints()
    mapPinFrame:SetFrameStrata("HIGH") -- above the map's own pins
  end
  local onThisMap = shown and WorldMapFrame:GetMapID() == shown.map
  mapPinFrame:SetShown(onThisMap and true or false)
  if not onThisMap then return end
  local width, height = canvas:GetWidth(), canvas:GetHeight()
  -- The canvas is scaled to fit the window; undo that so pins stay a readable size.
  local scale = canvas:GetEffectiveScale() / UIParent:GetEffectiveScale()
  local size = 16 / (scale > 0 and scale or 1)
  local marker = module.db.marker
  local atlas = PinAtlas()
  local count = math.min(#shown.spots, MAX_MAP_PINS)
  for i = 1, count do
    local spot = shown.spots[i]
    local pin = mapPins[i] or NewMapPin(i)
    mapPins[i] = pin
    PassClicks(pin)
    local texture = pin.texture
    if atlas then
      texture:SetAtlas(atlas)
      pin:SetSize(size * 1.4, size * 1.4)
    elseif marker > 0 then
      texture:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. marker)
      texture:SetVertexColor(1, 1, 1)
      pin:SetSize(size, size)
    else
      texture:SetColorTexture(1, 0.82, 0) -- no marker chosen: a gold dot
      pin:SetSize(size / 2, size / 2)
    end
    pin:ClearAllPoints()
    -- A pin points at the spot with its tip; the other shapes sit on it.
    pin:SetPoint(atlas and "BOTTOM" or "CENTER", mapPinFrame, "TOPLEFT", spot.x * width, -spot.y * height)
    pin:Show()
  end
  for i = count + 1, #mapPins do mapPins[i]:Hide() end
end

-- Whether the pins are on screen now, so a second click on the map button can clear them.
function module.MapPinsShown()
  return mapPinFrame ~= nil and mapPinFrame:IsVisible()
end

local mapHooked = false
function module.ShowMapPins()
  if not WorldMapFrame then return end
  if not mapHooked then
    mapHooked = true
    local function Refresh() ns.Safe("finder map pins", UpdateMapPins) end
    WorldMapFrame:HookScript("OnShow", Refresh)
    if WorldMapFrame.OnMapChanged then hooksecurefunc(WorldMapFrame, "OnMapChanged", Refresh) end
  end
  local shown = module.mapPins
  -- Opening a panel from addon code is blocked in combat; the pins are there when you open it.
  if InCombatLockdown() and not WorldMapFrame:IsShown() then
    ns.Print("open your map to see where %s spawns", shown.name)
    return
  end
  if not WorldMapFrame:IsShown() then ToggleWorldMap() end
  WorldMapFrame:SetMapID(shown.map)
  ns.Safe("finder map pins", UpdateMapPins)
end

local function UpdateUI()
  local db = module.db
  local targets = db.targets
  if targets[1] then
    button:SetText(#targets > 1 and ("%s +%d"):format(targets[1], #targets - 1) or targets[1])
  else
    button:SetText("Target Finder")
  end
  -- Left for PLAYER_REGEN_ENABLED, which calls this again, when in combat.
  if not InCombatLockdown() then
    button:SetShown(module.active and db.showButton and (db.keepButton or #targets > 0))
  end
  UpdateTargetButton()
  pinFrame:SetShown(module.active and db.minimapPins and #targets > 0)
  UpdateMapPins() -- the mob may have left the list, or the marker changed
  if not module.active then
    window:Hide()
    module.offer = nil
    StaticPopup_Hide("CRAZYJACKUTILS_FIND_SHARE")
  end
  if window:IsShown() then RefreshWindow() end
end

-- Called from events, including in combat and in instances: an error is noted, not raised.
function module.UpdateUI()
  ns.Safe("finder window", UpdateUI)
end

function module:BuildOptions(UI, anchor)
  local show = UI.Checkbox("Show the floating target button",
    "Click targets, right-click opens the list, shift-click finds a service, shift-drag moves it.",
    self.db, "showButton", anchor, nil, { onChange = module.UpdateUI })
  local keep = UI.Checkbox("Keep the button when there's nothing to find", nil,
    self.db, "keepButton", show, nil, { onChange = module.UpdateUI })
  local tooltip = UI.Checkbox("Show on mob tooltips",
    "Hovering a mob on your find list says so, and whether it's the only one.",
    self.db, "tooltip", keep)
  local targetButtonBox = UI.Checkbox("Show a Find button on the target frame", nil,
    self.db, "targetButton", tooltip, nil, { onChange = module.UpdateUI })
  local targetMenu = UI.Checkbox("Add Find to the target's right-click menu", nil,
    self.db, "targetMenu", targetButtonBox)
  local minimapPins = UI.Checkbox("Show spawn points on the minimap",
    "Where your mobs are known to spawn, drawn with the marker below. Needs QuestieDB.",
    self.db, "minimapPins", targetMenu, nil, { onChange = module.UpdateUI })
  local shares = UI.Checkbox("Accept find lists shared by other players",
    "You're always asked first. Turn this off to ignore them.",
    self.db, "acceptShares", minimapPins)
  local marker, dropdown = UI.Dropdown("Mark the mob with", self.db, "marker", MARKERS, shares, nil, 120,
    function() module:Changed() end)
  local open = UI.Button("Open Target Finder", 150, function()
    if module.active then
      if not window:IsShown() then module.ToggleWindow() end
    else
      ns.Print("Target Finder is off - tick Enable Target Finder first")
    end
  end)
  open:SetPoint("LEFT", dropdown, "RIGHT", 16, 0)
  return marker
end
