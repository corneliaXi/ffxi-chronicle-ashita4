--[[
    Chronicle on Ashita v4: loads _chronicle.dll without a Lua C API in the process.

    _chronicle.dll takes its lua_* functions from a module named LuaCore.dll. Ashita exports none, so
    libs/LuaCore.dll (ashita/src/luabridge.c) stands in: a value stack that carries arguments and results.
    This file drives it through the FFI and gives back the table require('_chronicle') gives on Windower.

        local native = require('ashita/native')
        native.open(libs_dir [, module]) -> the module's table; throws why it cannot
]]

local ffi = require('ffi')

local native = {}

ffi.cdef[[
typedef struct { double num; const void* p; int32_t type; int32_t len; int32_t pad; } cr_value;
typedef struct { cr_value key, val; } cr_entry;
typedef struct { cr_entry* e; int32_t n, cap; } cr_table;

int   cr_bridge_version(void);
void* cr_new(void);
void  cr_begin(void* L);
void  cr_pushref(void* L, const char* s, int len);
int   cr_call(void* L, void* f, cr_value** out);
void  lua_pushnumber(void* L, double n);
void  lua_pushboolean(void* L, int b);
void  lua_pushnil(void* L);
]]

local T_BOOLEAN, T_NUMBER, T_STRING, T_TABLE, T_FUNCTION = 1, 3, 4, 5, 6

local tables = ffi.typeof('const cr_table*')
local handles = {}              -- the DLLs stay loaded for as long as this Lua state lives

function native.open(dir, module)
    module = module or '_chronicle'
    dir = dir:gsub('/', '\\')
    if dir:sub(-1) ~= '\\' then dir = dir .. '\\' end

    -- the bridge first: _chronicle.dll looks for it by name when it opens
    local bridge = ffi.load(dir .. 'LuaCore.dll')
    if bridge.cr_bridge_version() ~= 1 then error('libs/LuaCore.dll is not the version this Chronicle needs', 0) end
    local dll = ffi.load(dir .. module .. '.dll')
    handles[#handles + 1], handles[#handles + 2] = bridge, dll

    local L = bridge.cr_new()
    if L == nil then error('out of memory', 0) end
    local out = ffi.new('cr_value*[1]')

    local wrap                                  -- a C function -> a Lua function (below)

    local function read(v)
        local t = v.type
        if t == T_NUMBER then return v.num
        elseif t == T_STRING then return ffi.string(v.p, v.len)
        elseif t == T_BOOLEAN then return v.num ~= 0
        elseif t == T_TABLE then
            local c, r = ffi.cast(tables, v.p), {}
            for i = 0, c.n - 1 do
                local e = c.e[i]
                r[read(e.key)] = read(e.val)
            end
            return r
        elseif t == T_FUNCTION then return wrap(ffi.cast('void*', v.p)) end
        return nil
    end

    local function results(n, i)                -- in order, nils kept
        if i >= n then return end
        return read(out[0][i]), results(n, i + 1)
    end

    local function call(f, n, ...)
        bridge.cr_begin(L)
        for i = 1, n do
            local a = select(i, ...)
            local t = type(a)
            if t == 'number' then bridge.lua_pushnumber(L, a)
            elseif t == 'string' then bridge.cr_pushref(L, a, #a)      -- alive: it is one of this call's arguments
            elseif t == 'boolean' then bridge.lua_pushboolean(L, a and 1 or 0)
            elseif t == 'nil' then bridge.lua_pushnil(L)
            else error('_chronicle.dll takes no ' .. t, 0) end
        end
        local got = bridge.cr_call(L, f, out)
        if got < 0 then return nil, 'the Lua bridge ran out of room' end
        return results(got, 0)
    end
    -- never from a compiled trace: the DLL may call into Direct3D, and other addons hook that
    if jit then jit.off(call, true) end

    wrap = function(f)
        return function(...) return call(f, select('#', ...), ...) end
    end

    ffi.cdef('int luaopen_' .. module .. '(void* L);')
    local mod = call(ffi.cast('void*', dll['luaopen_' .. module]), 0)
    if type(mod) ~= 'table' then error(module .. '.dll did not open (it found no LuaCore.dll)', 0) end
    return mod
end

return native
