---------------------------------------------------------------------------------
--
-- EverlookDB Chat, a modified version of Prat-3.0 (GPL-3.0).
-- This file is new in EverlookDB Chat. License: GPL-3.0, see LICENSE.txt.
--
-- The chat lines window: one chat window's lines, large, in the middle of the screen.
--
--   * A search box at the top: as you type only the lines with the words are listed, the words on a bright box;
--     "6 results for 'everlookdb'"; Enter, Shift+Enter, Older and Newer go from result to result.
--   * Channels: one chip per channel in the list (General, Trade, Yell, ...) with its count; a click hides that
--     channel's lines, another click brings them back.
--   * A click on a line shows it with the 3 lines before and after it, and "Show in chat" scrolls the chat window
--     there and flashes the line. The line is in the copy box at the bottom, selected: Ctrl+C copies it.
--   * Select all / Select shown: the lines as plain text in a box, selected, for Ctrl+C.
--
-- The lines are read when the window opens (and when Refresh is pressed), not while it is closed. Reading and
-- searching many lines runs a few milliseconds per frame (ChatLines.FilterJob). Only the rows on screen are drawn.
---------------------------------------------------------------------------------

local _, private = ...

local UI = LibStub("EverlookUI-1")
local U = UI.Util
local CL = private.ChatLines

local W = {}
private.LineWindow = W

local FONT = 14
local ROW_H = 22
local CTX_LINES = 3 -- before and after the clicked line
local COL_TIME, COL_CHAN, COL_SENDER = 64, 104, 150
local MARK_TEXT = "ff141414"                 -- a searched word's letters, on its box
local MARK_BOX = { 1.00, 0.80, 0.18, 0.95 }    -- the box behind a searched word
local MAX_BOXES = 4                           -- boxes per row

local function rgba(c) return c[1], c[2], c[3], c[4] or 1 end

local function theme()
	W.T = W.T or (UI.MakeTheme and UI.MakeTheme({ 1.0, 0.824, 0.0 })) or UI.Theme
	return W.T
end

local function saved()
	local db = private.db and private.db.global
	if not db then
		W.mem = W.mem or {}
		return W.mem
	end
	db.linewindow = db.linewindow or {}
	return db.linewindow
end

local function setFont(fs, size)
	fs:SetFont(U.Font(), size or FONT, "")
end

local function chatName(chatFrame)
	local id = chatFrame and chatFrame.GetID and chatFrame:GetID()
	local name = id and GetChatWindowInfo and GetChatWindowInfo(id)
	if type(name) == "string" and name ~= "" then return name end
	return chatFrame and chatFrame:GetName() or "Chat"
end

--[[------------------------------------------------
	Drawing a line
------------------------------------------------]] --

-- The sender in their class colour: the line's own colour codes when it has them, else the class the Player
-- names module knows.
local function senderText(line, runs, marks)
	local s = CL.Emit(runs, line.senderFrom, line.senderTo, marks, { codes = false, hl = MARK_TEXT })
	if not s:find("|c", 1, true) and line.senderName and private.Addon then
		local ok, pn = pcall(private.Addon.GetModule, private.Addon, "PlayerNames", true)
		local class = ok and pn and pn.getClass and pn:getClass(line.senderName)
		if class and private.GetClassColor then
			local c = private.GetClassColor(class, true)
			if c and c.r then
				s = ("|cff%02x%02x%02x%s|r"):format(c.r * 255, c.g * 255, c.b * 255, s)
			end
		end
	end
	return s
end

