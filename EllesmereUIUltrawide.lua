if EUI_CLIENT_BLOCKED then return end -- EllesmereUI's pre-12.1 client failsafe
-------------------------------------------------------------------------------
--  EllesmereUIUltrawide
--
--  ElvUI-style ultrawide support for EllesmereUI. A centered "play area"
--  (16:9 by default) the full height of the screen becomes the space the
--  layout lives in:
--
--    * The four Screen Edge anchor targets (SCREEN_LEFT/RIGHT/TOP/BOTTOM)
--      sit on the area's edges, so anything linked to a "screen edge" in
--      Unlock Mode follows the area instead of the monitor's real edge.
--    * Every placement EllesmereUI makes relative to UIParent is kept inside
--      the area horizontally (an element at the far right of a 32:9 screen
--      lands on the area's right edge). The clamp is idempotent and stands
--      down while Unlock Mode is open, so drags are never fought.
--    * In Unlock Mode the grid is trimmed to the area, the outside is
--      dimmed and the area's edges are drawn.
--
--  EllesmereUI keeps its own saved positions as offsets from screen center,
--  so nothing in its saved variables is rewritten by this addon.
--
--  Slash: /euiuw  (alias /ultrawide)
-------------------------------------------------------------------------------
local ADDON_NAME = ...
local EUI = EllesmereUI
if not EUI then return end

local floor, abs = math.floor, math.abs

local DEFAULTS = {
    enabled  = true,
    ratioW   = 16,
    ratioH   = 9,
    width    = 0,      -- physical pixels; 0 = use the aspect ratio
    clamp    = true,   -- keep EllesmereUI elements inside the area
    showArea = false,  -- outline the area outside Unlock Mode too
    dim      = 0.55,   -- Unlock Mode dimming outside the area
}
local db = CopyTable(DEFAULTS) -- replaced by the saved table at ADDON_LOADED

local issecret = issecretvalue or function() return false end
local function IsNum(v) return type(v) == "number" and not issecret(v) end

local function Print(msg)
    print("|cff0cd29fEllesmereUI|r Ultrawide: " .. msg)
end

local function UnlockOpen()
    return EUI._unlockActive or EUI._unlockModeSessionActive
end

-------------------------------------------------------------------------------
--  The area frame
-------------------------------------------------------------------------------
local area = CreateFrame("Frame", "EllesmereUIUltrawideArea", UIParent)
area:SetPoint("TOP", UIParent, "TOP", 0, 0)
area:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 0)
area:SetWidth(UIParent:GetWidth())
EUI.UltrawideArea = area

local areaW, lastUIW = UIParent:GetWidth(), 0
local active = false

-- The area's width in UIParent units.
local function TargetWidth()
    local uiW, uiH = UIParent:GetSize()
    if not db.enabled then return uiW end
    local w
    if db.width and db.width > 0 then
        local physW = GetPhysicalScreenSize()
        if IsNum(physW) and physW > 0 then w = db.width / physW * uiW end
    end
    if not w then w = uiH * (db.ratioW / db.ratioH) end
    if w >= uiW then return uiW end
    -- Whole physical pixels on each side, so both edges land on pixels.
    local PP = EUI.PP
    if PP and PP.SnapForES then
        w = PP.SnapForES(w / 2, UIParent:GetEffectiveScale()) * 2
    end
    return w
end

-- Returns true when the area's size changed.
local function UpdateArea()
    local uiW = UIParent:GetWidth()
    local w = TargetWidth()
    local changed = abs(w - areaW) > 0.01 or abs(uiW - lastUIW) > 0.01
    areaW, lastUIW = w, uiW
    area:SetWidth(w)
    active = w < uiW - 0.5
    return changed
end

-- Left edge of the area in UIParent units.
local function AreaLeft()
    return (UIParent:GetWidth() - areaW) / 2
end

function EUI.GetUltrawideArea()
    return active, AreaLeft(), areaW
end

