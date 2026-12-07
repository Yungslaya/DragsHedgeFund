local _, GG = ...
local min, max, floor = math.min, math.max, math.floor

local LEDGER = { goals = true, log = true, nextId = true, pct = true, version = true }
local function sum(goals, field)
    local n = 0
    for _, g in ipairs(goals or {}) do n = n + (g[field] or 0) end
    return n
end

function GG.IsShared()
    return GG.realmAccount ~= nil and GG.activeScope == "shared"
end

function GG.EntryIsMine(e)
    return not GG.IsShared() or e.owner == GG.characterKey
end

function GG.SourceOwed(ledger, key, goalId)
    local n = 0
    for _, e in ipairs(ledger.log) do
        if e.cut and e.owner == key then
            for id, c in pairs(e.remaining or {}) do
                if not goalId or id == goalId then n = n + c end
            end
        end
    end
    return n
end

function GG.MyGoalOwed(g)
    if GG.IsShared() then return GG.SourceOwed(GG.realmAccount.shared, GG.characterKey, g.id) end
    return g.owed
end

function GG.ReservedHere()
    if not GG.personal then return GG.TotalOwed() end
    return sum(GG.personal.goals, "owed") + GG.SourceOwed(GG.realmAccount.shared, GG.characterKey)
end

function GG.RecordWallet()
    if not GG.account or not GG.characterKey then return end
    local money = GG.safe(GetMoney)
    if not GG.isNum(money) then return end
    local row = GG.account.characters[GG.characterKey] or {}
    row.name, row.realm = GG.characterName, GG.characterRealm
    row.money, row.seen = money, time()
    row.personalOwed = sum(GG.personal.goals, "owed")
    row.personalSaved = sum(GG.personal.goals, "saved")
    GG.account.characters[GG.characterKey] = row
end

function GG.CharacterRows()
    GG.RecordWallet()
    local rows, total = {}, 0
    for key, row in pairs(GG.account.characters) do
        rows[#rows + 1] = { key = key, name = row.name, realm = row.realm,
            money = row.money or 0, seen = row.seen or 0, personalOwed = row.personalOwed or 0,
            personalSaved = row.personalSaved or 0 }
        total = total + (row.money or 0)
    end
    table.sort(rows, function(a, b)
        if a.key == GG.characterKey then return true end
        if b.key == GG.characterKey then return false end
        return a.name .. a.realm < b.name .. b.realm
    end)
    return rows, total
end

local function selectLedger()
    local personal = GG.personal
    local ledger = GG.IsShared() and GG.realmAccount.shared or personal
    GG.db = setmetatable({}, {
        __index = function(_, k) return LEDGER[k] and ledger[k] or personal[k] end,
        __newindex = function(_, k, v)
            if LEDGER[k] then ledger[k] = v else personal[k] = v end
        end,
    })
    GG.db.lastMoney = GG.safe(GetMoney)
end

function GG.SetScope(shared)
    if GG.OnMoney then GG.OnMoney() end
    GG.personal.scope = shared and "shared" or "personal"
    GG.activeScope = GG.personal.scope
    -- New alts start with shared goals after sharing is first enabled.
    if shared then GG.realmAccount.mode = "shared" end
    selectLedger()
    GG.lastAt = nil
    GG.RecordWallet()
    if GG.CancelMailDraft then GG.CancelMailDraft() end
    if GG.Show then GG.Show("main") end
end

