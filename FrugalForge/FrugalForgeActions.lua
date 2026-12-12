local ADDON_NAME = ... or "FrugalForge"

local Actions = {}
_G.FrugalForgeActions = Actions

local GetItemInfoCompat = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetItemCountCompat = (C_Item and C_Item.GetItemCount) or GetItemCount

local function Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cff7dd3fcFrugalForge|r: " .. tostring(msg))
end

local function CopperToText(c)
  if not c then return "?" end
  c = math.floor(c + 0.5)
  local gold = math.floor(c / 10000)
  local silver = math.floor((c % 10000) / 100)
  local copper = c % 100
  if gold > 0 then
    return string.format("%dg %ds %dc", gold, silver, copper)
  elseif silver > 0 then
    return string.format("%ds %dc", silver, copper)
  end
  return string.format("%dc", copper)
end

local function ParseItemIdFromLink(link)
  if type(link) ~= "string" then return nil end
  local id = string.match(link, "item:(%d+)")
  return id and tonumber(id) or nil
end

local function ResolveItemName(itemId, fallbackName)
  if itemId and type(GetItemInfoCompat) == "function" then
    local name = GetItemInfoCompat(itemId)
    if type(name) == "string" and name ~= "" then
      return name
    end
  end
  if type(fallbackName) == "string" and fallbackName ~= "" then
    return fallbackName
  end
  return nil
end

local function GetMerchantItemInfoCompat(index)
  if C_MerchantFrame and type(C_MerchantFrame.GetItemInfo) == "function" then
    local info = C_MerchantFrame.GetItemInfo(index)
    if type(info) == "table" then
      return info.name, info.texture, info.price or 0, info.stackCount or 1,
        info.numAvailable ~= nil and info.numAvailable or -1,
        info.isPurchasable ~= false, info.isUsable ~= false, info.hasExtendedCost == true
    end
  end
  if type(GetMerchantItemInfo) == "function" then
    local name, texture, price, stackCount, numAvailable, isPurchasable, isUsable, hasExtendedCost = GetMerchantItemInfo(index)
    return name, texture, price or 0, stackCount or 1,
      numAvailable ~= nil and numAvailable or -1,
      isPurchasable ~= false, isUsable ~= false, hasExtendedCost == true
  end
  return nil
end

function Actions.IsAtAuctionHouse()
  if AuctionHouseFrame and AuctionHouseFrame.IsShown and AuctionHouseFrame:IsShown() then
    return true
  end
  if AuctionFrame and AuctionFrame.IsShown and AuctionFrame:IsShown() then
    return true
  end
  return false
end

function Actions.IsAtMerchant()
  return MerchantFrame and MerchantFrame.IsShown and MerchantFrame:IsShown() or false
end

function Actions.IsAuctionatorShoppingReady()
  return type(Auctionator) == "table"
    and type(Auctionator.API) == "table"
    and type(Auctionator.API.v1) == "table"
    and type(Auctionator.API.v1.ConvertToSearchString) == "function"
    and type(Auctionator.API.v1.CreateShoppingList) == "function"
end

function Actions.IsAuctionatorSearchReady()
  return type(Auctionator) == "table"
    and type(Auctionator.API) == "table"
    and type(Auctionator.API.v1) == "table"
    and (type(Auctionator.API.v1.MultiSearchAdvanced) == "function"
      or type(Auctionator.API.v1.MultiSearchExact) == "function")
end

local function GetActiveShoppingItems()
  local plan = FrugalForgeDB and FrugalForgeDB.lastPlan
  if type(plan) ~= "table" or type(plan.shoppingItems) ~= "table" then
    return {}
  end
  return plan.shoppingItems
end

local function ComputeRemainingNeed(entry)
  if type(entry) ~= "table" then return 0 end
  local need = tonumber(entry.needToBuy) or 0
  if need <= 0 then return 0 end
  local baseLive = tonumber(entry.liveOwnedAtPlan) or 0
  local currentLive = 0
  if entry.itemId and type(GetItemCountCompat) == "function" then
    currentLive = GetItemCountCompat(entry.itemId, true) or 0
  end
  local gained = math.max(0, currentLive - baseLive)
  return math.max(0, math.ceil(need) - gained)
end

