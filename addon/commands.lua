-- /echat (also /edbchat): the chat-command pattern every EverlookDB addon shares, from EverlookUI (the parser only;
-- the window stays AceConfig). Every module is an on/off setting (/echat timestamps off), and find, clear, copy and
-- focus also work here, so they keep working when another addon (Prat-3.0) owns /find, /clear or /copychat.
-- The standalone commands (/find, /clear, /copychat, /chatfocus, /alias, ...) stay as they are.
local _, private = ...

local UI = LibStub("EverlookUI-1")
local NAME = "EverlookDB Chat"

local app = UI:NewApp({
	name = NAME, addon = "EverlookDBChat", slash = "/echat", aliases = { "/edbchat" },
	tagline = "Chat improvements, each one a module you can turn on or off.", accent = { 1.0, 0.824, 0.0 },
	settingsPanel = false, chatSearch = false, windowDesc = "the settings (also under Settings > AddOns)",
})
private.app = app
function app:Toggle() private:ToggleOptionsWindow() end
function app:Open() if not private:IsOptionsWindowShown() then private:ToggleOptionsWindow() end end
function app:Close() if private:IsOptionsWindowShown() then private:ToggleOptionsWindow() end end
function app:IsShown() return private:IsOptionsWindowShown() end

local BOOL = { on = true, off = true, toggle = true, enable = true, disable = true }

