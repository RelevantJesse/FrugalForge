local ADDON_NAME = ... or "FrugalForge"

local UI = {}
_G.FrugalForgeUI = UI

local GetItemInfoCompat = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetItemIconCompat = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
local InsertLinkCompat = (ChatFrameUtil and ChatFrameUtil.InsertLink) or ChatEdit_InsertLink

-- Color palette (modern dark slate + warm gold / sky / emerald / violet accents)
local C = {
  bgMain      = { 0.06, 0.08, 0.11, 0.96 },
  bgHeader    = { 0.09, 0.11, 0.16, 0.98 },
  bgSubbar    = { 0.07, 0.09, 0.13, 0.98 },
  bgInset     = { 0.05, 0.06, 0.09, 0.92 },
  bgCard      = { 0.10, 0.13, 0.18, 0.95 },
  bgCardHover = { 0.14, 0.18, 0.25, 0.98 },
  bgPrepCard  = { 0.12, 0.10, 0.20, 0.95 },
  bgReadyRow  = { 0.07, 0.16, 0.11, 0.55 },
  bgRowAlt    = { 1.00, 1.00, 1.00, 0.03 },
  border      = { 0.18, 0.23, 0.32, 1.00 },
  borderLight = { 0.28, 0.35, 0.48, 1.00 },
  gold        = { 0.96, 0.78, 0.32, 1.00 },
  sky         = { 0.38, 0.78, 0.98, 1.00 },
  emerald     = { 0.30, 0.85, 0.52, 1.00 },
  violet      = { 0.69, 0.54, 0.98, 1.00 },
  coral       = { 0.97, 0.45, 0.45, 1.00 },
  muted       = { 0.62, 0.68, 0.77, 1.00 },
  white       = { 0.95, 0.96, 0.98, 1.00 },
}

local PROF_ICONS = {
  ["Alchemy"]        = "Interface\\Icons\\Trade_Alchemy",
  ["Blacksmithing"]  = "Interface\\Icons\\Trade_BlackSmithing",
  ["Cooking"]        = "Interface\\Icons\\INV_Misc_Food_15",
  ["Enchanting"]     = "Interface\\Icons\\Trade_Engraving",
  ["Engineering"]    = "Interface\\Icons\\Trade_Engineering",
  ["First Aid"]      = "Interface\\Icons\\Spell_Holy_SealOfSacrifice",
  ["Jewelcrafting"]  = "Interface\\Icons\\INV_Misc_Gem_01",
  ["Leatherworking"] = "Interface\\Icons\\INV_Misc_ArmorKit_17",
  ["Tailoring"]      = "Interface\\Icons\\Trade_Tailoring",
}

local FLAT_BACKDROP = {
  bgFile = "Interface\\Buttons\\WHITE8X8",
  edgeFile = "Interface\\Buttons\\WHITE8X8",
  tile = false,
  edgeSize = 1,
  insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

local state = {
  frame = nil,
  activeTab = "route", -- "route" | "shopping" | "settings"
  stepExpanded = {},
  stepCards = {},
  shoppingWidgets = {},
  profMenu = nil,
  profMenuRows = {},
}

local function App()
  return _G.FrugalForgeApp or {}
end

local function CopperToText(c)
  local app = App()
  if type(app.copperToText) == "function" then
    return app.copperToText(c)
  end
  if not c then return "?" end
  c = math.floor(c + 0.5)
  local g = math.floor(c / 10000)
  local s = math.floor((c % 10000) / 100)
  local cp = c % 100
  if g > 0 then return string.format("%dg %ds %dc", g, s, cp) end
  if s > 0 then return string.format("%ds %dc", s, cp) end
  return string.format("%dc", cp)
end

local function GetFontSpec(delta)
  local fontFile, _, fontFlags = GameFontHighlightSmall:GetFont()
  local db = _G.FrugalForgeDB
  local base = (db and db.settings and tonumber(db.settings.fontSize)) or 12
  if base < 10 then base = 10 end
  if base > 16 then base = 16 end
  local sz = math.max(9, base + (delta or 0))
  return fontFile, sz, fontFlags
end

local function GetItemTex(itemId, fallback)
  if itemId then
    local tex = type(GetItemIconCompat) == "function" and GetItemIconCompat(itemId) or nil
    if not tex and type(GetItemInfoCompat) == "function" then
      tex = select(10, GetItemInfoCompat(itemId))
    end
    if tex then return tex end
  end
  return fallback or "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function ApplyBackdrop(frame, bg, border)
  if frame.SetBackdrop then
    frame:SetBackdrop(FLAT_BACKDROP)
    frame:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
    frame:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1)
  end
end

local BUTTON_STYLES = {
  default = {
    bg = { 0.13, 0.16, 0.22, 1 },
    hover = { 0.19, 0.24, 0.33, 1 },
    border = { 0.24, 0.30, 0.42, 1 },
    text = { 0.92, 0.94, 0.98, 1 },
  },
  primary = {
    bg = { 0.26, 0.20, 0.08, 1 },
    hover = { 0.36, 0.27, 0.10, 1 },
    border = { 0.85, 0.66, 0.24, 1 },
    text = { 0.99, 0.86, 0.45, 1 },
  },
  accent = {
    bg = { 0.08, 0.20, 0.30, 1 },
    hover = { 0.11, 0.28, 0.42, 1 },
    border = { 0.28, 0.68, 0.92, 1 },
    text = { 0.72, 0.92, 1.00, 1 },
  },
  emerald = {
    bg = { 0.07, 0.23, 0.14, 1 },
    hover = { 0.10, 0.32, 0.19, 1 },
    border = { 0.25, 0.78, 0.46, 1 },
    text = { 0.62, 0.98, 0.76, 1 },
  },
}

local function CreateFlatButton(parent, width, height, text, styleKey)
  local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
  btn:SetSize(width, height)
  local st = BUTTON_STYLES[styleKey or "default"] or BUTTON_STYLES.default
  btn._style = st
  btn._enabled = true
  ApplyBackdrop(btn, st.bg, st.border)

  local label = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  label:SetPoint("CENTER", 0, 0)
  label:SetText(text or "")
  label:SetTextColor(st.text[1], st.text[2], st.text[3], 1)
  btn.label = label

  function btn:SetLabel(t)
    self.label:SetText(t or "")
  end

  function btn:SetFlatEnabled(enabled)
    self._enabled = enabled == true
    if self._enabled then
      self:Enable()
      ApplyBackdrop(self, self._style.bg, self._style.border)
      self.label:SetTextColor(self._style.text[1], self._style.text[2], self._style.text[3], 1)
    else
      self:Disable()
      ApplyBackdrop(self, { 0.09, 0.10, 0.13, 0.85 }, { 0.15, 0.18, 0.23, 0.85 })
      self.label:SetTextColor(0.42, 0.46, 0.52, 1)
    end
  end

  btn:SetScript("OnEnter", function(self)
    if self._enabled then
      ApplyBackdrop(self, self._style.hover, self._style.border)
    end
  end)
  btn:SetScript("OnLeave", function(self)
    if self._enabled then
      ApplyBackdrop(self, self._style.bg, self._style.border)
    end
  end)

  return btn
end

local function CreateTogglePill(parent, width, height, labelText, onToggle)
  local pill = CreateFrame("Button", nil, parent, "BackdropTemplate")
  pill:SetSize(width, height)
  pill._checked = false

  local dot = pill:CreateTexture(nil, "ARTWORK")
  dot:SetSize(7, 7)
  dot:SetPoint("LEFT", 8, 0)
  dot:SetTexture("Interface\\Buttons\\WHITE8X8")
  pill.dot = dot

  local text = pill:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  text:SetPoint("LEFT", dot, "RIGHT", 5, 0)
  text:SetPoint("RIGHT", -6, 0)
  text:SetJustifyH("LEFT")
  text:SetWordWrap(false)
  text:SetText(labelText)
  pill.label = text

  function pill:SetCheckedState(checked)
    self._checked = checked == true
    if self._checked then
      ApplyBackdrop(self, { 0.12, 0.22, 0.32, 1 }, C.sky)
      self.dot:SetVertexColor(C.sky[1], C.sky[2], C.sky[3], 1)
      self.label:SetTextColor(0.88, 0.96, 1, 1)
    else
      ApplyBackdrop(self, { 0.09, 0.11, 0.16, 1 }, C.border)
      self.dot:SetVertexColor(0.38, 0.43, 0.52, 1)
      self.label:SetTextColor(C.muted[1], C.muted[2], C.muted[3], 1)
    end
  end

  pill:SetScript("OnClick", function(self)
    local nextVal = not self._checked
    self:SetCheckedState(nextVal)
    if onToggle then onToggle(nextVal) end
  end)
  pill:SetScript("OnEnter", function(self)
    if not self._checked then
      ApplyBackdrop(self, { 0.13, 0.16, 0.22, 1 }, C.borderLight)
    end
  end)
  pill:SetScript("OnLeave", function(self)
    self:SetCheckedState(self._checked)
  end)

  pill:SetCheckedState(false)
  return pill
end

local function CreateScrollArea(parent)
  local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  ApplyBackdrop(box, C.bgInset, C.border)

  local scroll = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 6, -6)
  scroll:SetPoint("BOTTOMRIGHT", -28, 6)

  local content = CreateFrame("Frame", nil, scroll)
  content:SetWidth(752)
  content:SetHeight(1)
  scroll:SetScrollChild(content)

  box.scroll = scroll
  box.content = content
  return box, scroll, content
end

local function ReadAddonVersion()
  local name = ADDON_NAME or "FrugalForge"
  if C_AddOns and C_AddOns.GetAddOnMetadata then
    return C_AddOns.GetAddOnMetadata(name, "Version") or C_AddOns.GetAddOnMetadata("FrugalForge", "Version")
  end
  if GetAddOnMetadata then
    return GetAddOnMetadata(name, "Version") or GetAddOnMetadata("FrugalForge", "Version")
  end
  return "1.4.2"
end

-- Profession Picker Popover
local function HideProfessionMenu()
  if state.profMenu then
    state.profMenu:Hide()
  end
end