-------------------------------------------------------------------------------
--  Screen-edge anchor targets onto the area's edges
-------------------------------------------------------------------------------
local EDGES = {
    SCREEN_LEFT   = { "TOPRIGHT",   "TOPLEFT",    "BOTTOMRIGHT", "BOTTOMLEFT"  },
    SCREEN_RIGHT  = { "TOPLEFT",    "TOPRIGHT",   "BOTTOMLEFT",  "BOTTOMRIGHT" },
    SCREEN_TOP    = { "BOTTOMLEFT", "TOPLEFT",    "BOTTOMRIGHT", "TOPRIGHT"    },
    SCREEN_BOTTOM = { "TOPLEFT",    "BOTTOMLEFT", "TOPRIGHT",    "BOTTOMRIGHT" },
}

local function AnchorEdgeStrips()
    local elems = EUI._unlockRegisteredElements
    if not elems then return end
    for key, def in pairs(EDGES) do
        local e = elems[key]
        local f = e and e.getFrame and e.getFrame(key)
        if f and not f:IsProtected() then
            f:ClearAllPoints()
            f:SetPoint(def[1], area, def[2], 0, 0)
            f:SetPoint(def[3], area, def[4], 0, 0)
        end
    end
end

-------------------------------------------------------------------------------
--  Re-placing the layout after the area changes
-------------------------------------------------------------------------------
local pendingReapply, reapplyQueued = false, false

local function ReapplyLayout()
    reapplyQueued = false
    if InCombatLockdown() then pendingReapply = true; return end
    pendingReapply = false
    if UnlockOpen() then return end
    if EUI.PropagateAnchorChain then
        for key in pairs(EDGES) do EUI.PropagateAnchorChain(key) end
    end
    if EUI._applySavedPositions then EUI._applySavedPositions() end
    if EUI.ReapplyAllUnlockAnchorsForced then EUI.ReapplyAllUnlockAnchorsForced() end
end

local function ScheduleReapply(delay)
    if reapplyQueued then return end
    reapplyQueued = true
    C_Timer.After(delay or 0.2, ReapplyLayout)
end

-------------------------------------------------------------------------------
--  Clamp: keep UIParent-relative placements inside the area
-------------------------------------------------------------------------------
-- Horizontal fraction of each anchor point (0 = left edge, 1 = right edge).
local H_FRAC = {
    TOPLEFT = 0,  LEFT = 0,    BOTTOMLEFT = 0,
    TOP = 0.5,    CENTER = 0.5, BOTTOM = 0.5,
    TOPRIGHT = 1, RIGHT = 1,   BOTTOMRIGHT = 1,
}

-- The shift a frame's first anchor got, so a second anchor of a two-point rect
-- moves with it instead of stretching the frame.
local lastShift = setmetatable({}, { __mode = "k" })

local function IsExcluded(frame)
    if frame.IsForbidden and frame:IsForbidden() then return true end
    local name = frame.GetName and frame:GetName()
    if type(name) == "string" and not issecret(name) then
        -- Chat keeps its own anchor guard that compares against its saved spot;
        -- moving it here would start a re-anchor tug of war.
        if name:find("^ChatFrame") or name:find("^GeneralDockManager") then return true end
    end
    return false
end

local function ClampOffset(frame, point, relPoint, x)
    local fp, rp = H_FRAC[point], H_FRAC[relPoint]
    if not fp or not rp or not IsNum(x) then return x end

    local np = frame:GetNumPoints()
    if not IsNum(np) then return x end
    if np > 0 then
        local s = lastShift[frame]
        return s and (x + s) or x
    end

    -- Parked off screen on purpose (hidden Blizzard frames).
    if x > 5000 or x < -5000 then return x end

    local w   = frame:GetWidth()
    local fS  = frame:GetEffectiveScale()
    local uiS = UIParent:GetEffectiveScale()
    if not (IsNum(w) and IsNum(fS) and IsNum(uiS)) or fS <= 0 or uiS <= 0 then return x end

    -- Everything below is in the frame's own units (its SetPoint offset units).
    local k   = uiS / fS
    local uiW = UIParent:GetWidth() * k
    local aL  = AreaLeft() * k
    local aW  = areaW * k

    local left = rp * uiW + x - fp * w
    local newLeft
    if w >= aW then
        newLeft = aL + (aW - w) / 2
    elseif left < aL then
        newLeft = aL
    elseif left + w > aL + aW then
        newLeft = aL + aW - w
    else
        return x
    end

    local nx = x + (newLeft - left)
    local PP = EUI.PP
    if PP then
        if fp == 0.5 and PP.SnapCenterForDim then
            nx = PP.SnapCenterForDim(nx, w, fS)
        elseif PP.SnapForES then
            nx = PP.SnapForES(nx, fS)
        end
    end
    lastShift[frame] = nx - x
    return nx