function Actions.GetRemainingAhItems()
  local list = {}
  local seen = {}
  for _, entry in ipairs(GetActiveShoppingItems()) do
    if entry and entry.itemId and not entry.isVendor and not entry.recipeVendorPrice then
      local remaining = ComputeRemainingNeed(entry)
      if remaining > 0 and not seen[entry.itemId] then
        local name = ResolveItemName(entry.itemId, entry.name)
        if name and not string.match(name, "^item %d+$") then
          seen[entry.itemId] = true
          table.insert(list, {
            itemId = entry.itemId,
            name = name,
            qty = remaining,
          })
        end
      end
    end
  end
  return list
end

function Actions.GetMerchantMatches()
  local result = { matches = {}, totalCost = 0, totalUnits = 0 }
  if not Actions.IsAtMerchant() or type(GetMerchantNumItems) ~= "function" then
    return result
  end

  local wantedById = {}
  for _, entry in ipairs(GetActiveShoppingItems()) do
    if entry and entry.itemId then
      local remaining = ComputeRemainingNeed(entry)
      if remaining > 0 then
        -- Allow vendor items, vendor recipes, or any mat that this vendor happens to sell
        local existing = wantedById[entry.itemId]
        if existing then
          existing.needQty = existing.needQty + remaining
        else
          wantedById[entry.itemId] = {
            itemId = entry.itemId,
            name = ResolveItemName(entry.itemId, entry.name) or ("item " .. tostring(entry.itemId)),
            needQty = remaining,
            isRecipe = entry.isRecipe == true,
          }
        end
      end
    end
  end

  if next(wantedById) == nil then
    return result
  end

  local numItems = GetMerchantNumItems() or 0
  local matchedIds = {}
  for i = 1, numItems do
    local itemId = (type(GetMerchantItemID) == "function" and GetMerchantItemID(i))
      or ParseItemIdFromLink(type(GetMerchantItemLink) == "function" and GetMerchantItemLink(i) or nil)
    if itemId and wantedById[itemId] and not matchedIds[itemId] then
      local name, _, price, stackCount, numAvailable, isPurchasable, _, hasExtendedCost = GetMerchantItemInfoCompat(i)
      if isPurchasable and (not hasExtendedCost) and (numAvailable == -1 or numAvailable > 0) then
        local want = wantedById[itemId]
        local buyQty = want.needQty
        if numAvailable ~= -1 and numAvailable < buyQty then
          buyQty = numAvailable
        end
        if buyQty > 0 then
          local maxStack = (type(GetMerchantItemMaxStack) == "function" and GetMerchantItemMaxStack(i))
            or (type(GetItemInfoCompat) == "function" and select(8, GetItemInfoCompat(itemId)))
            or 1
          if not maxStack or maxStack < 1 then maxStack = 1 end
          stackCount = (stackCount and stackCount > 0) and stackCount or 1
          local unitPrice = (price or 0) / stackCount
          local totalCost = math.floor(unitPrice * buyQty + 0.5)
          matchedIds[itemId] = true
          table.insert(result.matches, {
            index = i,
            itemId = itemId,
            name = name or want.name,
            needQty = buyQty,
            maxStack = maxStack,
            stackCount = stackCount,
            unitPrice = unitPrice,
            totalCost = totalCost,
            numAvailable = numAvailable,
          })
          result.totalCost = result.totalCost + totalCost
          result.totalUnits = result.totalUnits + buyQty
        end
      end
    end
  end

  return result
end