local function ToggleProfessionMenu(anchorBtn)
  local app = App()
  local profs = type(app.getProfessionList) == "function" and app.getProfessionList() or {}
  if #profs == 0 then return end

  if not state.profMenu then
    local menu = CreateFrame("Frame", "FrugalForgeProfMenu", UIParent, "BackdropTemplate")
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    ApplyBackdrop(menu, { 0.08, 0.10, 0.15, 0.98 }, C.borderLight)
    menu:Hide()
    state.profMenu = menu
  end

  local menu = state.profMenu
  if menu:IsShown() then
    menu:Hide()
    return
  end

  -- Split into learned vs other professions
  local learned, others = {}, {}
  for _, p in ipairs(profs) do
    local known, rank, maxRank = false, nil, nil
    if type(app.hasProfession) == "function" then
      known, rank, maxRank = app.hasProfession(p.name)
    end
    local entry = { prof = p, known = known, rank = rank, maxRank = maxRank }
    if known then
      table.insert(learned, entry)
    else
      table.insert(others, entry)
    end
  end
  local ordered = {}
  for _, e in ipairs(learned) do table.insert(ordered, e) end
  for _, e in ipairs(others) do table.insert(ordered, e) end

  local selectedId = _G.FrugalForgeDB and _G.FrugalForgeDB.settings and _G.FrugalForgeDB.settings.selectedProfessionId
  local rowH = 24
  local y = -6
  for i, entry in ipairs(ordered) do
    local row = state.profMenuRows[i]
    if not row then
      row = CreateFrame("Button", nil, menu, "BackdropTemplate")
      row:SetHeight(rowH)
      row.icon = row:CreateTexture(nil, "ARTWORK")
      row.icon:SetSize(16, 16)
      row.icon:SetPoint("LEFT", 8, 0)
      row.nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      row.nameText:SetPoint("LEFT", 30, 0)
      row.nameText:SetJustifyH("LEFT")
      row.skillText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      row.skillText:SetPoint("RIGHT", -8, 0)
      row.skillText:SetJustifyH("RIGHT")
      state.profMenuRows[i] = row
    end

    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 4, y)
    row:SetPoint("TOPRIGHT", -4, y)
    local isSel = (entry.prof.professionId == selectedId)
    ApplyBackdrop(row, isSel and { 0.16, 0.22, 0.34, 1 } or { 0, 0, 0, 0 }, isSel and C.gold or { 0, 0, 0, 0 })
    row.icon:SetTexture(PROF_ICONS[entry.prof.name] or "Interface\\Icons\\Trade_BlackSmithing")
    row.nameText:SetText(entry.prof.name)
    if entry.known then
      row.nameText:SetTextColor(1, 1, 1, 1)
      row.skillText:SetText(string.format("|cfff5c451%d/%d|r", entry.rank or 0, entry.maxRank or 300))
    else
      row.nameText:SetTextColor(0.58, 0.63, 0.72, 1)
      row.skillText:SetText("|cff64748bnot learned|r")
    end

    row:SetScript("OnEnter", function(self)
      ApplyBackdrop(self, { 0.14, 0.19, 0.28, 1 }, C.borderLight)
    end)
    row:SetScript("OnLeave", function(self)
      ApplyBackdrop(self, isSel and { 0.16, 0.22, 0.34, 1 } or { 0, 0, 0, 0 }, isSel and C.gold or { 0, 0, 0, 0 })
    end)
    row:SetScript("OnClick", function()
      menu:Hide()
      if _G.FrugalForgeDB and _G.FrugalForgeDB.settings then
        _G.FrugalForgeDB.settings.selectedProfessionId = entry.prof.professionId
        _G.FrugalForgeDB.lastPlan = nil
      end
      state.stepExpanded = {}
      UI.Update()
      if type(app.onProfessionSelected) == "function" then
        app.onProfessionSelected(entry.prof.professionId)
      end
    end)
    row:Show()
    y = y - rowH - 1
  end
  for i = #ordered + 1, #state.profMenuRows do
    state.profMenuRows[i]:Hide()
  end

  menu:SetSize(230, -y + 6)
  menu:ClearAllPoints()
  menu:SetPoint("TOPLEFT", anchorBtn, "BOTTOMLEFT", 0, -3)
  menu:Show()
end

-- Acquisition visual badges
local ACQ_META = {
  trainer       = { label = "Trainer",       hex = "|cff7dd3fc", bar = C.sky },
  known         = { label = "Known",         hex = "|cff4ade80", bar = C.emerald },
  vendor_recipe = { label = "Vendor Recipe", hex = "|cfffbbf24", bar = C.gold },
  drop_recipe   = { label = "AH / Drop",     hex = "|cfff87171", bar = C.coral },
  prep          = { label = "Prep / Smelt",  hex = "|cffc4b5fd", bar = C.violet },
}

-- Tab Switching
local function SelectTab(tabKey)
  state.activeTab = tabKey
  if not state.frame then return end
  local f = state.frame

  for key, tabBtn in pairs(f.tabs or {}) do
    local active = (key == tabKey)
    if active then
      ApplyBackdrop(tabBtn, { 0.13, 0.17, 0.24, 1 }, C.borderLight)
      tabBtn.label:SetTextColor(1, 0.94, 0.72, 1)
      tabBtn.underline:Show()
    else
      ApplyBackdrop(tabBtn, { 0.08, 0.10, 0.14, 1 }, { 0.13, 0.16, 0.22, 1 })
      tabBtn.label:SetTextColor(C.muted[1], C.muted[2], C.muted[3], 1)
      tabBtn.underline:Hide()
    end
  end

  if f.routePage then f.routePage:SetShown(tabKey == "route") end
  if f.shoppingPage then f.shoppingPage:SetShown(tabKey == "shopping") end
  if f.settingsPage then f.settingsPage:SetShown(tabKey == "settings") end
end

