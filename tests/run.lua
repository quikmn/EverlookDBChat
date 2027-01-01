-- Offline tests for /echat (addon/commands.lua): loads LibStub, EverlookUI and the command file against wowmock.lua
-- with a stand-in for the addon (its modules and AceDB profile), then drives the slash command. The settings pages with
-- the real modules are in tests/settings.lua.
local ROOT = ...
local failures, passes = {}, 0

local function step(name, fn)
	local ok, err = pcall(fn)
	if ok then passes = passes + 1; print("  ok   " .. name)
	else failures[#failures + 1] = name .. ": " .. tostring(err); print("  FAIL " .. name .. "\n         " .. tostring(err)) end
end
local function check(cond, msg) if not cond then error(msg, 2) end end
local function eq(a, b, what) if a ~= b then error((what or "value") .. ": expected " .. tostring(b) .. ", got " .. tostring(a), 2) end end
local function logHas(s)
	for _, l in ipairs(MOCK.log) do if l:find(s, 1, true) then return true end end
	return false
end
local function lastLog() return MOCK.log[#MOCK.log] or "" end

-- The addon, as far as the commands see it.
local calls = {}
local function module(name, on)
	local m = { moduleName = name, enabled = on, db = { profile = { on = on } } }
	function m:IsEnabled() return self.enabled end
	function m:Enable() self.enabled = true end
	function m:Disable() self.enabled = false end
	function m:GetDescription() return name .. " module" end
	return m
end
local modules = {
	Timestamps = module("Timestamps", true),
	Search = module("Search", true),
	Clear = module("Clear", false),
	CopyChat = module("CopyChat", true),
	Calm = module("Calm", true),
	Alias = module("Alias", true),
	Placement = module("Placement", true),
}
-- placement mode with the real lock state (addon/placement.lua, loaded below)
function modules.Placement:IsUnlocked() return self.state ~= nil and not self.state:IsLocked() end
function modules.Placement:SetUnlocked(on) self.state:SetLocked(not on) end
function modules.Search:Find(word, all) calls[#calls + 1] = "find " .. word .. (all and " all" or "") end
function modules.CopyChat:DoCopyChat(f) calls[#calls + 1] = "copy " .. tostring(f and f:GetName()) end
function modules.Calm:ToggleFocus() calls[#calls + 1] = "focus" end
function modules.Alias:listAliases(q) calls[#calls + 1] = "aliases " .. tostring(q) end

local private = {
	EnableTasks = {},
	db = {
		profile = { modules = {} },
		realm = { PlayerNameBlackList = { you = true } },
	},
}
function private.db:ResetProfile() calls[#calls + 1] = "resetprofile" end
private.Addon = {
	IterateModules = function() return pairs(modules) end,
	GetModule = function(_, name) return modules[name] end,
}
function private:GetModule(name) local m = modules[name]; return m and m:IsEnabled() and m or nil end
function private:GetLocalizer() return setmetatable({}, { __index = function(_, k) return k end }) end

strmatch = strmatch or string.match -- Ace's LibStub uses it
local cleared = {}
for i = 1, 10 do
	local f = CreateFrame("Frame", "ChatFrame" .. i)
	f.Clear = function() cleared[i] = true end
end
NUM_CHAT_WINDOWS = 10
SELECTED_CHAT_FRAME = ChatFrame3

local function load(path, ...)
	local f = assert(io.open(ROOT .. "/" .. path, "rb"))
	local src = f:read("*a"):gsub("^\239\187\191", "") -- some files start with a byte order mark, which the game skips
	f:close()
	local chunk, err = loadstring(src, "@" .. path)
	if not chunk then error("syntax: " .. err) end
	return chunk(...)
end

step("load LibStub, EverlookUI and addon/commands.lua", function()
	load("Libs/LibStub/LibStub.lua")
	load("Libs/EverlookUI/EverlookUI.lua")
	load("addon/placement.lua", "EverlookDBChat", private)
	modules.Placement.state = private.Placement.NewState({}, {})
	load("addon/options.lua", "EverlookDBChat", private)
	private.EnableTasks[#private.EnableTasks] = nil -- the names of the game's chat windows
	load("addon/commands.lua", "EverlookDBChat", private)
	for _, task in ipairs(private.EnableTasks) do task(private) end
	check(private.app, "app made")
	eq(SLASH_EDBCHAT1, "/echat", "main command")
	eq(SLASH_EDBCHAT2, "/edbchat", "old name kept")
end)

step("profile import on client build 71037 (GetRealmName \"\"): set for AceDB's own character key, not \"Name - \"", function()
	local p = {}
	load("addon/profileAPI.lua", "EverlookDBChat", p)
	local realName, realEnc = GetRealmName, C_EncodingUtil
	GetRealmName = function() return "" end
	C_EncodingUtil = { DecodeBase64 = function(s) return s end,
		DeserializeCBOR = function() return { profile = { a = 1 }, namespaces = {} } end }
	p.db = { keys = { char = "Mira Teststone" }, sv = { profiles = {}, profileKeys = {}, namespaces = {} } }
	p:ImportProfile("x", "Imported")
	eq(p.db.sv.profileKeys["Mira Teststone"], "Imported", "this character's profile")
	eq(next(p.db.sv.profileKeys), "Mira Teststone", "a second, nameless key")
	GetRealmName, C_EncodingUtil = realName, realEnc
end)

local function slash(msg) SlashCmdList.EDBCHAT(msg) end

step("/echat and /edbchat open the window", function()
	local app = private.app
	slash("")
	check(app:IsShown(), "bare /echat opens the window")
	slash("")
	check(not app:IsShown(), "and closes it")
	slash("options")
	check(app:IsShown(), "/echat options opens it")
	slash("options")
	check(app:IsShown(), "options never closes it")
	app:Close()
end)

step("/echat help lists find, clear, copy, focus and blacklist", function()
	MOCK.log = {}
	slash("help")
	for _, want in ipairs({ "/echat find <words>", "/echat clear [all]", "/echat copy", "/echat focus", "/echat blacklist <word>",
		"/echat unblacklist <word>", "/echat aliases", "/echat reset", "/echat get [setting]" }) do
		check(logHas(want), "help lists " .. want)
	end
	check(not logHas("debugmsg"), "debugmsg is hidden")
	local searchLines = 0
	for _, l in ipairs(MOCK.log) do if l:find("search <words>", 1, true) then searchLines = searchLines + 1 end end
	eq(searchLines, 1, "help offers /echat search <words> once")
	check(logHas("Also works as /edbchat"), "names the old command")
	check(MOCK.log[1]:find("EverlookDB Chat|r: ", 1, true), "prefix: " .. MOCK.log[1])
end)

step("modules are on/off settings: /echat timestamps off, off timestamps, get", function()
	slash("timestamps off")
	check(not modules.Timestamps.enabled and not modules.Timestamps.db.profile.on, "disabled")
	eq(private.db.profile.modules.Timestamps, 2, "Module control value off")
	slash("on timestamps")
	check(modules.Timestamps.enabled, "enabled")
	eq(private.db.profile.modules.Timestamps, 3, "Module control value on")
	MOCK.log = {}
	slash("get")
	check(logHas("timestamps") and logHas("copychat"), "get lists the modules")
	MOCK.log = {}
	slash("clear on")
	check(modules.Clear.enabled, "/echat clear on switches the Clear module")
	slash("clear off")
	check(not modules.Clear.enabled, "/echat clear off")
	slash("search off")
	check(not modules.Search.enabled, "/echat search off")
	slash("search on")
	check(modules.Search.enabled, "/echat search on")
end)

step("/echat search <words> searches in the window; search off still switches the module", function()
	local app = private.app
	slash("search calm")
	check(app:IsShown() and app.searching, "window open, searching")
	app:Close()
	slash("search off")
	check(not modules.Search.enabled, "/echat search off")
	slash("search on")
	check(modules.Search.enabled, "/echat search on")
end)

step("find, clear, copy, focus, aliases, blacklist under /echat", function()
	calls = {}
	slash("find dragon")
	eq(calls[1], "find dragon all", "find")
	slash("copy")
	eq(calls[2], "copy ChatFrame3", "copy the selected window")
	slash("focus")
	eq(calls[3], "focus", "focus")
	slash("aliases")
	eq(calls[4], "aliases nil", "aliases")
	slash("clear")
	check(cleared[3] and not cleared[1], "clear: the selected window only")
	slash("clear all")
	check(cleared[1] and cleared[10], "clear all")
	slash("blacklist Bob")
	check(private.db.realm.PlayerNameBlackList.bob, "blacklisted")
	slash("unblacklist bob")
	check(not private.db.realm.PlayerNameBlackList.bob, "unblacklisted")
	-- a command whose module is off says so and how to turn it on
	modules.Calm.enabled = false
	calls, MOCK.log = {}, {}
	slash("focus")
	check(#calls == 0, "nothing run")
	check(logHas("/echat calm on"), "says how to turn it on: " .. lastLog())
	modules.Calm.enabled = true
end)

step("/echat reset asks first", function()
	calls, MOCK.log = {}, {}
	slash("reset")
	eq(#calls, 0, "asked first")
	check(logHas("again within 10 s"), "says how")
	slash("reset")
	eq(calls[1], "resetprofile", "then resets the profile")
end)

step("/echat fnd x suggests find; status", function()
	MOCK.log = {}
	slash("fnd x")
	check(logHas("Did you mean /echat find x?"), "suggestion: " .. lastLog())
	MOCK.log = {}
	slash("status")
	check(logHas("6 of 7 modules on"), "status: " .. table.concat(MOCK.log, " / "))
	check(logHas("/chatfocus"), "names the standalone commands")
end)

------------------------------------------------------------------------
-- Chat placement (addon/placement.lua): edit box anchors, the Bottom-left preset, snapping, lock state
------------------------------------------------------------------------
local P = private.Placement

local function near(a, b, what) if math.abs(a - b) > 0.01 then error((what or "value") .. ": expected " .. tostring(b) .. ", got " .. tostring(a), 2) end end
local function rectEq(r, l, b, w, h, what)
	near(r.l, l, what .. " left"); near(r.b, b, what .. " bottom"); near(r.w, w, what .. " width"); near(r.h, h, what .. " height")
end
local SCREEN = { w = 1365.33, h = 768 } -- 1920x1080, pixel-perfect UI scale
local CHAT = { l = 8, b = 40, w = 430, h = 180 }
local CFG = { height = 22 }

step("edit box below the chat, same width; above when the chat is on the bottom edge", function()
	local r, side, lift = P.EditBoxRect("BELOW", CHAT, SCREEN, CFG)
	rectEq(r, 8, 16, 430, 22, "below"); eq(side, "below", "side"); eq(lift, 0, "no lift")
	check(r.b + r.h <= CHAT.b, "never overlaps the chat")
	local flush = { l = 0, b = 0, w = 658, h = 193 } -- the owner's Edit Mode placement
	r, side = P.EditBoxRect("BELOW", flush, SCREEN, CFG)
	eq(side, "above", "no room below")
	near(r.b, 193 + P.TAB_HEIGHT + P.GAP, "above the tabs")
	check(r.b >= flush.b + flush.h, "never overlaps the chat")
	r, side = P.EditBoxRect("BELOW", { l = 0, b = 24, w = 400, h = 100 }, SCREEN, CFG)
	eq(side, "below", "exactly fits"); near(r.b, 0, "on the bottom edge")
end)

step("edit box above, inside and free", function()
	local r, side = P.EditBoxRect("ABOVE", CHAT, SCREEN, CFG)
	rectEq(r, 8, 40 + 180 + P.TAB_HEIGHT + P.GAP, 430, 22, "above"); eq(side, "above", "side")
	r, side = P.EditBoxRect("ABOVE", { l = 8, b = 560, w = 430, h = 190 }, SCREEN, CFG)
	eq(side, "below", "no room above"); near(r.b, 560 - 2 - 22, "below instead")
	local lift
	r, side, lift = P.EditBoxRect("INSIDE", CHAT, SCREEN, CFG)
	rectEq(r, 8, 40, 430, 22, "inside"); eq(side, "inside", "side"); eq(lift, 22 + P.GAP, "lines move up by the box")
	r, side = P.EditBoxRect("FREE", CHAT, SCREEN, { height = 22, free = { l = 500, top = 300, w = 300 } })
	rectEq(r, 500, 278, 300, 22, "free"); eq(side, "free", "side")
	r = P.EditBoxRect("FREE", CHAT, SCREEN, { height = 22, free = { l = 1300, top = 5, w = 300 } })
	rectEq(r, SCREEN.w - 300, 0, 300, 22, "free, kept on screen")
	r = P.EditBoxRect("FREE", CHAT, SCREEN, CFG)
	rectEq(r, 8, 16, 430, 22, "free without a saved place starts below")
end)

step("edit box always fully on screen; old Prat values", function()
	local r = P.EditBoxRect("BELOW", { l = -50, b = 100, w = 400, h = 100 }, SCREEN, CFG)
	near(r.l, 0, "pulled in from the left")
	r = P.EditBoxRect("BELOW", { l = 1200, b = 100, w = 400, h = 100 }, SCREEN, CFG)
	near(r.l + r.w, SCREEN.w, "pulled in from the right")
	eq(P.NormalizeMode("BOTTOM"), "BELOW", "BOTTOM"); eq(P.NormalizeMode("TOP"), "ABOVE", "TOP")
	eq(P.NormalizeMode("LOCK"), "FREE", "LOCK"); eq(P.NormalizeMode(nil), "BELOW", "default")
	eq(P.NormalizeMode("INSIDE"), "INSIDE", "INSIDE")
	local x, y = P.Offset({ l = 8, b = 16 }, CHAT)
	eq(x, 0, "offset x"); eq(y, -24, "offset y")
end)

step("Bottom-left preset on a few screens: flush left, box below inside the screen", function()
	for _, s in ipairs({ { w = 1365.33, h = 768 }, { w = 1024, h = 768 }, { w = 1834.67, h = 768 }, { w = 1280, h = 720 }, { w = 800, h = 600 } }) do
		local name = s.w .. "x" .. s.h
		local r = P.Preset(s, 22, 8)
		eq(r.l, 8, name .. " left margin")
		eq(r.b, 8 + 22 + P.GAP, name .. " room for the box")
		check(r.w >= 340 and r.w <= 520, name .. " width " .. r.w)
		check(r.h >= 120 and r.h <= 220, name .. " height " .. r.h)
		check(r.b + r.h + P.TAB_HEIGHT <= s.h, name .. " fits")
		local eb, side = P.EditBoxRect("BELOW", r, s, CFG)
		eq(side, "below", name .. " box below")
		near(eb.b, 8, name .. " box on the margin")
	end
	rectEq(P.Preset(SCREEN, 22, 8), 8, 32, 437, 184, "1920x1080")
end)

step("drag snaps to the edges and keeps room for the box; resize keeps the opposite corner", function()
	local snap = { margin = 8, reserve = P.ReserveBelow("BELOW", 22), dist = 12 }
	local r = P.Drag(CHAT, -5, -15, SCREEN, snap) -- to l=3, b=25: near the margin and the reserve line
	rectEq(r, 8, 32, 430, 180, "snapped")
	r = P.Drag(CHAT, -100, -100, SCREEN, nil)
	rectEq(r, 0, 0, 430, 180, "no snap: kept on screen")
	r = P.Drag(CHAT, 925, 0, SCREEN, snap) -- right edge at 1363, within 12 of 1357
	near(r.l + r.w, SCREEN.w - 8, "snapped right")
	eq(P.ReserveBelow("INSIDE", 22), 0, "no reserve inside")
	r = P.Resize(CHAT, "TOPRIGHT", 50, 20, SCREEN, nil)
	rectEq(r, 8, 40, 480, 200, "top-right")
	r = P.Resize(CHAT, "BOTTOMLEFT", 30, -10, SCREEN, nil)
	rectEq(r, 38, 30, 400, 190, "bottom-left")
	r = P.Resize(CHAT, "TOPLEFT", 1000, -1000, SCREEN, nil)
	eq(r.w, P.MIN_W, "min width"); eq(r.h, P.MIN_H, "min height"); eq(r.l + r.w, 438, "right edge stays")
end)

step("lock state: unlock shows, lock saves only a moved chat, release hands it back", function()
	local db, shown, moved = {}, false, nil
	local st = P.NewState(db, {
		show = function() shown = true end,
		hide = function() shown = false end,
		read = function() return moved end,
	})
	check(st:IsLocked(), "starts locked")
	eq(st:Wanted(), nil, "Edit Mode keeps the chat at first")
	check(st:Unlock() and shown and not st:IsLocked(), "unlocked")
	check(not st:Unlock(), "unlock twice does nothing")
	check(st:Lock() and not shown, "locked")
	check(not db.managed, "nothing moved: Edit Mode still has it")
	st:Unlock()
	moved = { l = 8.4, b = 31.6, w = 437, h = 184 }
	eq(st:Toggle(), true, "toggle locks")
	check(db.managed, "placed")
	rectEq(st:Wanted(), 8, 32, 437, 184, "saved, rounded")
	check(not st:Lock(), "lock twice does nothing")
	st:Release()
	eq(st:Wanted(), nil, "back to Edit Mode")
	check(P.Same({ l = 1, b = 1, w = 2, h = 2 }, { l = 1.5, b = 1, w = 2, h = 2 }), "same within a pixel")
end)

step("/echat move, unlock and lock drive placement mode", function()
	local m = modules.Placement
	slash("unlock")
	check(m:IsUnlocked(), "unlocked")
	slash("lock")
	check(not m:IsUnlocked(), "locked")
	slash("move")
	check(m:IsUnlocked(), "move flips it on")
	slash("move")
	check(not m:IsUnlocked(), "and off")
	MOCK.log = {}
	slash("help")
	check(logHas("unlock") and logHas("move the chat and see where the chat box goes"), "help lists unlock and lock")
	m.enabled = false
	MOCK.log = {}
	slash("unlock")
	check(not m:IsUnlocked() and logHas("/echat placement on"), "module off says how: " .. lastLog())
	m.enabled = true
end)

step("the page in the EverlookDB window: status, rows and clicks", function()
	local page = LibStub("EverlookUI-1").homePages.EverlookDBChat
	check(page, "registered")
	local on, total = 0, 0
	for _, m in pairs(modules) do total = total + 1; if m.db.profile.on then on = on + 1 end end
	eq(page.status(), on .. " of " .. total .. " modules on", "status")
	local labels = {}
	for i, r in ipairs(page.rows) do labels[i] = r.label end
	eq(table.concat(labels, "|"), "Look|Messages|Tools|Profiles|Move the chat|Chat lines", "rows")
	eq(page.primary, nil, "no gold button")
	-- the pages are tabs of the home, with how many modules are on in each
	eq(page.rows[1].app, private.app, "Look is a page of the app")
	eq(page.rows[1].section, "look", "its page")
	local n1, n2 = private.GroupCounts("tools")
	eq(page.rows[3].value(), n1 .. " / " .. n2, "Tools: modules on")
	eq(page.rows[4].value(), nil, "Profiles: no count")
	page.rows[3].onClick()
	check(private.app:IsShown() and private.app.current == "tools", "a click opens the page")
	private.app:Close()
	-- Move the chat flips placement mode
	local m = modules.Placement
	m.enabled = true
	if m:IsUnlocked() then m:SetUnlocked(false) end
	page.rows[5].onClick()
	check(m:IsUnlocked() and page.rows[5].value() == "Unlocked", "move: unlocked")
	page.rows[5].onClick()
	check(not m:IsUnlocked() and page.rows[5].value() == nil, "move: locked again")
	-- Chat lines opens on the selected window
	local n = #calls
	page.rows[6].onClick()
	eq(calls[n + 1], "copy ChatFrame3", "copy")
	page.open()
	check(private.app:IsShown(), "Open opens the window")
	private.app:Close()
end)

------------------------------------------------------------------------
-- No way to get stuck: placement mode can be cancelled, the search box gives the scroll position back
------------------------------------------------------------------------
step("placement: Cancel leaves the mode and saves nothing", function()
	local db = { managed = true, rect = { l = 10, b = 20, w = 400, h = 150 } }
	local moved, shown, restored
	local st = P.NewState(db, {
		show = function() shown = true end,
		hide = function() shown = false end,
		read = function() return moved end,
		snapshot = function() return { tag = "before" } end,
		restore = function(kept) restored = kept end,
	})
	check(not st:Cancel(), "cancel while locked does nothing")
	st:Unlock()
	moved = { l = 300, b = 300, w = 500, h = 200 }
	db.rect.l = 999 -- even a write to the saved rectangle is undone
	check(st:Cancel(), "cancelled")
	check(st:IsLocked() and shown == false, "locked, overlay gone")
	rectEq(db.rect, 10, 20, 400, 150, "the saved placement is what it was")
	check(db.managed == true, "still placed here")
	eq(restored and restored.tag, "before", "the hooks put the chat back")
	-- Edit Mode had the chat: cancelling does not take it over
	local db2 = {}
	local st2 = P.NewState(db2, { read = function() return { l = 1, b = 2, w = 300, h = 100 } end })
	st2:Unlock()
	st2:Cancel()
	check(not db2.managed and db2.rect == nil, "Edit Mode still has it")
	-- and Lock after a cancel keeps working as before
	st2:Unlock()
	st2:Lock()
	check(db2.managed, "lock still saves")
end)

-- A real module file, with a stand-in for the addon object it registers with.
local function loadModule(path, extra)
	local made
	local addon = {
		Frames = {}, HookedFrames = {}, Events = {}, CLR = { Colorize = function(_, _, t) return t end },
		Placement = private.Placement,
		ChatUI = { IsMouseOverChat = function() return false end },
		RegisterChatEvent = function() end, UnregisterAllChatEvents = function() end,
		Addon = { GetModule = function() return extra and extra.editbox or nil end },
		app = { Print = function() end },
	}
	function addon:AddModuleToLoad(fn) self.loader = fn end
	function addon:NewModule(name)
		made = { name = name, moduleName = name, enabled = true, db = {},
			PL = setmetatable({}, { __index = function(_, k) return k end }) }
		function made:IsEnabled() return self.enabled end
		function made:IsHooked() return true end
		function made:SecureHook() end
		function made:SecureHookScript() end
		function made:UnhookAll() end
		return made
	end
	function addon:SetModuleDefaults(_, d) made.db.profile = d.profile end
	function addon:SetModuleOptions() end
	function addon:SetModuleInit(_, fn) made.init = fn end
	if extra and extra.setup then extra.setup(addon) end
	EverlookDBChat = addon -- stays: the module's functions look it up when they run
	load(path)
	addon.loader()
	if made.init then made.init(made) end
	return made
end

step("search box: Escape puts the chat back where it was scrolled to", function()
	SlashCmdList = SlashCmdList or {}
	local m = loadModule("modules/Search.lua")
	local cf = CreateFrame("Frame", "ChatFrame77")
	local at = 12
	function cf:GetScrollOffset() return at end
	function cf:SetScrollOffset(n) at = n end
	function cf:ScrollToBottom() at = 0 end
	function cf:GetNumMessages() return 0 end
	m.searchBoxes.ChatFrame77 = m:CreateSearchBox(cf)
	local box = m.searchBoxes.ChatFrame77
	m:OpenSearch(cf)
	check(box:IsShown(), "open")
	at = 40 -- jumping between matches scrolls the chat
	m:OpenSearch(cf) -- Ctrl+F again while open: the place to go back to stays
	box:GetScript("OnEscapePressed")(box)
	check(not box:IsShown(), "Escape closes it")
	eq(at, 12, "back where it was")
	at = 0
	m:OpenSearch(cf)
	at = 25
	box:GetScript("OnEscapePressed")(box)
	eq(at, 0, "was at the bottom: back at the bottom")
end)

step("Move the chat: Lock keeps, Cancel puts the chat and a free chat box back", function()
	local eb = { db = { profile = { editX = 5, editY = 6, editW = 7 } }, attached = 0 }
	function eb:IsEnabled() return true end
	function eb:GetConfig() return { mode = "FREE", height = 22, tabHeight = 24 } end
	function eb:SetAttach() self.attached = self.attached + 1 end
	function eb:SetFree(l, top, w) local p = self.db.profile; p.editX, p.editY, p.editW = l, top, w end
	local cf = ChatFrame1
	local rect = { l = 30, b = 40, w = 420, h = 160 }
	function cf:GetLeft() return rect.l end
	function cf:GetBottom() return rect.b end
	function cf:GetWidth() return rect.w end
	function cf:GetHeight() return rect.h end
	function cf:GetEffectiveScale() return 1 end
	-- Edit Mode's own versions on its frames: they write to EditModeManagerFrame, so the addon must not call them
	local editModeCalls = 0
	function cf:ClearAllPoints() editModeCalls = editModeCalls + 1 end
	function cf:SetPoint() editModeCalls = editModeCalls + 1 end
	function cf:ClearAllPointsBase() end
	function cf:SetPointBase(_, _, _, l, b) rect.l, rect.b = l, b end
	function cf:SetSize(w, h) rect.w, rect.h = w, h end
	function UIParent:GetEffectiveScale() return 1 end
	function UIParent:GetWidth() return 1920 end
	function UIParent:GetHeight() return 1080 end
	local m = loadModule("modules/Placement.lua", { editbox = eb })
	m:SetUnlocked(true)
	check(m:IsUnlocked(), "unlocked")
	local o = EverlookDBChatPlacementOverlay
	check(o and o:IsShown(), "overlay up")
	-- the way out is the shared mode panel: Lock keeps, Escape cancels
	local p = EverlookDBChatMovePanel
	check(p and p:IsShown() and o.panel == p, "the mode panel is up")
	eq(p.button:GetText(), "lock", "the panel's one button")
	eq(p.hint:GetText(), "panel_hint", "the hint (Esc: cancel)")
	check(not o.bar.lock and not o.bar.cancel and o.bar.preset and o.bar.snap, "the tools keep Bottom-left and Snap only")
	check(not o:GetScript("OnKeyDown"), "the overlay takes no keys itself")
	-- Bottom-left moves the chat; a dragged free chat box is written at once
	m:BottomLeft()
	check(rect.l ~= 30, "moved by the preset")
	eb:SetFree(100, 200, 300)
	p:GetScript("OnKeyDown")(p, "W")
	check(m:IsUnlocked() and p:IsShown(), "a movement key ended the mode")
	p:GetScript("OnKeyDown")(p, "ESCAPE")
	check(not m:IsUnlocked() and not o:IsShown() and not p:IsShown(), "Escape leaves the mode")
	eq(rect.l .. "," .. rect.b .. "," .. rect.w .. "," .. rect.h, "30,40,420,160", "chat back where it was")
	eq(eb.db.profile.editX .. "," .. eb.db.profile.editY .. "," .. eb.db.profile.editW, "5,6,7", "chat box back where it was")
	check(not m.db.profile.managed and m.db.profile.rect == nil, "nothing saved")
	-- unlock and cancel without touching anything: nothing changes
	m:SetUnlocked(true)
	m:CancelMove()
	check(not m.db.profile.managed and not p:IsShown(), "still Edit Mode's")
	-- Lock on the panel keeps the new place
	m:SetUnlocked(true)
	m:BottomLeft()
	local kept = rect.l
	p.button:GetScript("OnClick")(p.button, "LeftButton")
	check(not m:IsUnlocked() and not p:IsShown() and not o:IsShown(), "Lock leaves the mode")
	check(m.db.profile.managed and m.db.profile.rect.l == kept and rect.l == kept, "Lock keeps the new place")
	-- right-click on the chat keeps too
	m:SetUnlocked(true)
	o:GetScript("OnMouseUp")(o, "RightButton")
	check(not m:IsUnlocked() and not p:IsShown() and m.db.profile.rect.l == kept, "right-click locks and keeps")
	-- Escape after a lock: back to the place locked before, not to Edit Mode's
	m:SetUnlocked(true)
	rect.l = 500; m.moved = true
	p:GetScript("OnKeyDown")(p, "ESCAPE")
	check(rect.l == kept and m.db.profile.rect.l == kept and m.db.profile.managed, "Escape puts back the place locked before")
	-- /echat lock (or the settings) while the panel is up closes it without a second callback
	m:SetUnlocked(true)
	m:SetUnlocked(false)
	check(not p:IsShown() and not o:IsShown(), "locking from elsewhere closes the panel")
	eq(editModeCalls, 0, "calls of Edit Mode's SetPoint and ClearAllPoints")
end)

step("sticky channels: only a value that differs is written into Blizzard's table", function()
	local writes = {}
	local function info(name, sticky)
		return setmetatable({}, { __index = { sticky = sticky }, __newindex = function(_, k, v) writes[#writes + 1] = name .. "." .. k .. "=" .. tostring(v) end })
	end
	ChatTypeInfo = { SAY = info("SAY", 1), PARTY = info("PARTY", 1), YELL = info("YELL", 0) }
	local m = loadModule("modules/ChannelSticky.lua")
	m:Stickum("SAY", true)
	m:Stickum("PARTY", true)
	eq(#writes, 0, "already sticky: writes")
	m:Stickum("YELL", true)
	m:Stickum("SAY", false)
	eq(table.concat(writes, " "), "YELL.sticky=1 SAY.sticky=0", "the ones that change")
	ChatTypeInfo = nil
end)

step("hover tooltips: a battle pet link is left out where the game's tooltip has no Owned line", function()
	GameTooltip.SetOwner = GameTooltip.SetOwner or function() end
	BattlePetTooltip = { Hide = function() end }
	local shown = 0
	BattlePetToolTip_ShowLink = function() BattlePetTooltip.Owned:SetText(""); shown = shown + 1 end
	local m = loadModule("modules/HoverTips.lua")
	m:OnHyperlinkEnter(ChatFrame1, "battlepet:1:1:1:1:1:1", "[Cat]")
	eq(shown, 0, "not opened")
	m:OnHyperlinkLeave()
	BattlePetTooltip.Owned = { SetText = function() end }
	m:OnHyperlinkEnter(ChatFrame1, "battlepet:1:1:1:1:1:1", "[Cat]")
	eq(shown, 1, "opened where it has one")
	m:OnHyperlinkLeave()
	BattlePetTooltip, BattlePetToolTip_ShowLink = nil, nil
end)

step("chat frames keep Blizzard's gamepad methods with mouse and keyboard", function()
	LibStub:NewLibrary("AceAddon-3.0", 1).NewAddon = function()
		return setmetatable({}, { __index = function() return function() end end })
	end
	local p = {}
	load("addon/addon.lua", "EverlookDBChat", p)
	local cf = { GetName = function() return "ChatFrame1" end }
	local blizzard = function() end
	for _, k in ipairs({ "SetGamepadFocus", "ClearGamepadFocus", "HasGamepadFocus", "IsGamepadMenuOpen" }) do cf[k] = blizzard end
	p.HookedFrames = { ChatFrame1 = cf }
	local gamepad = false
	InputUtil = { IsGamepadUIEnabled = function() return gamepad end }
	p.Addon:ReplaceGamepadMethods()
	for _, k in ipairs({ "SetGamepadFocus", "ClearGamepadFocus", "HasGamepadFocus", "IsGamepadMenuOpen" }) do
		eq(cf[k], blizzard, k)
	end
	gamepad = true -- INPUT_DEVICE_INTERFACE_TRANSITION
	p.Addon:ReplaceGamepadMethods()
	check(cf.IsGamepadMenuOpen ~= blizzard and cf:IsGamepadMenuOpen() == false, "replaced with the gamepad interface")
	InputUtil = nil
end)

step("chat substitutions: a value the game hides leaves its code as typed, the rest of the line still goes", function()
	local secret = {}
	setmetatable(secret, { __div = function() error("attempt to perform arithmetic on a secret number value") end,
		__sub = function() error("attempt to perform arithmetic on a secret number value") end })
	local saved = {}
	local function set(name, v) saved[#saved + 1] = { name, _G[name] }; _G[name] = v end
	set("issecretvalue", function(v) return v == secret end)
	set("ChatEdit_GetActiveWindow", function() end)
	set("ICON_TAG_RAID_TARGET_STAR1", "rt1")
	set("UnitExists", function() return true end)
	set("UnitHealth", function() return secret end)
	set("UnitHealthMax", function() return 100 end)
	local level = 60
	set("UnitLevel", function() return level end)
	set("UnitName", function() return "Hogger" end)
	set("GetUnitName", function() return "Isa" end)
	set("GetGuildInfo", function() return "The Guild" end)
	set("IsInGuild", function() return nil end) -- you are in no guild; the target is
	set("C_Map", { GetBestMapForUnit = function() return 1 end, GetPlayerMapPosition = function() return nil end })
	set("GetRealZoneText", function() return "Elwynn Forest" end)
	local p = {}
	load("services/patterns.lua", "EverlookDBChat", p)
	local sub
	local m = loadModule("modules/Substitutions.lua", { setup = function(addon)
		function addon:SetModulePatterns(_, list) sub = list end
		addon.GetModulePatterns = function() return sub end
		addon.RegisterMatch = p.RegisterMatch
	end })
	for _, v in pairs(sub) do if v then p:RegisterPattern(v, "Substitutions") end end
	local function say(text)
		local msg = { MESSAGE = text }
		msg.MESSAGE = p:MatchPatterns(msg, "OUTBOUND")
		return (p:ReplaceMatches(msg, "OUTBOUND"))
	end
	eq(say("%pn: %tn in %zon"), "Isa: Hogger in Elwynn Forest", "names")
	eq(say("%tn is level %tl"), "Hogger is level 60", "a number")
	level = -1
	eq(say("%tn is level %tl"), "Hogger is level ??", "a level the game does not show")
	eq(say("%tn of %tg"), "Hogger of The Guild", "the target's guild, not yours")
	eq(say("me %hc, %hp, %hd; %tn %thp"), "me %hc, %hp, %hd; Hogger %thp", "hidden health")
	eq(say("at %pos, %tn"), "at %pos, Hogger", "no map position in a dungeon")
	eq(m:GetSubstDescription({ "PlayerPercentHP" }), "current-prompt", "the settings page draws")
	for i = #saved, 1, -1 do _G[saved[i][1]] = saved[i][2] end
end)

step("an alias for a chat command sends through the game's current chat box function", function()
	local saved = {}
	local function set(name, v) saved[#saved + 1] = { name, _G[name] }; _G[name] = v end
	local sent
	local box = { languageID = 7 }
	function box:ProcessChatType(msg, command) self.text, self.type = msg, command; return true end
	function box:GetChatType() return self.type end
	function box:GetText() return self.text end
	set("strlen", string.len); set("strsub", string.sub); set("strfind", string.find)
	set("ChatEdit_ParseText", function() end)
	set("ChatEdit_ChooseBoxForSend", nil) -- not in this client's chat code
	set("ChatFrameUtil", { ChooseBoxForSend = function() return box end, SubstituteChatMessageBeforeSend = function(t) return t end })
	set("hash_ChatTypeInfoList", { ["/G"] = "GUILD" })
	set("C_ChatInfo", { InChatMessagingLockdown = function() return false end,
		SendChatMessage = function(text, chatType, language) sent = table.concat({ text, chatType, language }, "|") end })
	local m = loadModule("modules/Alias.lua", { setup = function(addon)
		function addon:ReplaceMatches(text) return text end
		addon.Addon.ProcessUserEnteredChat = function() end
	end })
	m.Aliases = { gg = "g gratz" }
	m:ExecuteAlias("gg", "Isa")
	eq(sent, "gratz Isa|GUILD|7", "sent")
	for i = #saved, 1, -1 do _G[saved[i][1]] = saved[i][2] end
end)

-- The scroll bar and the search button run a script every frame: one wrong call there is an error per frame.
step("scroll bar and search button: their OnUpdate runs with the mouse over the chat and away from it", function()
	local cf = CreateFrame("ScrollingMessageFrame", "ChatFrame78")
	local over, max = false, 40
	function cf:IsMouseOver() return over end
	function cf:GetNumVisibleLines() return 10 end
	function cf:GetScrollOffset() return 5 end
	function cf:GetMaxScrollRange() return max end
	local bar = loadModule("modules/Buttons.lua"):CreateScrollBar(cf)
	local button = loadModule("modules/Search.lua"):CreateSearchButton(cf)
	for _, f in ipairs({ bar, bar.bottom, button }) do function f:IsMouseOver() return false end end
	local function tick()
		bar:GetScript("OnUpdate")(bar, 1)
		button:GetScript("OnUpdate")(button, 1)
	end
	tick()
	eq(bar:GetAlpha(), 0.35, "scroll bar, mouse away")
	eq(button:GetAlpha(), 0, "search button, mouse away")
	check(bar.bottom:IsShown(), "scrolled up: jump to newest shows")
	eq(bar:GetValue(), 35, "the thumb follows the chat")
	over = true
	tick()
	eq(bar:GetAlpha(), 1, "scroll bar, mouse over the chat")
	eq(button:GetAlpha(), 1, "search button, mouse over the chat")
	max = 0
	tick()
	check(bar:GetAlpha() == 0 and not bar.bottom:IsShown(), "nothing to scroll")
end)

-- Chat lines (services/chatlines.lua): plain text, marks, the parts of a line, the search and the channel filter.
local CLp = {}
step("chat lines: load", function()
	ChatTypeInfo = ChatTypeInfo or {
		SAY = { r = 1, g = 1, b = 1, id = 1 }, YELL = { r = 1, g = 0.25, b = 0.25, id = 6 },
		GUILD = { r = 0.25, g = 1, b = 0.25, id = 4 }, WHISPER = { r = 1, g = 0.5, b = 1, id = 7 },
		CHANNEL = { r = 1, g = 0.75, b = 0.75, id = 17 }, SYSTEM = { r = 1, g = 1, b = 0, id = 2 },
	}
	date = date or os.date
	load("services/chatlines.lua", "EverlookDBChat", CLp)
	check(CLp.ChatLines, "ChatLines")
end)
local CL = CLp.ChatLines or {}
-- a trade line as the game and Timestamps write it
local TRADE = "|cff8d94a3[20:14]|r |Hchannel:channel:2|h[2. Trade - City]|h |Hplayer:Kel-Realm:12:CHANNEL:2|h[|cffc79c6eKel|r]|h: WTB |cffa335ee|Hitem:19019::::|h[Thunderfury]|h|r now, pst || 5g"

step("chat lines: plain text has no codes, a link is its text", function()
	eq(CL.Plain(TRADE), "[20:14] [2. Trade - City] [Kel]: WTB [Thunderfury] now, pst | 5g")
	eq(CL.Plain("|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:0|t star |Kq12|k here"), " star ??? here", "icons and Battle.net names")
	eq(CL.Plain("plain"), "plain")
	-- the fast plain text and the runs' plain text are the same (marks are found in one and drawn in the other)
	for _, raw in ipairs({ TRADE, "a || b |cffzz c", "|TX:0|t|Hp:q|h[x]|h |Kabc|k|n end", "odd |H no close", "|cff112233[20:01]|r |r|r x" }) do
		local _, viaRuns = CL.Runs(raw)
		eq(CL.Plain(raw), viaRuns, "same plain text for " .. raw)
	end
end)

step("chat lines: the parts of a line", function()
	local l = CL.Parse({ message = TRADE, r = 1, g = 0.75, b = 0.75, extraData = { 17 } })
	eq(l.time, "20:14", "time")
	eq(l.channel, "Trade", "channel")
	eq(l.key, "trade", "key")
	eq(l.sender, "Kel", "sender")
	eq(l.senderName, "Kel-Realm", "name")
	eq(l.plain:sub(l.bodyFrom), "WTB [Thunderfury] now, pst | 5g", "text")
	eq(l.low, "[kel]: wtb [thunderfury] now, pst | 5g", "a search looks at the name and the text")
	local w = CL.Parse({ message = "|cff8d94a3[20:15]|r |Hplayer:Tharion:5:WHISPER|h[Tharion]|h whispers: are you up?", r = 1, g = 0.5, b = 1 })
	eq(w.channel, "Whisper", "a whisper by its colour and words")
	eq(w.plain:sub(w.bodyFrom), "are you up?", "the words after whispers:")
	local sys = CL.Parse({ message = "You receive loot: [Copper Ore].", r = 1, g = 1, b = 0, serverTime = 0 })
	eq(sys.channel, "System", "a system line by its colour")
	check(sys.sender == nil, "no sender")
	eq(sys.time, date("%H:%M", 0), "the saved time of a line from last session")
	local g = CL.Parse({ message = "|Hchannel:GUILD|h[Guild]|h |Hplayer:Morwen|h[Morwen]|h: hi", r = 0.25, g = 1, b = 0.25 })
	eq(g.channel, "Guild", "guild by its channel link")
	check(CL.Parse({ message = MOCK.Secret("hidden") }) == nil, "a line hidden from addons is left out")
end)

step("chat lines: every match is marked, the line otherwise the same", function()
	local entry = { message = TRADE }
	local marked, n = CL.MarkEntry(entry, "THUNDER", { hl = "ff3df2ff" })
	eq(n, 1, "one match")
	check(marked:find("|cff3df2ffThunder|r", 1, true), "the match in the mark colour: " .. marked)
	check(marked:find("|Hitem:19019::::|h", 1, true) and marked:find("|Hplayer:Kel-Realm:12:CHANNEL:2|h", 1, true), "links kept")
	eq(CL.Plain(marked), CL.Plain(TRADE), "same text")
	check(not marked:find("|c[^f]"), "colours written flat")
	local _, none = CL.MarkEntry(entry, "20:14")
	eq(none, 0, "the time is not searched")
	local m2, n2 = CL.MarkEntry({ message = "|Hplayer:Kel|h[Kel]|h: kel and KEL" }, "kel")
	eq(n2, 3, "the name and each word")
	eq(CL.Plain(m2), "[Kel]: kel and KEL")
	local esc = CL.MarkEntry({ message = "|Hplayer:A|h[A]|h: a || b" }, "b")
	check(esc:find("a || |c", 1, true), "an escaped bar stays escaped: " .. esc)
end)

local function chatLines(n)
	local lines = {}
	local chans = { { "Trade", 2 }, { "General", 1 }, { "LookingForGroup", 4 } }
	for i = 1, n do
		local c = chans[i % 3 + 1]
		local text = (i % 7 == 0) and "get EverlookDB now" or ("line " .. i)
		lines[i] = { entry = { message = ("|Hchannel:channel:%d|h[%d. %s]|h |Hplayer:P%d|h[P%d]|h: %s"):format(c[2], c[2], c[1], i, i, text) } }
	end
	return lines
end

step("chat lines: the search and the channel filter, with counts", function()
	local lines = {}
	for i, l in ipairs(chatLines(21)) do lines[i] = CL.Parse(l.entry) end
	local out, counts = CL.Filter(lines, "everlookdb")
	eq(#out, 3, "3 lines have it")
	eq(out[1], 7, "oldest first")
	local total = 0
	for _, c in pairs(counts) do total = total + c end
	eq(total, 3, "counted per channel")
	local hidden = { [lines[7].key] = true }
	local out2, counts2 = CL.Filter(lines, "EverlookDB", hidden)
	eq(#out2, 3 - counts2[lines[7].key], "a hidden channel's lines are left out")
	eq(counts2[lines[7].key], counts[lines[7].key], "and still counted on its chip")
	local all = CL.Filter(lines, "")
	eq(#all, 21, "no search: every line")
	local p1 = CL.Filter(lines, "p1")
	eq(#p1, 11, "a name matches: P1 and P10 to P19")
end)

step("chat lines: many lines are read and searched a few milliseconds per frame", function()
	local lines = chatLines(6000)
	CL.budget = 0 -- every yield point gives the frame back
	local got
	local job = CL.FilterJob(lines, "everlookdb", nil, function(out, counts, skipped) got = { out, counts, skipped } end)
	check(got == nil, "not done in the first frame")
	local frames = 0
	while CL.RunJobs() do frames = frames + 1 end
	CL.budget = 6
	check(got, "done")
	check(frames > 10, "spread over frames: " .. frames)
	eq(#got[1], math.floor(6000 / 7), "every line with the word")
	eq(got[3], 0, "none skipped")
	check(not job:IsRunning(), "finished")
	local small = chatLines(50)
	local now
	CL.FilterJob(small, "", nil, function(out) now = #out end)
	eq(now, 50, "a short chat is done at once")
end)

step("search: the chat marks matches only while a search is open, and the count says '2 of 3'", function()
	local m = loadModule("modules/Search.lua", { setup = function(addon) addon.ChatLines = CL end })
	local entries = {}
	for i = 1, 5 do entries[i] = { message = ("|Hplayer:P%d|h[P%d]|h: %s"):format(i, i, i % 2 == 1 and "EverlookDB rocks" or "spam") } end
	local cf = CreateFrame("Frame", "ChatFrame78")
	local callbacks = {}
	cf.historyBuffer = { GetEntryAtIndex = function(_, i) return entries[i] end }
	function cf:GetNumMessages() return #entries end
	function cf:AddOnDisplayRefreshedCallback(fn) callbacks[#callbacks + 1] = fn end
	cf.offset = 0
	function cf:SetScrollOffset(n) self.offset = n end
	function cf:GetScrollOffset() return self.offset end
	function cf:ScrollToBottom() self.offset = 0 end
	cf.visibleLines = {}
	for i = 1, 3 do
		local fs = cf:CreateFontString()
		cf.visibleLines[i] = fs
	end
	function cf:MarkDisplayDirty()
		for i, fs in ipairs(self.visibleLines) do fs.messageInfo = entries[i]; fs:SetText(entries[i].message); fs:Show() end
		for _, fn in ipairs(callbacks) do fn(self) end
	end
	m.searchBoxes.ChatFrame78 = m:CreateSearchBox(cf)
	local box = m.searchBoxes.ChatFrame78
	m:OpenSearch(cf)
	box:SetText("everlookdb")
	m:UpdateMatches(box)
	m:Step(box, 0)
	m:Step(box, 1)
	eq(box.count:GetText(), "2 of 3", "count")
	check(cf.visibleLines[1]:GetText():find("|c", 1, true), "a match is marked in the chat")
	eq(cf.visibleLines[2]:GetText(), entries[2].message, "a line without it is left alone")
	m:Step(box, 1)
	m:Step(box, 1)
	eq(box.count:GetText(), "3 of 3", "stops at the oldest")
	m:CloseSearch(box)
	eq(cf.visibleLines[1]:GetText(), entries[1].message, "closed: the chat as it was")
	check(m.hl == nil, "no search left")
end)

print(string.format("\n%d passed, %d failed", passes, #failures))
return #failures
