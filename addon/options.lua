-- EverlookDB Chat: the settings, in the window every EverlookDB addon shares (EverlookUI) and in /edb.
-- Three pages of cards (Look, Messages, Tools), one card per module with its switch; a click on a card opens that
-- module's own page. The modules keep describing their options as Ace option tables (private.Options); this file reads
-- those tables and draws them. A page is built when it is opened, never before.
local _, private = ...

local PL = private:GetLocalizer()
local UI = LibStub("EverlookUI-1")

local app = UI:NewApp({
	name = "EverlookDB Chat", addon = "EverlookDBChat", slash = "/echat", aliases = { "/edbchat" },
	tagline = "Chat improvements, each one a module you can turn on or off.", accent = { 1.0, 0.824, 0.0 },
	groups = { { id = "main" }, { id = "settings", title = "Settings" } },
	banner = "Interface\\AddOns\\EverlookDBChat\\Media\\ChatBanner", -- a tavern at night, behind the page's header in /edb
	chatSearch = false, windowDesc = "the settings",
})
private.app = app

-- Every module puts its own option table in one of these groups (modules.lua).
private.Options = {
	type = "group",
	childGroups = "tab",
	get = "GetValue",
	set = "SetValue",
	args = {
		display = {
			type = "group",
			name = PL["display_name"],
			desc = PL["display_desc"],
			get = "GetValue",
			set = "SetValue",
			args = {},
			order = 1,
		},
		formatting = {
			type = "group",
			name = PL["formatting_name"],
			desc = PL["formatting_desc"],
			get = "GetValue",
			set = "SetValue",
			args = {},
			order = 2,
		},
		extras = {
			type = "group",
			name = PL["extras_name"],
			desc = PL["extras_desc"],
			get = "GetValue",
			set = "SetValue",
			args = {},
			order = 3,
		},
	}
}

private.FrameList = {}
private.HookedFrameList = {}

local function updateFrameNames()
	for k, v in pairs(private.HookedFrames) do
		if v.isDocked == 1 or v:IsShown() then
			private.HookedFrameList[k] = v.name
		else
			private.HookedFrameList[k] = nil
		end
	end
	for k, v in pairs(private.Frames) do
		if v.isDocked == 1 or v:IsShown() then
			private.FrameList[k] = v.name
		else
			private.FrameList[k] = nil
		end
	end

	private:UpdateOptions()
end