end

local origSetFramePoint = EUI.SetFramePoint
EUI.SetFramePoint = function(frame, point, relativeTo, relativePoint, x, y)
    if frame and lastShift[frame] then
        local np = frame:GetNumPoints()
        if IsNum(np) and np == 0 then lastShift[frame] = nil end
    end
    if active and db.clamp and relativeTo == UIParent and frame
        and not UnlockOpen() and not IsExcluded(frame) then
        local ok, nx = pcall(ClampOffset, frame, point, relativePoint or point, x)
        if ok and nx then x = nx end
    end
    return origSetFramePoint(frame, point, relativeTo, relativePoint, x, y)
end

-------------------------------------------------------------------------------
--  Visuals: Unlock Mode mask, area outline, trimmed grid
-------------------------------------------------------------------------------
local function Accent()
    local eg = EUI.ELLESMERE_GREEN
    if eg then return eg.r, eg.g, eg.b end
    return 12/255, 210/255, 157/255
end

local overlay = CreateFrame("Frame", nil, UIParent)
overlay:SetFrameStrata("BACKGROUND")
overlay:SetFrameLevel(20)
overlay:SetAllPoints(UIParent)
overlay:EnableMouse(false)
overlay:Hide()

local maskL = overlay:CreateTexture(nil, "BACKGROUND")
maskL:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
maskL:SetPoint("BOTTOMRIGHT", area, "BOTTOMLEFT", 0, 0)

local maskR = overlay:CreateTexture(nil, "BACKGROUND")
maskR:SetPoint("TOPLEFT", area, "TOPRIGHT", 0, 0)
maskR:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", 0, 0)

local function MakeEdgeLine(side)
    local t = overlay:CreateTexture(nil, "ARTWORK")
    if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false); t:SetTexelSnappingBias(0) end
    t:SetPoint("TOP", area, "TOP" .. side, 0, 0)
    t:SetPoint("BOTTOM", area, "BOTTOM" .. side, 0, 0)
    return t
end
local lineL, lineR = MakeEdgeLine("LEFT"), MakeEdgeLine("RIGHT")

local function RefreshOverlay()
    local unlocked = UnlockOpen()
    if not active or not (unlocked or db.showArea) then
        overlay:Hide()
        return
    end
    local r, g, b = Accent()
    local thick = (EUI.PP and EUI.PP.mult or 1) * 2
    lineL:SetWidth(thick); lineR:SetWidth(thick)
    lineL:SetColorTexture(r, g, b, 0.9)
    lineR:SetColorTexture(r, g, b, 0.9)
    maskL:SetColorTexture(0, 0, 0, db.dim)
    maskR:SetColorTexture(0, 0, 0, db.dim)
    maskL:SetShown(unlocked)
    maskR:SetShown(unlocked)
    overlay:Show()
end

-- The Unlock Mode grid is a private frame of EllesmereUI's; find it by shape.
local gridFrame
local function FindGrid()
    if gridFrame then return gridFrame end
    local kids = { UIParent:GetChildren() }
    for i = 1, #kids do
        local f = kids[i]
        local ok, hit = pcall(function()
            return rawget(f, "_lines") and rawget(f, "_glows") and type(f.Rebuild) == "function"
        end)
        if ok and hit then gridFrame = f; return f end
    end
end