function Actions.BuyVendorMats()
  if not Actions.IsAtMerchant() then
    Print("Talk to a merchant first to buy vendor materials.")
    return false
  end
  if type(BuyMerchantItem) ~= "function" then
    Print("Merchant purchase API unavailable.")
    return false
  end

  local res = Actions.GetMerchantMatches()
  if #res.matches == 0 then
    Print("This merchant does not sell any remaining materials from your plan.")
    return false
  end

  local money = (type(GetMoney) == "function" and GetMoney()) or 0
  local boughtKinds = 0
  local boughtUnits = 0
  local spentCopper = 0
  local skippedForGold = 0

  for _, m in ipairs(res.matches) do
    local remaining = m.needQty
    local affordable = true
    if m.unitPrice > 0 and money < math.floor(m.unitPrice + 0.5) then
      affordable = false
      skippedForGold = skippedForGold + 1
    end
    if affordable then
      local boughtThis = 0
      while remaining > 0 do
        local chunk = math.min(remaining, m.maxStack)
        local chunkCost = math.floor(m.unitPrice * chunk + 0.5)
        if m.unitPrice > 0 and chunkCost > money then
          chunk = math.floor(money / m.unitPrice)
          if chunk <= 0 then
            skippedForGold = skippedForGold + 1
            break
          end
          chunkCost = math.floor(m.unitPrice * chunk + 0.5)
        end
        BuyMerchantItem(m.index, chunk)
        remaining = remaining - chunk
        boughtThis = boughtThis + chunk
        money = math.max(0, money - chunkCost)
        spentCopper = spentCopper + chunkCost
      end
      if boughtThis > 0 then
        boughtKinds = boughtKinds + 1
        boughtUnits = boughtUnits + boughtThis
      end
    end
  end

  if boughtUnits > 0 then
    Print(string.format("Purchased %d item(s) across %d vendor mat(s) for %s.",
      boughtUnits, boughtKinds, CopperToText(spentCopper)))
  end
  if skippedForGold > 0 then
    Print("Not enough gold to buy all remaining vendor materials.")
  end

  if type(_G.FrugalForge_RequestLiveRefresh) == "function" then
    _G.FrugalForge_RequestLiveRefresh(0.35)
  end
  if C_Timer and C_Timer.After then
    C_Timer.After(0.4, Actions.UpdateMerchantButton)
  end
  return boughtUnits > 0
end