-- Render Route Tab (Step Cards)
local function RenderRouteTab(plan)
  local f = state.frame
  if not f or not f.routeContent then return end
  local content = f.routeContent
  local steps = (plan and type(plan.steps) == "table") and plan.steps or {}
  local fontFile, fontSize, fontFlags = GetFontSpec(0)
  local _, smallSize = GetFontSpec(-1)
  local y = -4

  if #steps == 0 then
    for _, card in ipairs(state.stepCards) do card:Hide() end
    f.routeEmpty:SetText(plan and plan.staleWarning or "Select a profession above to generate your optimal leveling route.")
    f.routeEmpty:Show()
    content:SetHeight(80)
    return
  end
  f.routeEmpty:Hide()

  for i, step in ipairs(steps) do
    local card = state.stepCards[i]
    if not card then
      card = CreateFrame("Button", nil, content, "BackdropTemplate")
      card:RegisterForClicks("LeftButtonUp")

      card.accent = card:CreateTexture(nil, "ARTWORK")
      card.accent:SetWidth(3)
      card.accent:SetPoint("TOPLEFT", 1, -1)
      card.accent:SetPoint("BOTTOMLEFT", 1, 1)
      card.accent:SetTexture("Interface\\Buttons\\WHITE8X8")

      card.iconBorder = CreateFrame("Frame", nil, card, "BackdropTemplate")
      card.iconBorder:SetSize(30, 30)
      card.iconBorder:SetPoint("TOPLEFT", 10, -7)
      ApplyBackdrop(card.iconBorder, { 0, 0, 0, 1 }, C.borderLight)

      card.icon = card.iconBorder:CreateTexture(nil, "ARTWORK")
      card.icon:SetPoint("TOPLEFT", 1, -1)
      card.icon:SetPoint("BOTTOMRIGHT", -1, 1)

      card.skillPill = CreateFrame("Frame", nil, card, "BackdropTemplate")
      card.skillPill:SetSize(64, 20)
      card.skillPill:SetPoint("TOPLEFT", 48, -12)
      ApplyBackdrop(card.skillPill, { 0.06, 0.08, 0.12, 1 }, C.border)

      card.skillText = card.skillPill:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      card.skillText:SetPoint("CENTER", 0, 0)

      card.titleText = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      card.titleText:SetPoint("TOPLEFT", 120, -8)
      card.titleText:SetWidth(370)
      card.titleText:SetWordWrap(false)
      card.titleText:SetJustifyH("LEFT")

      card.subText = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      card.subText:SetPoint("TOPLEFT", 120, -25)
      card.subText:SetWidth(370)
      card.subText:SetWordWrap(false)
      card.subText:SetJustifyH("LEFT")

      card.countText = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      card.countText:SetPoint("TOPRIGHT", -144, -14)
      card.countText:SetWidth(76)
      card.countText:SetJustifyH("RIGHT")

      card.costText = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      card.costText:SetPoint("TOPRIGHT", -30, -14)
      card.costText:SetWidth(108)
      card.costText:SetJustifyH("RIGHT")

      card.chevron = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      card.chevron:SetPoint("TOPRIGHT", -10, -15)
      card.chevron:SetJustifyH("RIGHT")

      card.drawer = CreateFrame("Frame", nil, card, "BackdropTemplate")
      card.drawer:SetPoint("TOPLEFT", 12, -44)
      card.drawer:SetPoint("TOPRIGHT", -12, -44)
      ApplyBackdrop(card.drawer, { 0.06, 0.08, 0.12, 0.95 }, C.border)
      card.drawerText = card.drawer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      card.drawerText:SetPoint("TOPLEFT", 10, -7)
      card.drawerText:SetPoint("TOPRIGHT", -10, -7)
      card.drawerText:SetJustifyH("LEFT")
      card.drawerText:SetJustifyV("TOP")
      card.drawer:Hide()

      state.stepCards[i] = card
    end

    local isPrep = (step.kind == "prep" or step.kind == "rod")
    local acqKey = step.acquisition or (isPrep and "prep" or "trainer")
    local acq = ACQ_META[acqKey] or ACQ_META.trainer
    local baseBg = isPrep and C.bgPrepCard or C.bgCard
    ApplyBackdrop(card, baseBg, C.border)
    card.accent:SetVertexColor(acq.bar[1], acq.bar[2], acq.bar[3], 1)

    card.icon:SetTexture(GetItemTex(step.outputItemId, isPrep and "Interface\\Icons\\INV_Ingot_02" or "Interface\\Icons\\Trade_BlackSmithing"))

    card.skillText:SetFont(fontFile, smallSize, fontFlags)
    if isPrep then
      card.skillText:SetText("|cffc4b5fdPrep|r")
    else
      card.skillText:SetText(string.format("|cffe2e8f0%d - %d|r", step.startSkill or 0, step.endSkill or 0))
    end

    card.titleText:SetFont(fontFile, fontSize + 1, fontFlags)
    local titleStr = step.recipeName or step.text or "Step"
    card.titleText:SetText(titleStr)
    card.titleText:SetTextColor(isPrep and 0.88 or 0.97, isPrep and 0.82 or 0.97, 1, 1)

    card.subText:SetFont(fontFile, smallSize, fontFlags)
    if isPrep then
      if step.totalNeeded then
        card.subText:SetText(string.format("%s[%s]|r  |cff94a3b8Have %d / Need %d|r", acq.hex, acq.label, step.ownedOutput or 0, step.totalNeeded))
      else
        card.subText:SetText(acq.hex .. "[" .. acq.label .. "]|r")
      end
    else
      local regCount = type(step.reagentRows) == "table" and #step.reagentRows or 0
      card.subText:SetText(string.format("%s[%s]|r  |cff94a3b8%d reagent%s|r", acq.hex, acq.label, regCount, regCount == 1 and "" or "s"))
    end

    card.countText:SetFont(fontFile, fontSize, fontFlags)
    if step.craftCount and step.craftCount > 0 then
      card.countText:SetText(string.format("|cfffde68a%sx%d|r", step.craftPrefix or "", step.craftCount))
    else
      card.countText:SetText("")
    end

    card.costText:SetFont(fontFile, fontSize, fontFlags)
    if isPrep then
      card.costText:SetText("|cffc4b5fdTransition|r")
    elseif (step.rangeMissing or 0) > 0 then
      card.costText:SetText("|cfff87171" .. CopperToText(step.rangeCost or 0) .. "*|r")
    elseif (step.rangeCost or 0) <= 0 then
      card.costText:SetText("|cff4ade80Owned|r")
    else
      card.costText:SetText("|cfff5c451" .. CopperToText(step.rangeCost or 0) .. "|r")
    end

    local hasDrawer = (type(step.reagentRows) == "table" and #step.reagentRows > 0)
      or (type(step.breakdown) == "table" and #step.breakdown > 0)
    local expanded = hasDrawer and (state.stepExpanded[i] == true)
    card.chevron:SetFont(fontFile, fontSize, fontFlags)
    if hasDrawer then
      card.chevron:SetText(expanded and "|cfff5c451v|r" or "|cff64748b>|r")
    else
      card.chevron:SetText("")
    end

    local cardH = 44
    if expanded then
      local lines = {}
      if type(step.reagentRows) == "table" and #step.reagentRows > 0 then
        for _, rg in ipairs(step.reagentRows) do
          local buyColor = (rg.buy or 0) <= 0 and "|cff4ade80" or "|cfffef08a"
          local srcTag = rg.isVendor and " |cfffbbf24[Vendor]|r" or ""
          local pricePart = rg.unitPrice and (CopperToText(rg.unitPrice) .. " ea  =  " .. CopperToText(rg.totalCost or 0)) or "|cfff87171missing price|r"
          table.insert(lines, string.format("  |cffe2e8f0%s|r%s   |cff94a3b8Need %d  (Have %d)|r   %sBuy %d|r   |cff94a3b8@|r %s",
            rg.name or "Item", srcTag, rg.need or 0, rg.owned or 0, buyColor, rg.buy or 0, pricePart))
        end
      else
        for _, ln in ipairs(step.breakdown or {}) do
          table.insert(lines, ln)
        end
      end
      card.drawerText:SetFont(fontFile, smallSize, fontFlags)
      card.drawerText:SetText(table.concat(lines, "\n"))
      local drawerH = math.max(24, card.drawerText:GetStringHeight() + 14)
      card.drawer:SetHeight(drawerH)
      card.drawer:Show()
      cardH = 44 + drawerH + 8
    else
      card.drawer:Hide()
    end

    card:ClearAllPoints()
    card:SetPoint("TOPLEFT", 4, y)
    card:SetPoint("TOPRIGHT", -4, y)
    card:SetHeight(cardH)

    card:SetScript("OnEnter", function(self)
      ApplyBackdrop(self, isPrep and { 0.16, 0.13, 0.26, 0.98 } or C.bgCardHover, C.borderLight)
      if step.outputItemId then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if GameTooltip.SetItemByID then
          GameTooltip:SetItemByID(step.outputItemId)
        else
          GameTooltip:SetHyperlink("item:" .. tostring(step.outputItemId))
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Click card to toggle reagent breakdown", 0.6, 0.8, 1)
        GameTooltip:Show()
      end
    end)
    card:SetScript("OnLeave", function(self)
      ApplyBackdrop(self, baseBg, C.border)
      GameTooltip:Hide()
    end)
    card:SetScript("OnClick", function()
      if hasDrawer then
        state.stepExpanded[i] = not state.stepExpanded[i]
        RenderRouteTab(plan)
      end
    end)

    card:Show()
    y = y - cardH - 5
  end

  for i = #steps + 1, #state.stepCards do
    state.stepCards[i]:Hide()
  end
  content:SetHeight(math.max(40, -y + 8))
end

-- Pooled Shopping List Widgets (Section Headers + Prep Rows + Item Rows)
local function AcquireShopWidget(content, idx)
  local w = state.shoppingWidgets[idx]
  if w then return w end

  w = CreateFrame("Button", nil, content, "BackdropTemplate")
  w:RegisterForClicks("LeftButtonUp")
  w.accent = w:CreateTexture(nil, "ARTWORK")
  w.accent:SetWidth(3)
  w.accent:SetPoint("TOPLEFT", 1, -1)
  w.accent:SetPoint("BOTTOMLEFT", 1, 1)
  w.accent:SetTexture("Interface\\Buttons\\WHITE8X8")

  w.icon = w:CreateTexture(nil, "ARTWORK")
  w.icon:SetSize(20, 20)
  w.icon:SetPoint("LEFT", 10, 0)

  w.col1 = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  w.col1:SetPoint("LEFT", 36, 0)
  w.col1:SetWidth(258)
  w.col1:SetWordWrap(false)
  w.col1:SetJustifyH("LEFT")

  w.col2 = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  w.col2:SetPoint("LEFT", 300, 0)
  w.col2:SetWidth(295)
  w.col2:SetWordWrap(false)
  w.col2:SetJustifyH("LEFT")

  w.col3 = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  w.col3:SetPoint("RIGHT", -10, 0)
  w.col3:SetWidth(135)
  w.col3:SetWordWrap(false)
  w.col3:SetJustifyH("RIGHT")

  state.shoppingWidgets[idx] = w
  return w
end

local function RenderShoppingTab(plan)
  local f = state.frame
  if not f or not f.shopContent then return end
  local content = f.shopContent
  local fontFile, fontSize, fontFlags = GetFontSpec(0)
  local _, smallSize = GetFontSpec(-1)

  if not plan then
    for _, w in ipairs(state.shoppingWidgets) do w:Hide() end
    f.shopEmpty:SetText("Generate a plan to view your grouped shopping and prep list.")
    f.shopEmpty:Show()
    f.shopSummaryText:SetText("")
    content:SetHeight(80)
    return
  end

  local prepItems = plan.prepItems or {}
  local allItems = plan.shoppingItems or {}
  local recipeRows, vendorRows, ahRows, readyRows = {}, {}, {}, {}

  for _, item in ipairs(allItems) do
    local isReady = (tonumber(item.needToBuy) or 0) <= 0
    if isReady then
      table.insert(readyRows, item)
    elseif item.isRecipe then
      table.insert(recipeRows, item)
    elseif item.isVendor then
      table.insert(vendorRows, item)
    else
      table.insert(ahRows, item)
    end
  end

  f.shopSummaryText:SetText(string.format("|cff7dd3fcAH:|r %s   |cfffbbf24Vendor:|r %s   |cff4ade80%d Ready|r",
    CopperToText(plan.totalAhCostCopper or 0),
    CopperToText(plan.totalVendorCostCopper or 0),
    #readyRows))

  local totalWidgets = #prepItems + #recipeRows + #vendorRows + #ahRows + #readyRows
  if totalWidgets == 0 then
    for _, w in ipairs(state.shoppingWidgets) do w:Hide() end
    f.shopEmpty:SetText("|cff4ade80All materials are ready — nothing left to buy or smelt!|r")
    f.shopEmpty:Show()
    content:SetHeight(80)
    return
  end
  f.shopEmpty:Hide()

  local idx = 0
  local y = -4
  local rowH = math.max(26, fontSize + 14)

  local function AddSectionHeader(title, subtitle, accentColor)
    idx = idx + 1
    local w = AcquireShopWidget(content, idx)
    w:ClearAllPoints()
    w:SetPoint("TOPLEFT", 4, y)
    w:SetPoint("TOPRIGHT", -4, y)
    w:SetHeight(24)
    ApplyBackdrop(w, { 0.08, 0.10, 0.15, 1 }, { 0.14, 0.18, 0.26, 1 })
    w.accent:SetVertexColor(accentColor[1], accentColor[2], accentColor[3], 1)
    w.accent:Show()
    w.icon:Hide()
    w.col1:ClearAllPoints()
    w.col1:SetPoint("LEFT", 12, 0)
    w.col1:SetWidth(420)
    w.col1:SetFont(fontFile, smallSize, fontFlags)
    w.col1:SetText(title)
    w.col1:SetTextColor(accentColor[1], accentColor[2], accentColor[3], 1)
    w.col2:SetText("")
    w.col3:SetFont(fontFile, smallSize, fontFlags)
    w.col3:SetWidth(280)
    w.col3:SetText(subtitle or "")
    w.col3:SetTextColor(C.muted[1], C.muted[2], C.muted[3], 1)
    w:SetScript("OnEnter", nil)
    w:SetScript("OnLeave", nil)
    w:SetScript("OnClick", nil)
    w:Show()
    y = y - 27
  end

  local function AddPrepRow(prep)
    idx = idx + 1
    local w = AcquireShopWidget(content, idx)
    w:ClearAllPoints()
    w:SetPoint("TOPLEFT", 4, y)
    w:SetPoint("TOPRIGHT", -4, y)
    w:SetHeight(rowH)
    local bg = prep.allInputsOwned and { 0.11, 0.12, 0.22, 0.95 } or C.bgPrepCard
    ApplyBackdrop(w, bg, { 0.24, 0.20, 0.38, 1 })
    w.accent:SetVertexColor(C.violet[1], C.violet[2], C.violet[3], 1)
    w.accent:Show()
    w.icon:SetTexture(GetItemTex(prep.itemId, "Interface\\Icons\\INV_Ingot_02"))
    w.icon:SetDesaturated(false)
    w.icon:Show()

    w.col1:ClearAllPoints()
    w.col1:SetPoint("LEFT", 36, 0)
    w.col1:SetWidth(258)
    w.col1:SetFont(fontFile, fontSize, fontFlags)
    local verb = (prep.kind == "smelt" and "Smelt") or (prep.kind == "convert" and "Convert") or "Craft"
    w.col1:SetText(string.format("|cffc4b5fd%s %dx|r |cffffffff%s|r", verb, prep.needToMake or 0, prep.name or "Item"))

    local inputParts = {}
    for _, inp in ipairs(prep.inputs or {}) do
      local col = (inp.ownedQty or 0) >= (inp.needQty or 0) and "|cff4ade80" or "|cfffef08a"
      table.insert(inputParts, string.format("%s%d/%d %s|r", col, inp.ownedQty or 0, inp.needQty or 0, inp.name or "mat"))
    end
    w.col2:SetFont(fontFile, smallSize, fontFlags)
    w.col2:SetText(string.format("|cff94a3b8Have %d/%d|r  |cff64748b->|r  %s", prep.ownedOutput or 0, prep.totalNeed or 0, table.concat(inputParts, ", ")))

    w.col3:SetWidth(135)
    w.col3:SetFont(fontFile, smallSize, fontFlags)
    if prep.allInputsOwned then
      w.col3:SetText("|cff4ade80Raw Mats Ready|r")
    else
      w.col3:SetText("|cfffbbf24Need Raw Mats|r")
    end

    w:SetScript("OnEnter", function(self)
      ApplyBackdrop(self, { 0.16, 0.14, 0.28, 1 }, C.violet)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      if prep.itemId then
        if GameTooltip.SetItemByID then GameTooltip:SetItemByID(prep.itemId) else GameTooltip:SetHyperlink("item:" .. tostring(prep.itemId)) end
      else
        GameTooltip:AddLine(prep.name or "Transition Material", 0.78, 0.68, 1)
      end
      GameTooltip:AddLine(" ")
      GameTooltip:AddLine("FrugalForge Transition Material", 0.78, 0.68, 1)
      GameTooltip:AddDoubleLine("Finished Owned / Needed:", string.format("%d / %d", prep.ownedOutput or 0, prep.totalNeed or 0), 0.8, 0.8, 0.8, 1, 1, 1)
      GameTooltip:AddDoubleLine(verb .. " Count:", tostring(prep.needToMake or 0), 0.8, 0.8, 0.8, 1, 0.9, 0.4)
      for _, inp in ipairs(prep.inputs or {}) do
        GameTooltip:AddLine(" ")
        local ok = (inp.ownedQty or 0) >= (inp.needQty or 0)
        GameTooltip:AddDoubleLine("Requires " .. tostring(inp.name) .. ":", string.format("%d / %d owned", inp.ownedQty or 0, inp.needQty or 0), 0.85, 0.85, 0.95, ok and 0.3 or 1, ok and 0.9 or 0.85, ok and 0.5 or 0.3)
        local charMap = inp.byChar
        if (not charMap or next(charMap) == nil) and inp.itemId and FrugalScanDB and type(FrugalScanDB.lastOwnedByCharacter) == "table" then
          charMap = FrugalScanDB.lastOwnedByCharacter[inp.itemId]
        end
        if type(charMap) == "table" and next(charMap) ~= nil then
          local names = {}
          for chName in pairs(charMap) do table.insert(names, chName) end
          table.sort(names)
          for _, chName in ipairs(names) do
            local q = charMap[chName]
            if q and q > 0 then
              GameTooltip:AddDoubleLine("  " .. tostring(chName), tostring(q), 0.75, 0.8, 0.9, 0.5, 1, 0.6)
            end
          end
        end
      end
      GameTooltip:Show()
    end)
    w:SetScript("OnLeave", function(self)
      ApplyBackdrop(self, bg, { 0.24, 0.20, 0.38, 1 })
      GameTooltip:Hide()
    end)
    w:SetScript("OnClick", function()
      if IsShiftKeyDown and IsShiftKeyDown() and prep.itemId then
        local link = type(GetItemInfoCompat) == "function" and select(2, GetItemInfoCompat(prep.itemId))
        if link and type(InsertLinkCompat) == "function" then InsertLinkCompat(link) end
      end
    end)
    w:Show()
    y = y - rowH - 2
  end

  local function AddShoppingRow(item, rowIdx, isReady)
    idx = idx + 1
    local w = AcquireShopWidget(content, idx)
    w:ClearAllPoints()
    w:SetPoint("TOPLEFT", 4, y)
    w:SetPoint("TOPRIGHT", -4, y)
    w:SetHeight(rowH)

    local baseBg = isReady and C.bgReadyRow or (rowIdx % 2 == 0 and C.bgRowAlt or C.bgCard)
    local baseBorder = isReady and { 0.14, 0.30, 0.20, 0.8 } or { 0.13, 0.16, 0.22, 0.9 }
    ApplyBackdrop(w, baseBg, baseBorder)
    w.accent:Hide()

    w.icon:SetTexture(GetItemTex(item.itemId))
    w.icon:SetDesaturated(isReady)
    w.icon:Show()

    local displayName = item.name or (item.itemId and ("item " .. tostring(item.itemId))) or "Unknown"
    if item.itemId and type(GetItemInfoCompat) == "function" then
      local liveName, _, quality = GetItemInfoCompat(item.itemId)
      if liveName and liveName ~= "" then displayName = liveName end
      if not isReady and quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality] then
        displayName = ITEM_QUALITY_COLORS[quality].hex .. displayName .. "|r"
      end
    end
    if isReady then
      displayName = "|cff86efac" .. tostring(displayName):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. "|r"
    end

    w.col1:ClearAllPoints()
    w.col1:SetPoint("LEFT", 36, 0)
    w.col1:SetWidth(258)
    w.col1:SetFont(fontFile, fontSize, fontFlags)
    w.col1:SetText(displayName)

    local fmtNum = function(n)
      if item.isEssenceCombined then return string.format("%.1f", n or 0) end
      return tostring(math.floor((n or 0) + 0.5))
    end

    w.col2:SetFont(fontFile, smallSize, fontFlags)
    if isReady then
      w.col2:SetText(string.format("|cff4ade80Ready (%s / %s owned)|r", fmtNum(item.ownedTotal), fmtNum(item.totalNeed)))
    else
      local extra = ""
      if item.transitionHint and item.transitionHint.canMake then
        extra = string.format("  |cffc4b5fd(%s %d from owned)|r", item.transitionHint.verb or "Make", item.transitionHint.canMake)
      elseif item.craftQty and item.craftQty > 0 then
        extra = "  |cffc4b5fd(craft " .. fmtNum(item.craftQty) .. ")|r"
      end
      w.col2:SetText(string.format("|cff94a3b8Have %s/%s|r   |cfffef08aBuy %s|r%s",
        fmtNum(item.ownedTotal), fmtNum(item.totalNeed), fmtNum(item.needToBuy), extra))
    end

    w.col3:SetWidth(135)
    w.col3:SetFont(fontFile, fontSize, fontFlags)
    if isReady then
      w.col3:SetText("|cff86efac0c|r")
    elseif item.totalCost then
      w.col3:SetText("|cfff5c451" .. CopperToText(item.totalCost) .. "|r")
    else
      w.col3:SetText("|cfff87171missing|r")
    end

    w:SetScript("OnEnter", function(self)
      ApplyBackdrop(self, C.bgCardHover, C.borderLight)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      if item.itemId then
        if GameTooltip.SetItemByID then GameTooltip:SetItemByID(item.itemId) else GameTooltip:SetHyperlink("item:" .. tostring(item.itemId)) end
      else
        GameTooltip:AddLine(item.name or "Item", 1, 0.82, 0)
      end
      GameTooltip:AddLine(" ")
      GameTooltip:AddLine("FrugalForge Breakdown", 0.38, 0.78, 0.98)
      local sourceStr = item.isVendor and "Vendor" or (item.isRecipe and "Recipe (AH/Drop)" or "Auction House")
      local unitStr = item.unitPrice and CopperToText(item.unitPrice) or "missing price"
      GameTooltip:AddDoubleLine("Source / Unit:", sourceStr .. " @ " .. unitStr, 0.8, 0.8, 0.8, 1, 1, 1)
      GameTooltip:AddDoubleLine("Needed / Owned:", string.format("%s / %s", fmtNum(item.totalNeed), fmtNum(item.ownedTotal)), 0.8, 0.8, 0.8, 0.4, 1, 0.6)
      if not isReady then
        GameTooltip:AddDoubleLine("Still To Buy:", fmtNum(item.needToBuy), 0.8, 0.8, 0.8, 1, 0.9, 0.3)
      end
      if item.transitionHint then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(string.format("%s up to %d from owned: %s",
          item.transitionHint.verb or "Craft", item.transitionHint.canMake or 0, item.transitionHint.summary or ""), 0.78, 0.68, 1, true)
      end
      local charMap = item.byChar
      if (not charMap or next(charMap) == nil) and item.itemId and FrugalScanDB and type(FrugalScanDB.lastOwnedByCharacter) == "table" then
        charMap = FrugalScanDB.lastOwnedByCharacter[item.itemId]
      end
      if type(charMap) == "table" and next(charMap) ~= nil then
        GameTooltip:AddLine("Owned by character:", 0.7, 0.85, 1)
        local names = {}
        for chName in pairs(charMap) do table.insert(names, chName) end
        table.sort(names)
        for _, chName in ipairs(names) do
          local q = charMap[chName]
          if q and q > 0 then
            GameTooltip:AddDoubleLine("  " .. tostring(chName), tostring(q), 0.9, 0.9, 0.9, 0.6, 1, 0.6)
          end
        end
      end
      local actions = _G.FrugalForgeActions
      if not isReady and not item.isVendor and actions and actions.IsAtAuctionHouse() and actions.IsAuctionatorSearchReady() then
        GameTooltip:AddLine("Left-click: Search in Auctionator", 0.3, 0.9, 1)
      elseif not isReady and item.isVendor and actions and actions.IsAtMerchant() then
        GameTooltip:AddLine("Left-click: Buy matched vendor mats", 0.3, 1, 0.5)
      end
      if item.itemId then
        GameTooltip:AddLine("Shift-click: Link item in chat", 0.6, 0.6, 0.6)
      end
      GameTooltip:Show()
    end)
    w:SetScript("OnLeave", function(self)
      ApplyBackdrop(self, baseBg, baseBorder)
      GameTooltip:Hide()
    end)
    w:SetScript("OnClick", function()
      if IsShiftKeyDown and IsShiftKeyDown() and item.itemId then
        local link = type(GetItemInfoCompat) == "function" and select(2, GetItemInfoCompat(item.itemId))
        if link and type(InsertLinkCompat) == "function" then InsertLinkCompat(link) end
        return
      end
      local actions = _G.FrugalForgeActions
      if not actions then return end
      if item.isVendor and actions.IsAtMerchant() then
        actions.BuyVendorMats()
      elseif (not item.isVendor) and actions.IsAtAuctionHouse() and actions.IsAuctionatorSearchReady() then
        local searchName = (item.itemId and type(GetItemInfoCompat) == "function" and GetItemInfoCompat(item.itemId)) or item.name
        if searchName and searchName ~= "" then
          actions.SearchAuctionHouse(searchName, item.needToBuy)
        end
      end
    end)

    w:Show()
    y = y - rowH - 2
  end

  if #prepItems > 0 then
    AddSectionHeader(string.format("PREP / TRANSITION MATERIALS (%d)", #prepItems), "Smelt or craft from owned raw mats", C.violet)
    for _, prep in ipairs(prepItems) do
      AddPrepRow(prep)
    end
    y = y - 6
  end
  if #recipeRows > 0 then
    AddSectionHeader(string.format("RECIPES NEEDED (%d)", #recipeRows), "Unlearned patterns / plans", C.coral)
    for rIdx, item in ipairs(recipeRows) do AddShoppingRow(item, rIdx, false) end
    y = y - 6
  end
  if #vendorRows > 0 then
    AddSectionHeader(string.format("VENDOR MATERIALS (%d)", #vendorRows), "Talk to a vendor & click Buy Vendor Mats", C.gold)
    for rIdx, item in ipairs(vendorRows) do AddShoppingRow(item, rIdx, false) end
    y = y - 6
  end
  if #ahRows > 0 then
    AddSectionHeader(string.format("AUCTION HOUSE MATERIALS (%d)", #ahRows), "Click row at AH to search in Auctionator", C.sky)
    for rIdx, item in ipairs(ahRows) do AddShoppingRow(item, rIdx, false) end
    y = y - 6
  end
  if #readyRows > 0 then
    AddSectionHeader(string.format("OWNED & READY (%d)", #readyRows), "Already covered by your bags / alts", C.emerald)
    for rIdx, item in ipairs(readyRows) do AddShoppingRow(item, rIdx, true) end
  end

  for i = idx + 1, #state.shoppingWidgets do
    state.shoppingWidgets[i]:Hide()
  end
  content:SetHeight(math.max(40, -y + 10))
end

-- Create Modern Dark Frame
function UI.Create()
  if state.frame then return state.frame end
  local app = App()
  local db = _G.FrugalForgeDB or { settings = {} }
  local settings = db.settings or {}

  local f = CreateFrame("Frame", "FrugalForgeFrame", UIParent, "BackdropTemplate")
  f:SetSize(820, 620)
  f:SetPoint("CENTER")
  f:SetFrameStrata("MEDIUM")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:EnableKeyboard(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self)
    HideProfessionMenu()
    self:StartMoving()
  end)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  f:SetScript("OnHide", HideProfessionMenu)
  ApplyBackdrop(f, C.bgMain, C.border)
  f:Hide()

  local function setKeyboardPropagation(frame, propagate)
    if InCombatLockdown and InCombatLockdown() then return end
    frame:SetPropagateKeyboardInput(propagate)
  end
  f:SetScript("OnKeyDown", function(self, key)
    if key == "ESCAPE" then
      HideProfessionMenu()
      self:Hide()
      setKeyboardPropagation(self, false)
    else
      setKeyboardPropagation(self, true)
    end
  end)

  -- Header Container
  local header = CreateFrame("Frame", nil, f, "BackdropTemplate")
  header:SetPoint("TOPLEFT", 1, -1)
  header:SetPoint("TOPRIGHT", -1, -1)
  header:SetHeight(76)
  ApplyBackdrop(header, C.bgHeader, { 0.14, 0.18, 0.26, 1 })

  local goldLine = header:CreateTexture(nil, "ARTWORK")
  goldLine:SetHeight(2)
  goldLine:SetPoint("TOPLEFT", 0, 0)
  goldLine:SetPoint("TOPRIGHT", 0, 0)
  goldLine:SetTexture("Interface\\Buttons\\WHITE8X8")
  goldLine:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 0.85)

  -- Row 1: Brand + Profession Picker + Target + Refresh + Close
  local brandBox = CreateFrame("Frame", nil, header, "BackdropTemplate")
  brandBox:SetSize(28, 28)
  brandBox:SetPoint("TOPLEFT", 14, -10)
  ApplyBackdrop(brandBox, { 0, 0, 0, 1 }, C.gold)
  f.brandIcon = brandBox:CreateTexture(nil, "ARTWORK")
  f.brandIcon:SetPoint("TOPLEFT", 1, -1)
  f.brandIcon:SetPoint("BOTTOMRIGHT", -1, 1)
  f.brandIcon:SetTexture("Interface\\Icons\\Trade_BlackSmithing")

  f.titleText = header:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  f.titleText:SetPoint("LEFT", brandBox, "RIGHT", 8, 2)
  f.titleText:SetText("FrugalForge")
  f.titleText:SetTextColor(C.gold[1], C.gold[2], C.gold[3], 1)

  f.verText = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.verText:SetPoint("LEFT", f.titleText, "RIGHT", 6, -1)
  f.verText:SetText("v" .. tostring(ReadAddonVersion()))
  f.verText:SetTextColor(C.sky[1], C.sky[2], C.sky[3], 1)

  -- Profession picker button
  local profBtn = CreateFlatButton(header, 210, 26, "Select Profession...", "default")
  profBtn:SetPoint("TOPLEFT", 206, -11)
  profBtn.icon = profBtn:CreateTexture(nil, "ARTWORK")
  profBtn.icon:SetSize(16, 16)
  profBtn.icon:SetPoint("LEFT", 7, 0)
  profBtn.icon:SetTexture("Interface\\Icons\\Trade_BlackSmithing")
  profBtn.label:ClearAllPoints()
  profBtn.label:SetPoint("LEFT", 28, 0)
  profBtn.label:SetPoint("RIGHT", -20, 0)
  profBtn.label:SetJustifyH("LEFT")
  profBtn.arrow = profBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  profBtn.arrow:SetPoint("RIGHT", -7, 0)
  profBtn.arrow:SetText("v")
  profBtn.arrow:SetTextColor(C.muted[1], C.muted[2], C.muted[3], 1)
  profBtn:SetScript("OnClick", function(self)
    ToggleProfessionMenu(self)
  end)
  f.profBtn = profBtn

  local targetLbl = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  targetLbl:SetPoint("LEFT", profBtn, "RIGHT", 14, 0)
  targetLbl:SetText("Target Skill:")
  targetLbl:SetTextColor(C.muted[1], C.muted[2], C.muted[3], 1)

  local targetWrap = CreateFrame("Frame", nil, header, "BackdropTemplate")
  targetWrap:SetSize(54, 24)
  targetWrap:SetPoint("LEFT", targetLbl, "RIGHT", 6, 0)
  ApplyBackdrop(targetWrap, C.bgInset, C.borderLight)

  local deltaBox = CreateFrame("EditBox", nil, targetWrap)
  deltaBox:SetPoint("TOPLEFT", 6, -2)
  deltaBox:SetPoint("BOTTOMRIGHT", -6, 2)
  deltaBox:SetFontObject(GameFontHighlight)
  deltaBox:SetAutoFocus(false)
  deltaBox:SetNumeric(true)
  deltaBox:SetMaxLetters(3)
  deltaBox:SetJustifyH("CENTER")
  local build = select(4, GetBuildInfo())
  local defaultCap = (type(build) == "number" and build >= 16000 and build < 20000) and 300 or 375
  deltaBox:SetText(tostring(settings.targetSkill or defaultCap))
  local function commitTarget(box)
    box:ClearFocus()
    local val = tonumber(box:GetText() or "")
    if val and val > 0 and _G.FrugalForgeDB and _G.FrugalForgeDB.settings then
      _G.FrugalForgeDB.settings.targetSkill = val
      if type(app.runLivePipeline) == "function" then
        app.runLivePipeline({ forceTargets = true })
      end
    end
  end
  deltaBox:SetScript("OnEnterPressed", commitTarget)
  deltaBox:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
  deltaBox:SetScript("OnEditFocusLost", function(box)
    local val = tonumber(box:GetText() or "")
    if val and val > 0 and _G.FrugalForgeDB and _G.FrugalForgeDB.settings and val ~= _G.FrugalForgeDB.settings.targetSkill then
      _G.FrugalForgeDB.settings.targetSkill = val
      if type(app.runLivePipeline) == "function" then
        app.runLivePipeline({ forceTargets = true })
      end
    end
  end)
  f.deltaBox = deltaBox

  local closeBtn = CreateFlatButton(header, 26, 26, "X", "default")
  closeBtn:SetPoint("TOPRIGHT", -12, -11)
  closeBtn:SetScript("OnClick", function() f:Hide() end)

  local refreshBtn = CreateFlatButton(header, 88, 26, "Refresh", "primary")
  refreshBtn:SetPoint("RIGHT", closeBtn, "LEFT", -6, 0)
  refreshBtn:SetScript("OnClick", function()
    if type(app.runLivePipeline) == "function" then
      app.runLivePipeline({ forceTargets = true })
    end
  end)
  f.refreshBtn = refreshBtn

  -- Row 2: Skill Progress Bar + Big Estimated Cost Callout
  local progWrap = CreateFrame("Frame", nil, header, "BackdropTemplate")
  progWrap:SetPoint("TOPLEFT", 14, -46)
  progWrap:SetSize(492, 22)
  ApplyBackdrop(progWrap, C.bgInset, C.border)

  local progBar = CreateFrame("StatusBar", nil, progWrap)
  progBar:SetPoint("TOPLEFT", 2, -2)
  progBar:SetPoint("BOTTOMRIGHT", -2, 2)
  progBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
  progBar:SetStatusBarColor(0.22, 0.62, 0.44, 0.85)
  progBar:SetMinMaxValues(0, 300)
  progBar:SetValue(0)
  f.progBar = progBar

  f.progText = progBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.progText:SetPoint("CENTER", 0, 0)
  f.progText:SetText("Select a profession to calculate your route")

  f.costLabel = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.costLabel:SetPoint("LEFT", progWrap, "RIGHT", 16, 0)
  f.costLabel:SetText("Est. Cost:")
  f.costLabel:SetTextColor(C.muted[1], C.muted[2], C.muted[3], 1)

  f.costValue = header:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  f.costValue:SetPoint("LEFT", f.costLabel, "RIGHT", 6, 0)
  f.costValue:SetText("--")
  f.costValue:SetTextColor(C.gold[1], C.gold[2], C.gold[3], 1)

  f.coverageBadge = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.coverageBadge:SetPoint("RIGHT", -14, -19)
  f.coverageBadge:SetJustifyH("RIGHT")
  f.coverageBadge:SetText("")

  -- Tab & Quick-Filter Strip
  local subbar = CreateFrame("Frame", nil, f, "BackdropTemplate")
  subbar:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, 0)
  subbar:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", 0, 0)
  subbar:SetHeight(36)
  ApplyBackdrop(subbar, C.bgSubbar, { 0.12, 0.15, 0.22, 1 })

  f.tabs = {}
  local tabDefs = {
    { key = "route",    label = "Route",    width = 112 },
    { key = "shopping", label = "Shopping", width = 128 },
    { key = "settings", label = "Settings", width = 94 },
  }
  local prevTab = nil
  for _, td in ipairs(tabDefs) do
    local tb = CreateFrame("Button", nil, subbar, "BackdropTemplate")
    tb:SetSize(td.width, 28)
    if prevTab then
      tb:SetPoint("LEFT", prevTab, "RIGHT", 4, 0)
    else
      tb:SetPoint("LEFT", 14, 0)
    end
    tb.label = tb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    tb.label:SetPoint("CENTER", 0, 1)
    tb.label:SetText(td.label)
    tb.underline = tb:CreateTexture(nil, "OVERLAY")
    tb.underline:SetHeight(2)
    tb.underline:SetPoint("BOTTOMLEFT", 1, 1)
    tb.underline:SetPoint("BOTTOMRIGHT", -1, 1)
    tb.underline:SetTexture("Interface\\Buttons\\WHITE8X8")
    tb.underline:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 1)
    tb.underline:Hide()
    tb:SetScript("OnClick", function() SelectTab(td.key) end)
    f.tabs[td.key] = tb
    prevTab = tb
  end

  -- Inline Quick-Filter Pills on right of Tab Bar
  f.pillIgnoreOwned = CreateTogglePill(subbar, 114, 22, "Ignore Owned", function(checked)
    _G.FrugalForgeDB.settings.ignoreOwnedSelection = checked
    if type(app.generatePlan) == "function" then app.generatePlan() end
  end)
  f.pillIgnoreOwned:SetPoint("RIGHT", -14, 0)

  f.pillCurrentChar = CreateTogglePill(subbar, 108, 22, "Current Char", function(checked)
    _G.FrugalForgeDB.settings.currentCharOnlySelection = checked
    if type(app.generatePlan) == "function" then app.generatePlan() end
  end)
  f.pillCurrentChar:SetPoint("RIGHT", f.pillIgnoreOwned, "LEFT", -6, 0)

  f.pillTrainerOnly = CreateTogglePill(subbar, 122, 22, "Trainer / Known", function(checked)
    _G.FrugalForgeDB.settings.trainerAndKnownOnly = checked
    if type(app.generatePlan) == "function" then app.generatePlan() end
  end)
  f.pillTrainerOnly:SetPoint("RIGHT", f.pillCurrentChar, "LEFT", -6, 0)

  -- Footer bar
  local footer = CreateFrame("Frame", nil, f, "BackdropTemplate")
  footer:SetPoint("BOTTOMLEFT", 1, 1)
  footer:SetPoint("BOTTOMRIGHT", -1, 1)
  footer:SetHeight(24)
  ApplyBackdrop(footer, C.bgHeader, { 0.13, 0.17, 0.24, 1 })

  f.footerLeft = footer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.footerLeft:SetPoint("LEFT", 12, 0)
  f.footerLeft:SetText("Ready")
  f.footerLeft:SetTextColor(C.muted[1], C.muted[2], C.muted[3], 1)

  local footerRight = footer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  footerRight:SetPoint("RIGHT", -12, 0)
  footerRight:SetText("Drag header to move  |  Esc to close")
  footerRight:SetTextColor(0.45, 0.50, 0.60, 1)

  -- =====================================================================
  -- PAGE 1: ROUTE TAB
  -- =====================================================================
  local routePage = CreateFrame("Frame", nil, f)
  routePage:SetPoint("TOPLEFT", subbar, "BOTTOMLEFT", 12, -8)
  routePage:SetPoint("BOTTOMRIGHT", footer, "TOPRIGHT", -12, 8)
  f.routePage = routePage

  local routeHint = routePage:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  routeHint:SetPoint("TOPLEFT", 2, -2)
  routeHint:SetText("Click any step card to expand reagents  |  |cffc4b5fdViolet cards|r = Smelt / Transition prep from owned mats")
  routeHint:SetTextColor(C.muted[1], C.muted[2], C.muted[3], 1)

  local collapseBtn = CreateFlatButton(routePage, 88, 20, "Collapse All", "default")
  collapseBtn:SetPoint("TOPRIGHT", 0, 0)
  collapseBtn:SetScript("OnClick", function()
    state.stepExpanded = {}
    RenderRouteTab(_G.FrugalForgeDB and _G.FrugalForgeDB.lastPlan)
  end)

  local expandBtn = CreateFlatButton(routePage, 82, 20, "Expand All", "default")
  expandBtn:SetPoint("RIGHT", collapseBtn, "LEFT", -6, 0)
  expandBtn:SetScript("OnClick", function()
    local plan = _G.FrugalForgeDB and _G.FrugalForgeDB.lastPlan
    if plan and type(plan.steps) == "table" then
      for i = 1, #plan.steps do state.stepExpanded[i] = true end
      RenderRouteTab(plan)
    end
  end)

  local routeScrollBox, _, routeContent = CreateScrollArea(routePage)
  routeScrollBox:SetPoint("TOPLEFT", 0, -26)
  routeScrollBox:SetPoint("BOTTOMRIGHT", 0, 0)
  f.routeContent = routeContent

  f.routeEmpty = routeScrollBox:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  f.routeEmpty:SetPoint("CENTER", 0, 0)
  f.routeEmpty:SetTextColor(C.muted[1], C.muted[2], C.muted[3], 1)
  f.routeEmpty:Hide()

  -- =====================================================================
  -- PAGE 2: SHOPPING TAB
  -- =====================================================================
  local shoppingPage = CreateFrame("Frame", nil, f)
  shoppingPage:SetPoint("TOPLEFT", subbar, "BOTTOMLEFT", 12, -8)
  shoppingPage:SetPoint("BOTTOMRIGHT", footer, "TOPRIGHT", -12, 8)
  shoppingPage:Hide()
  f.shoppingPage = shoppingPage

  f.sendAucBtn = CreateFlatButton(shoppingPage, 168, 26, "Send to Auctionator", "accent")
  f.sendAucBtn:SetPoint("TOPLEFT", 0, 0)
  f.sendAucBtn:SetScript("OnClick", function()
    if _G.FrugalForgeActions then _G.FrugalForgeActions.SendToAuctionator() end
  end)

  f.searchAhBtn = CreateFlatButton(shoppingPage, 92, 26, "Search AH", "default")
  f.searchAhBtn:SetPoint("LEFT", f.sendAucBtn, "RIGHT", 6, 0)
  f.searchAhBtn:SetScript("OnClick", function()
    if _G.FrugalForgeActions then _G.FrugalForgeActions.SearchAuctionHouse() end
  end)

  f.buyVendorBtn = CreateFlatButton(shoppingPage, 148, 26, "Buy Vendor Mats", "emerald")
  f.buyVendorBtn:SetPoint("LEFT", f.searchAhBtn, "RIGHT", 6, 0)
  f.buyVendorBtn:SetScript("OnClick", function()
    if _G.FrugalForgeActions then _G.FrugalForgeActions.BuyVendorMats() end
  end)

  f.shopSummaryText = shoppingPage:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.shopSummaryText:SetPoint("TOPRIGHT", -2, -6)
  f.shopSummaryText:SetJustifyH("RIGHT")

  local shopScrollBox, _, shopContent = CreateScrollArea(shoppingPage)
  shopScrollBox:SetPoint("TOPLEFT", 0, -34)
  shopScrollBox:SetPoint("BOTTOMRIGHT", 0, 0)
  f.shopContent = shopContent

  f.shopEmpty = shopScrollBox:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  f.shopEmpty:SetPoint("CENTER", 0, 0)
  f.shopEmpty:SetTextColor(C.muted[1], C.muted[2], C.muted[3], 1)
  f.shopEmpty:Hide()

  -- =====================================================================
  -- PAGE 3: SETTINGS & DATA TAB
  -- =====================================================================
  local settingsPage = CreateFrame("Frame", nil, f)
  settingsPage:SetPoint("TOPLEFT", subbar, "BOTTOMLEFT", 12, -8)
  settingsPage:SetPoint("BOTTOMRIGHT", footer, "TOPRIGHT", -12, 8)
  settingsPage:Hide()
  f.settingsPage = settingsPage

  -- Left Card: Planner Preferences
  local prefCard = CreateFrame("Frame", nil, settingsPage, "BackdropTemplate")
  prefCard:SetPoint("TOPLEFT", 0, 0)
  prefCard:SetPoint("BOTTOMLEFT", 0, 0)
  prefCard:SetWidth(388)
  ApplyBackdrop(prefCard, C.bgCard, C.border)

  local prefHeader = prefCard:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  prefHeader:SetPoint("TOPLEFT", 14, -12)
  prefHeader:SetText("Planner Preferences")
  prefHeader:SetTextColor(C.gold[1], C.gold[2], C.gold[3], 1)

  local function AddSettingCheck(anchorY, name, label, settingKey, rebuild)
    local cb = CreateFrame("CheckButton", "FrugalForgeSet_" .. name, prefCard, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", 12, anchorY)
    cb.text:SetText(label)
    cb.text:SetTextColor(0.92, 0.94, 0.98, 1)
    cb:SetScript("OnClick", function(self)
      _G.FrugalForgeDB.settings[settingKey] = self:GetChecked() and true or false
      if rebuild and type(app.runLivePipeline) == "function" then
        app.runLivePipeline({ forceTargets = true })
      elseif type(app.generatePlan) == "function" then
        app.generatePlan()
      end
    end)
    return cb
  end

  f.chkAutoLive = AddSettingCheck(-38, "AutoLive", "Auto-Live plan updates on open / bags / skill-up", "autoLive", false)
  f.chkTrainerOnly = AddSettingCheck(-66, "TrainerOnly", "Trainer & already-known recipes only", "trainerAndKnownOnly", false)
  f.chkCurrentChar = AddSettingCheck(-94, "CurrentChar", "Use current character mats only (ignore alts)", "currentCharOnlySelection", false)
  f.chkIgnoreOwned = AddSettingCheck(-122, "IgnoreOwned", "Ignore owned mats when choosing recipes", "ignoreOwnedSelection", false)
  f.chkIntermediates = AddSettingCheck(-150, "Intermediates", "Craft intermediates & smelt owned ores", "useCraftIntermediates", true)

  -- Owned Value Factor Slider
  local ovLabel = prefCard:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  ovLabel:SetPoint("TOPLEFT", 14, -196)
  ovLabel:SetText("Owned Value Factor (Opportunity Cost)")
  ovLabel:SetTextColor(C.sky[1], C.sky[2], C.sky[3], 1)

  local ovSlider = CreateFrame("Slider", "FrugalForgeUI_OwnedValueSlider", prefCard, "OptionsSliderTemplate")
  ovSlider:SetPoint("TOPLEFT", 16, -222)
  ovSlider:SetWidth(346)
  ovSlider:SetMinMaxValues(0, 1)
  ovSlider:SetValueStep(0.05)
  ovSlider:SetObeyStepOnDrag(true)
  _G[ovSlider:GetName() .. "Low"]:SetText("0.0 (Free)")
  _G[ovSlider:GetName() .. "High"]:SetText("1.0 (Full AH)")
  ovSlider:SetValue(settings.ownedValueFactor or 0.9)
  _G[ovSlider:GetName() .. "Text"]:SetText(string.format("%.2f", ovSlider:GetValue()))
  ovSlider:SetScript("OnValueChanged", function(self, value)
    value = math.floor(value * 20 + 0.5) / 20
    _G[self:GetName() .. "Text"]:SetText(string.format("%.2f", value))
    if _G.FrugalForgeDB and _G.FrugalForgeDB.settings and math.abs((_G.FrugalForgeDB.settings.ownedValueFactor or 0.9) - value) > 0.001 then
      _G.FrugalForgeDB.settings.ownedValueFactor = value
      if type(app.generatePlan) == "function" then app.generatePlan() end
    end
  end)
  f.ovSlider = ovSlider

  local ovDesc = prefCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  ovDesc:SetPoint("TOPLEFT", 14, -254)
  ovDesc:SetWidth(356)
  ovDesc:SetJustifyH("LEFT")
  ovDesc:SetText("Controls how strongly FrugalForge values mats you already own. 0.90 prefers using your stock while preventing wasteful use of high-value mats.")
  ovDesc:SetTextColor(C.muted[1], C.muted[2], C.muted[3], 1)

  -- Font Size Slider
  local fsLabel = prefCard:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  fsLabel:SetPoint("TOPLEFT", 14, -310)
  fsLabel:SetText("Text Size")
  fsLabel:SetTextColor(C.sky[1], C.sky[2], C.sky[3], 1)

  local fsSlider = CreateFrame("Slider", "FrugalForgeUI_FontSizeSlider", prefCard, "OptionsSliderTemplate")
  fsSlider:SetPoint("TOPLEFT", 16, -336)
  fsSlider:SetWidth(346)
  fsSlider:SetMinMaxValues(10, 16)
  fsSlider:SetValueStep(1)
  fsSlider:SetObeyStepOnDrag(true)
  _G[fsSlider:GetName() .. "Low"]:SetText("10")
  _G[fsSlider:GetName() .. "High"]:SetText("16")
  fsSlider:SetValue(math.min(16, math.max(10, settings.fontSize or 12)))
  _G[fsSlider:GetName() .. "Text"]:SetText(tostring(fsSlider:GetValue()))
  fsSlider:SetScript("OnValueChanged", function(self, value)
    value = math.floor(value + 0.5)
    _G[self:GetName() .. "Text"]:SetText(tostring(value))
    if _G.FrugalForgeDB and _G.FrugalForgeDB.settings and _G.FrugalForgeDB.settings.fontSize ~= value then
      _G.FrugalForgeDB.settings.fontSize = value
      UI.Update()
    end
  end)
  f.fsSlider = fsSlider

  -- Right Card: Data Status & Manual Tools
  local dataCard = CreateFrame("Frame", nil, settingsPage, "BackdropTemplate")
  dataCard:SetPoint("TOPLEFT", prefCard, "TOPRIGHT", 10, 0)
  dataCard:SetPoint("BOTTOMRIGHT", 0, 0)
  ApplyBackdrop(dataCard, C.bgCard, C.border)

  local dataHeader = dataCard:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  dataHeader:SetPoint("TOPLEFT", 14, -12)
  dataHeader:SetText("Data Sources & Tools")
  dataHeader:SetTextColor(C.gold[1], C.gold[2], C.gold[3], 1)

  f.statusSnap = dataCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.statusSnap:SetPoint("TOPLEFT", 14, -36)
  f.statusSnap:SetWidth(370)
  f.statusSnap:SetJustifyH("LEFT")

  f.statusOwned = dataCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.statusOwned:SetPoint("TOPLEFT", 14, -54)
  f.statusOwned:SetWidth(370)
  f.statusOwned:SetJustifyH("LEFT")

  f.statusPlan = dataCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.statusPlan:SetPoint("TOPLEFT", 14, -72)
  f.statusPlan:SetWidth(370)
  f.statusPlan:SetJustifyH("LEFT")

  f.statusScan = dataCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.statusScan:SetPoint("TOPLEFT", 14, -90)
  f.statusScan:SetWidth(370)
  f.statusScan:SetJustifyH("LEFT")

  local btnScanAh = CreateFlatButton(dataCard, 178, 24, "Refresh Prices (AH)", "accent")
  btnScanAh:SetPoint("TOPLEFT", 14, -116)
  btnScanAh:SetScript("OnClick", function()
    if type(app.scanAh) == "function" then app.scanAh() end
  end)

  local btnScanMissing = CreateFlatButton(dataCard, 178, 24, "Scan Missing Prices", "default")
  btnScanMissing:SetPoint("LEFT", btnScanAh, "RIGHT", 8, 0)
  btnScanMissing:SetScript("OnClick", function()
    if type(app.scanMissing) == "function" then app.scanMissing() end
  end)

  local btnOwned = CreateFlatButton(dataCard, 178, 24, "Refresh Owned Mats", "default")
  btnOwned:SetPoint("TOPLEFT", 14, -146)
  btnOwned:SetScript("OnClick", function()
    if type(app.importOwned) == "function" then app.importOwned() end
  end)

  local btnTargets = CreateFlatButton(dataCard, 178, 24, "Rebuild Targets", "default")
  btnTargets:SetPoint("LEFT", btnOwned, "RIGHT", 8, 0)
  btnTargets:SetScript("OnClick", function()
    if type(app.buildTargetsFromUi) == "function" then app.buildTargetsFromUi() end
  end)

  local btnExport = CreateFlatButton(dataCard, 178, 24, "Export Plan (Text)", "primary")
  btnExport:SetPoint("TOPLEFT", 14, -176)
  btnExport:SetScript("OnClick", function()
    if type(app.exportPlan) == "function" then app.exportPlan() end
  end)

  local btnDebug = CreateFlatButton(dataCard, 178, 24, "Diagnostics / Debug", "default")
  btnDebug:SetPoint("LEFT", btnExport, "RIGHT", 8, 0)
  btnDebug:SetScript("OnClick", function()
    if type(app.showDebug) == "function" then app.showDebug() end
  end)

  local sumHdr = dataCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  sumHdr:SetPoint("TOPLEFT", 14, -214)
  sumHdr:SetText("Plan Summary")
  sumHdr:SetTextColor(C.sky[1], C.sky[2], C.sky[3], 1)

  local sumBoxFrame = CreateFrame("Frame", nil, dataCard, "BackdropTemplate")
  sumBoxFrame:SetPoint("TOPLEFT", 14, -230)
  sumBoxFrame:SetPoint("BOTTOMRIGHT", -14, 14)
  ApplyBackdrop(sumBoxFrame, C.bgInset, C.border)

  local sumScroll = CreateFrame("ScrollFrame", nil, sumBoxFrame, "UIPanelScrollFrameTemplate")
  sumScroll:SetPoint("TOPLEFT", 6, -6)
  sumScroll:SetPoint("BOTTOMRIGHT", -26, 6)

  local sumEdit = CreateFrame("EditBox", nil, sumScroll)
  sumEdit:SetMultiLine(true)
  sumEdit:SetFontObject(GameFontHighlightSmall)
  sumEdit:SetWidth(330)
  sumEdit:SetAutoFocus(false)
  sumEdit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  sumScroll:SetScrollChild(sumEdit)
  f.summaryBox = sumEdit

  state.frame = f
  SelectTab(state.activeTab)
  return f
end

function UI.GetFrame()
  return state.frame
end

function UI.GetTargetSkillInput()
  if state.frame and state.frame.deltaBox then
    return tonumber(state.frame.deltaBox:GetText() or "")
  end
  return nil
end

function UI.UpdateScanStatus()
  local f = state.frame
  if not f then return end
  local status = _G.FrugalScan_ScanStatus
  local text
  if status and status.running then
    local total = tonumber(status.total) or 0
    local remaining = tonumber(status.remaining) or 0
    local done = total - remaining
    if total > 0 then
      text = string.format("|cfffbbf24Scanning AH: %d / %d (%d left)|r", done, total, remaining)
    else
      text = "|cfffbbf24Scanning AH...|r"
    end
  else
    local db = _G.FrugalForgeDB
    local autoOn = not (db and db.settings and db.settings.autoLive == false)
    local app = _G.FrugalForgeApp
    local selProf = app and type(app.getProfessionById) == "function" and db and db.settings and app.getProfessionById(db.settings.selectedProfessionId) or nil
    local profName = (db and db.lastPlan and db.lastPlan.professionName) or (selProf and selProf.name) or nil
    local calCount = 0
    if profName and db and type(db.liveRecipeBounds) == "table" then
      local pMap = db.liveRecipeBounds[string.lower(profName)]
      if type(pMap) == "table" then
        for _ in pairs(pMap) do calCount = calCount + 1 end
      end
    end
    local calText = ""
    if app and app.isWowForever then
      if calCount > 0 then
        calText = string.format("  |cff38bdf8Forever DB|r |cff64748b(+%d live)|r", calCount)
      else
        calText = "  |cff38bdf8Forever DB (1.60.1)|r"
      end
    elseif profName then
      if calCount > 0 then
        calText = string.format("  |cff38bdf8Calibrated (%d)|r", calCount)
      else
        calText = string.format("  |cfffbbf24Open %s window to calibrate skillups|r", profName)
      end
    end
    text = (autoOn and "|cff4ade80Auto-Live active|r" or "|cff94a3b8Manual mode|r") .. calText
  end
  if f.footerLeft then f.footerLeft:SetText(text) end
  if f.statusScan then
    f.statusScan:SetText("Scanner: " .. (status and status.running and "running" or "idle"))
  end
end

function UI.UpdateActionButtons()
  local f = state.frame
  if not f then return end
  local actions = _G.FrugalForgeActions

  if f.sendAucBtn then
    local ahItems = actions and actions.GetRemainingAhItems and actions.GetRemainingAhItems() or {}
    local aucReady = actions and actions.IsAuctionatorShoppingReady and actions.IsAuctionatorShoppingReady()
    if aucReady and #ahItems > 0 then
      f.sendAucBtn:SetFlatEnabled(true)
      f.sendAucBtn:SetLabel(string.format("Send to Auctionator (%d)", #ahItems))
    else
      f.sendAucBtn:SetFlatEnabled(false)
      f.sendAucBtn:SetLabel("Send to Auctionator")
    end
  end

  if f.searchAhBtn then
    local ahItems = actions and actions.GetRemainingAhItems and actions.GetRemainingAhItems() or {}
    local canSearch = actions and actions.IsAtAuctionHouse and actions.IsAtAuctionHouse()
      and actions.IsAuctionatorSearchReady and actions.IsAuctionatorSearchReady()
    f.searchAhBtn:SetFlatEnabled(canSearch and #ahItems > 0)
  end

  if f.buyVendorBtn then
    local res = actions and actions.GetMerchantMatches and actions.GetMerchantMatches() or { matches = {} }
    local count = #(res.matches or {})
    if count > 0 then
      f.buyVendorBtn:SetFlatEnabled(true)
      f.buyVendorBtn:SetLabel(string.format("Buy Vendor Mats (%d)", count))
    else
      f.buyVendorBtn:SetFlatEnabled(false)
      f.buyVendorBtn:SetLabel("Buy Vendor Mats")
    end
  end
end

function UI.Update()
  local f = state.frame
  if not f then return end
  local app = App()
  local db = _G.FrugalForgeDB or { settings = {} }
  local settings = db.settings or {}
  local plan = db.lastPlan

  -- Profession button & icon
  local selProf = type(app.getProfessionById) == "function" and app.getProfessionById(settings.selectedProfessionId) or nil
  if selProf then
    local known, rank, maxRank = false, nil, nil
    if type(app.hasProfession) == "function" then
      known, rank, maxRank = app.hasProfession(selProf.name)
    end
    local iconPath = PROF_ICONS[selProf.name] or "Interface\\Icons\\Trade_BlackSmithing"
    f.brandIcon:SetTexture(iconPath)
    f.profBtn.icon:SetTexture(iconPath)
    if known and rank then
      f.profBtn:SetLabel(string.format("%s (%d)", selProf.name, rank))
    else
      f.profBtn:SetLabel(selProf.name)
    end
  else
    f.profBtn:SetLabel("Select Profession...")
  end

  -- Sync target box when not actively focused
  if f.deltaBox and not f.deltaBox:HasFocus() and settings.targetSkill then
    f.deltaBox:SetText(tostring(settings.targetSkill))
  end

  -- Sync quick-filter pills & settings checkboxes
  f.pillIgnoreOwned:SetCheckedState(settings.ignoreOwnedSelection == true)
  f.pillCurrentChar:SetCheckedState(settings.currentCharOnlySelection == true)
  f.pillTrainerOnly:SetCheckedState(settings.trainerAndKnownOnly == true)

  if f.chkAutoLive then f.chkAutoLive:SetChecked(settings.autoLive ~= false) end
  if f.chkTrainerOnly then f.chkTrainerOnly:SetChecked(settings.trainerAndKnownOnly == true) end
  if f.chkCurrentChar then f.chkCurrentChar:SetChecked(settings.currentCharOnlySelection == true) end
  if f.chkIgnoreOwned then f.chkIgnoreOwned:SetChecked(settings.ignoreOwnedSelection == true) end
  if f.chkIntermediates then f.chkIntermediates:SetChecked(settings.useCraftIntermediates ~= false) end

  -- Progress bar & header metrics
  if plan and plan.generatedAt then
    local curSkill = tonumber(plan.currentSkill) or 1
    local tgtSkill = tonumber(plan.targetSkill) or settings.targetSkill or 300
    local maxSkill = math.max(tgtSkill, tonumber(plan.maxSkill) or 300)
    f.progBar:SetMinMaxValues(0, math.max(1, tgtSkill))
    f.progBar:SetValue(math.min(tgtSkill, curSkill))
    local pct = tgtSkill > 0 and math.min(100, math.floor((curSkill / tgtSkill) * 100)) or 0
    f.progText:SetText(string.format("|cffffffff%s|r  |cff94a3b8•|r  Skill |cfff5c451%d|r / %d  ->  Target |cff4ade80%d|r  (%d%%)",
      plan.professionName or (selProf and selProf.name) or "Profession", curSkill, maxSkill, tgtSkill, pct))

    f.costValue:SetText(CopperToText(plan.totalCostCopper or 0))
    local miss = plan.missingPriceItemCount or 0
    if miss > 0 then
      f.coverageBadge:SetText(string.format("|cfff87171%d missing|r |cff94a3b8(%d%%)|r", miss, plan.coveragePercent or 0))
    else
      f.coverageBadge:SetText(string.format("|cff4ade80%d%% priced|r", plan.coveragePercent or 0))
    end

    local stepCount = type(plan.steps) == "table" and #plan.steps or 0
    local buyCount = tonumber(plan.buyCount) or 0
    local prepCount = type(plan.prepItems) == "table" and #plan.prepItems or 0
    f.tabs.route.label:SetText(string.format("Route (%d)", stepCount))
    if prepCount > 0 then
      f.tabs.shopping.label:SetText(string.format("Shopping (%d+%d)", buyCount, prepCount))
    else
      f.tabs.shopping.label:SetText(string.format("Shopping (%d)", buyCount))
    end
  else
    f.progBar:SetMinMaxValues(0, 300)
    f.progBar:SetValue(0)
    f.progText:SetText("Select a profession to calculate your route")
    f.costValue:SetText("--")
    f.coverageBadge:SetText("")
    f.tabs.route.label:SetText("Route")
    f.tabs.shopping.label:SetText("Shopping")
  end

  -- Data Status in Settings Tab
  local snap = type(app.latestSnapshot) == "function" and app.latestSnapshot() or nil
  local owned = type(app.latestOwned) == "function" and app.latestOwned() or nil
  local fmtAge = type(app.fmtAge) == "function" and app.fmtAge or function() return "" end
  local getEpoch = type(app.getSnapshotEpoch) == "function" and app.getSnapshotEpoch or function() return nil end

  if snap then
    local src = snap.source or "AH Scan"
    local cnt = type(snap.prices) == "table" and #snap.prices or 0
    f.statusSnap:SetText(string.format("|cff94a3b8Prices:|r |cffffffff%s|r (%d items, %s)", src, cnt, fmtAge(getEpoch(snap))))
  else
    f.statusSnap:SetText("|cff94a3b8Prices:|r |cfff87171none loaded|r")
  end

  if owned then
    local src = owned.source or "Inventory"
    local cnt = owned.itemCount or (type(owned.items) == "table" and #owned.items or 0)
    f.statusOwned:SetText(string.format("|cff94a3b8Owned Mats:|r |cffffffff%s|r (%d items, %s)", src, cnt, fmtAge(getEpoch(owned))))
  else
    f.statusOwned:SetText("|cff94a3b8Owned Mats:|r |cfff87171none loaded|r")
  end

  if plan and plan.generatedAt then
    f.statusPlan:SetText(string.format("|cff94a3b8Plan:|r |cffffffff%s|r (%s)", plan.generatedAt, fmtAge(plan.generatedAtEpochUtc or time())))
    if f.summaryBox then
      f.summaryBox:SetText(plan.summaryText or "")
    end
  else
    f.statusPlan:SetText("|cff94a3b8Plan:|r not generated yet")
    if f.summaryBox then f.summaryBox:SetText("") end
  end

  RenderRouteTab(plan)
  RenderShoppingTab(plan)
  UI.UpdateActionButtons()
  UI.UpdateScanStatus()
end

function UI.Toggle()
  local f = UI.Create()
  if f:IsShown() then
    HideProfessionMenu()
    f:Hide()
  else
    f:Show()
    local app = App()
    local db = _G.FrugalForgeDB
    if db and db.settings and db.settings.autoLive ~= false and type(app.runLivePipeline) == "function" then
      app.runLivePipeline()
    else
      UI.Update()
    end
  end
end

function UI.IsShown()
  return state.frame and state.frame:IsShown() or false
end