-- The text of a line from plain position `from`, with the marks; a long line whose first match is far in starts
-- a little before it ("..."), so the match is in sight.
local function bodyText(line, runs, marks, width)
	local from = line.bodyFrom
	local first
	for i = 1, #marks, 2 do
		if marks[i] >= from then first = marks[i] break end
	end
	local prefix = ""
	local room = math.max(30, math.floor((width or 600) / 8)) -- about the letters that fit
	if first and first - from > room - 20 then
		from = first - 20
		prefix = "..."
	end
	return prefix .. CL.Emit(runs, from, #line.plain, marks, { codes = false, hl = MARK_TEXT }), from, prefix
end

-- Boxes behind the marks in `fs` (text from plain position `from`, after `prefix`), measured with `measure`.
local function placeBoxes(boxes, fs, measure, line, from, prefix, marks)
	local n = 0
	local width = fs:GetWidth() or 0
	for i = 1, #marks, 2 do
		local s, e = marks[i], marks[i + 1]
		if e >= from and n < MAX_BOXES then
			s = math.max(s, from)
			measure:SetText(prefix .. line.plain:sub(from, s - 1):gsub("|", "||"))
			local x = measure:GetStringWidth() or 0
			measure:SetText(line.plain:sub(s, e):gsub("|", "||"))
			local w = measure:GetStringWidth() or 0
			if x < width then
				n = n + 1
				local b = boxes[n]
				b:ClearAllPoints()
				b:SetPoint("LEFT", fs, "LEFT", x - 1, 0)
				b:SetSize(math.min(w, width - x) + 2, FONT + 5)
				b:Show()
			end
		end
	end
	for k = n + 1, #boxes do boxes[k]:Hide() end
end

--[[------------------------------------------------
	The window
------------------------------------------------]] --

local function savePlace(f)
	local s = saved()
	local p, _, rp, x, y = f:GetPoint()
	s.place = { p, rp, x, y, math.floor(f:GetWidth() + 0.5), math.floor(f:GetHeight() + 0.5) }
end

function W:Create()
	if self.f then return self.f end
	local T = theme()
	local f = CreateFrame("Frame", "EverlookDBChatLinesWindow", UIParent)
	self.f = f
	f.eluiTheme = T
	f:SetFrameStrata("HIGH")
	f:SetToplevel(true)
	f:SetResizable(true)
	local minW, minH = 640, 420
	if f.SetResizeBounds then f:SetResizeBounds(minW, minH) elseif f.SetMinResize then f:SetMinResize(minW, minH) end
	UI.Movable(f, { name = "Chat: lines", onMoved = savePlace })
	UI.WindowChrome(f, T)
	local bar = UI.TitleBar(f, { title = "Chat lines", icon = "text" })
	f:SetScript("OnHide", function() W:OnHide() end)
	local top = -((UI.TITLEBAR_H or 28) + 12)

	-- the search row: box, Older / Newer, the count; Select all / Select shown on the right
	local search = UI.EditBox(f, 340, 28)
	search:SetPoint("TOPLEFT", 16, top)
	search:SetFont(U.Font(), FONT, "")
	search:SetTextInsets(26, 24, 0, 0)
	search:SetMaxLetters(80)
	local glass = search:CreateTexture(nil, "OVERLAY")
	glass:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
	glass:SetSize(14, 14)
	glass:SetPoint("LEFT", 8, -1)
	glass:SetVertexColor(rgba(T.muted))
	local hint = UI.Text(search, FONT - 1, T.muted)
	hint:SetPoint("LEFT", 26, 0)
	hint:SetText("Search: a name or words")
	search.hint = hint
	local clear = UI.IconButton(search, "close", "Clear the search", function() W:SetQuery("", true) end, 20)
	clear:SetPoint("RIGHT", -3, 0)
	search.clear = clear
	search:SetScript("OnTextChanged", function(box, userInput)
		local t = box:GetText() or ""
		hint:SetShown(t == "")
		clear:SetShown(t ~= "")
		if userInput then W:SetQuery(t) end
	end)
	search:SetScript("OnEnterPressed", function() W:Step(IsShiftKeyDown() and -1 or 1) end)
	search:SetScript("OnEscapePressed", function() W:Escape() end)
	search:SetScript("OnArrowPressed", function(_, key)
		if key == "UP" then W:Step(1) elseif key == "DOWN" then W:Step(-1) end
	end)
	search:SetScript("OnTabPressed", function() if W.copyBox then W.copyBox:SetFocus() end end)
	clear:Hide()
	f.search = search

	local older = UI.Button(f, "Older", function() W:Step(1) end, 72)
	older:SetPoint("LEFT", search, "RIGHT", 8, 0)
	older.tip = "The result before this one (Enter)"
	local newer = UI.Button(f, "Newer", function() W:Step(-1) end, 72)
	newer:SetPoint("LEFT", older, "RIGHT", 6, 0)
	f.older, f.newer = older, newer
	for _, b in ipairs({ older, newer }) do
		b:HookScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
			GameTooltip:AddLine(self == older and "The result before this one" or "The result after this one", 1, 1, 1)
			GameTooltip:AddLine(self == older and "Enter in the search box" or "Shift+Enter in the search box", nil, nil, nil, true)
			GameTooltip:Show()
		end)
		b:HookScript("OnLeave", function() GameTooltip:Hide() end)
	end

	local selShown = UI.Button(f, "Select shown", function() W:ShowCopy(true) end, 116)
	selShown:SetPoint("TOPRIGHT", -16, top)
	local selAll = UI.Button(f, "Select all", function() W:ShowCopy(false) end, 96)
	selAll:SetPoint("RIGHT", selShown, "LEFT", -6, 0)
	f.selAll, f.selShown = selAll, selShown

	local count = UI.Text(f, FONT, T.text)
	count:SetPoint("LEFT", newer, "RIGHT", 14, 0)
	count:SetPoint("RIGHT", selAll, "LEFT", -12, 0)
	count:SetWordWrap(false)
	f.count = count

	-- channels
	local chips = CreateFrame("Frame", nil, f)
	chips:SetPoint("TOPLEFT", 16, top - 28 - 10)
	chips:SetPoint("RIGHT", f, "RIGHT", -16, 0)
	chips:SetHeight(24)
	chips.label = UI.Text(chips, FONT - 2, T.muted)
	chips.label:SetPoint("TOPLEFT", 0, -5)
	chips.label:SetText("Channels")
	chips.items = {}
	f.chips = chips

	-- the footer: the clicked line in a box, selected for Ctrl+C
	local footer = CreateFrame("Frame", nil, f)
	footer:SetPoint("BOTTOMLEFT", 1, 1)
	footer:SetPoint("BOTTOMRIGHT", -1, 1)
	footer:SetHeight(46)
	local fl = U.Solid(footer, "ARTWORK", rgba(T.divider))
	fl:SetHeight(1)
	fl:SetPoint("TOPLEFT")
	fl:SetPoint("TOPRIGHT")
	local lineLabel = UI.Text(footer, FONT - 2, T.muted)
	lineLabel:SetPoint("LEFT", 16, 0)
	lineLabel:SetText("Line")
	local copyBox = UI.EditBox(footer, 400, 26)
	copyBox:SetPoint("LEFT", lineLabel, "RIGHT", 10, 0)
	copyBox:SetPoint("RIGHT", footer, "RIGHT", -290, 0)
	copyBox:SetFont(U.Font(), FONT - 1, "")
	copyBox:SetScript("OnEscapePressed", function(box) box:ClearFocus(); f.search:SetFocus() end)
	copyBox:SetScript("OnTabPressed", function() f.search:SetFocus() end)
	copyBox:SetScript("OnTextChanged", function(box, userInput)
		if userInput then box:SetText(box.value or ""); box:HighlightText() end -- it only holds the line to copy
	end)
	W.copyBox = copyBox
	local fhint = UI.Text(footer, FONT - 2, T.muted)
	fhint:SetPoint("LEFT", copyBox, "RIGHT", 12, 0)
	fhint:SetPoint("RIGHT", footer, "RIGHT", -24, 0)
	fhint:SetWordWrap(false)
	fhint:SetText("Click a line, then Ctrl+C copies it.")
	f.footerHint = fhint
	f.footer = footer

	-- the list
	local list = CreateFrame("Frame", nil, f)
	list:SetPoint("TOPLEFT", chips, "BOTTOMLEFT", 0, -8)
	list:SetPoint("BOTTOMRIGHT", footer, "TOPRIGHT", -16, 8)
	list:SetClipsChildren(true)
	U.Solid(list, "BACKGROUND", rgba(T.card)):SetAllPoints()
	list.rows = {}
	list.measure = list:CreateFontString(nil, "BACKGROUND")
	setFont(list.measure, FONT)
	list.measure:SetAlpha(0)
	list.measure:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -2000, 2000)
	list:EnableMouseWheel(true)
	list:SetScript("OnMouseWheel", function(_, delta) W:Scroll(-delta * 3) end)
	list:SetScript("OnSizeChanged", function() W:Layout() end)
	list.bar = UI.ScrollBar(list, {
		state = function()
			local n = W.shown and #W.shown or 0
			local vis = W:VisibleRows()
			return (W.top or 1) - 1, math.max(0, n - vis), vis / math.max(1, n)
		end,
		set = function(v) W:ScrollTo(math.floor(v + 0.5) + 1) end,
		page = function() return math.max(1, W:VisibleRows() - 1) end,
	})
	list.bar:SetPoint("TOPRIGHT", list, "TOPRIGHT", -2, -2)
	list.bar:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", -2, 2)
	list.empty = UI.Text(list, FONT, T.muted)
	list.empty:SetPoint("TOP", 0, -40)
	list.empty:SetJustifyH("CENTER")
	f.list = list

	-- the line in its place: 3 lines before and after
	local ctx = CreateFrame("Frame", nil, f)
	ctx:SetPoint("BOTTOMLEFT", footer, "TOPLEFT", 16, 8)
	ctx:SetPoint("BOTTOMRIGHT", footer, "TOPRIGHT", -16, 8)
	ctx:SetHeight(36 + (CTX_LINES * 2 + 1) * (FONT + 4) + 12)
	U.RoundBox(ctx, 6, T.card, T.border)
	local ch = UI.Text(ctx, FONT - 1, T.gold)
	ch:SetPoint("TOPLEFT", 12, -10)
	ch:SetText("In the chat")
	ctx.head = ch
	local showIn = UI.Button(ctx, "Show in chat", function() W:ShowInChat() end, 120, "accent")
	showIn:SetPoint("TOPRIGHT", -8, -6)
	local closeCtx = UI.Button(ctx, "Close", function() W:Select(nil) end, 70)
	closeCtx:SetPoint("RIGHT", showIn, "LEFT", -6, 0)
	ctx.lines = {}
	ctx.boxes = {}
	for k = 1, MAX_BOXES do
		ctx.boxes[k] = U.Solid(ctx, "ARTWORK", rgba(MARK_BOX))
		ctx.boxes[k]:Hide()
	end
	local prev
	for i = 1, CTX_LINES * 2 + 1 do
		local fs = ctx:CreateFontString(nil, "OVERLAY")
		setFont(fs, FONT)
		fs:SetJustifyH("LEFT")
		fs:SetWordWrap(false)
		if prev then fs:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -4) else fs:SetPoint("TOPLEFT", 12, -36) end
		fs:SetPoint("RIGHT", ctx, "RIGHT", -12, 0)
		ctx.lines[i] = fs
		prev = fs
	end
	local cband = U.Solid(ctx, "BORDER", 1, 1, 1, 0.07)
	cband:SetPoint("TOPLEFT", ctx.lines[CTX_LINES + 1], "TOPLEFT", -6, 2)
	cband:SetPoint("BOTTOMRIGHT", ctx.lines[CTX_LINES + 1], "BOTTOMRIGHT", 6, -2)
	local cbar = U.Solid(ctx, "ARTWORK", 1, 0.82, 0.2, 1)
	cbar:SetWidth(3)
	cbar:SetPoint("TOPLEFT", cband, "TOPLEFT")
	cbar:SetPoint("BOTTOMLEFT", cband, "BOTTOMLEFT")
	ctx:Hide()
	f.ctx = ctx

	-- Select all / Select shown: the lines as plain text, selected
	local copy = CreateFrame("Frame", nil, f)
	copy:SetPoint("TOPLEFT", chips, "BOTTOMLEFT", 0, -8)
	copy:SetPoint("BOTTOMRIGHT", footer, "TOPRIGHT", -16, 8)
	copy:Hide()
	copy.head = UI.Text(copy, FONT, T.text)
	copy.head:SetPoint("TOPLEFT", 0, -4)
	copy.back = UI.Button(copy, "Back to the list", function() W:HideCopy() end, 130)
	copy.back:SetPoint("TOPRIGHT", 0, 0)
	copy.head:SetPoint("RIGHT", copy.back, "LEFT", -12, 0)
	copy.head:SetWordWrap(false)
	f.copy = copy

	-- resize grip
	local grip = CreateFrame("Button", nil, f)
	grip:SetSize(16, 16)
	grip:SetPoint("BOTTOMRIGHT", -3, 3)
	for i = 0, 2 do
		for j = 0, i do
			local d = U.Solid(grip, "ARTWORK", T.muted[1], T.muted[2], T.muted[3], 0.5)
			d:SetSize(2, 2)
			d:SetPoint("BOTTOMRIGHT", -(2 + j * 4), 2 + (i - j) * 4)
		end
	end
	UI.Sizable(f, grip, { onSized = savePlace, minW = minW, minH = minH })

	UI.CloseOnEscape(f)
	f.eluiEscape = function() return W:Escape(true) end
	if UI.FamilyWindow then UI.FamilyWindow(f, { noHandOff = true }) end
	UI.RegisterWindow(f, { title = function() return bar.title:GetText() end })

	-- where it was, else 70% of the screen in the middle
	local s = saved()
	local pw, ph = UIParent:GetWidth() or 1920, UIParent:GetHeight() or 1080
	if s.place then
		local p = s.place
		f:SetPoint(p[1], UIParent, p[2], p[3], p[4])
		f:SetSize(math.max(minW, p[5] or 0), math.max(minH, p[6] or 0))
		UI.HoldTopLeft(f)
	else
		f:SetPoint("CENTER")
		f:SetSize(math.max(minW, math.floor(pw * 0.7)), math.max(minH, math.floor(ph * 0.7)))
	end
	f:Hide()
	return f
