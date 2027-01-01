---------------------------------------------------------------------------------
-- Search: a search box on each chat window, and /find.
--
-- EverlookDB Chat changes (GPL-3.0): Ctrl+F opens the box (while typing in the
-- chat, or with the mouse over a chat window), and so does the magnifier at a chat
-- window's top right corner (shown while the mouse is over the window); typing jumps to the newest match;
-- Enter, Shift+Enter and the arrow keys step through matches; Esc closes it.
-- Lines whose text is hidden from addons (secret values) are skipped.
--
-- The box is hidden until Ctrl+F (or a call to OpenSearch) and hides again when
-- it loses focus or Esc is pressed: there is never a box sitting on the chat.
-- It is flat (dark slate, thin blue line) without the game's input box art.
--
-- Ctrl+F is only taken where it is meant for the chat:
--   * in a chat edit box: a post-hook of its OnKeyDown, nothing else changes;
--   * with the mouse over the chat: a keyboard frame that passes every key on
--     (SetPropagateKeyboardInput) and keeps only Ctrl+F while the mouse is over a
--     chat window. That call is not allowed in combat, so this frame is hidden in
--     combat and Ctrl+F then works as it does without this addon.
---------------------------------------------------------------------------------

local issecretvalue = issecretvalue or function()
	return false
end