local function trim(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end

local function getModule(name) return private.Addon and private.Addon:GetModule(name, true) end

-- The module a command runs, or nil after saying it is off and how to turn it on.
local function needModule(name, key)
	local m = getModule(name)
	if m and m:IsEnabled() then return m end
	app:Print("|cffff6060" .. name .. " is off.|r Turn it on: /echat " .. key .. " on")
	return nil
end

-- "/echat clear off" (a module's on/off) on a command that has the module's name.
local function moduleSwitch(key, rest)
	local def = app:GetSetting(key)
	if def and BOOL[trim(rest):lower()] then app:SetFromText(def, rest) return true end
	return false
end

------------------------------------------------------------------------
-- Modules as settings: the same values the "Module control" page writes (2 = off, 3 = on).
------------------------------------------------------------------------
function private:AddModuleSettings()
	for name, m in private.Addon:IterateModules() do
		local key = tostring(m.moduleName or name):lower()
		if not app:GetSetting(key) then
			local desc
			if m.GetDescription then
				local ok, d = pcall(m.GetDescription, m)
				desc = ok and type(d) == "string" and d or nil
			end
			app:Setting({ key = key, type = "bool", label = m.moduleName or name, desc = desc,
				get = function() return m.db and m.db.profile.on and true or false end,
				set = function(on)
					private.db.profile.modules[m.moduleName or name] = on and 3 or 2
					if m.db then m.db.profile.on = on end
					if on then m:Enable() else m:Disable() end
					if private.UpdateOptions then private:UpdateOptions() end
				end })
		end
	end
end

if private.EnableTasks then
	private.EnableTasks[#private.EnableTasks + 1] = function() private:AddModuleSettings() end
end

------------------------------------------------------------------------
-- Commands
------------------------------------------------------------------------
app:Command("find", "find <words>", "search the chat window for a word", function(rest)
	local m = needModule("Search", "search")
	if m then m:Find(trim(rest), true) end
end)

app:Command("clear", "clear [all]", "clear this chat window, or every window", function(rest)
	if moduleSwitch("clear", rest) then return end
	local function clear(f) if f and f.Clear then f:Clear() end end
	if trim(rest):lower() == "all" then
		for i = 1, (NUM_CHAT_WINDOWS or 10) do clear(_G["ChatFrame" .. i]) end
	else
		clear(SELECTED_CHAT_FRAME or DEFAULT_CHAT_FRAME)
	end
end, { "cls" })

-- this chat window's text in the copy window
function private.CopyChat()
	local m = needModule("CopyChat", "copychat")
	local f = SELECTED_CHAT_FRAME or DEFAULT_CHAT_FRAME
	if m and f then m:DoCopyChat(f) end
end

app:Command("copy", "copy", "copy this chat window's text", function() private.CopyChat() end)

app:Command("focus", "focus", "focus on: hide General, Trade and the other numbered channels (Calm)", function()
	local m = needModule("Calm", "calm")
	if m then m:ToggleFocus() end
end)

function private.Blacklist(name, add)
	name = trim(name)
	if name == "" then
		app:Print("|cffff6060name a player.|r Example: /echat " .. (add and "" or "un") .. "blacklist you")
		return
	end
	local list = private.db.realm.PlayerNameBlackList
	list[name:lower()] = add or nil
	app:Print((add and "won't colour '" or "colours '") .. name .. "' as a player name again. /reload to apply.")
end

app:Command("blacklist", "blacklist <word>", "never colour this word as a player name", function(rest) private.Blacklist(rest, true) end)
app:Command("unblacklist", "unblacklist <word>", "take a word off that list", function(rest) private.Blacklist(rest, false) end)

app:Command("aliases", "aliases [pattern]", "list your /alias commands", function(rest)
	local m = needModule("Alias", "alias")
	if m then m:listAliases(trim(rest) ~= "" and trim(rest) or nil) end
end)

------------------------------------------------------------------------
-- Settings search from chat. The window is AceConfig and has no search box, so "/echat search <words>" looks
-- through every option's name and description (EverlookUI's matcher), opens the window on the best match's page
-- and names the others in chat.
------------------------------------------------------------------------
local function optionText(v, info)
	if type(v) == "function" then
		local ok, r = pcall(v, info)
		v = ok and r or nil
	end
	return type(v) == "string" and v or nil
end

-- Every option as a search entry; entry.path = the group keys to open, entry.where = "Calm > Focus".
function private.OptionEntries()
	local Search = UI.Search
	local out = {}
	local function walk(node, path, names)
		local children = {}
		for k, v in pairs(node.args or {}) do children[#children + 1] = { k, v } end
		for _, plugin in pairs(node.plugins or {}) do
			for k, v in pairs(plugin) do children[#children + 1] = { k, v } end
		end
		table.sort(children, function(a, b)
			local oa, ob = tonumber(a[2].order) or 100, tonumber(b[2].order) or 100
			if oa ~= ob then return oa < ob end
			return tostring(a[1]) < tostring(b[1])
		end)
		for _, kv in ipairs(children) do
			local key, opt = kv[1], kv[2]
			if type(opt) == "table" and opt.hidden ~= true and opt.type ~= "header" and opt.type ~= "description" then
				local info = { key }
				local name = optionText(opt.name, info)
				local desc = optionText(opt.desc, info)
				if name and name ~= "" then
					local isGroup = opt.type == "group"
					local groupPath = {}
					for i, p in ipairs(path) do groupPath[i] = p end
					if isGroup then groupPath[#groupPath + 1] = key end
					local e = Search.Entry({ label = name, desc = desc, section = table.concat(names, " "), keywords = tostring(key) })
					e.path = groupPath
					local where = {}
					for i, n in ipairs(names) do where[i] = n end
					if isGroup then where[#where + 1] = name end
					e.where = table.concat(where, " > ")
					e.name = name
					out[#out + 1] = e
					if isGroup then
						local sub = {}
						for i, n in ipairs(names) do sub[i] = n end
						sub[#sub + 1] = name
						walk(opt, groupPath, sub)
					end
				end
			end
		end
	end
	if type(private.Options) == "table" then walk(private.Options, {}, {}) end
	return out
end

function private.SearchOptions(text)
	text = trim(text)
	app:Open()
	if text == "" then return end
	local Search = UI.Search
	local entries = private.OptionEntries()
	local results = Search.Match(entries, text)
	if #results == 0 then
		local sug = Search.Suggest(entries, text)
		app:Print("no setting matches '" .. text .. "'." .. (sug and (" Did you mean /echat search " .. sug .. "?") or ""))
		return
	end
	local best = results[1].entry
	local acd = LibStub("AceConfigDialog-3.0", true)
	if acd and #best.path > 0 then
		pcall(acd.SelectGroup, acd, "EverlookDB Chat", unpack(best.path))
	end
	local function show(e) return e.where ~= "" and e.where:find(e.name, 1, true) == nil and (e.where .. " > " .. e.name) or (e.where ~= "" and e.where or e.name) end
	app:Print("'" .. text .. "': " .. show(best))
	local more = {}
	for i = 2, math.min(#results, 6) do more[#more + 1] = show(results[i].entry) end
	if #more > 0 then
		DEFAULT_CHAT_FRAME:AddMessage("  also: " .. table.concat(more, "; ") .. (#results > 6 and (" (+" .. (#results - 6) .. " more)") or ""))
	end
end

-- "/echat search off" switches the Search module; "/echat search <words>" finds a setting.
app:Command("search", "search <words>", "find a setting and open its page", function(rest)
	if moduleSwitch("search", rest) then return end
	private.SearchOptions(rest)
end)
function app:OpenSearch(text) private.SearchOptions(text) end

function private.DebugMessage()
	if private.LastMessage and private.PrintLiteral then private:PrintLiteral(private.LastMessage) end
	local cc = private.GetModule and private:GetModule("CopyChat")
	if cc then cc:DoCopyChat(DEFAULT_CHAT_FRAME, true) end
end
app:Command("debugmsg", "debugmsg", "", function() private.DebugMessage() end).hidden = true

-- Placement mode: /echat move (flips), /echat unlock, /echat lock.
app:Movable({
	what = "the chat and see where the chat box goes",
	get = function()
		local m = getModule("Placement")
		return not (m and m:IsEnabled() and m:IsUnlocked())
	end,
	set = function(locked)
		local m = needModule("Placement", "placement")
		if m then m:SetUnlocked(not locked) end
	end,
})

------------------------------------------------------------------------
-- Reset and status
------------------------------------------------------------------------
app:Reset(nil, "every " .. NAME .. " setting in this profile", function() private.db:ResetProfile() end)

-- modules on, modules in all
function private.ModuleCounts()
	local on, total = 0, 0
	if not private.Addon then return 0, 0 end
	for _, m in private.Addon:IterateModules() do
		total = total + 1
		if m.db and m.db.profile.on then on = on + 1 end
	end
	return on, total
end

app:StatusLines(function()
	local on, total = private.ModuleCounts()
	return { on .. " of " .. total .. " modules on (/echat get lists them).",
		"Also: /find, /clear, /copychat, /chatfocus, /alias, /tt." }
end)

app:RegisterSlash("EDBCHAT")

------------------------------------------------------------------------
-- The page in the EverlookDB window (/edb): how many modules are on, and one click to move the chat, copy it, the
-- module switches and every setting (the AceConfig window).
------------------------------------------------------------------------
-- The settings window, on one of its pages (group keys, e.g. "modulecontrol"), or where it was.
function private.OpenSettingsPage(...)
	app:Open()
	local acd = LibStub("AceConfigDialog-3.0", true)
	if acd and select("#", ...) > 0 then pcall(acd.SelectGroup, acd, NAME, ...) end
end

function private.ToggleMoveChat()
	local m = needModule("Placement", "placement")
	if m then m:SetUnlocked(not m:IsUnlocked()) end
end

if UI.RegisterHomePage then
	UI.RegisterHomePage({
		addon = "EverlookDBChat",
		banner = "Interface\\AddOns\\EverlookDBChat\\Media\\ChatBanner", -- a tavern at night, behind the page's header
		status = function()
			local on, total = private.ModuleCounts()
			if total == 0 then return nil end
			return on .. " of " .. total .. " modules on"
		end,
		rows = {
			{ label = "Move the chat", icon = "cursor", action = true, -- does something: a link, never a tab
				value = function()
					local m = getModule("Placement")
					return m and m:IsEnabled() and m:IsUnlocked() and "Unlocked" or nil
				end,
				desc = "Drag the chat where you want it and see where the chat box goes. Click again to lock it.",
				onClick = function() private.ToggleMoveChat() end },
			{ label = "Copy chat", icon = "text", action = true,
				desc = "This chat window's text in a box you can copy from.",
				onClick = function() private.CopyChat() end },
			{ label = "Modules on or off", icon = "list",
				value = function()
					local on, total = private.ModuleCounts()
					return total > 0 and (on .. " / " .. total) or nil
				end,
				desc = "Every chat improvement as a switch.",
				onClick = function() private.OpenSettingsPage("modulecontrol") end },
			{ label = "All chat settings", icon = "gear",
				desc = "The settings window with every option.",
				onClick = function() private.OpenSettingsPage() end },
		},
		open = function() private.OpenSettingsPage() end,
		settings = function() private.OpenSettingsPage() end,
	})
end
