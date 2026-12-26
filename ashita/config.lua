--[[
    Chronicle on Ashita v4: the part of Windower's config library Chronicle uses, for flat settings.

        config.dir, config.who()        -- set by ashita/windower.lua: the folder, and the character (nil: none)
        config.load(defaults) -> settings (settings:save()); throws when the file does not parse
        config.reload(settings)         -- the same table, now with the present character's settings

    One file per character, <Ashita>/config/addons/chronicle/settings_<name>.lua. A character without one starts from
    the defaults. Only the defaults' keys are read and written.
]]

local fsave = require('core/fsave')

local config = {dir = './', who = function() return nil end}

local known = setmetatable({}, {__mode = 'k'})         -- settings -> its defaults

local function path()
    local who = config.who() or 'global'
    return config.dir .. 'settings_' .. who:lower():gsub('[^%w_%-]', '_') .. '.lua'
end

local function read(p)
    local f = io.open(p, 'rb')
    if not f then return {} end
    local src = f:read('*a') or ''
    f:close()
    local fn, why = loadstring(src, '=settings')
    if not fn then error(why, 0) end
    setfenv(fn, {})
    local t = fn()
    if type(t) ~= 'table' then error('settings: not a table', 0) end
    return t
end

local methods = {}
function methods.save(settings)
    local defaults = known[settings]
    if not defaults then return false end
    local keys = {}
    for k in pairs(defaults) do keys[#keys + 1] = k end
    table.sort(keys)
    local out = {'return {'}
    for _, k in ipairs(keys) do
        local v = settings[k]
        local t = type(v)
        if t == 'string' then out[#out + 1] = ('    %s = %q,'):format(k, v)
        elseif t == 'number' then out[#out + 1] = ('    %s = %.14g,'):format(k, v)
        elseif t == 'boolean' then out[#out + 1] = ('    %s = %s,'):format(k, tostring(v)) end
    end
    out[#out + 1] = '}'
    fsave.mkdir(config.dir)
    return fsave.write(path(), table.concat(out, '\n') .. '\n')
end

local function fill(settings, defaults)
    local got = read(path())                            -- throws before anything changed
    for k, d in pairs(defaults) do
        local v = got[k]
        if type(v) == type(d) then settings[k] = v else settings[k] = d end
    end
end

function config.load(defaults)
    local settings = setmetatable({}, {__index = methods})
    fill(settings, defaults)
    known[settings] = defaults
    return settings
end

function config.reload(settings)
    fill(settings, assert(known[settings], 'not a settings table'))
end

return config