local function TrimGrid(g)
    if not active or not g or not g._lines then return end
    local mult = EUI.PP and EUI.PP.mult or 1
    local aL = floor(AreaLeft() / mult + 0.5) * mult
    local aR = aL + areaW
    local n = g._lineCount or #g._lines
    for i = 1, n do
        local tex = g._lines[i]
        if tex and tex:IsShown() and not tex._isWhite then
            if tex._isVert then
                local pos = tex._pos
                -- The center crosshair keeps _pos 0; it sits at screen center.
                if IsNum(pos) and pos ~= 0 and (pos < aL - 0.5 or pos > aR + 0.5) then
                    tex:Hide()
                end
            else
                local _, _, _, _, oy = tex:GetPoint(1)
                if IsNum(oy) then
                    tex:ClearAllPoints()
                    tex:SetWidth(areaW)
                    tex:SetPoint("TOPLEFT", UIParent, "TOPLEFT", aL, oy)
                end
            end
        end
    end
end

local gridHooked = false
local function HookGrid()
    local g = FindGrid()
    if not g then return end
    if not gridHooked then
        gridHooked = true
        hooksecurefunc(g, "Rebuild", TrimGrid)
    end
    TrimGrid(g)
end

-- Screen-edge marker lines (cog menu previews) follow the area too.
local markersHooked = false
local function HookMarkers()
    if markersHooked or type(EUI._ShowScreenEdgeMarker) ~= "function" then return end
    markersHooked = true
    hooksecurefunc(EUI, "_ShowScreenEdgeMarker", function(edgeKey)
        local store = EUI._screenEdgeMarkers
        local m = store and store[edgeKey]
        if not m then return end
        m:ClearAllPoints()
        if edgeKey == "SCREEN_LEFT" or edgeKey == "SCREEN_RIGHT" then
            local c = (edgeKey == "SCREEN_LEFT") and "LEFT" or "RIGHT"
            m:SetPoint("TOP", area, "TOP" .. c, 0, 0)
            m:SetPoint("BOTTOM", area, "BOTTOM" .. c, 0, 0)
        else
            local e = (edgeKey == "SCREEN_TOP") and "TOP" or "BOTTOM"
            m:SetPoint("LEFT", area, e .. "LEFT", 0, 0)
            m:SetPoint("RIGHT", area, e .. "RIGHT", 0, 0)
        end
    end)
end

if EUI.RegisterUnlockModeListener then
    EUI:RegisterUnlockModeListener(ADDON_NAME, function(isOpen)
        if isOpen then
            HookMarkers()
            RefreshOverlay()
            -- The grid is built and rebuilt during the open; trim after it.
            C_Timer.After(0, HookGrid)
            C_Timer.After(0.4, HookGrid)
        else
            RefreshOverlay()
            -- Pull anything left outside the area back in.
            ScheduleReapply(0.3)
        end
    end)
end

-------------------------------------------------------------------------------
--  Apply settings
-------------------------------------------------------------------------------
local function ApplyAll(reapply)
    UpdateArea()
    AnchorEdgeStrips()
    RefreshOverlay()
    if gridFrame and gridFrame:IsShown() and gridFrame.Rebuild then gridFrame:Rebuild() end
    if reapply then ScheduleReapply(0) end
end

-- Follow UIParent's size (resolution, window size, UI scale).
local watch = CreateFrame("Frame", nil, UIParent)
watch:SetAllPoints(UIParent)
watch:SetScript("OnSizeChanged", function()
    if UpdateArea() then
        RefreshOverlay()
        ScheduleReapply(0.2)
    end
end)

-- Strips exist from EllesmereUI's load; anchor them now so the very first
-- position pass (PLAYER_LOGIN) already sees the area.
UpdateArea()
AnchorEdgeStrips()

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON_NAME then return end
        EllesmereUIUltrawideDB = EllesmereUIUltrawideDB or {}
        db = EllesmereUIUltrawideDB
        for k, v in pairs(DEFAULTS) do
            if db[k] == nil then db[k] = v end
        end
        ApplyAll(false)
    elseif event == "PLAYER_LOGIN" then
        HookMarkers()
        ApplyAll(false)
    elseif event == "PLAYER_REGEN_ENABLED" then
        if pendingReapply then ScheduleReapply(0.1) end
    end
