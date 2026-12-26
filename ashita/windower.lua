--[[
    Chronicle on Ashita v4: the part of Windower's API Chronicle uses, on Ashita's.

    install(dir) makes the globals `windower` and `_addon`, the coroutine helpers and the modules 'config', 'packets',
    'ssl' and '_chronicle' that Chronicle requires, and registers Ashita's events. Chronicle itself (core/, ui/) is then
    the Windower addon, nearly unchanged (README.md lists the edits).

    Differences that matter:
      - Ashita runs addons on the game's own thread. Everything here is called from it.
      - Windower's 'login', 'logout' and 'zone change' come from packets 0x00A and 0x00B.
      - The mouse comes in window px (Windower: UI px), so core/nui.lua does not scale it.
      - keyboard_blockinput: this addon's own key events are answered with `blocked` while it is on. Nothing outside the
        addon is switched, so an unload or an error cannot leave the keyboard dead.
]]

local ffi = require('ffi')
local bit = require('bit')

local M = {}

local function cdef(s) pcall(ffi.cdef, s) end           -- another library of this Lua state may have declared it
cdef('int __stdcall GetClientRect(void* hwnd, void* rect);')
cdef('void* __stdcall GetForegroundWindow(void);')
cdef('short __stdcall GetKeyState(int vk);')
cdef('void* __stdcall GetModuleHandleA(const char* name);')
cdef('unsigned long __stdcall GetModuleFileNameA(void* module, char* name, unsigned long size);')

local function address(p) return tonumber(ffi.cast('uintptr_t', ffi.cast('void*', p))) end

