--[[
    Chronicle on Ashita v4: Windower's coroutine.schedule and coroutine.sleep, run from the frame event.

        coroutine.schedule(fn, seconds)     fn runs in a coroutine of its own, that many seconds from now
        coroutine.sleep(seconds)            inside one: the frames go on meanwhile (0: until the next frame)
        sched.pump(now)                     once a frame: runs what is due
]]

local sched = {}

local tasks, mine = {}, setmetatable({}, {__mode = 'k'})
local host_sleep = coroutine.sleep                      -- Ashita's own, for a coroutine that is not ours
sched.on_error = function(why) print(why) end

function coroutine.schedule(fn, delay)
    local co = coroutine.create(function() fn() end)
    mine[co] = true
    tasks[#tasks + 1] = {co = co, at = os.clock() + (delay or 0)}
end

function coroutine.sleep(delay)
    local co = coroutine.running()
    if co and mine[co] then return coroutine.yield(delay or 0) end
    if host_sleep then return host_sleep(delay) end
end

function sched.pump(now)
    if #tasks == 0 then return end
    local due, later = {}, {}
    for _, t in ipairs(tasks) do
        if now >= t.at then due[#due + 1] = t else later[#later + 1] = t end
    end
    tasks = later                                       -- what a task schedules now runs next frame at the earliest
    for _, t in ipairs(due) do
        local ok, delay = coroutine.resume(t.co)
        if not ok then
            sched.on_error(debug.traceback(t.co, tostring(delay)))
        elseif coroutine.status(t.co) ~= 'dead' then
            t.at = now + (tonumber(delay) or 0)
            tasks[#tasks + 1] = t
        end
    end
end

function sched.clear() tasks = {} end
function sched.count() return #tasks end

return sched