end)

-------------------------------------------------------------------------------
--  Slash commands
-------------------------------------------------------------------------------
local PRESETS = {
    ["16:9"] = { 16, 9 }, ["16:10"] = { 16, 10 }, ["21:9"] = { 64, 27 },
    ["4:3"]  = { 4, 3 },  ["32:9"]  = { 32, 9 },
}

local function Status()
    local physW, physH = GetPhysicalScreenSize()
    local uiW = UIParent:GetWidth()
    local areaDesc = (db.width and db.width > 0) and (db.width .. "px wide")
        or (db.ratioW .. ":" .. db.ratioH)
    Print(("%s | area %s | clamp %s | screen %dx%d"):format(
        db.enabled and "|cff00ff00on|r" or "|cffff4040off|r", areaDesc,
        db.clamp and "on" or "off", physW or 0, physH or 0))
    if active then
        local px = floor(areaW / uiW * (physW or uiW) + 0.5)
        Print(("Active: the layout lives in the middle %dpx of %dpx."):format(px, physW or 0))
    else
        Print("Inactive: the screen is not wider than the area.")
    end
end

local function Help()
    Print("commands:")
    print("  /euiuw on | off  - turn ultrawide support on or off")
    print("  /euiuw ratio 16:9 | 16:10 | 21:9 | 4:3 | W:H  - area aspect ratio")
    print("  /euiuw width <pixels>  - fixed area width in screen pixels (0 = use ratio)")
    print("  /euiuw clamp on | off  - keep elements inside the area")
    print("  /euiuw show  - outline the area outside Unlock Mode (toggle)")
    print("  /euiuw dim <0-1>  - how dark the outside is in Unlock Mode")
    print("  /euiuw status")
end

local function OnOff(arg, cur)
    if arg == "on" or arg == "1" or arg == "true" then return true end
    if arg == "off" or arg == "0" or arg == "false" then return false end
    return not cur
end

SLASH_EUIULTRAWIDE1 = "/euiuw"
SLASH_EUIULTRAWIDE2 = "/ultrawide"
SlashCmdList.EUIULTRAWIDE = function(msg)
    local cmd, arg = (msg or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
    if cmd == "on" or cmd == "off" or cmd == "toggle" then
        db.enabled = (cmd == "toggle") and not db.enabled or (cmd == "on")
        ApplyAll(true)
        Status()
    elseif cmd == "ratio" then
        local p = PRESETS[arg]
        local w, h
        if p then w, h = p[1], p[2] else
            w, h = arg:match("^(%d+%.?%d*)%s*[:x/]%s*(%d+%.?%d*)$")
            w, h = tonumber(w), tonumber(h)
            if not w then
                local r = tonumber(arg)
                if r then w, h = r, 1 end
            end
        end
        if not (w and h and w > 0 and h > 0) then Print("usage: /euiuw ratio 16:9"); return end
        db.ratioW, db.ratioH, db.width = w, h, 0
        ApplyAll(true)
        Status()
    elseif cmd == "width" then
        local px = tonumber(arg)
        if not px or px < 0 then Print("usage: /euiuw width 2560  (0 = use ratio)"); return end
        db.width = floor(px)
        ApplyAll(true)
        Status()
    elseif cmd == "clamp" then
        db.clamp = OnOff(arg, db.clamp)
        ApplyAll(true)
        Print("clamp " .. (db.clamp and "on" or "off"))
    elseif cmd == "show" then
        db.showArea = OnOff(arg, db.showArea)
        RefreshOverlay()
        Print("area outline " .. (db.showArea and "shown" or "hidden"))
    elseif cmd == "dim" then
        local a = tonumber(arg)
        if not a then Print("usage: /euiuw dim 0.55"); return end
        db.dim = math.max(0, math.min(1, a))
        RefreshOverlay()
    elseif cmd == "status" then
        Status()
    else
        Help()
    end
end