local function mergeSharedBucket(dst, src)
    if type(src) ~= "table" or type(src.shared) ~= "table" then return true end
    -- never merge a bucket into itself: the loops below would append to the list they read, forever
    if src == dst or src.shared == dst.shared then return false end
    local target = dst.shared
    local idMap, keptGoals, keptSet = {}, {}, {}
    -- read from copies, so adding to the target can never feed the loop
    local goals, log = {}, {}
    for i, g in ipairs(src.shared.goals or {}) do goals[i] = g end
    for i, e in ipairs(src.shared.log or {}) do log[i] = e end
    for _, g in ipairs(goals) do
        local existing
        for _, cur in ipairs(target.goals) do
            if cur.name == g.name then existing = cur break end
        end
        if existing then
            idMap[g.id] = existing.id
            existing.saved = (existing.saved or 0) + (g.saved or 0)
            existing.owed = (existing.owed or 0) + (g.owed or 0)
            if type(g.seeded) == "table" then
                existing.seeded = existing.seeded or {}
                for k, v in pairs(g.seeded) do existing.seeded[k] = v end
            end
        elseif #target.goals < GG.MAX_GOALS then
            local newId = target.nextId
            target.nextId = newId + 1
            idMap[g.id] = newId
            local copy = { id = newId, name = g.name, amount = g.amount, pct = g.pct,
                saved = g.saved or 0, owed = g.owed or 0, metSound = g.metSound }
            if type(g.seeded) == "table" then
                copy.seeded = {}
                for k, v in pairs(g.seeded) do copy.seeded[k] = v end
            end
            target.goals[#target.goals + 1] = copy
        else
            keptGoals[#keptGoals + 1] = g
            keptSet[g.id] = true
        end
    end
    local keptLog = {}
    local mergedAny = false
    for _, e in ipairs(log) do
        local parts, rem, hasMapped = {}, {}, false
        local kParts, kRem, hasKept = {}, {}, false
        for id, c in pairs(e.parts or {}) do
            local nid = idMap[id]
            if nid then parts[nid] = (parts[nid] or 0) + c; hasMapped = true
            elseif keptSet[id] then kParts[id] = c; hasKept = true end
        end
        for id, c in pairs(e.remaining or {}) do
            local nid = idMap[id]
            if nid then rem[nid] = (rem[nid] or 0) + c; hasMapped = true
            elseif keptSet[id] then kRem[id] = c; hasKept = true end
        end
        if hasMapped or not hasKept then
            local copy = {}
            for k, v in pairs(e) do copy[k] = v end
            copy.parts, copy.remaining = parts, rem
            target.log[#target.log + 1] = copy
            mergedAny = true
        end
        if hasKept then
            local keep = {}
            for k, v in pairs(e) do keep[k] = v end
            keep.parts, keep.remaining = kParts, kRem
            keptLog[#keptLog + 1] = keep
        end
    end
    if mergedAny and #target.log > 1 then
        table.sort(target.log, function(a, b) return (a.t or 0) < (b.t or 0) end)
    end
    if #keptGoals > 0 then
        src.shared.goals = keptGoals
        src.shared.log = keptLog
        return false
    end
    return true
end

local init = GG.InitDB
function GG.InitDB()
    -- The original per-character store stays intact, including all old goals.
    GG.realmAccount, GG.activeScope = nil, nil
    init()
    GG.personal = DragsHedgeFundDB
    local fullName, fullRealm = GG.safe(UnitFullName, "player")
    local name = fullName or GG.safe(UnitName, "player") or "Player"
    -- Forever puts the character's last name in UnitFullName's 2nd return, so use GetRealmName() first.
    local realRealm = GG.safe(GetRealmName)
    if type(realRealm) ~= "string" or realRealm == "" then realRealm = nil end
    local guid = GG.safe(UnitGUID, "player")
    GG.characterKey = type(guid) == "string" and guid or ((realRealm or "Unknown realm") .. ":" .. name)
    DragsHedgeFundAccountDB = DragsHedgeFundAccountDB or { characters = {}, realms = {} }
    GG.account = DragsHedgeFundAccountDB
    GG.account.characters = GG.account.characters or {}
    GG.account.realms = GG.account.realms or {}
    local savedRealm = type(GG.personal.realm) == "string" and GG.personal.realm ~= "" and GG.personal.realm or nil
    local realm = realRealm or savedRealm or "Unknown realm"
    if realRealm then GG.personal.realm = realRealm end
    GG.characterName, GG.characterRealm = name, realm
    if type(guid) ~= "string" then GG.characterKey = realm .. ":" .. name end
    local data = GG.account.realms[realm]
    if not data then
        data = { mode = "personal", shared = { version = 3, goals = {}, log = {}, nextId = 1, pct = 20 } }
        GG.account.realms[realm] = data
    end
    -- Carry over this character's old fake realm bucket (from UnitFullName's last name) or blank realm,
    -- without ever merging real realms or flipping other characters' scope.
    if realRealm then
        local function carry(oldKey)
            local old = GG.account.realms[oldKey]
            if not old then return end
            if old.mode == "shared" and not GG.personal.scope then GG.personal.scope = "shared" end
            if mergeSharedBucket(data, old) then
                GG.account.realms[oldKey] = nil
            else
                print("|cffffd700Savings Pal:|r some old shared goals did not fit (5 goal max) and were kept aside.")
            end
        end
        if type(fullRealm) == "string" and fullRealm ~= "" and fullRealm ~= realRealm then
            carry(fullRealm)
        end
        if GG.account.realms[""] then
            carry("")
        end
    end
    GG.realmAccount = data
    GG.activeScope = GG.personal.scope or data.mode
    GG.db = data.shared
    GG.RepairLedger()
    selectLedger()
    GG.RecordWallet()
end

local onMoney = GG.OnMoney
function GG.OnMoney(silent)
    local m = GG.safe(GetMoney)
    local skip = GG.personal and GG.personal.skipNextGain
    if not silent and skip and skip >= time() and GG.isNum(m) and
        GG.isNum(GG.db.lastMoney) and m > GG.db.lastMoney then
        -- Explicitly armed for a transfer of the player's own gold.
        onMoney(true)
        GG.personal.skipNextGain = nil
        GG.lastAt = nil
        print("|cffffd700Savings Pal:|r own transfer skipped. Normal tracking is back on.")
    else
        if skip and skip < time() then GG.personal.skipNextGain = nil end
        onMoney(silent)
    end
    GG.RecordWallet()
end

function GG.SkipOwnTransfer()
    GG.personal.skipNextGain = time() + 1800
    print("|cffffd700Savings Pal:|r the next gold gain will be ignored. Collect your own transfer now.")
end

local totalOwed, confirmSaved, removeGoal = GG.TotalOwed, GG.ConfirmSaved, GG.RemoveGoal
function GG.TotalOwed()
    if GG.IsShared() then return GG.SourceOwed(GG.realmAccount.shared, GG.characterKey) end
    return totalOwed()
end

function GG.ConfirmSaved(amt, to, limits, postage)
    if GG.IsShared() then
        local capped = {}
        for _, g in ipairs(GG.db.goals) do
            capped[g.id] = min(GG.MyGoalOwed(g), limits and (limits[g.id] or 0) or math.huge)
        end
        limits = capped
    end
    local actual = confirmSaved(amt, to, limits, postage)
    GG.RecordWallet()
    return actual
end

function GG.RemoveGoal(id)
    removeGoal(id)
    GG.RecordWallet()
end

function GG.ShareGoal(id)
    if GG.IsShared() then return false, "This goal is already shared." end
    local shared, old = GG.realmAccount.shared
    if #shared.goals >= GG.MAX_GOALS then return false, "Shared goals are full." end
    for _, g in ipairs(GG.personal.goals) do if g.id == id then old = g break end end
    if not old then return false, "Goal not found." end
    for _, g in ipairs(shared.goals) do
        if g.name == old.name then return false, "A shared goal already has that name." end
    end
    local pct = min(old.pct, max(100 - sum(shared.goals, "pct"), 0))
    local newId = shared.nextId
    shared.nextId = newId + 1
    shared.goals[#shared.goals + 1] = { id = newId, name = old.name, amount = old.amount,
        pct = pct, saved = old.saved, owed = old.owed, metSound = old.metSound }
    if old.owed > 0 then
        local remaining = { [newId] = old.owed }
        shared.log[#shared.log + 1] = { t = time(), gain = 0, cut = old.owed,
            parts = { [newId] = old.owed }, remaining = remaining, owner = GG.characterKey, carried = true }
    end
    removeGoal(id)
    GG.SetScope(true)
    return true
end

-- Build a preview, never reserve the same existing balance twice for the same goal.
function GG.PoolPlan()
    GG.RecordWallet()
    local shared, wallets, raw, stored = GG.realmAccount.shared, {}, 0, 0
    local signature = {}
    for key, row in pairs(GG.account.characters) do
        if row.realm == GG.characterRealm then
            local free = max((row.money or 0) - (row.personalOwed or 0) -
                GG.SourceOwed(shared, key), 0)
            wallets[#wallets + 1] = { key = key, free = free }
            raw = raw + free
            stored = stored + (row.personalSaved or 0)
        end
    end
    stored = stored + sum(shared.goals, "saved")
    -- Stored savings may already be held by a listed bank alt. Do not reserve them again.
    local usable = max(raw - stored, 0)
    signature[#signature + 1] = usable .. ":" .. stored
    local ratio = raw > 0 and usable / raw or 0
    table.sort(wallets, function(a,b) return a.key < b.key end)
    local remaining, plan = {}, { entries = {}, total = 0, available = usable, characters = #wallets }
    for _, g in ipairs(shared.goals) do
        remaining[g.id] = max(g.amount - g.saved - g.owed, 0)
        signature[#signature + 1] = g.id .. ":" .. g.amount .. ":" .. g.pct .. ":" .. g.saved .. ":" .. g.owed
    end
    local availableLeft = usable
    for _, w in ipairs(wallets) do
        local base = min(floor(w.free * ratio), availableLeft)
        availableLeft = availableLeft - base
        local budget = base
        local parts, total = {}, 0
        signature[#signature + 1] = w.key .. ":" .. w.free
        for _, g in ipairs(shared.goals) do
            local seeded = g.seeded and g.seeded[w.key]
            signature[#signature + 1] = seeded and "1" or "0"
            local cut = not seeded and min(floor(base * g.pct / 100 + 0.5), remaining[g.id], budget) or 0
            parts[g.id], total = cut, total + cut
            remaining[g.id], budget = remaining[g.id] - cut, budget - cut
        end
        plan.entries[#plan.entries + 1] = { owner = w.key, gain = base, parts = parts, cut = total }
        plan.total = plan.total + total
    end
    plan.signature = table.concat(signature, "|")
    return plan
end

function GG.ApplyPool(plan)
    if not GG.IsShared() then return false, "Switch to Shared first." end
    if not plan or GG.PoolPlan().signature ~= plan.signature then
        return false, "Balances changed. Preview the amount again."
    end
    if plan.total <= 0 then return false, "Nothing new to reserve." end
    local ledger = GG.realmAccount.shared
    for _, e in ipairs(plan.entries) do
        local rem = {}
        for _, g in ipairs(ledger.goals) do
            g.seeded = g.seeded or {}
            -- A zero balance can be refreshed later; it has not been used yet.
            if e.gain > 0 and g.pct > 0 then g.seeded[e.owner] = true end
            local c = e.parts[g.id] or 0
            g.owed, rem[g.id] = g.owed + c, c
        end
        if e.cut > 0 then
            ledger.log[#ledger.log + 1] = { t = time(), gain = e.gain, cut = e.cut, parts = e.parts,
                remaining = rem, owner = e.owner, pooled = true }
        end
    end
    GG.TrimLog()
    GG.RecordWallet()
    return true, plan.total
end
-- Wallet is saved on login, money changes, and goal actions (not PLAYER_LOGOUT, where GetMoney() can read 0).
