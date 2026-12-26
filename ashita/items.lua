--[[
    Chronicle on Ashita v4: the bags, by Windower's names, and 'add item' / 'remove item' events.

    Ashita has no item events. The client counts its item changes, so once the count has been still for a moment the bags
    are totalled per item and compared with the last totals: an item that only moved between bags changes nothing. The first
    totals after a login are the baseline. While a zone's bags are loading nothing is compared.
]]

local items = {}

local ID = {inventory = 0, safe = 1, storage = 2, temporary = 3, locker = 4, satchel = 5, sack = 6, case = 7, wardrobe = 8,
            safe2 = 9, wardrobe2 = 10, wardrobe3 = 11, wardrobe4 = 12, wardrobe5 = 13, wardrobe6 = 14, wardrobe7 = 15, wardrobe8 = 16}
local LAST_BAG = 17             -- the recycle bin counts for the events: a drop into it is a move
local SLOTS = 80                -- slot 0 is gil
local SETTLE = 0.75             -- seconds without an item change before the bags are compared

local counter, changed_at, totals = nil, nil, nil
local loading = false

local function inventory() return AshitaCore:GetMemoryManager():GetInventory() end

local function slot(inv, bag, i)
    local it = inv:GetContainerItem(bag, i)
    if it == nil then return 0, 0 end
    local id = it.Id
    if id == 0 or id == 65535 then return 0, 0 end
    return id, it.Count
end

-- Windower's windower.ffxi.get_items(bag): a list of every slot, {id = 0} for an empty one
function items.bag(name)
    local bag = ID[name]
    if not bag then return nil end
    local inv, out = inventory(), {}
    for i = 1, SLOTS do
        local id, n = slot(inv, bag, i)
        out[i] = {id = id, count = n}
    end
    return out
end

local function total()
    local inv, t = inventory(), {}
    for bag = 0, LAST_BAG do
        for i = 1, SLOTS do
            local id, n = slot(inv, bag, i)
            if id ~= 0 then t[id] = (t[id] or 0) + n end
        end
    end
    return t
end

function items.reset() counter, changed_at, totals, loading = nil, nil, nil, false end
function items.zoning() loading = true end
function items.loaded(now) loading = false changed_at = now end       -- 0x01D: every bag of this zone has arrived

-- once a frame while logged in. fire(name, bag, index, id, count)
function items.tick(now, fire)
    local c = inventory():GetContainerUpdateCounter()
    if c ~= counter then counter, changed_at = c, now end
    if loading or not changed_at or now - changed_at < SETTLE then return end
    changed_at = nil
    local new, old = total(), totals
    if not next(new) then return end                    -- not there yet; the next change looks again
    totals = new
    if not old then fire('add item', 0, 0, 0, 0) return end          -- the bags are readable now: requirements look again
    local lost, any = false, false
    for id, n in pairs(old) do
        local d = (new[id] or 0) - n
        if d < 0 then lost = true fire('remove item', 0, 0, id, -d) end
    end
    for id, n in pairs(new) do
        local d = n - (old[id] or 0)
        if d > 0 then any = true fire('add item', 0, 0, id, d) end
    end
    if lost and not any then fire('add item', 0, 0, 0, 0) end        -- Chronicle checks requirements again on this event only
end

return items