EverlookDBChat:AddModuleToLoad(function()
	local module = EverlookDBChat:NewModule("Search", "AceHook-3.0")
	local PL = module.PL
	local ChatUI = EverlookDBChat.ChatUI

	EverlookDBChat:SetModuleDefaults(module.name, {
		profile = {
			on = true,
			ctrlf = true,
			button = true,
		}
	})

	EverlookDBChat:SetModuleOptions(module.name, {
		name = PL.module_name,
		desc = PL.module_desc,
		type = "group",
		args = {
			info = {
				name = PL.module_info,
				type = "description",
				order = 10,
			},
			ctrlf = {
				name = PL["ctrlf_name"],
				desc = PL["ctrlf_desc"],
				type = "toggle",
				order = 15,
			},
			button = {
				name = PL["button_name"],
				desc = PL["button_desc"],
				type = "toggle",
				order = 16,
				set = function(_, v)
					module.db.profile.button = v
					module:UpdateButtons()
				end,
			},
		}
	})

	-- Buttons hides scroll/search chrome by name; this box is ours, keep it usable.
	local function release(f)
		f.everlookHidden = false
	end

	-- The game's input box art off, a flat dark box with a thin blue line instead.
	local function flatten(f)
		for _, key in ipairs({ "Left", "Middle", "Right", "Mid" }) do
			local t = f[key]
			if type(t) == "table" and t.SetTexture then
				t:SetTexture(nil)
			end
		end
		local bg = f:CreateTexture(nil, "BACKGROUND")
		bg:SetColorTexture(0.07, 0.09, 0.12, 0.92)
		bg:SetPoint("TOPLEFT", f, "TOPLEFT", -4, 2)
		bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, -2)
		local line = f:CreateTexture(nil, "BORDER")
		line:SetColorTexture(0.30, 0.62, 1.00, 1)
		line:SetHeight(1)
		line:SetPoint("BOTTOMLEFT", bg, "BOTTOMLEFT")
		line:SetPoint("BOTTOMRIGHT", bg, "BOTTOMRIGHT")
		f:SetTextColor(0.92, 0.94, 0.97)
	end

	-- A small square button next to the box (Older, Newer, Results).
	local function boxButton(f, icon, tip, body, onClick)
		local UI = LibStub("EverlookUI-1")
		local b = UI.IconButton(f, icon, tip, onClick, 18)
		b.tipBody = body
		b:SetFrameStrata("HIGH")
		local bg = b:CreateTexture(nil, "BACKGROUND", nil, -1)
		bg:SetColorTexture(0.07, 0.09, 0.12, 0.92)
		bg:SetAllPoints()
		release(b)
		return b
	end

	function module:CreateSearchBox(chatFrame)
		local name = chatFrame:GetName()
		local f = CreateFrame("EditBox", name .. "ChatSearchEditBox", chatFrame, "SearchBoxTemplate")
		f:Hide()
		release(f)
		flatten(f)

		f:SetWidth(170)
		f:SetHeight(18)
		f:SetFrameStrata("HIGH")
		f:SetPoint("TOPRIGHT", chatFrame, "TOPRIGHT", -62, -2)
		f:SetAutoFocus(false)
		f:HookScript("OnEditFocusLost", function()
			-- a click on its own buttons keeps it open
			if f.keep then return end
			f:Hide()
		end)
		f:HookScript("OnHide", function()
			module:BoxClosed(f)
		end)
		f.count = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
		f.count:SetPoint("RIGHT", f, "RIGHT", -18, 0)
		f:SetScript("OnEscapePressed", function()
			module:CloseSearch(f)
		end)
		f:SetScript("OnEnterPressed", function()
			module:Step(f, IsShiftKeyDown() and -1 or 1)
		end)
		f:SetScript("OnArrowPressed", function(_, key)
			if key == "UP" then
				module:Step(f, 1)
			elseif key == "DOWN" then
				module:Step(f, -1)
			end
		end)
		f:HookScript("OnTextChanged", function(_, userInput)
			if userInput then
				module:UpdateMatches(f, function()
					module:Step(f, 0)
					module:Typed(f)
				end)
			end
		end)

		-- Older, Newer and Results, right of the box
		local function keep(fn)
			return function()
				f.keep = true
				fn()
				f.keep = nil
				if f:IsShown() then f:SetFocus() end
			end
		end
		f.older = boxButton(f, "chevron-up", "Older match", "Enter or the up arrow.", keep(function() module:Step(f, 1) end))
		f.older:SetPoint("LEFT", f, "RIGHT", 2, 0)
		f.newer = boxButton(f, "chevron", "Newer match", "Shift+Enter or the down arrow.", keep(function() module:Step(f, -1) end))
		f.newer:SetPoint("LEFT", f.older, "RIGHT", 1, 0)
		f.list = boxButton(f, "text", "Results", "Only the lines with your words, large, in the middle of the screen.", function()
			module:OpenResults(f, true)
		end)
		f.list:SetPoint("LEFT", f.newer, "RIGHT", 1, 0)
		for _, b in ipairs({ f.older, f.newer, f.list }) do
			b:HookScript("OnMouseDown", function() f.keep = true end)
			b:HookScript("OnMouseUp", function() f.keep = nil end)
		end

		return f
	end

	-- A magnifier at the chat window's top right corner, shown while the mouse is over the window: a click opens
	-- the search box (the same as Ctrl+F). It hides while the box is open.
	function module:CreateSearchButton(chatFrame)
		local name = chatFrame:GetName()
		local b = CreateFrame("Button", name .. "EverlookSearchButton", chatFrame)
		b:SetSize(18, 18)
		b:SetFrameStrata("HIGH")
		b:SetPoint("TOPRIGHT", chatFrame, "TOPRIGHT", -2, -2)
		local icon = b:CreateTexture(nil, "ARTWORK")
		icon:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
		icon:SetAllPoints()
		icon:SetVertexColor(0.85, 0.88, 0.92)
		b.icon = icon
		b:SetAlpha(0)
		b:SetScript("OnClick", function()
			module:OpenSearch(chatFrame)
		end)
		b:SetScript("OnEnter", function(self)
			self.icon:SetVertexColor(1, 1, 1)
			GameTooltip:SetOwner(self, "ANCHOR_LEFT")
			GameTooltip:SetText(PL["button_name"])
			GameTooltip:AddLine(PL["button_tip"], 0.8, 0.8, 0.8, true)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function(self)
			self.icon:SetVertexColor(0.85, 0.88, 0.92)
			GameTooltip:Hide()
		end)
		-- seen while the mouse is over the chat window (checked a few times a second, only while shown)
		local wait = 0
		b:SetScript("OnUpdate", function(self, elapsed)
			wait = wait - elapsed
			if wait > 0 then
				return
			end
			wait = 0.15
			local box = module.searchBoxes[name]
			local over = chatFrame:IsMouseOver() or self:IsMouseOver()
			self:SetAlpha((over and not (box and box:IsShown())) and 1 or 0)
		end)
		release(b)
		return b
	end

	function module:UpdateButtons()
		local on = self:IsEnabled() and self.db.profile.button
		for name, frame in pairs(EverlookDBChat.HookedFrames) do
			if on and not self.searchButtons[name] then
				self.searchButtons[name] = self:CreateSearchButton(frame)
			end
		end
		for _, b in pairs(self.searchButtons) do
			b:SetShown(on and true or false)
		end
	end

	EverlookDBChat:SetModuleInit(module, function(self)
		self.searchBoxes = {}
		self.searchButtons = {}
	end)

	function module:EverlookDBChat_FramesUpdated(_, name, chatFrame)
		if not self.searchBoxes[name] then
			self.searchBoxes[name] = self:CreateSearchBox(chatFrame)
		end
		self:UpdateButtons()
	end

	--[[------------------------------------------------
		Search box: matches and jumping
	------------------------------------------------]] --

	local CL = EverlookDBChat.ChatLines

	-- f.matches = history entries (newest first) of the lines that contain the text (the name or the text of the
	-- line, as the results window searches). Lines read for the first time are read a few milliseconds per frame;
	-- after(f) runs when the matches are known (at once when the lines were read before).
	function module:UpdateMatches(f, after)
		local chatFrame = f:GetParent()
		if f.job then f.job:Stop(); f.job = nil end
		f.matches = {}
		f.pos = 0
		local query = f:GetText()
		if not query or issecretvalue(query) or query == "" or not chatFrame.historyBuffer then
			f.count:SetText("")
			f.query = nil
			self:SetHighlight(chatFrame, "", nil, "box")
			if after then after(f) end
			return
		end
		query = query:lower()
		local buffer = chatFrame.historyBuffer
		local n = chatFrame:GetNumMessages()
		f.job = CL.Job(function()
			local out = {}
			for i = 1, n do
				local entry = buffer:GetEntryAtIndex(i)
				local line = entry and CL.Line(entry)
				if line and line.low:find(query, 1, true) then
					out[#out + 1] = entry
				end
				if i % 64 == 0 then CL.Yield(i) end
			end
			return out
		end, function(out)
			f.job = nil
			f.matches = out
			f.query = query
			if after then after(f) end
		end)
		if not f.job:IsRunning() then f.job = nil end -- done at once
	end

	-- The history index of an entry now (new lines push it up): nil when it is gone.
	local function indexOf(chatFrame, entry, hint)
		local buffer = chatFrame.historyBuffer
		local n = chatFrame:GetNumMessages()
		hint = hint or 1
		for d = 0, n do
			local a, b = hint + d, hint - d
			if a <= n and buffer:GetEntryAtIndex(a) == entry then return a end
			if b >= 1 and b ~= a and buffer:GetEntryAtIndex(b) == entry then return b end
			if a > n and b < 1 then break end
		end
		return nil
	end

	-- The chat scrolled so that entry is in the middle.
	local function scrollTo(chatFrame, entry)
		local index = indexOf(chatFrame, entry)
		if not index then return end
		local visible = type(chatFrame.visibleLines) == "table" and #chatFrame.visibleLines or 0
		local offset = math.max(0, index - 1 - math.floor(visible / 2))
		if chatFrame.ResetAllFadeTimes then
			chatFrame:ResetAllFadeTimes()
		end
		chatFrame:SetScrollOffset(offset)
	end

	local function setCount(f)
		local total = f.matches and #f.matches or 0
		if total == 0 then
			local text = f:GetText()
			f.count:SetText((text and not issecretvalue(text) and text ~= "") and "none" or "")
		else
			f.count:SetText(("%d of %d"):format(f.pos or 0, total))
		end
		local steps = total > 0
		f.older:SetAlpha(steps and (f.pos or 0) < total and 1 or 0.35)
		f.newer:SetAlpha(steps and (f.pos or 0) > 1 and 1 or 0.35)
		f.list:SetAlpha(steps and 1 or 0.35)
	end

	-- step 1 = older match, -1 = newer, 0 = the newest (after typing). Stops at the oldest and the newest.
	function module:Step(f, step)
		local chatFrame = f:GetParent()
		if f.job then return end -- still reading: the newest match is shown when it is done
		if not f.matches then
			self:UpdateMatches(f, function() module:Step(f, step) end)
			return
		end
		local total = #f.matches
		if total == 0 then
			setCount(f)
			return
		end
		if step == 0 then
			f.pos = 1
		else
			f.pos = math.max(1, math.min(total, (f.pos or 0) + step))
		end
		setCount(f)
		local entry = f.matches[f.pos]
		self:SetHighlight(chatFrame, f.query or "", entry, "box")
		scrollTo(chatFrame, entry)
		local W = EverlookDBChat.LineWindow
		if W and W:IsShown() and W.chatFrame == chatFrame then
			W:SelectEntry(entry)
		end
	end

	-- Typing in the box: the results window follows (opened without taking the keyboard, when that is on).
	function module:Typed(f)
		local W = EverlookDBChat.LineWindow
		if not W then return end
		local chatFrame = f:GetParent()
		local text = f:GetText() or ""
		if issecretvalue(text) then return end
		if W:IsShown() and W.chatFrame == chatFrame then
			W:SetQuery(text, false, true)
			return
		end
		if not self.db.profile.results or #text < 2 or not (f.matches and #f.matches > 0) then return end
		if self.resultsTimer then self.resultsTimer:Cancel() end
		self.resultsTimer = C_Timer.NewTimer(0.35, function()
			self.resultsTimer = nil
			if f:IsShown() and f:GetText() == text then
				self:OpenResults(f, false)
			end
		end)
	end

	-- The results window on the box's search. focus: it takes the keyboard (the Results button).
	function module:OpenResults(f, focus)
		local W = EverlookDBChat.LineWindow
		if not W then return end
		local text = f:GetText() or ""
		if issecretvalue(text) then text = "" end
		W:Open(f:GetParent(), { query = text, focus = focus, fromSearch = true })
		local entry = f.matches and f.pos and f.matches[f.pos]
		if entry then W:SelectEntry(entry) end
		if not focus and f:IsShown() then f:SetFocus() end
	end

	--[[------------------------------------------------
		The searched words marked in the chat window
	------------------------------------------------]] --

	local CHAT_MARK = "ff3df2ff" -- a searched word in the chat: bright cyan, seen on every channel's colour
	local BAND_OTHER = { 1.00, 0.82, 0.20, 0.13 }
	local BAND_CURRENT = { 0.35, 0.66, 1.00, 0.34 }

	-- The search the chat window shows: hl = { frame, q (lower case), cur (the entry of the current match) }.
	-- owner: "box" or "window" (the one that set it last). q = "" clears it.
	function module:SetHighlight(chatFrame, q, cur, owner)
		local old = self.hl
		if q == nil or q == "" then
			if old and old.frame == chatFrame then
				self.hl = nil
				self:RedrawChat(chatFrame)
			end
			return
		end
		q = q:lower()
		if old and old.frame ~= chatFrame then
			self.hl = nil
			self:RedrawChat(old.frame)
		end
		self.hl = { frame = chatFrame, q = q, cur = cur, owner = owner }
		self:WatchChat(chatFrame)
		self:RedrawChat(chatFrame)
	end

	-- Our part of drawing a chat window: called by the chat window after it drew its lines (the game's own hook
	-- for that, AddOnDisplayRefreshedCallback). Nothing to do while no search is open.
	function module:WatchChat(chatFrame)
		if chatFrame.everlookSearchWatched or not chatFrame.AddOnDisplayRefreshedCallback then return end
		chatFrame.everlookSearchWatched = true
		chatFrame:AddOnDisplayRefreshedCallback(function(cf)
			if module.hl and module.hl.frame == cf then
				module:MarkChat(cf)
			elseif cf.everlookBands and cf.everlookBandsShown then
				for _, b in pairs(cf.everlookBands) do b:Hide() end
				cf.everlookBandsShown = nil
			end
		end)
	end

	function module:RedrawChat(chatFrame)
		if not chatFrame then return end
		if chatFrame.MarkDisplayDirty then
			chatFrame:MarkDisplayDirty()
		elseif chatFrame.RefreshDisplay then
			chatFrame:RefreshDisplay()
		end
		if not self.hl or self.hl.frame ~= chatFrame then
			if chatFrame.everlookBands then
				for _, b in pairs(chatFrame.everlookBands) do b:Hide() end
				chatFrame.everlookBandsShown = nil
			end
		end
	end

	local function band(cf, i)
		cf.everlookBands = cf.everlookBands or {}
		local b = cf.everlookBands[i]
		if not b then
			b = cf:CreateTexture(nil, "BACKGROUND", nil, 7)
			b.bar = cf:CreateTexture(nil, "BORDER")
			b.bar:SetWidth(2)
			b.bar:SetPoint("TOPLEFT", b, "TOPLEFT")
			b.bar:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT")
			b.bar:SetColorTexture(0.35, 0.66, 1.0, 1)
			hooksecurefunc(b, "Hide", function(self)
				self.bar:Hide()
				for _, x in ipairs(self.boxes or {}) do x:Hide() end
			end)
			cf.everlookBands[i] = b
		end
		return b
	end

	local MARK_ON_BOX = "ff141414" -- a searched word on its box (a line that fits on one row)
	local MARK_BOX = { 1.00, 0.80, 0.18, 0.95 }

	-- Boxes behind the matches of a line that fits on one row, measured with the line's own font.
	local function boxes(cf, b, fs, runs, marks)
		local m = cf.everlookMeasure
		if not m then
			m = cf:CreateFontString(nil, "BACKGROUND")
			m:SetAlpha(0)
			m:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -4000, 4000)
			cf.everlookMeasure = m
		end
		m:SetFontObject(fs:GetFontObject())
		b.boxes = b.boxes or {}
		local n = 0
		for i = 1, #marks, 2 do
			if n >= 4 then break end
			m:SetText(CL.Emit(runs, 1, marks[i] - 1, nil, { codes = false }))
			local x = m:GetStringWidth() or 0
			m:SetText(CL.Emit(runs, marks[i], marks[i + 1], nil, { codes = false }))
			local w = m:GetStringWidth() or 0
			n = n + 1
			local box = b.boxes[n]
			if not box then
				box = cf:CreateTexture(nil, "BORDER", nil, 1)
				box:SetColorTexture(MARK_BOX[1], MARK_BOX[2], MARK_BOX[3], MARK_BOX[4])
				b.boxes[n] = box
			end
			box:ClearAllPoints()
			box:SetPoint("TOPLEFT", fs, "TOPLEFT", x - 1, 1)
			box:SetPoint("BOTTOMLEFT", fs, "BOTTOMLEFT", x - 1, -1)
			box:SetWidth(w + 2)
			box:SetAlpha(fs:GetAlpha() or 1)
			box:Show()
		end
		for k = n + 1, #b.boxes do b.boxes[k]:Hide() end
	end

	-- The visible lines of the search's chat window: every match marked (on a bright box when the line fits on one
	-- row, else in bright cyan), a faint band behind a line with a match and a blue one behind the current match.
	function module:MarkChat(cf)
		local hl = self.hl
		local lines = cf.visibleLines
		if not (hl and type(lines) == "table") then return end
		local shown = false
		for i, fs in ipairs(lines) do
			local info = fs.messageInfo
			local b = cf.everlookBands and cf.everlookBands[i]
			local line = info and fs:IsShown() and CL.Line(info)
			local marks = line and CL.LineMarks(line, hl.q)
			if marks and #marks > 0 then
				local runs = CL.Runs(info.message)
				fs:SetText(CL.Emit(runs, 1, #line.plain, marks, { hl = CHAT_MARK }))
				b = band(cf, i)
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", fs, "TOPLEFT", -4, 1)
				b:SetPoint("BOTTOMRIGHT", fs, "BOTTOMRIGHT", 2, -1)
				local current = info == hl.cur
				local c = current and BAND_CURRENT or BAND_OTHER
				b:SetColorTexture(c[1], c[2], c[3], c[4])
				b:SetAlpha(fs:GetAlpha() or 1)
				b:Show()
				b.bar:SetShown(current)
				b.current = current
				local oneRow = fs.GetNumLines and fs:GetNumLines() == 1 and (not fs.GetJustifyH or fs:GetJustifyH() == "LEFT")
				if oneRow then
					fs:SetText(CL.Emit(runs, 1, #line.plain, marks, { hl = MARK_ON_BOX }))
					boxes(cf, b, fs, runs, marks)
				elseif b.boxes then
					for _, x in ipairs(b.boxes) do x:Hide() end
				end
				shown = true
			elseif b then
				b:Hide()
				b.current = nil
			end
		end
		cf.everlookBandsShown = shown or nil
	end

	-- "Show in chat" in the results window: the chat's search box gets the search, the chat scrolls to the line and
	-- the line flashes.
	function module:ShowEntry(chatFrame, entry, query)
		self:OpenSearch(chatFrame)
		local f = self.searchBoxes[chatFrame:GetName()]
		if not f then return end
		f:SetText(query or "")
		self:UpdateMatches(f, function()
			f.pos = 1
			for i, e in ipairs(f.matches or {}) do
				if e == entry then f.pos = i break end
			end
			setCount(f)
		end)
		self:SetHighlight(chatFrame, query, entry, "box")
		scrollTo(chatFrame, entry)
		self:Flash(chatFrame)
	end

	-- The current match's band blinks a few times.
	function module:Flash(chatFrame)
		if self.flashTicker then self.flashTicker:Cancel() end
		local n = 0
		self.flashTicker = C_Timer.NewTicker(0.15, function(t)
			n = n + 1
			for _, b in pairs(chatFrame.everlookBands or {}) do
				if b.current and b:IsShown() then
					b:SetAlpha(n % 2 == 1 and 0.25 or 1)
					b.bar:SetAlpha(n % 2 == 1 and 0.25 or 1)
				end
			end
			if n >= 8 then
				t:Cancel()
				module.flashTicker = nil
			end
		end, 8)
	end

	-- The box closed (Escape, or it lost the keyboard): its marks go, unless the results window still searches.
	function module:BoxClosed(f)
		if self.resultsTimer then self.resultsTimer:Cancel(); self.resultsTimer = nil end
		local chatFrame = f:GetParent()
		local W = EverlookDBChat.LineWindow
		if W and W:IsShown() and W.chatFrame == chatFrame then
			W:Highlight()
			return
		end
		self:SetHighlight(chatFrame, "", nil)
	end

	-- The results window closed: the box's search stays marked while the box is open, else the marks go.
	function module:WindowClosed(chatFrame)
		local f = self.searchBoxes and self.searchBoxes[chatFrame:GetName()]
		if f and f:IsShown() and f.matches and #f.matches > 0 then
			self:SetHighlight(chatFrame, f.query or "", f.matches[f.pos or 1], "box")
		else
			self:SetHighlight(chatFrame, "", nil)
		end
	end

	function module:OpenSearch(chatFrame)
		chatFrame = chatFrame or SELECTED_CHAT_FRAME
		if not (chatFrame and self:IsEnabled()) then
			return
		end
		local name = chatFrame:GetName()
		local f = self.searchBoxes[name]
		if not f and EverlookDBChat.HookedFrames[name] then
			f = self:CreateSearchBox(chatFrame)
			self.searchBoxes[name] = f
		end
		if not f then
			return
		end
		release(f)
		-- where the chat was scrolled to: Escape goes back there
		if not f:IsShown() then
			local at = chatFrame.GetScrollOffset and chatFrame:GetScrollOffset()
			f.scrollBefore = type(at) == "number" and not issecretvalue(at) and at or nil
		end
		f:Show()
		f:SetFocus()
		f:HighlightText()
		f.matches = nil
	end

	-- Escape: the search goes away and the chat is back where it was scrolled to before searching.
	function module:CloseSearch(f)
		local back = f.scrollBefore
		f.scrollBefore = nil
		f:SetText("")
		f.count:SetText("")
		f.matches = nil
		f:ClearFocus()
		f:Hide()
		local chatFrame = f:GetParent()
		if back and back > 0 and chatFrame.SetScrollOffset then
			chatFrame:SetScrollOffset(back)
		else
			chatFrame:ScrollToBottom()
		end
	end

	--[[------------------------------------------------
		Ctrl+F
	------------------------------------------------]] --

	local function isCtrlF(key)
		return key == "F" and IsControlKeyDown() and not IsAltKeyDown() and module.db.profile.ctrlf
	end

	-- Typing in a chat edit box: open the search of that window.
	function module:OnChatEditKeyDown(editBox, key)
		if issecretvalue(key) or not isCtrlF(key) then
			return
		end
		local chatFrame = editBox.chatFrame or SELECTED_CHAT_FRAME
		C_Timer.After(0, function()
			module:OpenSearch(chatFrame)
		end)
	end

	function module:HookEditBoxes()
		for _, frameName in ipairs(CHAT_FRAMES or {}) do
			local editBox = _G[frameName .. "EditBox"]
			if editBox and not self:IsHooked(editBox, "OnKeyDown") then
				self:SecureHookScript(editBox, "OnKeyDown", "OnChatEditKeyDown")
			end
		end
	end

	-- Mouse over the chat: a frame that sees keys first and passes all of them on,
	-- except Ctrl+F while the mouse is over a chat window. Out of combat only.
	function module:CreateKeyCatcher()
		if self.keyCatcher or InCombatLockdown() then
			return
		end
		local catcher = CreateFrame("Frame", nil, UIParent)
		self.keyCatcher = catcher
		catcher:SetPropagateKeyboardInput(true)
		catcher:EnableKeyboard(true)
		catcher:SetScript("OnKeyDown", function(frame, key)
			if InCombatLockdown() or issecretvalue(key) or not isCtrlF(key) then
				return
			end
			local over, chatFrame = ChatUI:IsMouseOverChat()
			if not over then
				return
			end
			frame:SetPropagateKeyboardInput(false) -- keep this one key
			C_Timer.After(0, function()
				if not InCombatLockdown() then
					frame:SetPropagateKeyboardInput(true)
				end
			end)
			module:OpenSearch(chatFrame or SELECTED_CHAT_FRAME)
		end)
		catcher:RegisterEvent("PLAYER_REGEN_DISABLED")
		catcher:RegisterEvent("PLAYER_REGEN_ENABLED")
		catcher:SetScript("OnEvent", function(frame, event)
			if event == "PLAYER_REGEN_DISABLED" then
				frame:Hide()
			elseif module:IsEnabled() then
				frame:SetPropagateKeyboardInput(true)
				frame:Show()
			end
		end)
	end

	function module:OnModuleEnable()
		EverlookDBChat.RegisterChatEvent(self, EverlookDBChat.Events.FRAMES_UPDATED)

		self:HookEditBoxes()
		if FCF_OpenTemporaryWindow and not self:IsHooked("FCF_OpenTemporaryWindow") then
			self:SecureHook("FCF_OpenTemporaryWindow", "HookEditBoxes")
		end
		if self.keyCatcher then
			if not InCombatLockdown() then
				self.keyCatcher:SetPropagateKeyboardInput(true)
				self.keyCatcher:Show()
			end
		elseif InCombatLockdown() then
			self.waitFrame = self.waitFrame or CreateFrame("Frame")
			self.waitFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
			self.waitFrame:SetScript("OnEvent", function(frame)
				frame:UnregisterAllEvents()
				if module:IsEnabled() then
					module:CreateKeyCatcher()
				end
			end)
		else
			self:CreateKeyCatcher()
		end

		for name, frame in pairs(EverlookDBChat.HookedFrames) do
			if not self.searchBoxes[name] then
				self.searchBoxes[name] = self:CreateSearchBox(frame)
			end
		end
		self:UpdateButtons()
	end

	function module:OnModuleDisable()
		for _, f in pairs(self.searchBoxes) do
			f:Hide()
		end
		for _, b in pairs(self.searchButtons) do
			b:Hide()
		end
		if self.keyCatcher then
			self.keyCatcher:Hide()
		end
		self:UnhookAll()
	end

	SLASH_EDBCHAT_FIND1 = "/find"
	SlashCmdList["EDBCHAT_FIND"] = function(msg)
		module:Find(msg, true)
	end

	local foundlines = {}
	local scrapelines = {}

	local CLR = EverlookDBChat.CLR
	local function SearchTerm(term)
		return CLR:Colorize("ffff40", term)
	end

	function module:Find(word, all, frame)
		if not self.db.profile.on then
			return
		end

		if frame == nil then
			frame = SELECTED_CHAT_FRAME
		end

		if not word then
			return
		end

		if #word <= 1 then
			frame:ScrollToBottom()
			self:Output(frame, PL.err_tooshort)
			return
		end

		if frame:GetNumMessages() == 0 then
			frame:ScrollToBottom()
			self:Output(frame, PL.err_notfound)
			return
		end

		self.lastsearch = word

		self:ScrapeFrame(frame, nil, true)

		for _, v in ipairs(scrapelines) do
			if v.message and v.message:find(EverlookDBChat:CaseInsensitveWordPattern(word)) then
				if all then
					table.insert(foundlines, v)
				else
					return
				end
			end
		end

		self.lastsearch = nil

		frame:ScrollToBottom()

		if all and #foundlines > 0 then
			self:Output(frame, "-------------------------------------------------------------")
			self:Output(frame, PL.find_results .. ": " .. SearchTerm(word))

			EverlookDBChat.loading = true -- prevent double timestamp
			for _, v in ipairs(foundlines) do
				frame:AddMessage(v.message:gsub("|K.-|k", PL.bnet_removed), v.r, v.g, v.b)
			end
			EverlookDBChat.loading = nil
			self:Output(frame, "-------------------------------------------------------------")
		else
			self:Output(frame, PL.err_notfound)
		end

		wipe(foundlines)
		wipe(scrapelines)
	end

	function module:ScrapeFrame(frame)
		wipe(scrapelines)

		for i = frame:GetNumMessages(), 1, -1 do
			local msg = frame.historyBuffer:GetEntryAtIndex(i)

			if msg and msg.message then
				table.insert(scrapelines, msg)
			end
		end
	end

	return
end) -- EverlookDBChat:AddModuleToLoad
