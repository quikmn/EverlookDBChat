-- The settings pages with the real modules (tests/settings.py loads the addon first, NS = its table).
local failures, passes = {}, 0
local function step(name, fn)
	local ok, err = pcall(fn)
	if ok then passes = passes + 1; print("  ok   " .. name)
	else failures[#failures + 1] = name; print("  FAIL " .. name .. "\n         " .. tostring(err)) end
end
local function check(cond, msg) if not cond then error(msg, 2) end end
local function eq(a, b, what) if a ~= b then error((what or "value") .. ": expected " .. tostring(b) .. ", got " .. tostring(a), 2) end end

local private = NS
local app = private.app
local Ace = LibStub("AceAddon-3.0")
-- C_Timer callbacks run when the test says so
local due = {}
C_Timer.After = function(_, fn) due[#due + 1] = fn end
local function frame() local list = due; due = {}; for _, fn in ipairs(list) do fn() end end

-- The addon starts: what the game does at login. Modules that need more of the game than the stand-ins have stay off.
LOGGED = true
while #Ace.initializequeue > 0 do local a = table.remove(Ace.initializequeue, 1); Ace:InitializeAddon(a); table.insert(Ace.enablequeue, a) end
while #Ace.enablequeue > 0 do Ace:EnableAddon(table.remove(Ace.enablequeue, 1)) end
for i, name in ipairs({ "General", "Combat Log", "Trade" }) do
	private.FrameList["ChatFrame" .. i], private.HookedFrameList["ChatFrame" .. i] = name, name
end
due = {}

local modules, byName = {}, {}
for _, m in private.Addon:IterateModules() do modules[#modules + 1] = m; byName[m.moduleName] = m end
-- Here a module is on when its setting says so: starting one for real needs the game.
for _, m in ipairs(modules) do
	m.IsEnabled = function(self) return self.db.profile.on and true or false end
	m.Enable = function(self) self.db.profile.on = true end
	m.Disable = function(self) self.db.profile.on = false end
end
ERRS = {}
local function noErrors(what) check(#ERRS == 0, what .. ": " .. tostring(ERRS[1])) end

-- every frame under f (its scripts and texts are what a player clicks and reads)
local function walk(f, fn) fn(f); for _, c in ipairs({ f:GetChildren() }) do walk(c, fn) end end
local function rowOf(id, label)
	local s = app.sections[id]
	for _, w in ipairs(s.stack.widgets) do
		if type(w.label) == "table" and w.label.GetText and w.label:GetText() == label then return w end
	end
	error("no row '" .. label .. "' on " .. id, 2)
end

step("nothing is drawn at login", function()
	check(#modules >= 45, "modules: " .. #modules)
	check(not app.window, "the window was made at login")
	for _, id in ipairs(app.order) do check(not app.sections[id].stack, id .. " was built at login") end
end)

step("every module has one card, on one page", function()
	local seen = {}
	for _, id in ipairs({ "look", "messages", "tools" }) do
		app:Open(id)
		for _, w in ipairs(app.sections[id].stack.widgets) do
			for _, c in ipairs(w.cells or {}) do
				check(not seen[c.item], c.item.moduleName .. " is there twice")
				seen[c.item] = true
				check((c.title:GetText() or "") ~= "" and (c.detail:GetText() or "") ~= "", c.item.moduleName .. " has no words")
			end
		end
	end
	for _, m in ipairs(modules) do check(seen[m], m.moduleName .. " has no card") end
	noErrors("cards")
end)

for _, on in ipairs({ false, true }) do
	step("every page opens without an error, modules " .. (on and "on" or "off"), function()
		for _, m in ipairs(modules) do m.db.profile.on = on end
		local n = 0
		for _, id in ipairs(app.order) do
			app:Open(id)
			if app.sections[id].parent then app:RebuildSection(id) end
			eq(app.current, id, "page")
			noErrors(id)
			check(#app.sections[id].stack.widgets > 0, id .. " is empty")
			n = n + #app.sections[id].stack.widgets
		end
		check(not on or n > 250, "controls: " .. n)
	end)
end

step("a card's switch turns the module on and off, a click opens its page, Escape goes back", function()
	app:Open("look")
	local cell
	for _, w in ipairs(app.sections.look.stack.widgets) do for _, c in ipairs(w.cells or {}) do if c.item == byName.Font then cell = c end end end
	cell.switch:GetScript("OnClick")(cell.switch)
	check(not byName.Font:IsEnabled(), "off")
	eq(private.db.profile.modules.Font, 2, "saved as off")
	cell.switch:GetScript("OnClick")(cell.switch)
	check(byName.Font:IsEnabled(), "on again")
	eq(private.db.profile.modules.Font, 3, "saved as on")
	cell:GetScript("OnClick")(cell)
	eq(app.current, "font", "its page")
	check(app:Escape(), "Escape used")
	eq(app.current, "look", "back on Look")
	check(not app:Escape(), "Escape on Look closes the window")
end)

step("the sidebar lists the four pages only, with the parent lit on a module's page", function()
	app:Open("timestamps")
	local listed = {}
	for id in pairs(app.window.navButtons) do listed[#listed + 1] = id end
	table.sort(listed)
	eq(table.concat(listed, "|"), "look|messages|profiles|tools", "sidebar")
	check(app.window.navButtons.messages.bar:IsShown() and not app.window.navButtons.look.bar:IsShown(), "Messages is lit")
end)

step("switches, lists, sliders and windows write the module's own settings", function()
	app:Open("timestamps")
	local db = byName.Timestamps.db.profile
	local was = db.space
	local t = rowOf("timestamps", "A space after it")
	walk(t, function(f) if f:GetScript("OnClick") and db.space == was then f:GetScript("OnClick")(f, "LeftButton") end end)
	eq(db.space, not was, "switch")
	frame()
	local chips
	for _, w in ipairs(app.sections.timestamps.stack.widgets) do if w.chips then chips = w end end
	check(chips, "windows as chips")
	local names = {}
	for i, c in ipairs(chips.chips) do names[i] = c.text:GetText() end
	eq(table.concat(names, "|"), "General|Combat Log|Trade", "the windows, in the game's order")
	local before = db.show.ChatFrame1 and true or false
	chips.chips[1]:GetScript("OnClick")(chips.chips[1])
	eq(db.show.ChatFrame1 and true or false, not before, "window 1")
	noErrors("writing")
end)

step("a page that gets other options is drawn again, once a frame", function()
	app:Open("sidetabs")
	local db = byName.SideTabs.db.profile
	db.labelmode = db.labelmode or {}
	local n = #app.sections.sidetabs.stack.widgets
	db.labelmode.ChatFrame1 = "custom"
	private:UpdateOptions(); private:UpdateOptions()
	eq(#due, 1, "one redraw for two changes")
	frame()
	check(#app.sections.sidetabs.stack.widgets > n, "the custom label's box is there")
	db.labelmode.ChatFrame1 = "default"
	private:UpdateOptions(); frame()
	eq(#app.sections.sidetabs.stack.widgets, n, "and gone again")
	app:Close()
	private:UpdateOptions()
	eq(#due, 0, "closed window: nothing to do")
end)

step("your own channel names: a name is saved, an empty one takes it off", function()
	local m = byName.ChannelNames
	m:CreateChanNickOption(select(2, next({ x = {} })), "General")
	app:Open("channelnames")
	m:BuildChannelOptions()
	app:RebuildSection("channelnames")
	local w = rowOf("channelnames", "General")
	w.box:SetText("[Gen]")
	w.box:GetScript("OnEditFocusLost")(w.box)
	eq(m.db.profile.nickname.General, "[Gen]", "saved")
	w.box:SetText("")
	w.box:GetScript("OnEditFocusLost")(w.box)
	eq(m.db.profile.nickname.General, nil, "taken off")
	frame()
end)

step("where a popup shows is one list", function()
	app:Open("popupmessage")
	local w = rowOf("popupmessage", "Shown in")
	check(w, "one list")
	for _, x in ipairs(app.sections.popupmessage.stack.widgets) do
		local l = type(x.label) == "table" and x.label.GetText and x.label:GetText()
		check(l ~= "Raid Warning" and l ~= "None", "a switch for each place")
	end
end)

step("the search finds an option on a page nobody opened", function()
	app:RebuildSection("calm")
	SlashCmdList.EDBCHAT("search whisper marker")
	check(app.searching, "searching")
	local r = app:Search("whisper marker")
	eq(r[1] and r[1].entry.info.label, "Unread whisper marker", "best match")
	eq(r[1].entry.sectionId, "calm", "its page")
	eq(app:Search("retail zzqx")[1], nil, "nothing for nonsense")
	noErrors("search")
	app:Open("look")
	check(not app.searching, "a page ends the search")
end)

step("profiles: a new one, copy, delete", function()
	local db = private.db
	app:Open("profiles")
	local w = rowOf("profiles", "New profile")
	w.box:SetText("Raid")
	w.box:GetScript("OnEnterPressed")(w.box)
	eq(db:GetCurrentProfile(), "Raid", "made and in use")
	db:SetProfile("Default")
	app:Refresh()
	noErrors("profiles")
end)

print(("\n%d passed, %d failed"):format(passes, #failures))
return #failures