end

-- The copy view's text box, made when first needed (it is as wide as the window).
function W:CopyArea()
	local f = self.f
	if not f.copy.area then
		local area = UI.TextArea(f.copy, f.copy:GetWidth() > 0 and f.copy:GetWidth() or 800, 300)
		area:ClearAllPoints()
		area:SetPoint("TOPLEFT", 0, -34)
		area:SetPoint("BOTTOMRIGHT", 0, 0)
		area.box:SetFont(U.Font(), FONT, "")
		area.box:SetMaxLetters(0)
		area.box:SetScript("OnEscapePressed", function() W:HideCopy() end)
		area.box:SetScript("OnTextChanged", function(box, userInput)
			if userInput then box:SetText(W.copyText or ""); box:HighlightText() end
		end)
		area:SetScript("OnSizeChanged", function(a, w) a.box:SetWidth(math.max(100, (w or 800) - 30)) end)
		f.copy.area = area
	end
	return f.copy.area
end

--[[------------------------------------------------
	Open, read, search
------------------------------------------------]] --

-- Opens the window on chatFrame's lines. opts: query (the search to start with), focus (default true: the search
-- box takes the keyboard), fromSearch (the chat's search box opened it).
function W:Open(chatFrame, opts)
	opts = opts or {}
	chatFrame = chatFrame or SELECTED_CHAT_FRAME or DEFAULT_CHAT_FRAME
	if not chatFrame then return end
	local f = self:Create()
	local same = self.chatFrame == chatFrame
	self.chatFrame = chatFrame
	self.fromSearch = opts.fromSearch
	if not same then
		self.hidden = {}
		self.selEntry = nil
	end
	self.hidden = self.hidden or {}
	f.titleBar:SetTitle("Chat lines: " .. chatName(chatFrame))
	self:HideCopy(true)
	local q = opts.query
	if q == nil then q = same and self.query or "" end
	self.query = q
	f.search:SetText(q)
	f.search.hint:SetShown(q == "")
	f.search.clear:SetShown(q ~= "")
	f:Show()
	self:Read()
	if opts.focus ~= false then
		f.search:SetFocus()
		f.search:SetCursorPosition(#q)
	end
end

function W:IsShown() return self.f ~= nil and self.f:IsShown() end

function W:Close()
	if self.f then self.f:Hide() end
end

function W:Toggle(chatFrame)
	if self:IsShown() and (chatFrame == nil or chatFrame == self.chatFrame) then self:Close() else self:Open(chatFrame) end
end

-- Reads the chat window's lines (cheap: the lines are parsed while filtering, a few per frame when many).
function W:Read()
	local lines = CL.Collect(self.chatFrame, false)
	self.lines = lines
	self.skipped = 0
	self:Filter(true)
end

-- The lines that pass the search and the channel filter. keepPlace: stay on the selected line.
function W:Filter(first)
	if self.job then self.job:Stop() end
	local f = self.f
	local lines = self.lines or {}
	local q = (self.query or ""):lower()
	if #lines > 2000 then f.count:SetText(("Reading %d lines..."):format(#lines)) end
	self.job = CL.FilterJob(lines, q, self.hidden, function(shown, counts, skipped)
		self.job = nil
		self.shown, self.counts = shown, counts
		self.skipped = (self.skipped or 0) + (skipped or 0)
		self.q = q
		-- the result to be on: the line clicked before if it is still listed, else the newest
		local pos
		if self.selEntry then
			for i = #shown, 1, -1 do
				if self.lines[shown[i]].entry == self.selEntry then pos = i break end
			end
		end
		if not pos and q ~= "" and #shown > 0 then pos = #shown end
		self.cur = pos
		self:Chips()
		self:Count()
		self:Select(pos, q == "" and not self.selEntry)
		if not pos then self:ScrollTo(math.huge) end
		self:Highlight()
	end)
	if not self.job:IsRunning() then self.job = nil end -- done at once
end

-- fromButton: the x or Escape (the box is set and takes the keyboard); fromBox: the chat's search box typed it.
function W:SetQuery(text, fromButton, fromBox)
	text = text or ""
	if issecretvalue and issecretvalue(text) then return end
	self.query = text
	if (fromButton or fromBox) and self.f then
		self.f.search:SetText(text)
		self.f.search.hint:SetShown(text == "")
		self.f.search.clear:SetShown(text ~= "")
		if fromButton then self.f.search:SetFocus() end
	end
	self.selEntry = nil
	self:Filter()
end

-- Selects the line of a history entry (the chat's search box stepped to it); after the search, if one runs.
function W:SelectEntry(entry)
	self.selEntry = entry
	if self.job then return end
	for i, li in ipairs(self.shown or {}) do
		if self.lines[li].entry == entry then
			self:Select(i)
			return
		end
	end
end

function W:Count()
	local f = self.f
	local n = self.shown and #self.shown or 0
	local total = self.lines and #self.lines or 0
	local q = self.query or ""
	local hiddenN = 0
	for _, on in pairs(self.hidden or {}) do if on then hiddenN = hiddenN + 1 end end
	local text
	if q ~= "" then
		local T = theme()
		if n == 0 then
			text = ("|cffef5d5dNo results for '%s'|r"):format(q:gsub("|", "||"))
		else
			local at = self.cur and (n - self.cur + 1)
			text = ("%d %s for '%s'"):format(n, n == 1 and "result" or "results", q:gsub("|", "||"))
			if at then text = text .. ("   |cff8d94a3%d of %d, newest first|r"):format(at, n) end
		end
	else
		text = ("%d lines"):format(total)
		if hiddenN > 0 then text = ("%d of %d lines"):format(n, total) end
	end
	if hiddenN > 0 then text = text .. ("   |cff8d94a3%d %s hidden|r"):format(hiddenN, hiddenN == 1 and "channel" or "channels") end
	f.count:SetText(text)
	local steps = q ~= "" and n > 0
	f.older:SetUsable(steps and self.cur ~= nil and self.cur > 1 or (steps and self.cur == nil))
	f.newer:SetUsable(steps and self.cur ~= nil and self.cur < n)
	f.selShown:SetText(("Select %d shown"):format(n))
	f.selShown:SetUsable(n > 0)
	f.selAll:SetUsable(total > 0)
	f.footerHint:SetText(self.skipped and self.skipped > 0
		and ("Click a line, then Ctrl+C copies it. %d lines the game hides from addons are not listed."):format(self.skipped)
		or "Click a line, then Ctrl+C copies it.")
end

--[[------------------------------------------------
	Channel chips
------------------------------------------------]] --

function W:Chips()
	local f = self.f
	local T = theme()
	local chips = f.chips
	-- every channel in the window's lines, the most lines first
	local seen, order, total = {}, {}, {}
	for _, line in ipairs(self.lines or {}) do
		if line.key then
			total[line.key] = (total[line.key] or 0) + 1
			if not seen[line.key] then
				seen[line.key] = line
				order[#order + 1] = line.key
			end
		end
	end
	table.sort(order, function(a, b)
		if total[a] ~= total[b] then return total[a] > total[b] end
		return a < b
	end)
	local x, y = 70, 0
	local width = chips:GetWidth() or 800
	local q = self.q or ""
	for i, key in ipairs(order) do
		local c = chips.items[i]
		if not c then
			c = CreateFrame("Button", nil, chips)
			c:SetHeight(22)
			c.bg, c.border = U.RoundBox(c, 11, T.surface, T.border)
			c.dot = U.Solid(c, "ARTWORK", 1, 1, 1, 1)
			c.dot:SetSize(8, 8)
			c.dot:SetPoint("LEFT", 9, 0)
			c.label = UI.Text(c, FONT - 2, T.text)
			c.label:SetPoint("LEFT", 22, 0)
			c.label:SetWordWrap(false)
			c:SetScript("OnClick", function(self)
				W.hidden[self.key] = not W.hidden[self.key] or nil
				W:Filter()
			end)
			c:SetScript("OnEnter", function(self)
				self.bg:SetVertexColor(rgba(T.surfaceHi))
				GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
				GameTooltip:AddLine(self.name, 1, 1, 1)
				GameTooltip:AddLine(W.hidden[self.key] and "Hidden. Click to show its lines again." or "Click to hide its lines.", nil, nil, nil, true)
				GameTooltip:Show()
			end)
			c:SetScript("OnLeave", function(self)
				self.bg:SetVertexColor(rgba(T.surface))
				GameTooltip:Hide()
			end)
			chips.items[i] = c
		end
		local line = seen[key]
		local n = q ~= "" and (self.counts and self.counts[key] or 0) or total[key]
		c.key, c.name = key, line.channel
		c.label:SetText(("%s  |cff8d94a3%d|r"):format(line.channel, n))
		c.dot:SetColorTexture(line.r or 1, line.g or 1, line.b or 1, 1)
		local w = math.floor((c.label:GetStringWidth() or 40) + 32)
		c:SetWidth(w)
		if x + w > width and x > 70 then
			x, y = 70, y + 26
		end
		c:ClearAllPoints()
		c:SetPoint("TOPLEFT", chips, "TOPLEFT", x, -y)
		x = x + w + 6
		local off = self.hidden[key]
		c:SetAlpha(off and 0.45 or 1)
		c.label:SetTextColor(rgba(off and T.muted or T.text))
		c:Show()
	end
	for i = #order + 1, #chips.items do chips.items[i]:Hide() end
	-- "Show all" when something is hidden
	if not chips.all then
		chips.all = UI.Button(chips, "Show all", function()
			W.hidden = {}
			W:Filter()
		end, 80)
		chips.all:SetHeight(22)
	end
	local any = next(self.hidden) ~= nil
	chips.all:SetShown(any)
	if any then
		if x + 80 > width then x, y = 70, y + 26 end
		chips.all:ClearAllPoints()
		chips.all:SetPoint("TOPLEFT", chips, "TOPLEFT", x, -y)
	end
	chips:SetHeight(y + 24)
	chips.label:SetShown(#order > 0)
end

--[[------------------------------------------------
	Rows
------------------------------------------------]] --

function W:VisibleRows()
	local list = self.f and self.f.list
	local h = list and list:GetHeight() or 0
	return math.max(1, math.floor((h - 4) / ROW_H))
end

local function makeRow(list, i)
	local T = theme()
	local row = CreateFrame("Button", nil, list)
	row:SetHeight(ROW_H)
	row:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -2 - (i - 1) * ROW_H)
	row:SetPoint("RIGHT", list, "RIGHT", -14, 0)
	row.stripe = U.Solid(row, "BACKGROUND", 1, 1, 1, (i % 2 == 0) and 0.025 or 0)
	row.stripe:SetAllPoints()
	row.hl = U.Solid(row, "BORDER", 1, 1, 1, 0.06)
	row.hl:SetAllPoints()
	row.hl:Hide()
	row.sel = U.Solid(row, "BORDER", T.accent[1], T.accent[2], T.accent[3], 0.16)
	row.sel:SetAllPoints()
	row.selBar = U.Solid(row, "ARTWORK", rgba(T.accent))
	row.selBar:SetWidth(3)
	row.selBar:SetPoint("TOPLEFT")
	row.selBar:SetPoint("BOTTOMLEFT")
	row.time = row:CreateFontString(nil, "OVERLAY")
	row.chan = row:CreateFontString(nil, "OVERLAY")
	row.sender = row:CreateFontString(nil, "OVERLAY")
	row.body = row:CreateFontString(nil, "OVERLAY")
	local x = 10
	for _, spec in ipairs({ { row.time, COL_TIME }, { row.chan, COL_CHAN }, { row.sender, COL_SENDER } }) do
		local fs, w = spec[1], spec[2]
		setFont(fs, FONT)
		fs:SetJustifyH("LEFT")
		fs:SetWordWrap(false)
		fs:SetPoint("LEFT", row, "LEFT", x, 0)
		fs:SetWidth(w - 8)
		x = x + w
	end
	row.time:SetTextColor(rgba(T.muted))
	setFont(row.body, FONT)
	row.body:SetJustifyH("LEFT")
	row.body:SetWordWrap(false)
	row.body:SetPoint("LEFT", row, "LEFT", x, 0)
	row.body:SetPoint("RIGHT", row, "RIGHT", -6, 0)
	row.boxes, row.sboxes = {}, {}
	for k = 1, MAX_BOXES do
		row.boxes[k] = U.Solid(row, "ARTWORK", rgba(MARK_BOX))
		row.boxes[k]:Hide()
	end
	for k = 1, 2 do
		row.sboxes[k] = U.Solid(row, "ARTWORK", rgba(MARK_BOX))
		row.sboxes[k]:Hide()
	end
	row:SetScript("OnEnter", function(self)
		self.hl:Show()
		if self.cut and self.line then
			GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
			GameTooltip:AddLine(self.line.raw, 1, 1, 1, true)
			GameTooltip:Show()
		end
	end)
	row:SetScript("OnLeave", function(self) self.hl:Hide(); GameTooltip:Hide() end)
	row:SetScript("OnClick", function(self) W:Select(self.pos, false, true) end)
	row:SetScript("OnMouseWheel", function(_, delta) W:Scroll(-delta * 3) end)
	return row
end

function W:Layout()
	if not (self.f and self.f:IsShown()) then return end
	local list = self.f.list
	local vis = self:VisibleRows()
	for i = #list.rows + 1, vis do list.rows[i] = makeRow(list, i) end
	self:Chips()
	self:ScrollTo(self.top or 1)
end

function W:Scroll(delta) self:ScrollTo((self.top or 1) + delta) end

function W:ScrollTo(top)
	local n = self.shown and #self.shown or 0
	local vis = self:VisibleRows()
	self.top = math.max(1, math.min(top or 1, n - vis + 1))
	self:Render()
end

function W:Render()
	local f = self.f
	if not (f and f:IsShown()) then return end
	local list = f.list
	local vis = self:VisibleRows()
	for i = #list.rows + 1, vis do list.rows[i] = makeRow(list, i) end
	local shown = self.shown or {}
	local q = self.q or ""
	local T = theme()
	for i, row in ipairs(list.rows) do
		local pos = (self.top or 1) + i - 1
		local li = i <= vis and shown[pos]
		local line = li and self.lines[li]
		if line then
			row.pos, row.line = pos, line
			local runs = CL.Runs(line.raw)
			local marks = q ~= "" and CL.LineMarks(line, q) or {}
			row.time:SetText(line.time or "")
			row.chan:SetText(line.channel)
			row.chan:SetTextColor(line.r or 1, line.g or 1, line.b or 1)
			row.body:SetTextColor(line.r or 1, line.g or 1, line.b or 1)
			local width = row.body:GetWidth() or 600
			if line.senderFrom then
				row.sender:SetText(senderText(line, runs, marks))
				row.sender:SetTextColor(line.r or 1, line.g or 1, line.b or 1)
				placeBoxes(row.sboxes, row.sender, list.measure, line, line.senderFrom, "", q ~= "" and self:Clip(marks, line.senderTo) or {})
			else
				row.sender:SetText("")
				for _, b in ipairs(row.sboxes) do b:Hide() end
			end
			local text, from, prefix = bodyText(line, runs, marks, width)
			row.body:SetText(text)
			list.measure:SetText(text)
			row.cut = (list.measure:GetStringWidth() or 0) > width or prefix ~= ""
			if q ~= "" then placeBoxes(row.boxes, row.body, list.measure, line, from, prefix, marks)
			else for _, b in ipairs(row.boxes) do b:Hide() end end
			local sel = self.cur == pos
			row.sel:SetShown(sel)
			row.selBar:SetShown(sel)
			row:Show()
		else
			row.pos, row.line = nil, nil
			row:Hide()
		end
	end
	if #shown == 0 then
		local q0 = self.query or ""
		list.empty:SetText(q0 ~= "" and ("Nothing in this chat window has '%s'."):format(q0:gsub("|", "||"))
			or (self.lines and #self.lines > 0 and "Every channel is hidden. Show all brings them back." or "This chat window has no lines yet."))
		list.empty:Show()
	else
		list.empty:Hide()
	end
	list.bar:Update()
end

-- The marks that end at or before plain position `to` (the sender's part).
function W:Clip(marks, to)
	local out = {}
	for i = 1, #marks, 2 do
		if marks[i] <= to then
			out[#out + 1] = marks[i]
			out[#out + 1] = math.min(marks[i + 1], to)
		end
	end
	return out
end

--[[------------------------------------------------
	The selected line
------------------------------------------------]] --

-- pos: index into the shown lines, or nil. bottom: no selection, list at the newest line. clicked: by the mouse
-- (the line's copy box takes the keyboard, so Ctrl+C copies it).
function W:Select(pos, bottom, clicked)
	local f = self.f
	local shown = self.shown or {}
	if pos and not shown[pos] then pos = nil end
	self.cur = pos
	local line = pos and self.lines[shown[pos]]
	self.selEntry = line and line.entry or nil
	f.ctx:SetShown(line ~= nil)
	f.list:ClearAllPoints()
	f.list:SetPoint("TOPLEFT", f.chips, "BOTTOMLEFT", 0, -8)
	if line then
		f.list:SetPoint("BOTTOMRIGHT", f.ctx, "TOPRIGHT", 0, 8)
	else
		f.list:SetPoint("BOTTOMRIGHT", f.footer, "TOPRIGHT", -16, 8)
	end
	local box = self.copyBox
	box.value = line and line.plain or ""
	box:SetText(box.value)
	if line then
		self:Context(line)
		local vis = self:VisibleRows()
		local top = self.top or 1
		if pos < top or pos > top + vis - 1 then
			self.top = pos - math.floor(vis / 2)
		end
		if clicked then
			box:SetFocus()
			box:HighlightText()
		end
	end
	if bottom then self.top = math.huge end
	self:Count()
	self:ScrollTo(self.top)
	self:Highlight()
end

-- Enter: the result before (older, step 1) or after (newer, -1) the current one.
function W:Step(step)
	local n = self.shown and #self.shown or 0
	if n == 0 then return end
	local pos = self.cur
	if not pos then
		pos = step > 0 and n or 1
	else
		pos = math.max(1, math.min(n, pos - step))
	end
	self:Select(pos)
end

-- The line with the 3 lines before and after it in the chat (all lines, not only the results), dimmed.
function W:Context(line)
	local f = self.f
	local ctx = f.ctx
	local lines = self.lines
	local at
	for i = #lines, 1, -1 do
		if lines[i] == line then at = i break end
	end
	local q = self.q or ""
	for k, fs in ipairs(ctx.lines) do
		local l = at and lines[at + k - CTX_LINES - 1]
		if l and not l.low then l = CL.Line(l.entry) end
		if l then
			local marks = q ~= "" and CL.LineMarks(l, q) or {}
			local main = k == CTX_LINES + 1
			local text = CL.Emit(CL.Runs(l.raw), 1, #l.plain, main and marks or {}, { codes = false, hl = MARK_TEXT })
			fs:SetText(text)
			if main then placeBoxes(ctx.boxes, fs, f.list.measure, l, 1, "", marks) end
			fs:SetTextColor(l.r or 1, l.g or 1, l.b or 1)
			fs:SetAlpha(k == CTX_LINES + 1 and 1 or 0.5)
			fs:Show()
		else
			fs:SetText(" ")
			fs:SetAlpha(0)
		end
	end
	local when = line.time and (" at " .. line.time) or ""
	ctx.head:SetText(("In the chat%s: %s, %s"):format(when, line.channel, line.sender or "no sender"))
end

-- Scrolls the chat window to the selected line and flashes it there; the window steps aside and the chat's
-- search box keeps the search, with a button back to these results.
function W:ShowInChat()
	local entry = self.selEntry
	local cf = self.chatFrame
	if not (entry and cf) then return end
	local search = private.Addon and private.Addon:GetModule("Search", true)
	self.handing = true
	self.f:Hide()
	self.handing = nil
	if search and search.ShowEntry then
		search:ShowEntry(cf, entry, self.query or "")
	end
end

-- The words marked in the chat window itself while this window (or the chat's search box) searches.
function W:Highlight()
	local search = private.Addon and private.Addon:GetModule("Search", true)
	if search and search.SetHighlight and search:IsEnabled() and self.chatFrame then
		search:SetHighlight(self.chatFrame, self.q or "", self.selEntry, "window")
	end
end

function W:OnHide()
	if self.job then self.job:Stop(); self.job = nil end
	GameTooltip:Hide()
	if self.handing then return end
	local search = private.Addon and private.Addon:GetModule("Search", true)
	if search and search.WindowClosed and self.chatFrame then search:WindowClosed(self.chatFrame) end
end

-- Escape: back from the copy view, then clears the search, then closes.
function W:Escape(fromWindow)
	local f = self.f
	if f.copy:IsShown() then self:HideCopy() return true end
	if (self.query or "") ~= "" then
		self:SetQuery("", true)
		return true
	end
	if fromWindow then return false end
	f:Hide()
	return true
end

--[[------------------------------------------------
	Select all / shown
------------------------------------------------]] --

function W:ShowCopy(onlyShown)
	local f = self.f
	local out = {}
	local lines = self.lines or {}
	if onlyShown then
		for _, li in ipairs(self.shown or {}) do out[#out + 1] = lines[li].plain end
	else
		for _, l in ipairs(lines) do
			if not l.low then l = CL.Line(l.entry) or l end
			if l.plain then out[#out + 1] = l.plain end
		end
	end
	self.copyText = table.concat(out, "\n")
	f.list:Hide()
	f.ctx:Hide()
	f.copy:Show()
	local area = self:CopyArea()
	area.box:SetWidth(math.max(100, (f.copy:GetWidth() or 800) - 30))
	area.box:SetText(self.copyText)
	area.box:SetFocus()
	area.box:HighlightText()
	f.copy.head:SetText(("%d lines selected. Press Ctrl+C to copy them."):format(#out))
end

function W:HideCopy(quiet)
	local f = self.f
	if not f then return end
	f.copy:Hide()
	if f.copy.area then f.copy.area.box:SetText(""); f.copy.area.box:ClearFocus() end
	self.copyText = nil
	f.list:Show()
	f.ctx:SetShown(self.selEntry ~= nil)
	if not quiet then f.search:SetFocus() end
end