function M.install(dir)
    local config = require('ashita/config')
    local packets = require('ashita/packets')
    local items = require('ashita/items')
    local sched = require('ashita/sched')

    local user32 = ffi.load('user32')
    local kernel32 = ffi.load('kernel32')

    -- the player's own files: Ashita's config folder, so replacing the addon folder on an update loses nothing
    local user_dir = (AshitaCore:GetInstallPath():gsub('\\', '/'):gsub('/+$', '')) .. '/config/addons/chronicle/'
    ashita.fs.create_dir((user_dir:gsub('/', '\\')))

    local me = nil                  -- the character's name; nil when nobody is logged in
    local zone = 0
    local focus = true
    local block = false             -- keyboard_blockinput
    local in_text = false           -- inside text_in: a line added to the chat there would come straight back
    local held_lines = {}

    -------------------------------------------------------------------------------------------------------
    -- chat, errors
    -------------------------------------------------------------------------------------------------------
    local function chat(mode, text)
        if in_text then held_lines[#held_lines + 1] = {mode, text} return end
        AshitaCore:GetChatManager():AddChatMessage(mode, false, text)
    end

    local said = {}                 -- an error is said once, not every frame
    local function failed(where, why)
        why = tostring(why)
        local first = why:match('^[^\r\n]*')
        if said[first] then return end
        said[first] = true
        chat(167, ('Chronicle: error in %s: %s'):format(where, first))
        print(why)
    end
    sched.on_error = function(why) failed('a background task', why) end

    -------------------------------------------------------------------------------------------------------
    -- events: Chronicle's handlers, by Windower's names
    -------------------------------------------------------------------------------------------------------
    local handlers = {}
    local trace = function(why) return debug.traceback(tostring(why), 2) end
    local function fire(name, ...)
        local r
        for _, fn in ipairs(handlers[name] or {}) do
            local n, args = select('#', ...), {...}
            local ok, x = xpcall(function() return fn(unpack(args, 1, n)) end, trace)
            if not ok then failed(name, x) elseif x ~= nil then r = x end
        end
        return r
    end

    -------------------------------------------------------------------------------------------------------
    -- the game window
    -------------------------------------------------------------------------------------------------------
    local function hwnd() return AshitaCore:GetProperties():GetFinalFantasyHwnd() end
    local function focused()
        local ok, same = pcall(function() return address(user32.GetForegroundWindow()) == address(hwnd()) end)
        return not ok or same
    end

    local rect = ffi.new('int32_t[4]')
    local function window_size()
        local ok, w, h = pcall(function()
            if user32.GetClientRect(ffi.cast('void*', hwnd()), rect) == 0 then return 0, 0 end
            return rect[2] - rect[0], rect[3] - rect[1]
        end)
        if ok and w >= 320 and h >= 240 then return w, h end
        local cfg = AshitaCore:GetConfigurationManager()                 -- minimized: what the game was started at
        return cfg:GetUInt32('boot', 'ffxi.registry', '0001', 0), cfg:GetUInt32('boot', 'ffxi.registry', '0002', 0)
    end

    -- window px per UI px, from Ashita's scaling library. It reads the game once, when first required; before the
    -- game has the numbers it throws or holds zeros, so it is tried again, but not at every call
    local ui_scale, scale_try = nil, -1
    local function read_ui_scale()
        if ui_scale or os.clock() < scale_try then return ui_scale end
        scale_try = os.clock() + 5
        local ok, s = pcall(require, 'scaling')
        if ok and type(s) == 'table' and s.menu.w > 0 and s.window.w > 0 then
            ui_scale = s.window.w / s.menu.w
        else
            package.loaded['scaling'] = nil
        end
        return ui_scale
    end

    -------------------------------------------------------------------------------------------------------
    -- windower.*
    -------------------------------------------------------------------------------------------------------
    local function ffxi_dir()
        local buf = ffi.new('char[1024]')
        local m = kernel32.GetModuleHandleA('FFXiMain.dll')
        if m == nil then return nil end
        local n = kernel32.GetModuleFileNameA(m, buf, 1024)
        if n == 0 or n >= 1024 then return nil end
        return ffi.string(buf, n):match('^(.*\\)')
    end

    local function memory() return AshitaCore:GetMemoryManager() end

    local KEY_ITEMS = 7 * 512 - 1                       -- 0x055 sends them in tables of 512
    windower = {
        addon_path = dir,
        chronicle_data_dir = user_dir,
        ffxi_path = ffxi_dir(),
        register_event = function(name, fn)
            handlers[name] = handlers[name] or {}
            table.insert(handlers[name], fn)
        end,
        add_to_chat = chat,
        create_dir = function(path) return ashita.fs.create_dir((path:gsub('/', '\\'))) end,
        open_url = function(url) ashita.misc.open_url(url) end,
        has_focus = focused,
        send_command = function(c)
            local v = c:match('^keyboard_blockinput (%d)$')
            if v then block = v == '1' end
        end,
        get_windower_settings = function()
            local w, h = window_size()
            local s = read_ui_scale()
            return {x_res = w, y_res = h, ui_x_res = s and w / s or nil, ui_y_res = s and h / s or nil}
        end,
        ffxi = {
            get_player = function() return me and {name = me} or nil end,
            get_info = function()
                return {logged_in = me ~= nil, zone = zone, chat_open = AshitaCore:GetChatManager():IsInputOpen() ~= 0}
            end,
            get_items = function(bag) return items.bag(bag) end,
            get_key_items = function()
                local player, out = memory():GetPlayer(), {}
                if not me then return out end
                for id = 0, KEY_ITEMS do
                    if player:HasKeyItem(id) then out[#out + 1] = id end
                end
                return out
            end,
        },
    }
    _addon = {}

    -------------------------------------------------------------------------------------------------------
    -- the modules Chronicle requires
    -------------------------------------------------------------------------------------------------------
    config.dir = user_dir
    config.who = function() return me end
    package.preload['config'] = function() return config end
    package.preload['packets'] = function() return packets end
    package.preload['ssl'] = function()
        -- Ashita's copy of LuaSec calls string.fmt, which its 'common' library adds
        if not string.fmt then string.fmt = string.format end
        return require('socket.ssl')
    end
    package.preload['_chronicle'] = function() return require('ashita/native').open(dir .. 'libs/') end

    -------------------------------------------------------------------------------------------------------
    -- who is logged in already (the addon was loaded in game)
    -------------------------------------------------------------------------------------------------------
    do
        local party = memory():GetParty()
        if memory():GetPlayer():GetLoginStatus() == 2 and party:GetMemberIsActive(0) ~= 0 then
            local name = party:GetMemberName(0)
            if name and name ~= '' then me, zone = name, party:GetMemberZone(0) end
        end
    end

    -------------------------------------------------------------------------------------------------------
    -- Ashita's events
    -------------------------------------------------------------------------------------------------------
    local function on(event, fn) ashita.events.register(event, 'chronicle_' .. event .. '_cb', fn) end

    on('d3d_present', function()
        local now = os.clock()
        if #held_lines > 0 then
            local lines = held_lines
            held_lines = {}
            for _, l in ipairs(lines) do chat(l[1], l[2]) end
        end
        local f = focused()
        if f ~= focus then
            focus = f
            fire(f and 'gain focus' or 'lose focus')
        end
        sched.pump(now)
        if me then
            local ok, why = pcall(items.tick, now, fire)
            if not ok then failed('the item check', why) end
        end
        fire('prerender')
    end)

    -- WM_* -> Windower's mouse event: 0 move, 1/2/3 left down/up/double, 4/5/6 right, 7/8/9 middle, 10 wheel
    local MOUSE = {[0x200] = 0, [0x201] = 1, [0x202] = 2, [0x203] = 3, [0x204] = 4, [0x205] = 5, [0x206] = 6,
                   [0x207] = 7, [0x208] = 8, [0x209] = 9, [0x20A] = 10}
    on('mouse', function(e)
        local t = MOUSE[e.message]
        if t and fire('mouse', t, e.x, e.y, t == 10 and e.delta or 0, e.blocked) then e.blocked = true end
    end)

    -- Keys. 'key' (window messages) drives Chronicle: the scan code and the extended bit are the DirectInput code Windower
    -- gives. 'key_data' and 'key_state' (what the game reads from DirectInput) are only kept empty while the block is on.
    -- Alt comes as another message, and one released elsewhere never comes: the modifiers are checked at each press.
    local MODIFIERS = {{0xA0, 0x2A}, {0xA1, 0x36}, {0xA2, 0x1D}, {0xA3, 0x9D}, {0xA4, 0x38}, {0xA5, 0xB8}}     -- VK, DIK
    local mod_down, is_mod = {}, {}
    for _, m in ipairs(MODIFIERS) do mod_down[m[2]], is_mod[m[2]] = false, true end

    local function key(dik, down)
        if is_mod[dik] then
            if mod_down[dik] == down then return false end
            mod_down[dik] = down
        end
        return fire('keyboard', dik, down, 0, false) == true
    end

    on('key', function(e)
        local lparam = e.lparam
        local dik = bit.band(bit.rshift(lparam, 16), 0x7F)
        if bit.band(bit.rshift(lparam, 24), 1) == 1 then dik = dik + 0x80 end
        if e.wparam == 0x13 then dik = 0xC5 elseif e.wparam == 0x90 then dik = 0x45 end       -- Pause and Num Lock share a scan code
        local down = bit.band(bit.rshift(lparam, 31), 1) == 0
        if dik == 0 then return end
        if down and e.blocked then return end           -- another addon (a text box) has this key
        if down and not is_mod[dik] then
            for _, m in ipairs(MODIFIERS) do key(m[2], user32.GetKeyState(m[1]) < 0) end
        end
        local was = block
        if key(dik, down) or block or was then e.blocked = true end
    end)
    on('key_data', function(e) if block then e.blocked = true end end)
    on('key_state', function(e)
        if not block then return end
        local ok, why = pcall(function() ffi.fill(ffi.cast('uint8_t*', e.data_raw), 256) end)
        if not ok then failed('the keyboard block', why) end
    end)

    local function name_in(raw) return raw:sub(0x85, 0x94):match('^[^%z]*') end
    on('packet_in', function(e)
        if e.injected then return end
        local id, raw = e.id, e.data
        if id == 0x00A then
            items.zoning()
            local name = name_in(raw)
            zone = raw:byte(0x31) + raw:byte(0x32) * 256
            if name ~= '' and name ~= me then
                if me then fire('logout') end
                items.reset()
                items.zoning()
                me = name
                fire('login', name)
            end
            fire('zone change', zone)
        elseif id == 0x00B then
            items.zoning()
            if raw:byte(5) == 1 and me then
                fire('logout')                          -- the name is still there: the window's place is saved under it
                me = nil
                items.reset()
            end
            return
        elseif id == 0x01D then
            if raw:byte(5) == 1 then items.loaded(os.clock()) end
            return
        end
        fire('incoming chunk', id, raw)
    end)

    on('text_in', function(e)
        if e.injected then return end
        in_text = true
        fire('incoming text', e.message, e.message_modified, bit.band(e.mode, 0xFF))
        in_text = false
    end)

    local commands = {}
    for _, c in ipairs(require('core/ident').commands) do commands['/' .. c], commands['//' .. c] = true, true end
    on('command', function(e)
        local args = {}
        for word in e.command:gmatch('%S+') do args[#args + 1] = word end
        local first = table.remove(args, 1)
        if not first or not commands[first:lower()] then return end
        e.blocked = true
        fire('addon command', unpack(args))
    end)

    on('unload', function()
        fire('unload')
        block = false
        sched.clear()
    end)
end

return M
