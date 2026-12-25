do -- the game's xpcall passes arguments on
	local x = xpcall
	xpcall = function(f, eh, ...) local a, n = { ... }, select("#", ...) return x(function() return f(unpack(a, 1, n)) end, eh) end
end
strmatch = strmatch or string.match
strsub, strlen, strfind, strlower, strupper, strrep, strbyte, strchar, gsub, gmatch, strgsub, format, strformat = string.sub, string.len, string.find, string.lower, string.upper, string.rep, string.byte, string.char, string.gsub, string.gmatch, string.gsub, string.format, string.format
strtrim = strtrim or function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
strsplit = strsplit or function(d, s, n) local t = {} for x in (s .. d):gmatch("(.-)" .. d:gsub("%p", "%%%0")) do t[#t + 1] = x end return unpack(t) end
tinsert, tremove, tconcat, sort = table.insert, table.remove, table.concat, table.sort
wipe = wipe or function(t) for k in pairs(t) do t[k] = nil end return t end
tostringall = tostringall or function(...) local t = { ... } for i = 1, select("#", ...) do t[i] = tostring(t[i]) end return unpack(t) end
abs, floor, ceil, max, min, mod, random = math.abs, math.floor, math.ceil, math.max, math.min, math.fmod, math.random
date, time = os.date, os.time
debugstack = debugstack or function() return "" end
hooksecurefunc = hooksecurefunc or function(t, n, f) end
geterrorhandler = function() return function(e) ERRS = ERRS or {}; ERRS[#ERRS + 1] = tostring(e) end end
seterrorhandler = function() end
GetLocale = GetLocale or function() return "enUS" end
GetCurrentRegion = GetCurrentRegion or function() return 3 end
UnitName = UnitName or function() return "Tester" end
UnitClass = UnitClass or function() return "Mage", "MAGE", 8 end
UnitRace = UnitRace or function() return "Human", "Human" end
UnitFactionGroup = UnitFactionGroup or function() return "Alliance", "Alliance" end
GetRealmName = GetRealmName or function() return "Realm" end
GetCVar = GetCVar or function() return "0" end
SetCVar = SetCVar or function() end
GetBuildInfo = GetBuildInfo or function() return "1.60.1", "71037", "Dec 1 2026", 16001 end
issecretvalue = issecretvalue or function() return false end
IsLoggedIn = function() return LOGGED end

-- anything of the game's we don't model: a value that takes every call and every index
local MAGIC = {}
local mt = {}
mt.__index = function(t, k) return MAGIC end
mt.__call = function() return nil end
mt.__newindex = function() end
mt.__concat = function() return "" end
mt.__tostring = function() return "magic" end
setmetatable(MAGIC, mt)
local function open(name) -- a real table whose unknown fields are functions doing nothing
	local t = rawget(_G, name) or {}
	if type(t) == "table" and not getmetatable(t) then setmetatable(t, { __index = function(s, k) return function() end end }) end
	_G[name] = t
end
for _, n in ipairs({ "ChatFrameUtil", "C_ChatInfo", "ChatFrameEditBoxMixin", "ChatFrameMixin", "C_Club", "C_BattleNet", "C_FriendList", "C_GuildInfo", "C_CVar", "C_ChatBubbles", "C_Texture", "ItemRefTooltip", "FCFDock_mixin", "EditModeManagerFrame", "C_PlayerInfo", "C_Item", "C_Spell", "C_SpellBook", "C_AchievementInfo", "C_VoiceChat", "C_StringUtil", "EventRegistry", "ChatTypeInfo2", "TextToSpeechFrame", "QuickJoinToastButton" }) do open(n) end
C_Timer = C_Timer or { After = function() end }
Constants = { ChatFrameConstants = { MaxChatWindows = 10, MaxRememberedWhisperTargets = 10, MaxChatChannels = 20 } }
NUM_CHAT_WINDOWS, CHAT_FRAME_FADE_TIME = 10, 0.15
CHAT_FRAMES = {}
for i = 1, 10 do
	local f = CreateFrame("Frame", "ChatFrame" .. i, UIParent)
	_G["ChatFrame" .. i .. "EditBox"] = _G["ChatFrame" .. i .. "EditBox"] or CreateFrame("EditBox", "ChatFrame" .. i .. "EditBox", f)
	_G["ChatFrame" .. i .. "Tab"] = _G["ChatFrame" .. i .. "Tab"] or CreateFrame("Button", "ChatFrame" .. i .. "Tab", f)
	CHAT_FRAMES[i] = "ChatFrame" .. i
end
DEFAULT_CHAT_FRAME, SELECTED_CHAT_FRAME = ChatFrame1, ChatFrame1
GetChatWindowInfo = function(i) return "Window " .. i, 14, 0, 0, 0, 1, i < 3, false, i < 3 and i or nil end
GetChannelList = function() return 1, "General", false, 2, "Trade", false end
GetChannelName = function() return 0 end
EnumerateServerChannels = function() return "General", "Trade", "LocalDefense" end
ChatTypeInfo = setmetatable({}, { __index = function(t, k) local v = { r = 1, g = 1, b = 1, sticky = 0 } rawset(t, k, v) return v end })
RAID_CLASS_COLORS = RAID_CLASS_COLORS or { MAGE = { r = 0.25, g = 0.78, b = 0.92, colorStr = "ff3fc7eb" } }
CUSTOM_CLASS_COLORS = nil
FCF_SetWindowName = function() end

UnitNameUnmodified = UnitName
table.wipe = wipe
bit = { band = function(a, b) local r, p = 0, 1 while a > 0 and b > 0 do if a % 2 == 1 and b % 2 == 1 then r = r + p end a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2 end return r end, bor = function(a, b) return a + b end }
EnableAddOn, DisableAddOn = function() end, function() end
Minimap = Minimap or CreateFrame("Frame", "Minimap", UIParent)
StaticPopupDialogs = StaticPopupDialogs or {}

GetCurrentRegionName = GetCurrentRegionName or function() return "EU" end
open("C_UIFileAsset")
C_AddOns = C_AddOns or {}
C_AddOns.EnableAddOn = C_AddOns.EnableAddOn or function() end
C_AddOns.LoadAddOn = C_AddOns.LoadAddOn or function() end
do
	local make = CreateFrame
	CreateFrame = function(...)
		local f = make(...)
		for _, k in ipairs({ "Normal", "Pushed", "Highlight", "Disabled" }) do
			local get = "Get" .. k .. "Texture"
			if not rawget(f, get) then local t; f[get] = function(self) t = t or self:CreateTexture(); return t end end
		end
		return f
	end
end

strlenutf8 = function(s) return #s end
C_UIFileAsset.IsKnownFile = function() return true end

Settings = { RegisterCanvasLayoutCategory = function(f, n) return { ID = n } end, RegisterCanvasLayoutSubcategory = function(c, f, n) return { ID = n } end, RegisterAddOnCategory = function() end, GetCategory = function(n) return { ID = n } end, OpenToCategory = function() end }

IsCombatLog = function() return false end
issecurevariable = function() return true end
GetChatWindowChannels = GetChatWindowChannels or function() end
FCF_SetChatWindowFontSize = FCF_SetChatWindowFontSize or function() end
GetServerTime = GetServerTime or function() end
UnitLevel = UnitLevel or function() end
open("ICON_TAG_RAID_TARGET_STAR1")
open("ChatFrameMenuButton")
IsInGuild = IsInGuild or function() end
