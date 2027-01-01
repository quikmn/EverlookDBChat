-- /echat (also /edbchat): the chat-command pattern every EverlookDB addon shares, from EverlookUI, and its window
-- (its pages are in options.lua). Every module is an on/off setting (/echat timestamps off), and find, clear, copy
-- and focus also work here, so they keep working when another addon (Prat-3.0) owns /find, /clear or /copychat.
-- The standalone commands (/find, /clear, /copychat, /chatfocus, /alias, ...) stay as they are.
local _, private = ...

local UI = LibStub("EverlookUI-1")
local app = private.app -- made in options.lua
local NAME = app.name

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
-- Modules as settings, by their short names. private.SetModule (options.lua) switches one.
------------------------------------------------------------------------
function private:AddModuleSettings()
	for name, m in private.Addon:IterateModules() do
		local key = tostring(m.moduleName or name):lower()
		if not app:GetSetting(key) then
			local label, desc = private.ModuleText(m)
			app:Setting({ key = key, type = "bool", label = label, desc = desc,
				get = function() return m.db and m.db.profile.on and true or false end,
				set = function(on) private.SetModule(m, on); private:UpdateOptions() end })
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

-- "/echat search off" switches the Search module; "/echat search <words>" finds a setting in the window.
app:Command("search", "search <words>", "find a setting in the window", function(rest)
	if moduleSwitch("search", rest) then return end
	app:OpenSearch(rest)
end)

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
-- The page in the EverlookDB window (/edb): the same pages as tabs, and two things to do, moving the chat and copying it.
------------------------------------------------------------------------
function private.ToggleMoveChat()
	local m = needModule("Placement", "placement")
	if m then m:SetUnlocked(not m:IsUnlocked()) end
end

if UI.RegisterHomePage then
	local function tab(id, label, icon, desc)
		return { label = label, icon = icon, desc = desc, app = app, section = id, onClick = function() app:Open(id) end,
			value = function()
				local on, total = private.GroupCounts(id)
				return total > 0 and (on .. " / " .. total) or nil
			end }
	end
	UI.RegisterHomePage({
		addon = "EverlookDBChat",
		status = function()
			local on, total = private.ModuleCounts()
			if total == 0 then return nil end
			return on .. " of " .. total .. " modules on"
		end,
		rows = {
			tab("look", "Look", "eye", "The chat window itself: where it is, what shows and when."),
			tab("messages", "Messages", "text", "How a line of chat reads, and which ones you see."),
			tab("tools", "Tools", "wrench", "Things to do with the chat."),
			tab("profiles", "Profiles", "user", "Different settings for different characters."),
			{ label = "Move the chat", icon = "cursor", action = true, -- does something: a link, never a tab
				value = function()
					local m = getModule("Placement")
					return m and m:IsEnabled() and m:IsUnlocked() and "Unlocked" or nil
				end,
				desc = "Drag the chat where you want it and see where the chat box goes. Click again to lock it.",
				onClick = function() private.ToggleMoveChat() end },
			{ label = "Chat lines", icon = "text", action = true,
				desc = "This chat window's lines, large: search, hide channels, copy.",
				onClick = function() private.CopyChat() end },
		},
		open = function() app:Open() end,
	})
end