function Actions.SendToAuctionator()
  if not Actions.IsAuctionatorShoppingReady() then
    Print("Auctionator is not loaded or does not support Shopping List API v1.")
    return false
  end

  local ahItems = Actions.GetRemainingAhItems()
  if #ahItems == 0 then
    Print("No remaining Auction House items in your current plan.")
    return false
  end

  local plan = FrugalForgeDB and FrugalForgeDB.lastPlan
  local profName = (plan and plan.professionName)
    or (FrugalForgeDB and FrugalForgeDB.targets and FrugalForgeDB.targets.professionName)
    or "Plan"
  local listName = "FrugalForge: " .. tostring(profName)

  local searchStrings = {}
  for _, item in ipairs(ahItems) do
    local ok, searchStr = pcall(Auctionator.API.v1.ConvertToSearchString, "FrugalForge", {
      searchString = item.name,
      isExact = true,
      categoryKey = "",
      quantity = item.qty,
    })
    if ok and type(searchStr) == "string" and searchStr ~= "" then
      table.insert(searchStrings, searchStr)
    end
  end

  if #searchStrings == 0 then
    Print("Could not convert shopping items for Auctionator.")
    return false
  end

  local ok, err = pcall(Auctionator.API.v1.CreateShoppingList, "FrugalForge", listName, searchStrings)
  if not ok then
    Print("Auctionator shopping list error: " .. tostring(err))
    return false
  end

  Print(string.format("Sent %d item(s) to Auctionator list \"%s\".", #searchStrings, listName))
  return true
end

function Actions.SearchAuctionHouse(singleItemName, singleQty)
  if not Actions.IsAuctionatorSearchReady() then
    Print("Auctionator is not loaded.")
    return false
  end
  if not Actions.IsAtAuctionHouse() then
    Print("Open the Auction House first to search.")
    return false
  end

  local items = {}
  if type(singleItemName) == "string" and singleItemName ~= "" then
    table.insert(items, { name = singleItemName, qty = tonumber(singleQty) or nil })
  else
    items = Actions.GetRemainingAhItems()
  end

  if #items == 0 then
    Print("No remaining Auction House items to search.")
    return false
  end

  -- Prefer MultiSearchAdvanced so Auctionator displays exact target quantities
  if type(Auctionator.API.v1.MultiSearchAdvanced) == "function" then
    local terms = {}
    for _, item in ipairs(items) do
      local clean = tostring(item.name):gsub('[;"^]', "")
      if clean ~= "" then
        local term = {
          searchString = clean,
          isExact = true,
          categoryKey = "",
        }
        if item.qty and item.qty > 0 then
          term.quantity = math.ceil(item.qty)
        end
        table.insert(terms, term)
      end
    end
    if #terms > 0 then
      local ok, err = pcall(Auctionator.API.v1.MultiSearchAdvanced, "FrugalForge", terms)
      if ok then
        return true
      end
      -- Fall through to MultiSearchExact if MultiSearchAdvanced rejected anything
    end
  end

  if type(Auctionator.API.v1.MultiSearchExact) == "function" then
    local names = {}
    for _, item in ipairs(items) do
      local clean = tostring(item.name):gsub('[;"^]', "")
      if clean ~= "" then
        table.insert(names, clean)
      end
    end
    if #names > 0 then
      local ok, err = pcall(Auctionator.API.v1.MultiSearchExact, "FrugalForge", names)
      if not ok then
        Print("Auctionator search error: " .. tostring(err))
        return false
      end
      return true
    end
  end

  return false
end

-- Docked quick-buy button on Blizzard's MerchantFrame
local merchantBtn = nil

local function EnsureMerchantButton()
  if merchantBtn or not MerchantFrame then return merchantBtn end

  local btn = CreateFrame("Button", "FrugalForgeMerchantBuyButton", MerchantFrame, "UIPanelButtonTemplate")
  btn:SetSize(164, 24)
  btn:SetPoint("BOTTOMRIGHT", MerchantFrame, "TOPRIGHT", -24, 2)
  btn:SetText("FF: Buy Vendor Mats")
  btn:Hide()

  btn:SetScript("OnClick", function()
    Actions.BuyVendorMats()
  end)

  btn:SetScript("OnEnter", function(self)
    local res = Actions.GetMerchantMatches()
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("FrugalForge — Buy Vendor Mats", 1, 0.82, 0)
    if #res.matches == 0 then
      GameTooltip:AddLine("No remaining vendor mats at this merchant.", 0.7, 0.7, 0.7)
    else
      for _, m in ipairs(res.matches) do
        GameTooltip:AddDoubleLine(
          string.format("%s x%d", m.name, m.needQty),
          CopperToText(m.totalCost),
          1, 1, 1, 0.4, 1, 0.6
        )
      end
      GameTooltip:AddLine(" ")
      GameTooltip:AddDoubleLine("Total vendor cost:", CopperToText(res.totalCost), 1, 0.82, 0, 1, 1, 1)
    end
    GameTooltip:Show()
  end)

  btn:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)

  merchantBtn = btn
  return merchantBtn
end

function Actions.UpdateMerchantButton()
  if not Actions.IsAtMerchant() then
    if merchantBtn then merchantBtn:Hide() end
    if type(_G.FrugalForge_UpdateActionButtons) == "function" then
      pcall(_G.FrugalForge_UpdateActionButtons)
    end
    return
  end

  local btn = EnsureMerchantButton()
  local res = Actions.GetMerchantMatches()
  if btn then
    if #res.matches > 0 then
      btn:SetText(string.format("FF: Buy Mats (%d)", #res.matches))
      btn:Show()
    else
      btn:Hide()
    end
  end

  if type(_G.FrugalForge_UpdateActionButtons) == "function" then
    pcall(_G.FrugalForge_UpdateActionButtons)
  end
end

local actionEvents = CreateFrame("Frame")
pcall(actionEvents.RegisterEvent, actionEvents, "MERCHANT_SHOW")
pcall(actionEvents.RegisterEvent, actionEvents, "MERCHANT_CLOSED")
pcall(actionEvents.RegisterEvent, actionEvents, "MERCHANT_UPDATE")
pcall(actionEvents.RegisterEvent, actionEvents, "AUCTION_HOUSE_SHOW")
pcall(actionEvents.RegisterEvent, actionEvents, "AUCTION_HOUSE_CLOSED")
pcall(actionEvents.RegisterEvent, actionEvents, "BAG_UPDATE_DELAYED")

actionEvents:SetScript("OnEvent", function(_, event)
  if event == "MERCHANT_SHOW" or event == "MERCHANT_UPDATE" then
    if C_Timer and C_Timer.After then
      C_Timer.After(0.1, Actions.UpdateMerchantButton)
    else
      Actions.UpdateMerchantButton()
    end
  elseif event == "MERCHANT_CLOSED" then
    if merchantBtn then merchantBtn:Hide() end
    if type(_G.FrugalForge_UpdateActionButtons) == "function" then
      pcall(_G.FrugalForge_UpdateActionButtons)
    end
  elseif event == "AUCTION_HOUSE_SHOW" or event == "AUCTION_HOUSE_CLOSED" then
    if type(_G.FrugalForge_UpdateActionButtons) == "function" then
      pcall(_G.FrugalForge_UpdateActionButtons)
    end
  elseif event == "BAG_UPDATE_DELAYED" then
    if Actions.IsAtMerchant() then
      if C_Timer and C_Timer.After then
        C_Timer.After(0.2, Actions.UpdateMerchantButton)
      else
        Actions.UpdateMerchantButton()
      end
    end
  end
end)
