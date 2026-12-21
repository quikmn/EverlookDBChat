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

	function module:CreateSearchBox(chatFrame)
		local name = chatFrame:GetName()
		local f = CreateFrame("EditBox", name .. "ChatSearchEditBox", chatFrame, "SearchBoxTemplate")
		f:Hide()
		release(f)
		flatten(f)

		f:SetWidth(180)
		f:SetHeight(18)
		f:SetFrameStrata("HIGH")
		f:SetPoint("TOPRIGHT", chatFrame, "TOPRIGHT", -2, -2)
		f:SetAutoFocus(false)
		f:HookScript("OnEditFocusLost", function()
			f:Hide()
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
				module:UpdateMatches(f)
				module:Step(f, 0)
			end
		end)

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

	-- Plain text of a chat line: colours, links and icons removed.
	local function plain(text)
		text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
		text = text:gsub("|H.-|h(.-)|h", "%1"):gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|K.-|k", "")
		return text:lower()
	end

	-- f.matches = history indices (1 = newest line) of the lines that contain the text.
	function module:UpdateMatches(f)
		local chatFrame = f:GetParent()
		f.matches = {}
		f.pos = 0
		local query = f:GetText()
		if not query or issecretvalue(query) or query == "" or not chatFrame.historyBuffer then
			f.count:SetText("")
			return
		end
		query = query:lower()
		for i = 1, chatFrame:GetNumMessages() do
			local entry = chatFrame.historyBuffer:GetEntryAtIndex(i)
			local text = entry and entry.message
			if type(text) == "string" and not issecretvalue(text) and plain(text):find(query, 1, true) then
				f.matches[#f.matches + 1] = i
			end
		end
	end

	-- step 1 = older match, -1 = newer, 0 = the newest (after typing).
	function module:Step(f, step)
		local chatFrame = f:GetParent()
		if not f.matches then
			self:UpdateMatches(f)
		end
		local total = #f.matches
		if total == 0 then
			local text = f:GetText()
			f.count:SetText((text and not issecretvalue(text) and text ~= "") and "0" or "")
			return
		end
		if step == 0 then
			f.pos = 1
		else
			f.pos = ((f.pos or 0) - 1 + step) % total + 1
		end
		f.count:SetText(("%d/%d"):format(f.pos, total))
		local index = f.matches[f.pos]
		local visible = type(chatFrame.visibleLines) == "table" and #chatFrame.visibleLines or 0
		local offset = math.max(0, index - 1 - math.floor(visible / 2))
		if chatFrame.ResetAllFadeTimes then
			chatFrame:ResetAllFadeTimes()
		end
		chatFrame:SetScrollOffset(offset)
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
