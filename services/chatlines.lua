---------------------------------------------------------------------------------
--
-- EverlookDB Chat, a modified version of Prat-3.0 (GPL-3.0).
-- This file is new in EverlookDB Chat. License: GPL-3.0, see LICENSE.txt.
--
-- Chat lines as data, for the search and the chat lines window (no UI here):
--
--   * Runs(raw): a chat line cut into its visible text (with the colour each part is drawn in) and its codes
--     (links, icons), so the same line can be drawn again with the searched words marked;
--   * Plain(raw): the text as you read it: no colour codes, a link is its text ("[Linen Cloth]");
--   * Mark(raw, query, opt): the line again, every match of query (any case) in the mark colour. Colours are written
--     flat (|c...|r, never one inside another), so the line looks the same as before apart from the marks;
--   * Parse(entry): one line of a chat window's history with its time, channel, sender and text;
--   * Filter(lines, query, hidden): the lines that match, in a job that runs a few milliseconds per frame when
--     there are many (Job).
---------------------------------------------------------------------------------

local _, private = ...

local issecretvalue = issecretvalue or function()
	return false
end

local L = {}
private.ChatLines = L

local find, sub, lower, byte = string.find, string.sub, string.lower, string.byte

-- Cuts raw into runs: { text = "visible", color = "ffrrggbb" or nil } and { code = "|H...|h", kind = "link"/"close"/
-- "icon"/"k" }. Returns runs, plain, links (each { kind = "player", arg = "Name-Realm:...", from, to }: the plain
-- positions of the link's text).
function L.Runs(raw)
	local runs, parts, links = {}, {}, {}
	local stack = {}
	local plainLen = 0
	local open -- the link whose text we are in
	local i, n = 1, #raw
	local function text(t)
		if t == "" then return end
		local last = runs[#runs]
		local color = stack[#stack]
		if last and last.text and last.color == color then
			last.text = last.text .. t
		else
			runs[#runs + 1] = { text = t, color = color }
		end
		parts[#parts + 1] = t
		plainLen = plainLen + #t
	end
	while i <= n do
		local at = find(raw, "|", i, true)
		if not at then
			text(sub(raw, i))
			break
		end
		if at > i then text(sub(raw, i, at - 1)) end
		local c = sub(raw, at + 1, at + 1)
		if c == "|" then
			text("|")
			i = at + 2
		elseif c == "c" and find(raw, "^%x%x%x%x%x%x%x%x", at + 2) then
			stack[#stack + 1] = lower(sub(raw, at + 2, at + 9))
			i = at + 10
		elseif c == "r" then
			stack[#stack] = nil
			i = at + 2
		elseif c == "H" then
			local close = find(raw, "|h", at + 2, true)
			if not close then
				text(sub(raw, at))
				break
			end
			local target = sub(raw, at + 2, close - 1)
			runs[#runs + 1] = { code = sub(raw, at, close + 1), kind = "link" }
			local kind, arg = target:match("^([^:]+):?(.*)$")
			open = { kind = kind or target, arg = arg or "", from = plainLen + 1 }
			i = close + 2
		elseif c == "h" then
			runs[#runs + 1] = { code = "|h", kind = "close" }
			if open then
				open.to = plainLen
				links[#links + 1] = open
				open = nil
			end
			i = at + 2
		elseif c == "T" or c == "A" then
			local close = find(raw, c == "T" and "|t" or "|a", at + 2, true)
			if not close then
				text(sub(raw, at))
				break
			end
			runs[#runs + 1] = { code = sub(raw, at, close + 1), kind = "icon", at = plainLen }
			i = close + 2
		elseif c == "K" then
			local close = find(raw, "|k", at + 2, true)
			if not close then
				text(sub(raw, at))
				break
			end
			-- a Battle.net name: the game draws it, an addon can't read it
			runs[#runs + 1] = { code = sub(raw, at, close + 1), kind = "k", at = plainLen }
			text("")
			parts[#parts + 1] = "???"
			plainLen = plainLen + 3
			runs[#runs].len = 3
			i = close + 2
		elseif c == "n" then
			text(" ")
			i = at + 2
		else
			text("|")
			i = at + 1
		end
	end
	return runs, table.concat(parts), links
end

-- The same text as Runs gives, with the string library alone (many lines at once: several times faster).
local gsub = string.gsub
function L.Plain(raw)
	if type(raw) ~= "string" or issecretvalue(raw) then return "" end
	if not find(raw, "|", 1, true) then return raw end
	local bars = find(raw, "||", 1, true)
	local s = bars and gsub(raw, "||", "\1") or raw
	s = gsub(s, "|c%x%x%x%x%x%x%x%x", "")
	s = gsub(s, "|r", "")
	if find(s, "|H", 1, true) then
		s = gsub(s, "|H.-|h", "")
		s = gsub(s, "|h", "")
	end
	if find(s, "|[TAKn]") then
		s = gsub(s, "|T.-|t", "")
		s = gsub(s, "|A.-|a", "")
		s = gsub(s, "|K.-|k", "???")
		s = gsub(s, "|n", " ")
	end
	return bars and (gsub(s, "\1", "|")) or s
end

-- The start and end (plain positions) of every match of q (lower case) in low (the plain text in lower case).
function L.Matches(low, q, out)
	out = out or {}
	if not q or q == "" then return out end
	local init = 1
	while true do
		local s, e = find(low, q, init, true)
		if not s then break end
		out[#out + 1] = s
		out[#out + 1] = e
		init = e + 1
	end
	return out
end

local function escape(t) return (t:gsub("|", "||")) end

-- The runs between plain positions from and to drawn again, with the plain ranges in marks ({ s1, e1, s2, e2, ... })
-- in opt.hl. opt.codes = false leaves links out (a list row that isn't clicked through); icons stay.
function L.Emit(runs, from, to, marks, opt)
	opt = opt or {}
	local out = {}
	local pos = 0 -- plain characters before this run
	local m = 1 -- the next mark
	local hl = opt.hl or "ffffd200"
	local codes = opt.codes ~= false
	for _, r in ipairs(runs) do
		if r.text then
			local s, e = pos + 1, pos + #r.text
			pos = e
			local a, b = math.max(s, from), math.min(e, to)
			while a <= b do
				while marks and marks[m + 1] and marks[m + 1] < a do m = m + 2 end
				local ms, me = marks and marks[m], marks and marks[m + 1]
				local piece, color
				if ms and ms <= a then -- inside a mark
					local stop = math.min(b, me)
					piece, color = sub(r.text, a - s + 1, stop - s + 1), hl
					a = stop + 1
				else
					local stop = (ms and ms <= b) and ms - 1 or b
					piece, color = sub(r.text, a - s + 1, stop - s + 1), r.color
					a = stop + 1
				end
				if color then
					out[#out + 1] = "|c" .. color .. escape(piece) .. "|r"
				else
					out[#out + 1] = escape(piece)
				end
			end
		elseif r.kind == "k" then
			local s = pos + 1
			pos = pos + (r.len or 0)
			if s >= from and s <= to then out[#out + 1] = r.code end
		elseif r.kind == "icon" then
			if pos + 1 >= from and pos <= to then out[#out + 1] = r.code end
		elseif codes and from <= 1 then
			out[#out + 1] = r.code
		end
	end
	return table.concat(out)
end

-- raw with every match of query marked. Returns the new text and the number of matches (0: raw unchanged).
function L.Mark(raw, query, opt)
	if type(raw) ~= "string" or issecretvalue(raw) or not query or query == "" then return raw, 0 end
	local runs, plain = L.Runs(raw)
	local marks = L.Matches(lower(plain), lower(query))
	if #marks == 0 then return raw, 0 end
	return L.Emit(runs, 1, #plain, marks, opt), #marks / 2
end

-- raw with every match of query marked. Returns the new text and the number of matches (0: raw unchanged).
-- Only the part a search looks in is marked (from the sender's name on: not the time or the channel).
function L.MarkEntry(entry, query, opt)
	local line = L.Line(entry)
	local raw = entry and entry.message
	if not line or not query or query == "" then return raw, 0 end
	local marks = L.LineMarks(line, lower(query))
	if #marks == 0 then return raw, 0 end
	return L.Emit(L.Runs(raw), 1, #line.plain, marks, opt), #marks / 2
end

-- The plain positions of the matches of q (lower case) in a line.
function L.LineMarks(line, q, out)
	out = L.Matches(line.low, q, out)
	local shift = line.lowFrom - 1
	if shift ~= 0 then
		for i = 1, #out do out[i] = out[i] + shift end
	end
	return out
end

--[[------------------------------------------------
	One line: time, channel, sender, text
------------------------------------------------]] --

-- Chat types, as the game tells them apart, to the name a player knows them by.
local TYPE_NAMES = {
	SAY = "Say", YELL = "Yell", EMOTE = "Emote", TEXT_EMOTE = "Emote", GUILD = "Guild", OFFICER = "Officer",
	PARTY = "Party", PARTY_LEADER = "Party", RAID = "Raid", RAID_LEADER = "Raid", RAID_WARNING = "Raid warning",
	INSTANCE_CHAT = "Instance", INSTANCE_CHAT_LEADER = "Instance", BATTLEGROUND = "Battleground",
	BATTLEGROUND_LEADER = "Battleground", WHISPER = "Whisper", WHISPER_INFORM = "Whisper", AFK = "Whisper",
	DND = "Whisper", BN_WHISPER = "Whisper", BN_WHISPER_INFORM = "Whisper", SYSTEM = "System",
	LOOT = "Loot", MONEY = "Loot", CURRENCY = "Loot", SKILL = "Skill", TRADESKILLS = "Skill",
	COMBAT_XP_GAIN = "Experience", COMBAT_HONOR_GAIN = "Honor", COMBAT_FACTION_CHANGE = "Reputation",
	MONSTER_SAY = "NPC", MONSTER_YELL = "NPC", MONSTER_EMOTE = "NPC", MONSTER_WHISPER = "NPC", MONSTER_PARTY = "NPC",
	RAID_BOSS_EMOTE = "NPC", RAID_BOSS_WHISPER = "NPC", ACHIEVEMENT = "Achievement", GUILD_ACHIEVEMENT = "Achievement",
	CHANNEL = "Channel", BN_INLINE_TOAST_ALERT = "Friends", CHANNEL_NOTICE = "System", CHANNEL_NOTICE_USER = "System",
	IGNORED = "System", ERRORS = "System",
}
L.TYPE_NAMES = TYPE_NAMES

-- The order colours are compared in, when a line carries no chat type (some addons add lines without one).
local COLOR_ORDER = { "SAY", "YELL", "GUILD", "OFFICER", "PARTY", "PARTY_LEADER", "RAID", "RAID_LEADER",
	"RAID_WARNING", "INSTANCE_CHAT", "WHISPER", "BN_WHISPER", "EMOTE", "SYSTEM", "LOOT", "MONEY", "SKILL",
	"COMBAT_XP_GAIN", "COMBAT_FACTION_CHANGE", "MONSTER_SAY", "MONSTER_YELL" }

local typeById
local function typeOfId(id)
	if not typeById then
		typeById = {}
		for k, v in pairs(ChatTypeInfo or {}) do
			if type(v) == "table" and type(v.id) == "number" then typeById[v.id] = k end
		end
	end
	return typeById[id]
end

local function typeOfColor(r, g, b)
	if type(r) ~= "number" or issecretvalue(r) then return nil end
	for _, k in ipairs(COLOR_ORDER) do
		local info = ChatTypeInfo and ChatTypeInfo[k]
		if info and info.r and math.abs(info.r - r) < 0.01 and math.abs(info.g - g) < 0.01 and math.abs(info.b - b) < 0.01 then
			return k
		end
	end
	return nil
end

-- A channel's own name ("Trade" for "2. Trade - City").
local function channelName(num, shown)
	local name
	if num and GetChannelName then
		local _, n = GetChannelName(num)
		if type(n) == "string" and not issecretvalue(n) and n ~= "" then name = n end
	end
	name = name or (shown or ""):gsub("^%[", ""):gsub("%]$", ""):gsub("^%d+%.%s*", "")
	name = name:gsub("%s+%-%s+.*$", "")
	return name ~= "" and name or ("Channel " .. tostring(num or "?"))
end

-- The time as the line shows it ("[20:14]" from the Timestamps module): its plain length and the time text.
local function leadingTime(plain)
	local t = plain:match("^%[?(%d%d?:%d%d[:%d]*%s?[AaPp]?[Mm]?)%]?%s?")
	if t then
		local len = #plain:match("^%[?%d%d?:%d%d[:%d]*%s?[AaPp]?[Mm]?%]?%s?")
		return len, (t:gsub("%s+$", ""))
	end
	return 0, nil
end

-- One history entry as a line for the list: nil for a line addons can't read (a secret value).
-- { entry, raw, plain, low, time, type, channel (name), key (channel key, lower case), sender (plain name),
--   senderFrom/senderTo, bodyFrom (plain positions), r, g, b }
function L.Parse(entry)
	local raw = entry and entry.message
	if type(raw) ~= "string" or issecretvalue(raw) then return nil end
	-- the channel and the sender link: their starts marked (\2, \3) to find them in the plain text, one pass
	local cs, _, carg, cshown = find(raw, "|Hchannel:([^|]*)|h(.-)|h")
	local ps, _, kind, parg, pshown = find(raw, "|H(B?N?player):([^|]*)|h(.-)|h")
	local plain
	if cs or ps then
		local m = raw
		if ps then m = sub(m, 1, ps - 1) .. "\3" .. sub(m, ps) end
		if cs then m = sub(m, 1, cs - 1) .. "\2" .. sub(m, cs) end
		plain = L.Plain(m)
		local at2 = cs and find(plain, "\2", 1, true)
		if at2 then plain = sub(plain, 1, at2 - 1) .. sub(plain, at2 + 1) end
		local at3 = ps and find(plain, "\3", 1, true)
		if at3 then plain = sub(plain, 1, at3 - 1) .. sub(plain, at3 + 1) end
		cs, ps = at2, at3
	else
		plain = L.Plain(raw)
	end
	local line = { entry = entry, raw = raw, plain = plain, r = entry.r, g = entry.g, b = entry.b }
	if issecretvalue(line.r) then line.r, line.g, line.b = nil, nil, nil end

	-- time: as shown in the line, else when the line was saved (lines from last session)
	local tlen, t = leadingTime(plain)
	line.time = t
	if not t and type(entry.serverTime) == "number" and date then line.time = date("%H:%M", entry.serverTime) end

	-- chat type: from the game's id on the line, else its channel link, else its colour, else words in it
	local extra = entry.extraData
	local id = type(extra) == "table" and extra[1]
	local ctype = type(id) == "number" and not issecretvalue(id) and typeOfId(id) or nil
	local bodyFrom = tlen + 1
	if cs then
		local num = tonumber(carg:match("(%d+)$") or "")
		if num then
			line.channel = channelName(num, L.Plain(cshown))
			ctype = ctype or "CHANNEL"
		elseif carg ~= "" then
			local up = carg:upper():gsub("^CHANNEL:", "")
			ctype = ctype or (TYPE_NAMES[up] and up) or nil
		end
		local from = cs
		if from <= bodyFrom + 1 then bodyFrom = math.max(bodyFrom, from + #L.Plain(cshown)) end
	end
	if ps then
		local shownPlain = L.Plain(pshown)
		local from = ps
		local to = from + #shownPlain - 1
		line.sender = shownPlain:gsub("^%[", ""):gsub("%]$", "")
		line.senderName = kind == "player" and parg:match("^([^:]+)") or nil
		line.senderFrom, line.senderTo = from, to
		-- the text starts after "Name: ", "Name says: ", "Name whispers: "
		local after = sub(plain, to + 1, to + 24)
		local colon = after:find(": ", 1, true) or (after:sub(1, 1) == ":" and 1)
		if colon then
			bodyFrom = to + colon + (after:sub(colon + 1, colon + 1) == " " and 2 or 1)
		else
			bodyFrom = to + 1
		end
		local lowAfter = after:lower()
		if not ctype then
			if lowAfter:find("^%]?%s*whispers") then ctype = "WHISPER"
			elseif lowAfter:find("^%]?%s*says") then ctype = "SAY"
			elseif lowAfter:find("^%]?%s*yells") then ctype = "YELL" end
		end
	end
	if not ctype then
		ctype = typeOfColor(line.r, line.g, line.b)
		if ctype == "WHISPER" or not ctype then
			if plain:find("^" .. (t and ".-%s" or "") .. "To %[") then ctype = "WHISPER" end
		end
	end
	line.type = ctype
	line.channel = line.channel or TYPE_NAMES[ctype or ""] or "Other"
	line.key = lower(line.channel)
	while sub(plain, bodyFrom, bodyFrom) == " " do bodyFrom = bodyFrom + 1 end
	line.bodyFrom = bodyFrom
	-- a search looks at the name and the text, not at the time or the channel
	line.lowFrom = math.min(line.senderFrom or bodyFrom, #plain + 1)
	line.low = lower(sub(plain, line.lowFrom))
	return line
end

-- A history entry's line (L.Parse), kept until its message changes. nil for a line addons can't read.
local cache = setmetatable({}, { __mode = "k" })
function L.Line(entry)
	local msg = entry and entry.message
	if type(msg) ~= "string" or issecretvalue(msg) then return nil end
	local c = cache[entry]
	if c and c.raw == msg then return c end
	c = L.Parse(entry)
	cache[entry] = c
	return c
end

-- The lines of a chat window's history, oldest first. Returns lines, skipped (lines hidden from addons).
-- parse = false keeps only { entry } (parsed later, a few at a time, by Job).
function L.Collect(chatFrame, parse)
	local lines, skipped = {}, 0
	local buffer = chatFrame and chatFrame.historyBuffer
	if not (buffer and chatFrame.GetNumMessages) then return lines, 0 end
	local n = chatFrame:GetNumMessages()
	for i = n, 1, -1 do
		local entry = buffer:GetEntryAtIndex(i)
		if entry then
			if parse == false then
				lines[#lines + 1] = { entry = entry }
			else
				local line = L.Line(entry)
				if line then lines[#lines + 1] = line else skipped = skipped + 1 end
			end
		end
	end
	return lines, skipped
end

-- Does line pass: not in a hidden channel, and (with a query, lower case) its plain text has it.
function L.Passes(line, q, hidden)
	if hidden and hidden[line.key] then return false end
	if q and q ~= "" then return find(line.low, q, 1, true) ~= nil end
	return true
end

-- The indexes (into lines) of the lines that pass, and per channel key how many lines match the query (hidden or
-- not: the channel filter shows them).
function L.Filter(lines, query, hidden)
	local q = query and lower(query) or ""
	local out, counts = {}, {}
	for i, line in ipairs(lines) do
		if q == "" or find(line.low, q, 1, true) then
			counts[line.key] = (counts[line.key] or 0) + 1
			if not (hidden and hidden[line.key]) then out[#out + 1] = i end
		end
	end
	return out, counts
end

--[[------------------------------------------------
	Work spread over frames
------------------------------------------------]] --

local clock = debugprofilestop or function() return os.clock() * 1000 end
L.budget = 6 -- milliseconds per frame

-- Runs fn (a function that calls L.Yield() now and then) a few milliseconds per frame until it returns.
-- done(result) gets its return value. Job:Stop() drops it. The first slice runs at once, so small work finishes
-- in the same call.
local driver
local jobs = {}
local Job = {}
Job.__index = Job

local function step(job)
	job.until_ = clock() + L.budget
	local ok, res = coroutine.resume(job.co)
	if not ok then
		job.dead = true
		if geterrorhandler then geterrorhandler()(res) else error(res) end
		return true
	end
	if coroutine.status(job.co) == "dead" then
		job.dead = true
		if job.done then job.done(res) end
		return true
	end
	return false
end

local current
function L.Yield(n)
	-- n: how far it got, for the caller's progress line
	if current and clock() > current.until_ then
		current.progress = n
		coroutine.yield()
	end
end

function L.Job(fn, done)
	local job = setmetatable({ done = done }, Job)
	job.co = coroutine.create(function()
		return fn(job)
	end)
	local before = current
	current = job
	local finished = step(job)
	current = before
	if not finished then
		jobs[job] = true
		if not driver then
			driver = CreateFrame("Frame")
			driver:SetScript("OnUpdate", function(self)
				if not L.RunJobs() then self:Hide() end
			end)
		end
		driver:Show()
	end
	return job
end

-- One slice of every running job (the driver's OnUpdate). False when none is left.
function L.RunJobs()
	for j in pairs(jobs) do
		if j.dead then
			jobs[j] = nil
		else
			current = j
			if step(j) then jobs[j] = nil end
			current = nil
		end
	end
	return next(jobs) ~= nil
end

function Job:Stop()
	self.dead = true
	jobs[self] = nil
end

function Job:IsRunning() return not self.dead end

-- Parses every line not parsed yet and filters them, spread over frames. done(indexes, counts, skipped).
function L.FilterJob(lines, query, hidden, done)
	return L.Job(function()
		local skipped = 0
		local i = 1
		while i <= #lines do
			local line = lines[i]
			if not line.low then
				local parsed = L.Line(line.entry)
				if parsed then
					lines[i] = parsed
					i = i + 1
				else
					table.remove(lines, i)
					skipped = skipped + 1
				end
			else
				i = i + 1
			end
			if i % 64 == 0 then L.Yield(i) end
		end
		local q = query and lower(query) or ""
		local out, counts = {}, {}
		for j, line in ipairs(lines) do
			if q == "" or find(line.low, q, 1, true) then
				counts[line.key] = (counts[line.key] or 0) + 1
				if not (hidden and hidden[line.key]) then out[#out + 1] = j end
			end
			if j % 256 == 0 then L.Yield(j) end
		end
		return { out, counts, skipped }
	end, function(res)
		if done then done(res[1], res[2], res[3]) end
	end)
end
