local _, GG = ...

local FONT = GG.FONT
local W = 460
local CARD = 78      -- height of one goal card
local floor, max, min = math.floor, math.max, math.min

-- house style (Theme.lua): clean body font, title font for big text, soft shadow, no outline
local function text(parent, size, r, g, b, justify)
    local w = GG.C.white
    return GG.Text(parent, size, { r or w[1], g or w[2], b or w[3] }, justify or "CENTER")
end

local function button(parent, label, w, h, size, onClick)
    return GG.FlatButton(parent, label, w, h, size, onClick)
end

local function editBox(parent, w, numeric, maxLetters)
    local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    e:SetSize(w, 28)
    e:SetAutoFocus(false)
    e:SetNumeric(numeric and true or false)
    e:SetMaxLetters(maxLetters or 6)
    e:SetFont(FONT, 15, "")
    e:SetJustifyH(numeric and "CENTER" or "LEFT")
    e:SetScript("OnEnterPressed", e.ClearFocus)
    e:SetScript("OnEscapePressed", e.ClearFocus)
    return e
end

-- bright bar = saved, dim bar behind it = waiting to be put away
local function goalBar(parent, w, h, size)
    local back = CreateFrame("StatusBar", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    back:SetSize(w, h)
    local T = GG.THEME
    back:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    back:SetStatusBarColor(unpack(T.barAside))
    back:SetMinMaxValues(0, 1)
    local bg = back:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(unpack(T.barBack))
    if back.SetBackdrop then
        back:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
        back:SetBackdropBorderColor(unpack(T.border))
    end
    local bar = CreateFrame("StatusBar", nil, back)
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("BOTTOMRIGHT", -1, 1)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:SetStatusBarColor(unpack(T.barSaved))
    bar:SetMinMaxValues(0, 1)
    back.top = bar
    local holder = CreateFrame("Frame", nil, back)   -- keeps the words above both bars
    holder:SetAllPoints()
    holder:SetFrameLevel(bar:GetFrameLevel() + 1)
    back.label = text(holder, size or 14)
    back.label:SetPoint("CENTER")
    return back
end
GG.GoalBar = goalBar

local F -- the window
local confirm = { id = nil, at = 0 }   -- two-click Remove

------------------------------------------------------------ main view
local function BuildMain(m)
    local wallet = m:CreateTexture(nil, "BACKGROUND")
    wallet:SetPoint("TOPLEFT", 18, -40)
    wallet:SetSize(W - 36, 90)
    wallet:SetColorTexture(unpack(GG.THEME.inset))
    DragbagEmporiumTheme.CardOn(m, wallet)
    m.spendLabel = text(m, 15, unpack(GG.C.gray))
    m.spendLabel:SetPoint("TOP", 0, -50)
    m.spendLabel:SetText("CAN SPEND")
    m.spend = text(m, 32)
    m.spend:SetPoint("TOP", 0, -68)
    m.accountTotal = text(m, 14, unpack(GG.C.gray))
    m.accountTotal:SetPoint("TOP", 0, -106)
    m.accountTotal:SetWidth(W - 48)

    m.owedLabel = text(m, 15, unpack(GG.C.gold))
    m.owedLabel:SetPoint("TOP", -W / 4 + 10, -138)
    m.owedLabel:SetText((GG.IsShared() and "PUT AWAY HERE" or "PUT AWAY") .. "  (" .. GG.TotalPct() .. "% of gains)")
    m.owed = text(m, 24)
    m.owed:SetPoint("TOP", -W / 4 + 10, -157)
    m.storedLabel = text(m, 15, unpack(GG.C.gray))
    m.storedLabel:SetPoint("TOP", W / 4 - 10, -138)
    m.storedLabel:SetText("STORED")
    m.stored = text(m, 24)
    m.stored:SetPoint("TOP", W / 4 - 10, -157)
    m.saveBtn = button(m, "I put it away", 180, 28, 16, function() GG.ConfirmSaved(); GG.Refresh() end)
    m.saveBtn:SetPoint("TOP", 0, -190)

    m.none = text(m, 17, unpack(GG.C.gray))
    m.none:SetPoint("TOP", 0, -242)
    m.none:SetText("Click Goals to start saving.")
    m.cards = {}
    for i = 1, GG.MAX_GOALS do
        local c = CreateFrame("Frame", nil, m)
        c:SetSize(W - 36, CARD - 6)
        c:SetPoint("TOP", 0, -228 - (i - 1) * CARD)
        local bg = c:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        local T = GG.THEME
        bg:SetColorTexture(T.inset[1], T.inset[2], T.inset[3], i % 2 == 1 and 1 or 0.6)
        DragbagEmporiumTheme.CardOn(c, bg)
        c.name = text(c, 17, unpack(GG.C.gold))
        c.name:SetJustifyH("LEFT")
        c.name:SetPoint("TOPLEFT", 10, -6)
        c.name:SetWidth(W - 135)
        c.name:SetWordWrap(false)
        c.pct = text(c, 15, unpack(GG.C.gray))
        c.pct:SetJustifyH("RIGHT")
        c.pct:SetPoint("TOPRIGHT", -10, -8)
        c.bar = goalBar(c, W - 56, 20, 14)
        c.bar:SetPoint("TOP", 0, -29)
        c.need = text(c, 14, 1, 1, 1, "LEFT")
        c.need:SetPoint("TOPLEFT", 10, -53)
        c.owed = text(c, 14, unpack(GG.C.gold))
        c.owed:SetJustifyH("RIGHT")
        c.owed:SetPoint("TOPRIGHT", -10, -53)
        m.cards[i] = c
    end
    m.gain = text(m, 14, 0.75, 0.84, 0.92)
    m.gain:SetWidth(W - 48)
    m.tipHead = text(m, 14, 0.93, 0.79, 0.47)
    m.tipHead:SetText("")
    m.tips = {}
    for i = 1, 2 do
        m.tips[i] = text(m, 14, 0.8, 0.85, 0.92)
        m.tips[i]:SetWidth(W - 48)
    end
    local bw, gap = 96, 6
    local x = (W - (bw * 4 + gap * 3)) / 2
    local function bottom(label, f)
        local b = button(m, label, bw, 28, 15, f)
        b:SetPoint("BOTTOMLEFT", x, 17)
        x = x + bw + gap
        return b
    end
    m.goalBtn = bottom("Goals", function() GG.Show("setup") end)
    m.listBtn = bottom("History", function() GG.listPage = 1; GG.Show("list") end)
    m.miniBtn = bottom("Overlay", function() GG.ToggleMini() end)
    m.tipBtn = bottom("Characters", function() GG.Show("characters") end)
end

------------------------------------------------------------ list view (every gain and every save)
local ROWS = 12
local function BuildList(l)
    l.head = text(l, 19, 0.94, 0.78, 0.47)
    l.head:SetPoint("TOP", 0, -36)
    l.head:SetText("Gold list")

    l.owed = text(l, 17)
    l.owed:SetPoint("TOP", 0, -62)
    l.saveBtn = button(l, "I saved it", 140, 28, 15, function() GG.ConfirmSaved(); GG.Refresh() end)
    l.saveBtn:SetPoint("TOP", 0, -88)

    l.colA = text(l, 13, 0.94, 0.78, 0.47, "LEFT");  l.colA:SetPoint("TOPLEFT", 22, -126);  l.colA:SetText("When")
    l.colB = text(l, 13, 0.94, 0.78, 0.47, "RIGHT"); l.colB:SetPoint("TOPRIGHT", -130, -126); l.colB:SetText("Gained")
    l.colC = text(l, 13, 0.94, 0.78, 0.47, "RIGHT"); l.colC:SetPoint("TOPRIGHT", -22, -126); l.colC:SetText("Put away")

    l.rows = {}
    for i = 1, ROWS do
        local y = -126 - i * 21
        local r = {}
        r.a = text(l, 13, 0.75, 0.75, 0.75, "LEFT");  r.a:SetPoint("TOPLEFT", 22, y)
        r.b = text(l, 14, 1, 1, 1, "RIGHT");          r.b:SetPoint("TOPRIGHT", -130, y)
        r.c = text(l, 14, 1, 1, 1, "RIGHT");          r.c:SetPoint("TOPRIGHT", -22, y)
        l.rows[i] = r
    end
    l.empty = text(l, 15, 0.8, 0.8, 0.8)
    l.empty:SetPoint("TOP", 0, -170)
    l.empty:SetText("No gold gained yet")

    l.page = text(l, 13, 0.8, 0.8, 0.8)
    l.page:SetPoint("BOTTOM", 0, 56)
    l.newer = button(l, "Newer", 80, 24, 13, function() GG.listPage = max((GG.listPage or 1) - 1, 1); GG.Refresh() end)
    l.newer:SetPoint("BOTTOMLEFT", 22, 50)
    l.older = button(l, "Older", 80, 24, 13, function() GG.listPage = (GG.listPage or 1) + 1; GG.Refresh() end)
    l.older:SetPoint("BOTTOMRIGHT", -22, 50)
    l.back = button(l, "Back", 90, 26, 14, function() GG.Show("main") end)
    l.back:SetPoint("BOTTOM", 0, 18)
end

------------------------------------------------------------ goals screen (add, remove, set %)
local ROW_H = 48
local function BuildSetup(s)
    s.head = text(s, 19, 0.94, 0.78, 0.47)
    s.head:SetPoint("TOP", 0, -44)
    s.head:SetText("Your goals")
    s.none = text(s, 15, 0.8, 0.8, 0.8)
    s.none:SetPoint("TOP", 0, -84)
    s.none:SetText("No goals yet. Add one below.")

    s.rows = {}
    local editor = CreateFrame("Frame", nil, s, "BackdropTemplate")
    editor:SetSize(300, 164)
    editor:SetPoint("CENTER")
    editor:SetFrameStrata("DIALOG")
    editor:EnableMouse(true)
    editor.title = text(editor, 16, unpack(GG.C.gold))
    editor.title:SetPoint("TOP", 0, -10)
    GG.Skin(editor, 34, nil, { title = editor.title })
    editor.label = text(editor, 13, 1, 1, 1)
    editor.label:SetPoint("TOP", 0, -40)
    editor.label:SetText("Edit saved amount")
    editor.coins = {}
    for i, label in ipairs({ "Gold", "Silver", "Copper" }) do
        local x = (i - 2) * 82
        local caption = text(editor, 13, 1, 1, 1)
        caption:SetPoint("TOP", x, -57)
        caption:SetText(label)
        local field = editBox(editor, 64, true, i == 1 and 10 or 2)
        field:SetPoint("TOP", x, -77)
        editor.coins[i] = field
    end
    local save = button(editor, "Save", 80, 25, 14, function()
        local goal = editor.goal
        for _, current in ipairs(GG.db.goals) do
            if current == goal then
                local amounts = {}
                for i, field in ipairs(editor.coins) do
                    local value = field:GetText()
                    if value == "" then value = "0" end
                    if not value:match("^%d+$") or (i > 1 and tonumber(value) > 99) then
                        editor.label:SetText("Use whole numbers. Silver and copper: 0-99.")
                        return
                    end
                    amounts[i] = tonumber(value)
                end
                if not GG.SetSavedCopper(goal, amounts[1] * 10000 + amounts[2] * 100 + amounts[3]) then
                    editor.label:SetText("Enter a valid saved amount.")
                    return
                end
                break
            end
        end
        editor:Hide()
        GG.Refresh()
    end)
    save:SetPoint("BOTTOM", -49, 13)
    local cancel = button(editor, "Cancel", 80, 25, 14, function() editor:Hide() end)
    cancel:SetPoint("BOTTOM", 49, 13)
    editor:Hide()
    s.savedEditor = editor

    for i = 1, GG.MAX_GOALS do
        local r = CreateFrame("Frame", nil, s)
        r:SetSize(W - 40, ROW_H - 2)
        r:SetPoint("TOPLEFT", 20, -72 - (i - 1) * ROW_H)
        r.name = text(r, 14, 0.94, 0.78, 0.47, "LEFT")
        r.name:SetPoint("TOPLEFT", 2, -2)
        r.name:SetWidth(260)
        r.name:SetWordWrap(false)
        r.amt = text(r, 13, 0.85, 0.85, 0.85, "LEFT")
        r.amt:SetPoint("TOPRIGHT", -2, -2)
        r.minus = button(r, "-", 26, 24, 16, function()
            local g = r.goal; if g then GG.SetGoalPct(g, g.pct - 5); GG.Refresh() end
        end)
        r.minus:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 2, 1)
        r.pct = text(r, 15)
        r.pct:SetPoint("LEFT", r.minus, "RIGHT", 2, 0)
        r.pct:SetWidth(42)
        r.plus = button(r, "+", 26, 24, 16, function()
            local g = r.goal; if g then GG.SetGoalPct(g, g.pct + 5); GG.Refresh() end
        end)
        r.plus:SetPoint("LEFT", r.pct, "RIGHT", 2, 0)
        -- two clicks to remove, so a stray click can't delete a goal
        r.del = button(r, "Remove", 66, 24, 12, function(self)
            local g = r.goal
            if not g then return end
            if confirm.id == g.id then
                GG.RemoveGoal(g.id); confirm.id = nil; s.msg:SetText("")
            else
                confirm.id, confirm.at = g.id, GetTime()
            end
            GG.Refresh()
        end)
        r.del:SetPoint("LEFT", r.plus, "RIGHT", 8, 0)
        r.share = button(r, "Share", 64, 24, 12, function()
            if not r.goal then return end
            local ok, why = GG.ShareGoal(r.goal.id)
            if not ok then s.msg:SetText(why) end
        end)
        r.share:SetPoint("LEFT", r.del, "RIGHT", 6, 0)
        r.editSaved = button(r, "Edit saved", 64, 24, 12, function()
            if not r.goal then return end
            editor.goal = r.goal
            editor.title:SetText(r.goal.name)
            editor.label:SetText("Edit saved amount")
            local saved = r.goal.saved
            editor.coins[1]:SetText(tostring(math.floor(saved / 10000)))
            editor.coins[2]:SetText(tostring(math.floor(saved / 100) % 100))
            editor.coins[3]:SetText(tostring(saved % 100))
            editor:Show()
        end)
        r.editSaved:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", 0, 1)
        s.rows[i] = r
    end

    -- everything about adding a goal sits in one part that follows the last goal (RefreshSetup moves it)
    local form = CreateFrame("Frame", nil, s)
    form:SetSize(W, 230)
    s.form = form
    local y = 0
    s.add = text(form, 17, 0.94, 0.78, 0.47)
    s.add:SetPoint("TOP", 0, y)
    s.add:SetText("Add a goal")
    s.presets = {}
    for i, p in ipairs(GG.PRESETS) do
        local b = button(form, p.name, 280, 28, 14, function()
            local ok, why = GG.PickPreset(p.key)
            s.msg:SetText(ok and "" or why)
            GG.Refresh()
        end)
        b:SetPoint("TOP", 0, y - 22 - (i - 1) * 32)
        b.preset = p
        s.presets[i] = b
    end
    y = y - 22 - #GG.PRESETS * 32
    s.note = text(form, 12, 0.8, 0.8, 0.8)
    s.note:SetPoint("TOP", 0, y)

    local nl = text(form, 14, 1, 1, 1, "RIGHT")
    nl:SetPoint("TOPRIGHT", form, "TOPLEFT", 82, y - 24)
    nl:SetText("Name:")
    s.name = editBox(form, 150, false, 30)
    s.name:SetPoint("TOPLEFT", 92, y - 18)
    local gl = text(form, 14, 1, 1, 1, "RIGHT")
    gl:SetPoint("TOPRIGHT", form, "TOPLEFT", 82, y - 56)
    gl:SetText("Gold:")
    s.gold = editBox(form, 80, true, 6)
    s.gold:SetPoint("TOPLEFT", 92, y - 50)
    s.addBtn = button(form, "Add", 80, 28, 15, function()
        local gold = tonumber(s.gold:GetText() or "")
        local name = (s.name:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
        if not gold or gold <= 0 then s.msg:SetText("Type how much gold.") return end
        if name == "" then name = "Save " .. GG.Commas(gold) .. "g" end
        local ok, why = GG.AddGoal(name, gold)
        if not ok then s.msg:SetText(why) return end
        s.msg:SetText("")
        s.name:SetText(""); s.gold:SetText("")
        GG.Refresh()
    end)
    s.addBtn:SetPoint("LEFT", s.gold, "RIGHT", 14, 0)

    s.msg = text(form, 14, 1, 0.3, 0.3)
    s.msg:SetPoint("TOP", 0, y - 86)
    s.countNote = text(form, 13, 0.8, 0.8, 0.8)
    s.countNote:SetPoint("TOP", 0, y - 106)
    s.countNote:SetWidth(W - 48)
    s.countNote:SetWordWrap(true)
    s.countNote:SetText("Gold you have now is not counted.")

    s.back = button(s, "Done", 90, 26, 14, function() GG.Show("main") end)
    s.back:SetPoint("BOTTOM", 0, 18)
end

-- All character balances are snapshots. Only the character being played is live.
local CHARACTER_ROWS = 6
local poolPreview
local function BuildCharacters(p)
    p.head = text(p, 20, 0.94, 0.78, 0.47)
    p.head:SetPoint("TOP", 0, -36)
    p.head:SetText("All your gold")
    p.total = text(p, 28); p.total:SetPoint("TOP", 0, -66)
    p.note = text(p, 14, 0.8, 0.85, 0.92)
    p.note:SetPoint("TOP", 0, -102); p.note:SetWidth(W - 44)
    p.note:SetText("Bags only. Alts show their last recorded balance.\nLog into each character once.")
    p.rows = {}
    for i = 1, CHARACTER_ROWS do
        local r = {}
        local y = -152 - (i - 1) * 44
        r.name = text(p, 15, 0.94, 0.78, 0.47, "LEFT")
        r.name:SetPoint("TOPLEFT", 24, y); r.name:SetWidth(245); r.name:SetWordWrap(false)
        r.money = text(p, 16, 1, 1, 1, "RIGHT")
        r.money:SetPoint("TOPRIGHT", -24, y)
        r.seen = text(p, 12, 0.7, 0.8, 0.9, "LEFT")
        r.seen:SetPoint("TOPLEFT", 24, y - 19); r.seen:SetWidth(W - 48)
        p.rows[i] = r
    end
    p.page = text(p, 13, 0.8, 0.85, 0.92); p.page:SetPoint("TOP", 0, -434)
    p.newer = button(p, "Back", 76, 24, 13, function()
        GG.characterPage = max((GG.characterPage or 1) - 1, 1); GG.Refresh()
    end)
    p.newer:SetPoint("TOPLEFT", 24, -426)
    p.older = button(p, "Next", 76, 24, 13, function()
        GG.characterPage = (GG.characterPage or 1) + 1; GG.Refresh()
    end)
    p.older:SetPoint("TOPRIGHT", -24, -426)
    p.use = button(p, "Use current gold for shared goals", 300, 28, 14, function()
        if not GG.IsShared() then
            GG.SetScope(true); GG.Show("characters")
            p.msg:SetText("Shared goals selected. Click again to preview.")
            return
        end
        poolPreview = GG.PoolPlan()
        if #GG.db.goals == 0 then
            p.msg:SetText("Add a shared goal first."); poolPreview = nil
        elseif poolPreview.total == 0 then
            p.msg:SetText("Nothing new to reserve."); poolPreview = nil
        else
            p.msg:SetText("Reserve " .. GG.Money(poolPreview.total) .. " from " .. poolPreview.characters ..
                " character(s) on this realm?\nLast recorded balances. This is not stored yet.")
        end
        GG.Refresh()
    end)
    p.use:SetPoint("TOP", 0, -466)
    p.msg = text(p, 14, 0.93, 0.79, 0.47)
    p.msg:SetPoint("TOP", 0, -502); p.msg:SetWidth(W - 48)
    p.confirm = button(p, "Reserve it", 130, 26, 14, function()
        local ok, value = GG.ApplyPool(poolPreview)
        poolPreview = nil
        p.msg:SetText(ok and ("To put away increased by " .. GG.Money(value)) or value)
        GG.Refresh()
    end)
    p.confirm:SetPoint("TOP", -72, -548)
    p.cancel = button(p, "Cancel", 120, 26, 14, function()
        poolPreview = nil; p.msg:SetText(""); GG.Refresh()
    end)
    p.cancel:SetPoint("TOP", 68, -548)
    p.transfer = button(p, "Skip next own transfer", 222, 26, 14, function()
        GG.SkipOwnTransfer()
        p.msg:SetText("Collect your own transfer next. Normal tracking resumes after one gain.")
    end)
    p.transfer:SetPoint("BOTTOMLEFT", 24, 18)
    p.done = button(p, "Done", 96, 26, 14, function() GG.Show("main") end)
    p.done:SetPoint("BOTTOMRIGHT", -24, 18)
end

local function RefreshCharacters(p)
    local rows, total = GG.CharacterRows()
    p.total:SetText(GG.Money(total))
    local pages = max(math.ceil(#rows / CHARACTER_ROWS), 1)
    local page = min(GG.characterPage or 1, pages)
    GG.characterPage = page
    for i, r in ipairs(p.rows) do
        local row = rows[(page - 1) * CHARACTER_ROWS + i]
        if row then
            r.name:SetText(row.name .. (row.realm ~= GG.characterRealm and (" - " .. row.realm) or ""))
            r.money:SetText(GG.Money(row.money))
            local due = row.personalOwed
            local realm = GG.account.realms[row.realm]
            if realm then due = due + GG.SourceOwed(realm.shared, row.key) end
            local seen = row.key == GG.characterKey and "Playing now" or ("Last seen " .. date("%b %d  %I:%M %p", row.seen))
            r.seen:SetText(seen .. (due > 0 and ("   Put away: " .. GG.Money(due)) or ""))
        else
            r.name:SetText(""); r.money:SetText(""); r.seen:SetText("")
        end
    end
    p.page:SetText("Page " .. page .. " of " .. pages)
    p.newer:SetShown(page > 1); p.older:SetShown(page < pages)
    p.confirm:SetShown(poolPreview ~= nil); p.cancel:SetShown(poolPreview ~= nil)
    F:SetHeight(660)
end


------------------------------------------------------------ window
function GG.BuildUI()
    if F then return end
    local db = GG.db
    local wasShown = db.shown
    F = CreateFrame("Frame", "DragsHedgeFundFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    GG.frame = F
    F:SetSize(W, 480)
    F:SetFrameStrata("MEDIUM")
    F:SetClampedToScreen(true)
    local p = db.pos
    if p then F:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else F:SetPoint("RIGHT", -80, 40) end
    F:EnableMouse(true)
    F:SetMovable(true)
    F:RegisterForDrag("LeftButton")
    F:SetScript("OnDragStart", F.StartMoving)
    F:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local a, _, b, x, y = self:GetPoint()
        db.pos = { a, b, x, y }
    end)

    local title = GG.Text(F, 18, GG.C.gold)
    title:SetPoint("TOPLEFT", 14, -9)
    title:SetText("Savings Pal")

    local close = CreateFrame("Button", nil, F, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -8, -5)
    close:SetScript("OnClick", function() GG.Hide() end)
    GG.Skin(F, 34, nil, { title = title, close = close })

    F.personalBtn = button(F, "This character", 132, 26, 14, function() GG.SetScope(false) end)
    F.personalBtn:SetPoint("TOPLEFT", 18, -42)
    F.sharedBtn = button(F, "Shared goals", 132, 26, 14, function() GG.SetScope(true) end)
    F.sharedBtn:SetPoint("TOPLEFT", 160, -42)
    F.charactersBtn = button(F, "Options", 128, 26, 14, function() GG.Show("options") end)
    F.charactersBtn:SetPoint("TOPLEFT", 302, -42)

    F.main = CreateFrame("Frame", nil, F)
    F.main:SetPoint("TOPLEFT", F, "TOPLEFT", 0, -36)
    F.main:SetPoint("BOTTOMRIGHT", F, "BOTTOMRIGHT", 0, 0)
    BuildMain(F.main)
    F.setup = CreateFrame("Frame", nil, F)
    F.setup:SetPoint("TOPLEFT", F, "TOPLEFT", 0, -36)
    F.setup:SetPoint("BOTTOMRIGHT", F, "BOTTOMRIGHT", 0, 0)
    BuildSetup(F.setup)
    F.list = CreateFrame("Frame", nil, F)
    F.list:SetPoint("TOPLEFT", F, "TOPLEFT", 0, -36)
    F.list:SetPoint("BOTTOMRIGHT", F, "BOTTOMRIGHT", 0, 0)
    BuildList(F.list)
    F.characters = CreateFrame("Frame", nil, F)
    F.characters:SetPoint("TOPLEFT", F, "TOPLEFT", 0, -36)
    F.characters:SetPoint("BOTTOMRIGHT", F, "BOTTOMRIGHT", 0, 0)
    BuildCharacters(F.characters)

    F.options=CreateFrame("Frame",nil,F);F.options:SetAllPoints(F.main)
    F.optionChecks={}
    for i,entry in ipairs({{"mini","Show savings overlay"},{"miniHideCombat","Hide overlay in combat"},
        {"miniLock","Lock overlay position"},{"miniTips","Show gold-making tips on overlay"},{"spendTip","Warn on vendor and trainer prices"},{"sound","Play savings warning and goal sounds"}}) do
        local key,label=unpack(entry)
        local c=CreateFrame("CheckButton",nil,F.options,"UICheckButtonTemplate")
        c:SetPoint("TOPLEFT",24,-54-(i-1)*42)
        local t=text(c,15);t:SetPoint("LEFT",c,"RIGHT",3,0);t:SetText(label)
        c:SetScript("OnClick",function(self) GG.db[key]=self:GetChecked() and true or false;GG.Refresh() end)
        F.optionChecks[key]=c
    end
    local starter=button(F.options,"Use starter setup",185,28,14,function() GG.StarterSetup() end)
    starter:SetPoint("TOPLEFT",30,-322)
    local restore=button(F.options,"Restore my setup",185,28,14,function() GG.StarterSetup(true) end)
    restore:SetPoint("LEFT",starter,"RIGHT",12,0)

    local acc = 0
    F:SetScript("OnUpdate", function(_, el)
        acc = acc + el
        if acc >= 1 then acc = 0; GG.Refresh() end
    end)
    tinsert(UISpecialFrames, "DragsHedgeFundFrame")

    GG.Show(#db.goals > 0 and "main" or "setup")
    if not wasShown then GG.Hide() end
end

function GG.Show(view)
    if not F then return end
    view = view or F.view or "main"
    F.view = view
    F.main:SetShown(view == "main")
    F.setup:SetShown(view == "setup")
    F.list:SetShown(view == "list")
    F.characters:SetShown(view == "characters")
    F.options:SetShown(view == "options")
    if view ~= "characters" then poolPreview = nil end
    confirm.id = nil
    F.setup.msg:SetText("")
    F:Show()
    GG.db.shown = true
    GG.Refresh()
end

function GG.Hide()
    if not F then return end
    F:Hide()
    GG.db.shown = false
end

function GG.Toggle()
    if F and F:IsShown() then GG.Hide() else GG.Show() end
end

------------------------------------------------------------ fill in the numbers
local function RefreshSetup(s)
    local goals = GG.db.goals
    if confirm.id and GetTime() - confirm.at > 5 then confirm.id = nil end
    s.head:SetText(GG.IsShared() and "Shared goals" or "This character's goals")
    s.countNote:SetText(GG.IsShared() and "Shared goals take cuts on every character. Existing gold is optional." or
        "This mode saves to personal goals. Share a goal to combine progress.")
    s.none:SetShown(#goals == 0)
    for i, r in ipairs(s.rows) do
        local g = goals[i]
        r.goal = g
        r:SetShown(g ~= nil)
        if g then
            r.name:SetText(g.name)
            r.amt:SetText(GG.Money(g.amount) .. (GG.GoalStatus(g).done and "  |cff20ff20MET|r" or ""))
            r.pct:SetText(g.pct .. "%")
            r.del:SetText(confirm.id == g.id and "|cffff3030Sure?|r" or "Remove")
            r.share:SetShown(not GG.IsShared())
        end
    end
    local _, class = GG.safe(UnitClass, "player")
    for _, b in ipairs(s.presets) do
        local p = b.preset
        b:SetText(p.name .. "  (" .. GG.Commas(GG.PresetGold(p)) .. "g)")
    end
    s.note:SetText("Each gain: " .. GG.TotalPct() .. "% saved (100% max)")
    local used = 72 + max(#goals, 1) * ROW_H + 10
    s.form:ClearAllPoints()
    s.form:SetPoint("TOPLEFT", s, "TOPLEFT", 0, -used)
    F:SetHeight(36 + used + 230 + 56)
end

local function RefreshMain(m)
    local db = GG.db
    local goals = db.goals
    local owed = GG.TotalOwed()

    m.owedLabel:SetText((GG.IsShared() and "PUT AWAY HERE" or "PUT AWAY") .. "  (" .. GG.TotalPct() .. "% of gains)")
    m.owed:SetText(GG.Money(owed))
    m.storedLabel:SetText(GG.IsShared() and "STORED (SHARED)" or "STORED")
    m.stored:SetText(GG.Money(GG.TotalSaved()))
    m.saveBtn:SetShown(owed > 0)
    local spend = GG.CanSpend()
    m.spendLabel:SetText(spend < 0 and "|cffff7777SHORT ON SAVINGS|r" or "CAN SPEND (HERE)")
    m.spend:SetText(GG.Money(math.abs(spend)))
    local _, allGold = GG.CharacterRows()
    m.accountTotal:SetText("All characters: " .. GG.Money(allGold))

    local now = GetTime()
    if GG.lastAt and now - GG.lastAt < 20 and (GG.lastPut or 0) > 0 then
        m.gain:SetText("Received " .. GG.Money(GG.lastGain) .. "   Put away " .. GG.Money(GG.lastPut))
    else
        m.gain:SetText("")
    end

    m.none:SetShown(#goals == 0)
    for i, c in ipairs(m.cards) do
        local g = goals[i]
        c:SetShown(g ~= nil)
        if g then
            local st = GG.GoalStatus(g)
            c.name:SetText(g.name)
            c.pct:SetText(g.pct .. "% of each gain")
            c.bar.top:SetValue(st.frac)
            c.bar:SetValue(st.frac2)
            c.bar.label:SetText(GG.Money(g.saved) .. "  |cffccccccof|r " .. GG.Money(g.amount) .. "  |cffcccccc(" .. GG.PctText(st.frac) .. ")|r")
            if st.done then
                c.need:SetText("|cff7bddacGOAL MET|r")
            elseif st.allIn then
                c.need:SetText("|cffffd100Ready to put away|r")
            else
                c.need:SetText("Still need: " .. GG.Money(st.need))
            end
            local here = GG.MyGoalOwed(g)
            c.owed:SetText(here > 0 and ("Set aside " .. GG.Money(here)) or "")
        end
    end

    local y = -228 - max(#goals, 1) * CARD - 4
    m.gain:ClearAllPoints(); m.gain:SetPoint("TOP", 0, y)
    m.tips[1]:ClearAllPoints(); m.tips[1]:SetPoint("TOP", 0, y - 24)
    m.tips[1]:SetText(GG.Tips()[1] or "")
    m.tips[2]:SetText("")
    F:SetHeight(-y + 128)
end

local function RefreshList(l)
    local db = GG.db
    local owed = GG.TotalOwed()
    if owed > 0 then
        l.owed:SetText("To put away: " .. GG.Money(owed))
        l.saveBtn:Show()
    else
        l.owed:SetText("Saved so far: " .. GG.Money(GG.TotalSaved()))
        l.saveBtn:Hide()
    end

    local log = db.log
    local pages = max(math.ceil(#log / ROWS), 1)
    local page = min(GG.listPage or 1, pages)
    GG.listPage = page
    local first = #log - (page - 1) * ROWS   -- newest first
    for i = 1, ROWS do
        local r, e = l.rows[i], log[first - i + 1]
        if e then
            r.a:SetText(date("%b %d  %I:%M %p", e.t))
            if e.saved then
                r.b:SetText(e.to and "|cff20ff20MAILED|r" or "|cff20ff20SAVED|r")
                r.c:SetText(GG.Money(e.saved))
            else
                r.b:SetText(GG.Money(e.gain))
                r.c:SetText(GG.Money(e.done and e.cut or e.unpaid or e.cut) .. (e.done and " |cff20ff20ok|r" or " |cffffd100owed|r"))
            end
        else
            r.a:SetText(""); r.b:SetText(""); r.c:SetText("")
        end
    end
    l.empty:SetShown(#log == 0)
    l.page:SetText(#log > ROWS and ("Page " .. page .. " of " .. pages) or "")
    l.newer:SetShown(page > 1)
    l.older:SetShown(page < pages)
    F:SetHeight(516)
end

function GG.Refresh()
    if not F or not F:IsShown() then return end
    F.personalBtn:SetText("This character")
    F.sharedBtn:SetText("Shared goals")
    DragbagEmporiumTheme.Select(F.personalBtn, not GG.IsShared())   -- tabs: gold underline on the one you are on
    DragbagEmporiumTheme.Select(F.sharedBtn, GG.IsShared())
    if F.view == "options" then
        for key,c in pairs(F.optionChecks) do c:SetChecked(GG.db[key] and true or false) end
        F:SetHeight(462)
    elseif F.view == "characters" then RefreshCharacters(F.characters)
    elseif F.view == "setup" then RefreshSetup(F.setup)
    elseif F.view == "list" then RefreshList(F.list)
    else RefreshMain(F.main) end
end
