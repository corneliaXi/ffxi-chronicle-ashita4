--[[
    Chronicle on Ashita v4: packets.parse('incoming', raw) for the one packet Chronicle parses by field, 0x056 (the quest
    and mission log). The fields and labels are those of Windower's libs/packets/fields.lua. `raw` has its 4-byte header.
]]

local packets = {}

local function u8(s, o) return s:byte(o + 1) or 0 end
local function u16(s, o) return u8(s, o) + u8(s, o + 1) * 256 end
local function i32(s, o)
    local v = u16(s, o) + u16(s, o + 2) * 65536
    return v >= 2147483648 and v - 4294967296 or v
end
local function bytes(s, o, n) return s:sub(o + 1, o + n) end

-- {label, offset, bytes (a string field) | nil (a signed 32-bit number)}
local LAYOUT = {
    [0x0080] = {{'Current TOAU Quests', 0x04, 16}, {'Current Assault Mission', 0x14}, {'Current TOAU Mission', 0x18},
                {'Current WOTG Mission', 0x1C}, {'Current Campaign Mission', 0x20}},
    [0x00C0] = {{'Completed TOAU Quests', 0x04, 16}, {'Completed Assaults', 0x14, 16}},
    [0x00D0] = {{"Completed San d'Oria Missions", 0x04, 8}, {'Completed Bastok Missions', 0x0C, 8},
                {'Completed Windurst Missions', 0x14, 8}, {'Completed Zilart Missions', 0x1C, 8}},
    [0x00D8] = {{'Completed TOAU Missions', 0x04, 8}, {'Completed WOTG Missions', 0x0C, 8}},
    [0xFFFE] = {{'Current TVR Mission', 0x04}},
    [0xFFFF] = {{'Nation', 0x04}, {'Current Nation Mission', 0x08}, {'Current ROZ Mission', 0x0C}, {'Current COP Mission', 0x10},
                {'_unknown1', 0x14}, {'Current SOA Mission', 0x1C}, {'Current ROV Mission', 0x20}},
}

function packets.parse(dir, raw)
    if dir ~= 'incoming' or type(raw) ~= 'string' or #raw < 0x26 or u16(raw, 0) % 512 ~= 0x056 then return nil end
    local p = {Type = u16(raw, 0x24)}
    local layout = LAYOUT[p.Type]
    if not layout then
        p['Quest Flags'] = bytes(raw, 0x04, 32)
        return p
    end
    for _, f in ipairs(layout) do
        if f[3] then p[f[1]] = bytes(raw, f[2], f[3]) else p[f[1]] = i32(raw, f[2]) end
    end
    if p.Type == 0xFFFF then
        p['Current ACP Mission'] = u8(raw, 0x18) % 16
        p['Current MKD Mission'] = math.floor(u8(raw, 0x18) / 16)
        p['Current ASA Mission'] = u8(raw, 0x19) % 16
    end
    return p
end

return packets
