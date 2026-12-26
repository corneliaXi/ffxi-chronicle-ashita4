--[[
    Chronicle for Ashita v4: a quest, mission and Records of Eminence tracker drawn in the game's own windows.

    The addon is Jintawk's, written for Windower (https://github.com/jintawk/ffxi-chronicle, BSD 3-Clause, see LICENSE).
    This file and ashita/ are the port: they give core/main.lua, the Windower addon, the API it expects.
]]

addon.name    = 'chronicle'
addon.author  = 'Jintawk (Ashita v4 port)'
addon.version = '2.3.5'
addon.desc    = 'Quest, mission and Records of Eminence tracker with walkthroughs.'
addon.link    = 'https://github.com/jintawk/ffxi-chronicle'

local dir = addon.path:gsub('\\', '/')
if dir:sub(-1) ~= '/' then dir = dir .. '/' end
package.path = dir .. '?.lua;' .. package.path

require('ashita/windower').install(dir)
require('core/main')