private.EnableTasks[#private.EnableTasks + 1] = function(self)
	self:SecureHook("FCF_SetWindowName", updateFrameNames)

	FCF_SetWindowName(ChatFrame1, (GetChatWindowInfo(1)), 1)
end

local english = GetLocale() == "enUS" or GetLocale() == "enGB"

------------------------------------------------------------------------
-- The pages and what is on them, most wanted first. In English a module gets the name and line below, else its own
-- (translated) ones.
------------------------------------------------------------------------
local GROUPS = {
	{ id = "look", title = "Look", icon = "eye", desc = "The chat window itself: where it is, what shows and when.",
		{ "Font", "Font", "Font, size, outline and shadow of the chat text." },
		{ "Placement", "Placement", "Move and resize the chat, and see where the chat box goes." },
		{ "Editbox", "Chat box", "Where the line you type in sits, and how it looks." },
		{ "Background", "Background", "How see-through the chat windows are." },
		{ "Calm", "Calm", "Fewer lines on screen while you are not using the chat, and a focus mode." },
		{ "IdleFade", "Fade when idle", "The whole chat fades out while nothing happens." },
		{ "Fading", "Fade old lines", "Lines fade out after a while. Scroll to see them again." },
		{ "Buttons", "Buttons", "Scroll bar, arrows, chat menu, social and channel buttons." },
		{ "TabStyle", "Flat tabs", "Tabs as plain text, with a thin line under the open one." },
		{ "ChatTabs", "Tab visibility", "When tabs show, how clearly, and whether they flash." },
		{ "SideTabs", "Tabs at the side", "Tabs stacked down the side of the chat, with your own labels." },
		{ "Frames", "Window limits", "How small and large the windows can be, up to the screen's edge." },
		{ "Paragraph", "Line spacing", "The space between lines, and left, centred or right text." },
		{ "OriginalButtons", "Classic buttons", "The old arrows and menu button beside the chat." },
	},
	{ id = "messages", title = "Messages", icon = "text", desc = "How a line of chat reads, and which ones you see.",
		{ "Timestamps", "Timestamps", "The time in front of every line, your way." },
		{ "ChannelNames", "Short channel names", "[G] instead of [Guild], with your own short names." },
		{ "PlayerNames", "Player names", "Class colours, levels, brackets and raid groups." },
		{ "ServerNames", "Realm names", "Shorten, colour or hide the realm after a name." },
		{ "ChannelColorMemory", "Channel colours", "A channel keeps its colour when its number changes." },
		{ "Highlight", "Highlight", "Your name and guild names stand out." },
		{ "UrlCopy", "Web links", "Click a web address in chat to copy it." },
		{ "HoverTips", "Link tooltips", "Point at a link in chat to see its tooltip." },
		{ "LinkInfoIcons", "Link icons", "Icons, item level and class next to links." },
		{ "Tidy", "Tidy lines", "Fewer repeated system lines." },
		{ "Achievements", "Achievements", "Hide them, see when you got yours, or say grats in one click." },
		{ "Bubbles", "Speech bubbles", "Font, size, colour and icons of the bubbles over heads." },
		{ "AltNames", "Alts", "Shows whose alt you are talking to." },
		{ "Mentions", "Mentions", "Type @ and a name to mention someone." },
		{ "Filtering", "Filters", "Fewer channel notices, AFK replies and repeated messages." },
		{ "CustomFilters", "Your own filters", "Hide, change or send on lines that match your own rules." },
		{ "EventNames", "Event names", "For addon authors: the game event behind each line." },
	},
	{ id = "tools", title = "Tools", icon = "wrench", desc = "Things to do with the chat.",
		{ "CopyChat", "Chat lines", "A chat window's lines, large: search them, hide channels, copy them." },
		{ "Search", "Search", "Ctrl+F or the magnifier: every match marked, the results in a large window." },
		{ "History", "History", "How many lines are kept, also between sessions." },
		{ "Scroll", "Scrolling", "Mouse wheel speed, and jumping back to the newest line." },
		{ "Sounds", "Sounds", "A sound of your choice for whispers, guild, party and raid." },
		{ "PopupMessage", "Name popup", "A popup when someone says your name." },
		{ "ChannelSticky", "Remember the channel", "The chat box opens on the channel you used last." },
		{ "CommandsFirst", "Commands first", "A line that starts with / is a command, also while you whisper." },
		{ "TellTarget", "Whisper your target", "/tt sends a whisper to your target." },
		{ "Invites", "Quick invites", "Alt-click a name, or the word invite, to invite." },
		{ "Alias", "Aliases", "Your own short commands: /alias." },
		{ "Substitutions", "Text codes", "%t for your target's name, and more, in what you type." },
		{ "Clear", "Clear", "/clear empties the window, /clearall every one." },
		{ "KeyBindings", "Key bindings", "Keys for say, party, guild and copy chat, in the game's own list." },
		{ "ChatLog", "Log to a file", "Turns the game's chat and combat log on by itself." },
		{ "Memory", "Same chat everywhere", "Saves windows, tabs and channels to use on other characters." },
	},
}

-- Clearer words for some options, in English: ["Module/option"] = "name" or { "name", "line" }; false: the option's own
-- name, or no line.
local WORDS = {
	["Font/fontface"] = "Font", ["Font/rememberfont"] = { "Use it after a restart", false }, ["Font/size"] = { "Size", false },
	["Font/outlinemode"] = { "Outline", false }, ["Font/monochrome"] = { "No smoothing", "Hard pixel edges." },
	["Font/slug"] = { "Sharp text", "The game's newer way to draw text." }, ["Font/shadowcolor"] = { "Shadow", false },
	["Background/opacity"] = "Background",
	["Buttons/showButtons"] = { "Arrows", false }, ["Buttons/scrollReminder"] = { "Jump to newest", "A button while the chat is scrolled up." },
	["Buttons/showBnet"] = { "Social button", false }, ["Buttons/showMenu"] = { "Chat menu", false },
	["Buttons/showminimize"] = { "Minimize button", false }, ["Buttons/showchannel"] = { "Channel button", false },
	["ChatTabs/displaymode"] = { "Tabs per window", false }, ["ChatTabs/activealpha"] = { "The open tab", "0 is invisible, 1 is solid." },
	["ChatTabs/notactivealpha"] = { "Other tabs", "0 is invisible, 1 is solid." }, ["ChatTabs/showtabtextures"] = "The game's tab art",
	["ChatTabs/tabfontsize"] = { "Text size", false }, ["ChatTabs/highlightgroup"] = "Flashing",
	["ChatTabs/disableflash"] = { "No flashing for whispers", false },
	["ChatTabs/foreveralert"] = { "Flash until you open the tab", false }, ["ChatTabs/alerttimeout"] = { "Seconds to flash", false },
	["ChatTabs/keephighlightinactive"] = { "Stop when the tab is open", false },
	["Editbox/background"] = { "Background", false }, ["Editbox/backgroundColor"] = { "Background colour", false },
	["Editbox/border"] = { "Border", false }, ["Editbox/borderColor"] = { "Border colour", false },
	["Editbox/colorByChannel"] = { "Border in the channel's colour", false }, ["Editbox/edgeSize"] = { "Border size", false },
	["Editbox/font"] = { "Font", false }, ["Editbox/inset"] = { "Background inset", false }, ["Editbox/tileSize"] = { "Tile size", false },
	["Editbox/useAltKey"] = { "Arrow keys only with Alt", "Without Alt they still move your character." },
	["Fading/textfade"] = { "Windows that fade", false }, ["Fading/duration"] = { "Seconds a line stays", false },
	["Frames/maxchatheight"] = { "Largest height", false }, ["Frames/maxchatwidth"] = { "Largest width", false },
	["Frames/minchatheight"] = { "Smallest height", false }, ["Frames/minchatwidth"] = { "Smallest width", false },
	["Frames/removeclamp"] = { "Right up to the screen's edge", false },
	["Frames/framealphastatic"] = { "Same background with and without the mouse", false },
	["Frames/defaultframealpha"] = { "Background under the mouse", false },
	["History/chatlinesframes"] = { "Windows", "They keep the number of lines below." }, ["History/chatlines"] = "Lines to keep",
	["History/cmdhistheader"] = "What you typed", ["History/savehistory"] = { "Keep it between sessions", "The up arrow in the chat box goes through it." },
	["History/maxlines"] = { "Lines to keep", false },
	["Paragraph/justification"] = { "Alignment", false }, ["Paragraph/spacing"] = { "Space between lines", false },
	["Scroll/lowdown"] = { "Jump back to the newest line", "Windows that go back by themselves after you scrolled up." },
	["Scroll/lowdowndelay"] = { "Seconds before they jump", false }, ["Scroll/mousewheel"] = { "Mouse wheel", "Windows you can scroll with it." },
	["Scroll/normscrollspeed"] = { "Lines per wheel step", false }, ["Scroll/ctrlscrollspeed"] = { "Lines per wheel step with Shift", false },
	["ChannelSticky/smartgroup"] = "/smart picks party, raid or battleground",
	["Timestamps/show"] = { "Windows", false }, ["Timestamps/helpheader"] = "What it says", ["Timestamps/formatpre"] = { "Before the time", false },
	["Timestamps/formatcode"] = { "Time", false }, ["Timestamps/formatpost"] = { "After the time", false }, ["Timestamps/formatdate"] = { "Date", false },
	["Timestamps/otherheader"] = "More", ["Timestamps/colortimestamp"] = { "In its own colour", false }, ["Timestamps/timestampcolor"] = { "Colour", false },
	["Timestamps/localtime"] = { "Your computer's time", "Off: the realm's time." }, ["Timestamps/space"] = { "A space after it", false },
	["ChannelNames/etypes"] = { "Short names", "Type a short name and switch it on. An empty one hides the channel's name." },
	["ChannelNames/ntypes"] = { "Names for your own channels", false }, ["ChannelNames/ctypes"] = { "After the name", false },
	["ChannelNames/colon"] = { "A colon", false }, ["ChannelNames/space"] = { "A space", false },
	["PlayerNames/brackets"] = { "Brackets", false }, ["PlayerNames/bracketscommoncolor"] = { "Brackets in one colour", false },
	["PlayerNames/bracketscolor"] = { "Bracket colour", false }, ["PlayerNames/usecommoncolor"] = { "Unknown players in one colour", false },
	["PlayerNames/color"] = { "Their colour", false }, ["PlayerNames/colormode"] = { "Colour names by", false },
	["PlayerNames/levelcolor"] = { "Colour levels by", false }, ["PlayerNames/realidcolor"] = { "Battle.net friends' colour", false },
	["PlayerNames/realidname"] = { "Battle.net friends by character name", false }, ["PlayerNames/bnetclienticon"] = { "Battle.net game icon", "Which game or app your friend is using." },
	["PlayerNames/level"] = { "Level", false }, ["PlayerNames/subgroup"] = { "Raid group", false }, ["PlayerNames/showtargeticon"] = { "Raid target icon", false },
	["PlayerNames/tabcomplete"] = { "Tab completes names", "While you type." }, ["PlayerNames/keep"] = { "Remember friends and guild members", "Their class and level, between sessions." },
	["PlayerNames/keeplots"] = { "Remember everyone on your realm", false }, ["PlayerNames/reset"] = "Forget all players",
	["ServerNames/hide"] = { "Hide them", false }, ["ServerNames/autoabbreviate"] = { "Three letters only", false }, ["ServerNames/randomclr"] = { "A colour per realm", false },
	["UrlCopy/bracket"] = { "In brackets", false }, ["UrlCopy/popup"] = { "Open in a small window", "Off: the address goes in the chat box." },
	["UrlCopy/colorurl"] = { "In its own colour", false }, ["UrlCopy/color"] = { "Colour", false },
	["Highlight/guild"] = { "Guild names", false }, ["Highlight/player"] = { "Your name", false },
	["Achievements/dontShowAchievements"] = { "Hide achievements", false }, ["Achievements/showCompletedDate"] = { "When you got it", "The date next to the link." },
	["Achievements/showGratsLink"] = { "Grats link", "One click says grats." }, ["Achievements/customGrats"] = { "Your own grats message", "Off: a different one each time." },
	["Achievements/customGratsText"] = "Message",
	["Bubbles/color"] = { "Border in the chat's colour", false }, ["Bubbles/font"] = { "Your chat font", false }, ["Bubbles/format"] = { "Same names and links as in chat", false },
	["Bubbles/icons"] = { "Raid icons", false }, ["Bubbles/shorten"] = { "One line only", "Point at a bubble to see the rest." },
	["Bubbles/transparent"] = { "No background", "Turning it off again needs a /reload." }, ["Bubbles/fontsize"] = { "Text size", false },
	["Filtering/notices"] = { "Hide channel notices", "Like a new moderator." }, ["Filtering/afkdnd"] = { "AFK and busy replies once in a while", false },
	["Filtering/tradespam"] = { "The same message once", "Repeats are held back for a while." },
	["Filtering/useai"] = { "Learning spam filter", "Learns from what you mark." }, ["Filtering/training"] = { "Mark messages to teach it", false },
	["EventNames/allevents"] = "Every event", ["EventNames/show"] = { "Windows", false },
	["Invites/altinvite"] = { "Alt-click a name", false }, ["Invites/linkinvite"] = { "Click the word invite", false },
	["PopupMessage/show"] = { "Windows", false }, ["PopupMessage/helpheader"] = "Names", ["PopupMessage/addnick"] = "Also this name",
	["PopupMessage/removenick"] = "Take a name off", ["PopupMessage/clearnick"] = "Clear all names",
	["OriginalButtons/reminder"] = { "Jump to newest", false }, ["OriginalButtons/buttonframe"] = { "Button column", false },
	["OriginalButtons/chatmenu"] = { "Chat menu", false }, ["OriginalButtons/chatarrows"] = { "Windows with arrows", false },
	["OriginalButtons/position"] = { "Place", false }, ["OriginalButtons/alpha"] = { "How clearly", "0 is invisible, 1 is solid." },
	["ChatLog/chat"] = { "Chat", "Logs\\WoWChatLog.txt" }, ["ChatLog/combat"] = { "Combat", "Logs\\WoWCombatLog.txt" }, ["ChatLog/quiet"] = { "Don't say so in chat", false },
	["Alias/add"] = { "New alias", "Like: gg g gratz" }, ["Alias/del"] = { "Take one away", false }, ["Alias/find"] = { "Find", false }, ["Alias/list"] = "List them in chat",
	["Alias/inline"] = { "Replace while you type", false }, ["Alias/noclobber"] = { "Never overwrite one", false },
	["CustomFilters/outputchannel"] = { "Send to", false }, ["CustomFilters/outputchanneldata"] = "Name or channel",
	["CustomFilters/outputmessageonly"] = { "Only the message", "Without the channel and the name." },
	["AltNames/mainpos"] = { "Main's name", "Where it goes when someone is on an alt." }, ["AltNames/pncol"] = { "Class colour", false }, ["AltNames/colour"] = { "Colour", false },
	["SideTabs/xoffset"] = { "Sideways", false }, ["SideTabs/yoffset"] = { "Up and down", false }, ["SideTabs/spacing"] = { "Space between tabs", false },
	["SideTabs/tabwidth"] = { "Width", false }, ["SideTabs/tabheight"] = { "Height", false }, ["SideTabs/tabscale"] = { "Scale", false },
	["SideTabs/simpleskin"] = { "Plain tabs", "No tab art, a simple background." }, ["SideTabs/sizing"] = "Size", ["SideTabs/visual"] = "Look",
	["SideTabs/normalizeuiscale"] = { "Same size at every UI scale", false }, ["SideTabs/fontsize"] = { "Size", false },
	["SideTabs/fontcolor"] = { "Colour", false }, ["SideTabs/behavior"] = "Windows", ["SideTabs/undocked"] = { "Also loose windows", "Windows that are not in the main one." },
	["SideTabs/tablabels"] = "Labels", ["SideTabs/labelmode"] = { false, false }, ["SideTabs/labelsenabled"] = { "Your own label per tab", "A symbol, a coloured shape or your own text." }, ["SideTabs/help"] = "",
	["History/scrollbackhistheader"] = "Between sessions", ["LinkInfoIcons/description"] = "", ["History/scrollback"] = { "Keep the chat", "The lines are back after you log in again." },
	["History/scrollbackduration"] = { "Hours to keep it", false }, ["History/scrollbacklines"] = { "Lines per window to keep", false },
	["History/removespam"] = { "Leave out old notices", "Addon messages, and who came online or went offline." },
	["LinkInfoIcons/item"] = "Items", ["LinkInfoIcons/spell"] = "Spells", ["LinkInfoIcons/achievement"] = "Achievements", ["LinkInfoIcons/player"] = "Players",
	["LinkInfoIcons/itemLevel"] = "Item level", ["LinkInfoIcons/itemType"] = "Item type", ["LinkInfoIcons/raceLabel"] = "Race",
	["LinkInfoIcons/classIcon"] = "Class icon", ["LinkInfoIcons/classLabel"] = "Class",
	["PlayerNames/usewho"] = { "Ask the server about unknown players", "Slowly, one by one, and not kept." },
	["PlayerNames/coloreverywhere"] = { "Colour names inside messages too", false },
	["Memory/load"] = { "Load", "The saved windows, tabs and channels on this character." }, ["Memory/save"] = { "Save", "This character's windows, tabs and channels." },
	["Memory/autoload"] = { "Load when you log in", false }, ["Memory/command_header"] = "Now", ["Memory/options_header"] = "By itself",
	["Memory/info"] = "Save on the character whose chat you like, load on the others. Experimental.",
	["AltNames/find"] = { "Find a character", false }, ["AltNames/listalts"] = { "List someone's alts", false }, ["AltNames/link"] = { "Add an alt", "The alt's name, then the main's." },
	["AltNames/del"] = { "Take an alt away", false }, ["AltNames/quiet"] = { "Don't say so in chat", false }, ["AltNames/noclobber"] = { "Never change a link that is there", false },
	["AltNames/listall"] = "List all", ["AltNames/clearall"] = "Clear all", ["AltNames/fixalts"] = "Repair", ["AltNames/importheader"] = "Get them from",
	["AltNames/guildimport"] = "Guild notes", ["AltNames/ggimport"] = "Guild Greet", ["AltNames/importfromlok"] = "LOKWhoIsWho",
	["AltNames/autoguildalts"] = { "Read the guild notes by itself", false }, ["AltNames/usealtlib"] = { "What other addons know", false },
	["CustomFilters/addpattern"] = { "New rule", "Its name. It is also the text to look for, until you change that." }, ["CustomFilters/removepattern"] = { "Take a rule away", false },
	["CustomFilters/inbound"] = { "Lines you see", false }, ["CustomFilters/outbound"] = { "Lines you send", false },
	["Calm/linefade"] = "Lines also fade out by themselves after a while.", ["Calm/linefadeopen"] = "Fade old lines",
	["Mentions/info"] = "Experimental. The other player needs the addon too.",
}

------------------------------------------------------------------------
-- Modules
------------------------------------------------------------------------
local function byShortName(name)
	for _, m in private.Addon:IterateModules() do if m.moduleName == name then return m end end
end

local function isOn(m) return m:IsEnabled() and true or false end

function private.SetModule(m, on)
	private.db.profile.modules[m.moduleName] = on and 3 or 2
	if m.db then m.db.profile.on = on and true or false end
	if on then m:Enable() else m:Disable() end
end

-- The module's option table and the tables above it, or nil.
local function chainOf(m)
	for key, group in pairs(private.Options.args) do
		local opt = type(group) == "table" and group.args and group.args[m.name]
		if opt then return { private.Options, group, opt }, { key, m.name } end
	end
end

------------------------------------------------------------------------
-- Reading an Ace option table
------------------------------------------------------------------------
-- These come from the closest table above that has them, and a text in them names a method of the handler.
local INHERITED = { get = true, set = true, func = true, confirm = true, validate = true, disabled = true, hidden = true }
local METHODS = { get = true, set = true, func = true, validate = true, disabled = true, hidden = true, values = true, order = true, sorting = true }
local MODULE_AT = 3 -- the module's own table in a chain: its hidden ("while the module is off") is the page's business

local function handlerOf(chain)
	for i = #chain, 1, -1 do if chain[i].handler then return chain[i].handler end end
end

local function member(chain, info, key, ...)
	local v
	if INHERITED[key] then
		for i = #chain, 1, -1 do
			if key == "hidden" and i <= MODULE_AT then break end
			v = chain[i][key]
			if v ~= nil then break end
		end
	else
		v = chain[#chain][key]
	end
	if type(v) == "function" then return v(info, ...) end
	if type(v) == "string" and METHODS[key] then
		local h = info.handler
		if type(h) == "table" and type(h[v]) == "function" then return h[v](h, info, ...) end
		return nil
	end
	return v
end

-- The same, for drawing: an option that can't say something is drawn without it.
local function ask(...)
	local ok, a, b, c, d = pcall(member, ...)
	if ok then return a, b, c, d end
end

local function infoOf(chain, path)
	local opt = chain[#chain]
	local info = { options = private.Options, appName = "EverlookDB Chat", uiType = "dialog", uiName = "EverlookUI",
		option = opt, type = opt.type, arg = opt.arg, handler = handlerOf(chain) }
	for i, k in ipairs(path) do info[i] = k end
	return info
end

local function with(list, one)
	local t = {}
	for i, v in ipairs(list) do t[i] = v end
	t[#t + 1] = one
	return t
end

-- An option's parts that show now, in order: { chain, path, info, key, opt }.
local function children(chain, path)
	local out = {}
	local function add(args)
		for k, opt in pairs(args or {}) do
			-- (a table can have a part per chat window: only the windows there are)
			local window = type(k) == "string" and k:find("^ChatFrame%d+$") and not private.FrameList[k]
			if type(opt) == "table" and opt.type and not window then
				local c, p = with(chain, opt), with(path, k)
				local info = infoOf(c, p)
				if not ask(c, info, "hidden") then
					out[#out + 1] = { chain = c, path = p, info = info, key = tostring(k), opt = opt,
						order = tonumber((ask(c, info, "order"))) or 100, name = tostring(ask(c, info, "name") or "") }
				end
			end
		end
	end
	local opt = chain[#chain]
	add(opt.args)
	for _, args in pairs(opt.plugins or {}) do add(args) end
	table.sort(out, function(a, b)
		if (a.order < 0) ~= (b.order < 0) then return b.order < 0 end -- below zero: at the end
		if a.order ~= b.order then return a.order < b.order end
		if a.name ~= b.name then return a.name < b.name end
		return a.key < b.key
	end)
	return out
end

-- What is on a page now, as one text: when it changes, the page is built again.
local function shape(chain, path, out)
	for _, c in ipairs(children(chain, path)) do
		out[#out + 1] = c.key .. ":" .. c.opt.type
		if c.opt.type == "group" then shape(c.chain, c.path, out); out[#out + 1] = ")" end
	end
	return out
end

local function clean(s)
	s = tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")
	return s ~= "" and s or nil
end

-- Name and line of an option.
local function words(m, c)
	local name, desc = clean(c.name), clean(ask(c.chain, c.info, "desc"))
	if english then
		local w = WORDS[m.moduleName .. "/" .. c.key]
		if type(w) == "table" then
			name = w[1] or name
			if w[2] == false then desc = nil elseif w[2] then desc = w[2] end
		elseif w then
			name = w
		elseif name then
			local short = name:match("^Toggle (.+)") or name:match("^Set (.+)")
			if short then name = short:sub(1, 1):upper() .. short:sub(2) end
		end
	end
	if c.title then
		local w = english and WORDS[m.moduleName .. "/" .. c.key]
		if type(w) == "table" then w = w[1] end
		if not w then name = c.title end -- the only thing in its group: the group's name, unless it has a clear one of its own
	end
	if desc == name then desc = nil end
	return name or c.key, desc
end

------------------------------------------------------------------------
-- Drawing it
------------------------------------------------------------------------
local PERCENT = " (%)"

local function sortedValues(c)
	local values = ask(c.chain, c.info, "values")
	local list = {}
	if type(values) ~= "table" then return list end
	local media = tostring(c.opt.dialogControl or ""):find("^LSM30_") -- a font or sound: its name is what is kept
	local font = c.opt.dialogControl == "LSM30_Font"
	local order = ask(c.chain, c.info, "sorting")
	if type(order) == "table" then
		for _, k in ipairs(order) do if values[k] ~= nil then list[#list + 1] = { value = k, text = tostring(values[k]) } end end
		return list
	end
	for k, v in pairs(values) do list[#list + 1] = { value = k, text = media and tostring(k) or tostring(v), font = font and v or nil } end
	table.sort(list, function(a, b)
		if type(a.value) == "number" and type(b.value) == "number" then return a.value < b.value end
		local x, y = tostring(a.value):match("^ChatFrame(%d+)$"), tostring(b.value):match("^ChatFrame(%d+)$")
		if x and y then return tonumber(x) < tonumber(y) end
		if a.text:lower() ~= b.text:lower() then return a.text:lower() < b.text:lower() end
		return tostring(a.value) < tostring(b.value)
	end)
	return list
end

local draw = {}

-- What every control needs: its words, whether it can be used, how to read and change it.
local function bind(m, c)
	local label, desc = words(m, c)
	local b = { label = label, desc = desc, keywords = { m.moduleName, c.key } }
	b.disabled = function() return ask(c.chain, c.info, "disabled") and true or false end
	b.after = function() private:UpdateOptions() end
	-- true when it was taken
	b.write = function(...)
		local ok, why = pcall(member, c.chain, c.info, "validate", ...)
		if ok and (type(why) == "string" or why == false) then
			app:Print(type(why) == "string" and why or (label .. ": that doesn't work."))
			return false
		end
		member(c.chain, c.info, "set", ...)
		return true
	end
	return b
end

function draw.toggle(stack, m, c)
	local b = bind(m, c)
	b.get = function() return ask(c.chain, c.info, "get") and true or false end
	b.set = function(on) b.write(on and true or false) end
	return UI.Toggle(stack, b)
end

function draw.range(stack, m, c)
	local b, o = bind(m, c), c.opt
	local lo, hi = o.softMin or o.min or 0, o.softMax or o.max or 100
	local step = o.step or o.bigStep or (hi - lo <= 20 and 0.1 or 1)
	local k = o.isPercent and 100 or 1
	if o.isPercent then b.label = b.label .. PERCENT end
	b.min, b.max, b.step = lo * k, hi * k, step * k
	b.fmt = b.step >= 1 and b.step % 1 == 0 and "%d" or b.step * 10 % 1 == 0 and "%.1f" or "%.2f"
	b.get = function() return (tonumber((ask(c.chain, c.info, "get"))) or lo) * k end
	b.set = function(v) b.write(v / k) end
	return UI.Slider(stack, b)
end

function draw.color(stack, m, c)
	local b = bind(m, c)
	b.hasAlpha = c.opt.hasAlpha and true or false
	b.get = function()
		local r, g, bl, a = ask(c.chain, c.info, "get")
		return { r or 1, g or 1, bl or 1, a or 1 }
	end
	b.set = function(v) b.write(v[1], v[2], v[3], v[4]) end
	return UI.Color(stack, b)
end

function draw.select(stack, m, c)
	local b = bind(m, c)
	b.items = function() return sortedValues(c) end
	b.get = function() local v = ask(c.chain, c.info, "get") if v == false then return nil end return v end
	local sound = c.opt.dialogControl == "LSM30_Sound"
	b.set = function(v)
		if v == nil then return end
		b.write(v)
		if sound then private:PlaySound(v) end -- hear what you chose
	end
	return UI.Dropdown(stack, b)
end

function draw.multiselect(stack, m, c)
	local b = bind(m, c)
	if c.opt.tristate then -- on, off, or as the game does it: a row for each
		for _, it in ipairs(sortedValues(c)) do
			UI.Dropdown(stack, { label = b.label .. ": " .. it.text, disabled = b.disabled, after = b.after, width = 170, keywords = b.keywords,
				items = { { value = "on", text = "Always" }, { value = "off", text = "Never" }, { value = "game", text = "As the game does it" } },
				get = function() local v = ask(c.chain, c.info, "get", it.value) return v and "on" or v == false and "off" or "game" end,
				set = function(v) local t if v == "on" then t = true elseif v == "off" then t = false end b.write(it.value, t) end })
		end
		return
	end
	b.items = function() return sortedValues(c) end
	b.get = function(v) return ask(c.chain, c.info, "get", v) and true or false end
	b.set = function(v, on) b.write(v, on and true or false) end
	return UI.Chips(stack, b)
end

function draw.input(stack, m, c)
	local b = bind(m, c)
	local usage = clean(c.opt.usage)
	b.placeholder = usage and usage ~= "<string>" and usage or nil
	b.width = 260
	local get
	for i = #c.chain, 1, -1 do get = c.chain[i].get if get ~= nil then break end end
	if get then
		b.get = function() local v = ask(c.chain, c.info, "get") return v ~= nil and tostring(v) or "" end
		b.set = function(v) b.write(v) end
	else -- something to do with what you type (add, find): Enter
		b.write, b.run = nil, b.write
		b.clear = false
		b.placeholder = b.placeholder or "Enter"
		b.onEnter = function(text, box)
			if clean(text) and b.run(text) then box:SetText("") end
			b.after()
		end
	end
	return UI.Input(stack, b)
end

function draw.description(stack, m, c)
	local own = english and WORDS[m.moduleName .. "/" .. c.key]
	if own then return own ~= "" and UI.Note(stack, own) or nil end
	local text = clean(c.name)
	if not text or text == clean(m:GetDescription()) then return end
	return UI.Note(stack, function() return clean(ask(c.chain, c.info, "name")) or "" end)
end

-- Buttons next to each other, as many as fit in a row.
local function buttons(stack, m, list)
	local row, used = {}, 0
	local function flush()
		if #row == 0 then return end
		local defs, live = {}, row
		for i, r in ipairs(row) do defs[i] = r.def end
		defs.refresh = function(f)
			for i, r in ipairs(live) do f.buttons[i]:SetUsable(not r.disabled()) end
		end
		UI.ButtonRow(stack, defs)
		row, used = {}, 0
	end
	for _, c in ipairs(list) do
		local b = bind(m, c)
		local width = math.max(120, #b.label * 7 + 28)
		if used > 0 and used + width > stack.width then flush() end
		used = used + width + 8
		row[#row + 1] = { disabled = b.disabled, def = { label = b.label, desc = b.desc, width = width,
			confirm = ask(c.chain, c.info, "confirm") and true or nil,
			onClick = function() member(c.chain, c.info, "func"); b.after() end } }
	end
	flush()
end

-- A group that is one short name and its switch (a channel): one row.
local function nameRow(stack, m, c, kids)
	local text, switch
	for _, k in ipairs(kids) do
		if k.opt.type == "input" then text = k elseif k.opt.type == "toggle" then switch = k end
	end
	if #kids ~= 2 or not (text and switch) then return false end
	local T = stack.T
	local f = CreateFrame("Frame")
	f:SetParent(stack.parent)
	f.eluiRow = true
	local label = UI.Text(f, T.font, T.text)
	label:SetPoint("LEFT", 0, 0)
	label:SetPoint("RIGHT", -190, 0)
	label:SetWordWrap(false)
	label:SetText(clean(c.name) or c.key)
	local bText, bOn = bind(m, text), bind(m, switch)
	local box = UI.EditBox(f, 120, 24)
	box:SetPoint("RIGHT", -52, 0)
	local on = CreateFrame("Button", nil, f)
	on:SetSize(44, 28)
	on:SetPoint("RIGHT", 0, 0)
	local pill = UI.Switch(on, T)
	pill:SetPoint("RIGHT", 0, 0)
	local function get() local v = ask(text.chain, text.info, "get") return v ~= nil and tostring(v) or "" end
	local function getOn() return ask(switch.chain, switch.info, "get") and true or false end
	function f:Refresh()
		if not box:HasFocus() then box:SetText(get()) end
		pill:SetOn(getOn())
	end
	box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	box:SetScript("OnEscapePressed", function(self) self:SetText(get()); self:ClearFocus() end)
	box:HookScript("OnEditFocusLost", function(self) if self:GetText() ~= get() then bText.write(self:GetText()) end end)
	on:SetScript("OnClick", function() bOn.write(not getOn()); f:Refresh() end)
	stack:Add(f, 34, 0)
	f:Refresh()
	return true
end

-- A channel of your own: its short name in one box (the table has a box to add one and a button to take it off).
local function nickRow(stack, m, c, kids)
	local add, remove
	for _, k in ipairs(kids) do
		if k.key == "addnick" then add = k elseif k.key == "removenick" then remove = k end
	end
	if #kids ~= 2 or not (add and remove) then return false end
	local b = bind(m, add)
	UI.Input(stack, { label = clean(c.name) or c.key, width = 160, placeholder = "Its own name", after = b.after,
		get = function() return ask(add.chain, add.info, "get") or "" end,
		set = function(v) if clean(v) then b.write(clean(v)) else member(remove.chain, remove.info, "func") end end })
	return true
end

-- Where something is shown (LibSink's table: a switch per place, of which one is on): one list.
local function placeRow(stack, m, c, kids)
	local places, rest = {}, {}
	for _, k in ipairs(kids) do
		if k.key == "Sticky" or k.key == "ScrollArea" then rest[#rest + 1] = k
		elseif k.opt.type == "toggle" then places[#places + 1] = k end
	end
	if #rest ~= 2 or #places < 3 then return false end
	local items = {}
	for i, k in ipairs(places) do items[i] = { value = k.key, text = clean(k.name) or k.key } end
	UI.Dropdown(stack, { label = english and "Shown in" or c.name, items = items, disabled = function() return ask(c.chain, c.info, "disabled") and true or false end,
		get = function() for _, k in ipairs(places) do if ask(k.chain, k.info, "get") == true then return k.key end end end,
		set = function(v) for _, k in ipairs(places) do if k.key == v then member(k.chain, k.info, "set", true) end end end,
		after = function() private:UpdateOptions() end })
	for _, k in ipairs(rest) do
		if not ask(k.chain, k.info, "disabled") then draw[k.opt.type](stack, m, k) end
	end
	return true
end

-- Many buttons that only differ by name (the text codes): small ones in a few lines, "%tn target name".
local MANY = 12
local function codes(stack, list)
	local items, byKey = {}, {}
	for i, c in ipairs(list) do
		local what, code = c.name:match("^(.-)%s*%(?(%%%w+)%)?$")
		what = (what or c.name):gsub("(%l)(%u)", "%1 %2"):lower():gsub("possesive", "possessive")
		items[i] = { value = c.key, text = code and (code .. "  " .. what) or c.name }
		byKey[c.key] = c
	end
	table.sort(items, function(a, b) return a.text < b.text end)
	UI.Chips(stack, { label = english and "Click one to put it in the chat box" or "", items = items, get = function() return false end,
		set = function(key, on) if on then local c = byKey[key] member(c.chain, c.info, "func") end end })
end

local LONG = 160 -- a longer explanation goes to the end of the page: what you can set comes first
local function drawAll(stack, m, chain, path, skipDesc)
	local pending, later = {}, {}
	local function flush()
		if #pending > MANY then codes(stack, pending) elseif #pending > 0 then buttons(stack, m, pending) end
		pending = {}
	end
	for _, c in ipairs(children(chain, path)) do
		if c.opt.type == "execute" then
			pending[#pending + 1] = c
		else
			flush()
			if c.opt.type == "group" then
				local kids = children(c.chain, c.path)
				if #kids == 1 and draw[kids[1].opt.type] and kids[1].opt.type ~= "description" then
					local k = kids[1] -- one thing to set: a row with the group's name
					local own = setmetatable({ title = (words(m, c)) }, { __index = k })
					draw[k.opt.type](stack, m, own)
				elseif #kids > 0 and not (nameRow(stack, m, c, kids) or nickRow(stack, m, c, kids)) then
					local name, desc = words(m, c)
					if desc == skipDesc then desc = nil end
					UI.Header(stack, name, desc)
					if not placeRow(stack, m, c, kids) then drawAll(stack, m, c.chain, c.path) end
				end
			elseif c.opt.type == "description" and #path == MODULE_AT - 1 and #c.name > LONG and not WORDS[m.moduleName .. "/" .. c.key] then
				later[#later + 1] = c
			elseif c.opt.type == "header" then
				local name = words(m, c)
				if clean(c.name) then UI.Header(stack, name) end
			elseif draw[c.opt.type] then
				draw[c.opt.type](stack, m, c)
			end
		end
	end
	flush()
	if #later > 0 then
		UI.Header(stack, english and "How it works" or "?")
		for _, c in ipairs(later) do draw.description(stack, m, c) end
	end
end

------------------------------------------------------------------------
-- The pages
------------------------------------------------------------------------
local pageOf, moduleOf, textOf = {}, {}, {} -- by module; by page; by module { name, line }

function private.ModuleText(m)
	local t = textOf[m]
	return t and t[1] or m.moduleName, t and t[2] or m:GetDescription()
end

local function shapeOf(m)
	if not isOn(m) then return "off" end
	local chain, path = chainOf(m)
	return chain and table.concat(shape(chain, path, {}), " ") or ""
end

local function modulePage(m)
	return function(stack, _, section)
		local name, line = private.ModuleText(m)
		UI.BackLink(stack)
		UI.Toggle(stack, { label = name, desc = line, search = false, get = function() return isOn(m) end,
			set = function(on) private.SetModule(m, on) end, after = function() private:UpdateOptions() end })
		section.shape = shapeOf(m)
		if not isOn(m) then
			UI.Note(stack, "Its settings are here once it is on.")
			return
		end
		local chain, path = chainOf(m)
		drawAll(stack, m, chain, path, clean(m:GetDescription()))
	end
end

-- Has something to set. Asked when a card is drawn: some modules make their options when they start.
local function hasSettings(m)
	if not pageOf[m] then return false end
	if not isOn(m) then return true end
	local chain, path = chainOf(m)
	for _, c in ipairs(children(chain, path)) do
		if c.opt.type ~= "description" and (c.opt.type ~= "group" or #children(c.chain, c.path) > 0) then return true end
	end
	return false
end

local function cardsPage(g)
	return function(stack)
		UI.Cards(stack, {
			items = g.modules,
			title = function(m) return (private.ModuleText(m)) end,
			detail = function(m) return (select(2, private.ModuleText(m))) end,
			toggle = { get = isOn, set = private.SetModule },
			more = hasSettings,
			onClick = function(m) app:Open(pageOf[m]) end,
		})
	end
end

-- on, all of one page's modules
function private.GroupCounts(id)
	for _, g in ipairs(GROUPS) do
		if g.id == id then
			local on = 0
			for _, m in ipairs(g.modules or {}) do if isOn(m) then on = on + 1 end end
			return on, #(g.modules or {})
		end
	end
	return 0, 0
end

local function profilesPage(stack)
	local db = private.db
	local function names(others)
		local list, now = {}, db:GetCurrentProfile()
		for _, n in ipairs(db:GetProfiles()) do if not others or n ~= now then list[#list + 1] = { value = n, text = n } end end
		table.sort(list, function(a, b) return a.text:lower() < b.text:lower() end)
		return list
	end
	local function redraw() stack:RefreshAll() end
	UI.Dropdown(stack, { label = "Profile", desc = "The settings this character uses. Characters with the same profile share them.",
		items = function() return names() end, get = function() return db:GetCurrentProfile() end,
		set = function(v) if v and v ~= db:GetCurrentProfile() then db:SetProfile(v) end end })
	local function create(text, box)
		text = clean(text)
		if not text then return end
		if #text > 50 then app:Print("A profile's name can be 50 letters at most.") return end
		db:SetProfile(text)
		box:SetText("")
		box:ClearFocus()
		redraw()
	end
	UI.Input(stack, { label = "New profile", desc = "Starts with the standard settings.", placeholder = "Name", onEnter = create, clear = false,
		button = { label = "Create", width = 80, onClick = create } })
	UI.Dropdown(stack, { label = "Copy from", desc = "Replaces this profile's settings with another one's.", placeholder = "Choose a profile",
		items = function() return names(true) end, get = function() return nil end, disabled = function() return #names(true) == 0 end,
		set = function(v) if v then db:CopyProfile(v); app:Print("Copied the settings of " .. v .. ".") end end })
	UI.Header(stack, "Clean up")
	local victim
	UI.Dropdown(stack, { label = "Delete a profile", placeholder = "Choose a profile", items = function() return names(true) end,
		get = function() return victim end, set = function(v) victim = v end, disabled = function() return #names(true) == 0 end })
	UI.ButtonRow(stack, {
		{ label = "Delete it", width = 120, confirm = true, onClick = function()
			if victim and victim ~= db:GetCurrentProfile() then db:DeleteProfile(victim, true) end
			victim = nil
			redraw()
		end },
		{ label = "Reset this profile", width = 170, confirm = true, desc = "Every setting back to the standard one.", onClick = function() db:ResetProfile(); redraw() end },
		refresh = function(f) f.buttons[1]:SetUsable(victim ~= nil) end,
	})
end

-- Once the modules are there: a page per group, and a page per module that has options (under its group's).
function private.MakeSettingsPages()
	if private.pagesMade then return end
	private.pagesMade = true
	local seen = {}
	for _, g in ipairs(GROUPS) do
		g.modules = {}
		for _, e in ipairs(g) do
			local m = byShortName(e[1])
			if m then
				seen[m] = true
				g.modules[#g.modules + 1] = m
				if english then textOf[m] = { e[2], e[3] } end
			end
		end
	end
	local tools = GROUPS[#GROUPS]
	for _, m in private.Addon:IterateModules() do if not seen[m] then tools.modules[#tools.modules + 1] = m end end -- a new one
	for _, g in ipairs(GROUPS) do
		app:Section(g.id, g.title, cardsPage(g), { icon = g.icon, desc = g.desc, group = "main" })
		for _, m in ipairs(g.modules) do
			local chain, path = chainOf(m)
			if chain then
				if not textOf[m] then textOf[m] = { clean(ask(chain, infoOf(chain, path), "name")) or m.moduleName, m:GetDescription() } end
				local id = m.moduleName:lower()
				app:Section(id, (private.ModuleText(m)), modulePage(m), { parent = g.id, icon = g.icon, desc = "", group = "main" })
				pageOf[m], moduleOf[id] = id, m
			end
		end
	end
	app:Section("profiles", "Profiles", profilesPage, { icon = "user", desc = "Different settings for different characters.", group = "settings" })
end

-- Something changed: the open page reads its values again, or is built again when what is on it changed. Once per frame.
local waiting
function private:UpdateOptions()
	if waiting or not (app and app:IsShown()) then return end
	waiting = true
	C_Timer.After(0, function()
		waiting = nil
		if not app:IsShown() then return end
		local id = app.current
		local m, s = moduleOf[id], app.sections[id]
		if m and s and s.shape and s.shape ~= shapeOf(m) then app:RebuildSection(id) else app:Refresh() end
	end)
end

-- Opens a module's page, or one of the pages above; nothing named: the one shown last.
function private.OpenSettings(name)
	local m = name and byShortName(name)
	app:Open(m and pageOf[m] or name)
end

function private:ToggleOptionsWindow() app:Toggle() end
function private:IsOptionsWindowShown() return app:IsShown() end
EverlookDBChat_ToggleOptionsWindow = function() app:Toggle() end

table.insert(private.EnableTasks, 1, private.MakeSettingsPages)
