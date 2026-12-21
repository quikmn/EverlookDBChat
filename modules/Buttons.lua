--
-- Prat - A framework for World of Warcraft chat mods
--
-- Copyright (C) 2006-2018  Prat Development Team
--
-- This program is free software; you can redistribute it and/or
-- modify it under the terms of the GNU General Public License
-- as published by the Free Software Foundation; either version 2
-- of the License, or (at your option) any later version.
--
-- This program is distributed in the hope that it will be useful,
-- but WITHOUT ANY WARRANTY; without even the implied warranty of
-- MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
-- GNU General Public License for more details.
--
-- You should have received a copy of the GNU General Public License
-- along with this program; if not, write to:
--
-- Free Software Foundation, Inc.,
-- 51 Franklin Street, Fifth Floor,
-- Boston, MA  02110-1301, USA.
--
--
-------------------------------------------------------------------------------

EverlookDBChat:AddModuleToLoad(function()
	local module = EverlookDBChat:NewModule("Buttons", "AceHook-3.0")
	local PL = module.PL

	EverlookDBChat:SetModuleDefaults(module.name, {
		profile = {
			on = true,
			scrollReminder = true,
			scrollBar = true,
			showButtons = false,
			showBnet = true,
			showMenu = true,
			showminimize = true,
			showvoice = true,
			showchannel = true,
		}
	})

	EverlookDBChat:SetModuleOptions(module.name, {
		name = PL["Buttons"],
		desc = PL["Chat window button options."],
		type = "group",
		args = {
			showButtons = {
				name = PL["Show Arrows"],
				desc = PL["Toggle showing chat arrows for each chat window."],
				type = "toggle",
				order = 100
			},
			scrollBar = {
				name = PL["scrollBar_name"],
				desc = PL["scrollBar_desc"],
				type = "toggle",
				order = 105
			},
			scrollReminder = {
				name = PL["scrollReminder_name"],
				desc = PL["scrollReminder_desc"],
				type = "toggle",
				order = 110
			},
			showBnet = {
				name = PL["showbnet_name"],
				desc = PL["showbnet_desc"],
				type = "toggle",
				order = 120
			},
			showMenu = {
				name = PL["showmenu_name"],
				desc = PL["showmenu_desc"],
				type = "toggle",
				order = 130
			},
			showminimize = {
				name = PL["showminimize_name"],
				desc = PL["showminimize_desc"],
				type = "toggle",
				order = 140
			},
			showvoice = {
				name = PL["showvoice_name"],
				desc = PL["showvoice_desc"],
				type = "toggle",
				order = 150,
				hidden = not EverlookDBChat.IsModernAPI,
			},
			showchannel = {
				name = PL["showchannel_name"],
				desc = PL["showchannel_desc"],
				type = "toggle",
				order = 160,
			}
		}
	})

	--[[------------------------------------------------
	  Module Event Functions
	------------------------------------------------]] --

	function module:GetDescription()
		return PL["Chat window button options."]
	end

	local function hide(self)
		if not self.override then
			self:Hide()
		end
		self.override = nil
	end

	function module:OnModuleEnable()
		local buttons3 = EverlookDBChat:GetModule("OriginalButtons")
		if buttons3 then
			self.disabledB3 = true
			buttons3.db.profile.on = false
			buttons3:Disable()
			LibStub("AceConfigRegistry-3.0"):NotifyChange("EverlookDB Chat")
		end

		self:APLyAllSettings()

		EverlookDBChat.RegisterChatEvent(self, EverlookDBChat.Events.POST_ADDMESSAGE)

		self:SecureHook("FCF_SetButtonSide")

		-- New windows (whisper tabs, a new chat window) get the same treatment.
		EverlookDBChat.RegisterChatEvent(self, EverlookDBChat.Events.FRAMES_UPDATED)
		for _, fn in ipairs({ "FCF_OpenTemporaryWindow", "FCF_OpenNewWindow" }) do
			if _G[fn] and not self:IsHooked(fn) then
				self:SecureHook(fn, "ReapplyChrome")
			end
		end
		if not self.chromeEvents then
			self.chromeEvents = CreateFrame("Frame")
			self.chromeEvents:SetScript("OnEvent", function()
				module:ReapplyChrome()
			end)
		end
		self.chromeEvents:RegisterEvent("UPDATE_CHAT_WINDOWS")
		self:UpdateScrollBars()
	end

	function module:EverlookDBChat_FramesUpdated()
		self:ReapplyChrome()
		self:UpdateScrollBars()
	end

	-- A thin scroll bar of our own on the right edge of each chat window, without arrows: drag its thumb to go
	-- anywhere in the window's history at once, or click the track to jump there. The mouse wheel works on it too.
	-- Faint until the mouse is over the window. The chat's own scroll offset is the truth: 0 is the newest line.
	local function scrollInfo(frame)
		local max = frame.GetMaxScrollRange and frame:GetMaxScrollRange()
		local off = frame.GetScrollOffset and frame:GetScrollOffset()
		if type(max) ~= "number" or type(off) ~= "number" or (issecretvalue and (issecretvalue(max) or issecretvalue(off))) then
			return nil
		end
		return max, off
	end
	function module:CreateScrollBar(frame)
		local bar = CreateFrame("Slider", frame:GetName() .. "EverlookScrollBar", frame)
		bar:SetOrientation("VERTICAL")
		bar:SetWidth(8)
		bar:SetPoint("TOPLEFT", frame, "TOPRIGHT", 2, -22)
		bar:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT", 2, 2)
		bar:SetFrameStrata("HIGH")
		if bar.SetObeyStepOnDrag then bar:SetObeyStepOnDrag(true) end
		bar:SetValueStep(1)
		-- held: the mouse is down on the bar (this client has no IsDraggingThumb)
		bar:SetScript("OnMouseDown", function(self) self.held = true end)
		bar:SetScript("OnMouseUp", function(self) self.held = nil end)
		local track = bar:CreateTexture(nil, "BACKGROUND")
		track:SetColorTexture(0.07, 0.09, 0.12, 0.6)
		track:SetAllPoints()
		local thumb = bar:CreateTexture(nil, "ARTWORK")
		thumb:SetColorTexture(0.55, 0.62, 0.72, 1)
		thumb:SetSize(8, 32)
		bar:SetThumbTexture(thumb)
		bar.thumb = thumb
		bar:SetMinMaxValues(0, 0)
		bar:SetValue(0)
		bar:SetScript("OnValueChanged", function(self, value, userInput)
			if userInput == false or self.syncing then
				return
			end
			local max = scrollInfo(frame)
			if not max then
				return
			end
			frame:SetScrollOffset(math.max(0, max - math.floor(value + 0.5)))
		end)
		bar:EnableMouseWheel(true)
		bar:SetScript("OnMouseWheel", function(_, delta)
			if delta > 0 then
				frame:ScrollUp()
			else
				frame:ScrollDown()
			end
		end)
		local wait = 0
		bar:SetScript("OnUpdate", function(self, elapsed)
			wait = wait - elapsed
			if wait > 0 then
				return
			end
			wait = 0.1
			local max, off = scrollInfo(frame)
			if not max or max <= 0 then
				self:SetAlpha(0)
				self.bottom:Hide()
				return
			end
			if self.held and not IsMouseButtonDown("LeftButton") then self.held = nil end
			local over = frame:IsMouseOver() or self:IsMouseOver() or self.bottom:IsMouseOver() or self.held
			self:SetAlpha(over and 1 or 0.35)
			-- scrolled up: the jump-to-newest button shows, always (so the newest lines are one click away)
			self.bottom:SetShown(off > 0)
			if self.held then
				return
			end
			-- a longer history: a shorter thumb, never under 16 px
			local h = self:GetHeight() or 100
			local lines = frame.GetNumVisibleLines and frame:GetNumVisibleLines() or 10
			if type(lines) ~= "number" or (issecretvalue and issecretvalue(lines)) then lines = 10 end
			thumb:SetHeight(math.max(16, math.min(h, h * lines / (max + lines))))
			self.syncing = true
			self:SetMinMaxValues(0, max)
			self:SetValue(max - off)
			self.syncing = nil
		end)
		-- under the bar: back to the newest line, shown while the chat is scrolled up
		local bottom = CreateFrame("Button", frame:GetName() .. "EverlookBottomButton", frame)
		bottom:SetSize(18, 18)
		bottom:SetFrameStrata("HIGH")
		bottom:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", 5, -2)
		local bg = bottom:CreateTexture(nil, "BACKGROUND")
		bg:SetColorTexture(0.30, 0.62, 1.00, 0.9)
		bg:SetAllPoints()
		local arrow = bottom:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		arrow:SetPoint("CENTER", 0, 0)
		arrow:SetText("v")
		bottom:SetScript("OnClick", function()
			frame:ScrollToBottom()
			bottom:Hide()
		end)
		bottom:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_LEFT")
			GameTooltip:SetText(PL["bottom_tip"])
			GameTooltip:Show()
		end)
		bottom:SetScript("OnLeave", function() GameTooltip:Hide() end)
		bottom:Hide()
		bottom.everlookHidden = false
		bar.bottom = bottom
		bar:HookScript("OnHide", function() bottom:Hide() end)
		bar.everlookHidden = false
		return bar
	end

	function module:UpdateScrollBars()
		self.scrollBars = self.scrollBars or {}
		local on = self:IsEnabled() and self.db.profile.scrollBar
		for _, name in ipairs(CHAT_FRAMES or {}) do
			local frame = _G[name]
			if on and frame and frame.SetScrollOffset and not self.scrollBars[name] then
				self.scrollBars[name] = self:CreateScrollBar(frame)
			end
		end
		for _, bar in pairs(self.scrollBars) do
			bar:SetShown(on and true or false)
		end
	end

	-- Hide the modern scroll bar and its buttons on every chat window, also ones
	-- made after the first pass. Cheap and idempotent.
	function module:ReapplyChrome()
		if not (self:IsEnabled() and EverlookDBChat.IsModernAPI) or self.db.profile.showButtons then
			return
		end
		for _, name in ipairs(CHAT_FRAMES or {}) do
			local frame = _G[name]
			if frame then
				self:HideModernChrome(frame)
			end
		end
	end

	function module:APLyAllSettings()
		if not self.db.profile.showButtons then
			self:HideButtons()
		else
			self:ShowButtons()
		end

		self:UpdateMenuButtons()

		self:AdjustMinimizeButtons()

		self:UpdateVoiceButtons()

		self:UpdateChannelButton()

		self:UpdateReminder()

		self:UpdateScrollBars()

		self:AdjustButtonFrames()
		self:MarkButtonFramesDirty()
	end

	function module:MarkButtonFramesDirty()
		for _, frame in pairs(EverlookDBChat.Frames) do
			if frame.buttonFrame and frame.buttonFrame.IsLayoutFrame and frame.buttonFrame:IsLayoutFrame() then
				frame.buttonFrame:MarkDirty()
			end
		end
	end

	function module:OnModuleDisable()
		self:DisableBottomButton()
		for _, bar in pairs(self.scrollBars or {}) do
			bar:Hide()
		end
		self:ShowButtons()

		EverlookDBChat.UnregisterAllChatEvents(self)
	end

	function module:UpdateReminder()
		local v = self.db.profile.scrollReminder
		if v then
			module:EnableBottomButton()
		elseif self.buttonsEnabled then
			module:DisableBottomButton()
		end
	end

	function module:OnValueChanged()
		self:APLyAllSettings()
	end

	function module:UpdateMenuButtons()
		local socialBtn = _G.QuickJoinToastButton or _G.FriendsMicroButton
		if socialBtn then
			if self.db.profile.showBnet then
				socialBtn:Show()
			else
				socialBtn:Hide()
			end
		end

		if self.db.profile.showMenu then
			ChatFrameMenuButton:SetScript("OnShow", nil)
			ChatFrameMenuButton:Show()
		else
			ChatFrameMenuButton:SetScript("OnShow", hide)
			ChatFrameMenuButton:Hide()
		end
	end

	function module:UpdateVoiceButtons()
		if ChatFrameToggleVoiceDeafenButton and ChatFrameToggleVoiceMuteButton then
			if self.db.profile.showvoice then
				ChatFrameToggleVoiceDeafenButton:SetScript("OnShow", nil)
				ChatFrameToggleVoiceMuteButton:SetScript("OnShow", nil)

				if C_VoiceChat.IsLoggedIn() then
					ChatFrameToggleVoiceDeafenButton:Show()
					ChatFrameToggleVoiceMuteButton:Show()
				end
			else
				ChatFrameToggleVoiceDeafenButton:SetScript("OnShow", hide)
				ChatFrameToggleVoiceDeafenButton:Hide()

				ChatFrameToggleVoiceMuteButton:SetScript("OnShow", hide)
				ChatFrameToggleVoiceMuteButton:Hide()
			end
		end
	end

	function module:UpdateChannelButton()
		if self.db.profile.showchannel then
			ChatFrameChannelButton:SetScript("OnShow", nil)
			ChatFrameChannelButton:Show()
		else
			ChatFrameChannelButton:SetScript("OnShow", hide)
			ChatFrameChannelButton:Hide()
		end
	end


	-- The modern chat frame has a scroll bar (arrows, track) and a jump-to-bottom
	-- button beside the text. Arrows off means all of that is gone for good: the
	-- mouse wheel still scrolls, and Ctrl+F still searches (that box is ours, see
	-- Search.lua, and is left alone here).
	--
	-- Hidden = moved under a frame that is never shown. Blizzard can Show or
	-- SetShown them and fade their alpha as much as it likes, nothing ever draws,
	-- so there is no one-frame flicker. Their anchors and methods are untouched.
	local chromeKeys = { "ScrollBar", "ScrollToBottomButton", "SearchBox", "SearchButton", "Search" }
	local holder = CreateFrame("Frame")
	holder:Hide()
	local function keepHidden(f)
		if f.everlookHidden then return end
		f.everlookHidden = true
		f.everlookParent = f.everlookParent or f:GetParent()
		f:SetParent(holder)
	end
	local function isOwn(n)
		return n:find("chatsearcheditbox", 1, true) or n:find("everlook", 1, true)
	end
	local function isChrome(child)
		local n = (child.GetName and child:GetName()) or ""
		local key = (child.GetParentKey and child:GetParentKey()) or ""
		local s = (n .. " " .. key):lower()
		if isOwn(s) then
			return false
		end
		return s:find("scroll") or s:find("search")
	end
	function module:HideModernChrome(frame)
		for _, key in ipairs(chromeKeys) do
			local f = frame[key]
			if type(f) == "table" and f.SetParent and not isOwn(((f.GetName and f:GetName()) or ""):lower()) then keepHidden(f) end
		end
		local bf = _G[frame:GetName() .. "ButtonFrame"]
		for _, parent in ipairs({ frame, bf }) do
			if parent and parent.GetChildren then
				for _, child in ipairs({ parent:GetChildren() }) do
					if isChrome(child) then keepHidden(child) end
				end
			end
		end
	end

	function module:ShowModernChrome(frame)
		local function undo(f)
			if f.everlookHidden then
				f.everlookHidden = false
				f:SetParent(f.everlookParent or frame)
				f:Show()
			end
		end
		local bf = _G[frame:GetName() .. "ButtonFrame"]
		for _, child in ipairs({ holder:GetChildren() }) do
			if child.everlookParent == frame or (bf and child.everlookParent == bf) then
				undo(child)
			end
		end
	end

	function module:HideButtons()
		self:UpdateMenuButtons()

		local upButton, downButton, bottomButton

		for name, frame in pairs(EverlookDBChat.Frames) do
			if not EverlookDBChat.IsModernAPI then
				upButton = _G[name .. "ButtonFrameUpButton"]
				upButton:SetScript("OnShow", hide)
				upButton:Hide()
				downButton = _G[name .. "ButtonFrameDownButton"]
				downButton:SetScript("OnShow", hide)
				downButton:Hide()
				bottomButton = _G[name .. "ButtonFrameBottomButton"]
				bottomButton:SetScript("OnShow", hide)
				bottomButton:Hide()
				--bottomButton:SetParent(frame)

				bottomButton:SetScript("OnClick", function()
					frame:ScrollToBottom()
				end)
			end
			if EverlookDBChat.IsModernAPI then
				module:HideModernChrome(frame)
			end
			self:FCF_SetButtonSide(frame)
		end

		self:AdjustMinimizeButtons()
	end

	function module:AdjustButtonFrames()
		for name, _ in pairs(EverlookDBChat.Frames) do
			local f = _G[name .. "ButtonFrame"]

			local hasChildren = false
			for _, child in ipairs({ f:GetChildren() }) do
				if child:IsShown() then
					hasChildren = true
					break
				end
			end

			if hasChildren then
				f:SetScript("OnShow", nil)
				f:Show()
				f:SetWidth(29)
			else
				f:SetScript("OnShow", hide)
				f:Hide()
				f:SetWidth(0.1)
			end
		end
	end

	function module:AdjustMinimizeButtons()
		for name, frame in pairs(EverlookDBChat.Frames) do
			local min = _G[name .. "ButtonFrameMinimizeButton"] or _G[name .. "MinimizeButton"]

			if min then

				if self.db.profile.showminimize then
					min:ClearAllPoints()

					min:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", 2, 2)
					--min:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", -32, -4);

					min:SetParent(_G[frame:GetName() .. "Tab"])

					min:SetScript("OnShow",
						function(mself)
							if frame.isDocked then
								mself:Hide()
							end
						end)

					min:SetScript("OnClick",
						function()
							FCF_MinimizeFrame(frame, strupper(frame.buttonSide))
						end)

					min:Show()
				else
					min:SetScript("OnShow", hide)
					min:Hide()
				end
			end
		end
	end

	function module:ShowButtons()
		self:Unhook("FCF_SetButtonSide")
		self:UpdateMenuButtons()
		local upButton, downButton, bottomButton

		for name, frame in pairs(EverlookDBChat.Frames) do
			if not EverlookDBChat.IsModernAPI then
				upButton = _G[name .. "ButtonFrameUpButton"]
				upButton:SetScript("OnShow", nil)
				upButton:Show()
				downButton = _G[name .. "ButtonFrameDownButton"]
				downButton:SetScript("OnShow", nil)
				downButton:Show()
				bottomButton = _G[name .. "ButtonFrameBottomButton"]
				bottomButton:SetScript("OnShow", nil)
				bottomButton:SetShown(self.showButtons)
				bottomButton:SetParent(_G[name .. "ButtonFrame"])
			else
				module:ShowModernChrome(frame)
			end

			self:FCF_SetButtonSide(frame)
		end

		self:AdjustMinimizeButtons()
	end

	--[[ - - ------------------------------------------------
	  Core Functions
	--------------------------------------------- - ]] --
	function module:FCF_SetButtonSide(chatFrame)
		local f = _G[chatFrame:GetName() .. "ButtonFrameBottomButton"]
		local bf = _G[chatFrame:GetName() .. "ButtonFrame"]

		if not EverlookDBChat.IsModernAPI then
			if self.db.profile.showButtons then
				f:ClearAllPoints()
				f:SetPoint("BOTTOM", bf, "BOTTOM", 0, 0)
			else
				f:ClearAllPoints()
				f:SetPoint("BOTTOMRIGHT", chatFrame, "BOTTOMRIGHT", 2, 2)
			end
		end
	end

	function module:EnableBottomButton()
		if self.buttonsEnabled then
			return
		end
		self.buttonsEnabled = true
		for name, f in pairs(EverlookDBChat.Frames) do
			self:SecureHook(f, "ScrollUp")
			self:SecureHook(f, "ScrollToTop", "ScrollUp")
			self:SecureHook(f, "PageUp", "ScrollUp")

			self:SecureHook(f, "ScrollDown")
			self:SecureHook(f, "ScrollToBottom", "ScrollDownForce")
			self:SecureHook(f, "PageDown", "ScrollDown")

			local button = _G[name .. "ButtonFrameBottomButton"]

			if button then
				if f:GetScrollOffset() ~= 0 then
					button.override = true
					button:Show()
				else
					button:Hide()
				end
			end
		end
	end

	function module:DisableBottomButton()
		if not self.buttonsEnabled then
			return
		end
		self.buttonsEnabled = false
		for name, f in pairs(EverlookDBChat.Frames) do
			if f then
				self:Unhook(f, "ScrollUp")
				self:Unhook(f, "ScrollToTop")
				self:Unhook(f, "PageUp")
				self:Unhook(f, "ScrollDown")
				self:Unhook(f, "ScrollToBottom")
				self:Unhook(f, "PageDown")
				local button = _G[name .. "ButtonFrameBottomButton"]
				if button then
					button:Hide()
				end
			end
		end
	end

	function module:ScrollUp(frame)
		local button = _G[frame:GetName() .. "ButtonFrameBottomButton"]
		if button then
			button.override = true
			button:Show()
		end
		self:MarkButtonFramesDirty()
	end

	function module:ScrollDown(frame)
		if frame:GetScrollOffset() == 0 then
			local button = _G[frame:GetName() .. "ButtonFrameBottomButton"]
			if button then
				button:Hide()
			end
		end
		self:MarkButtonFramesDirty()
	end

	function module:ScrollDownForce(frame)
		local button = _G[frame:GetName() .. "ButtonFrameBottomButton"]
		if button then
			button:Hide()
		end
		self:MarkButtonFramesDirty()
	end

	--function module:AddMessage(frame, text, ...)
	function module:EverlookDBChat_PostAddMessage(_, _, frame)
		local button = _G[frame:GetName() .. "ButtonFrameBottomButton"]

		if not button then
			return
		end
		if frame:GetScrollOffset() > 0 then
			button.override = true
			button:Show()
		else
			button:Hide()
		end
		self:MarkButtonFramesDirty()
	end

	return
end) -- EverlookDBChat:AddModuleToLoad
