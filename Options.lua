-- Options under Esc > Options > AddOns > Instance Lockout Tracker, built from Blizzard's
-- native settings controls so they're searchable and have a Defaults button.
local _, ns = ...

local category, layout
local settings = {} -- db key -> Setting, so slash commands can move the controls too.

local function register(key, varType, name, default, onChange)
	local setting = Settings.RegisterAddOnSetting(category, "InstanceLockoutTracker_" .. key, key, ns.db, varType, name, default)
	settings[key] = setting
	if onChange then
		Settings.SetOnValueChangedCallback("InstanceLockoutTracker_" .. key, function(_, _, value) onChange(value) end)
	end
	return setting
end

local function checkbox(key, name, tooltip, default, onChange)
	local setting = register(key, Settings.VarType.Boolean, name, default, onChange)
	return Settings.CreateCheckbox(category, setting, tooltip)
end

-- format: a format string for the value, or a function returning its label.
local function slider(key, name, default, min, max, step, format, tooltip, onChange)
	local setting = register(key, Settings.VarType.Number, name, default, onChange)
	local options = Settings.CreateSliderOptions(min, max, step)
	options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
		if type(format) == "function" then return format(value) end
		return format:format(value)
	end)
	return Settings.CreateSlider(category, setting, options, tooltip)
end

-- A text size in points for one role (title, heading, body, detail). It
-- shows the current theme's size until you set it; from then on that size
-- is yours in every theme, until you press Defaults.
local function fontSlider(role, name, tooltip)
	local min, max = unpack(ns.UI.ROLE_RANGE[role])
	local function themeSize() return ns.Theme().fonts[role] end
	local setting = Settings.RegisterProxySetting(category, "InstanceLockoutTracker_font_" .. role,
		Settings.VarType.Number, name, themeSize(),
		function() return ns.UI.FontSize(role) end,
		function(value)
			ns.db.fontSizes[role] = value
			ns.UI.ApplyFonts()
		end)
	setting.GetDefaultValueDerived = themeSize -- Whichever theme is on now.
	-- Defaults hands the size back to the themes. (Setting the value would
	-- keep it as yours, and the client skips the setter when it's unchanged.)
	function setting:SetValueToDefault()
		ns.db.fontSizes[role] = nil
		ns.UI.ApplyFonts()
		self:NotifyUpdate()
		return true
	end
	settings["font_" .. role] = setting
	local options = Settings.CreateSliderOptions(min, max, 1)
	options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
		return ("%d pt"):format(value)
	end)
	return Settings.CreateSlider(category, setting, options, tooltip)
end

-- choices: { { value, label, tooltip }, ... }, or a function returning one
-- (built each time the menu opens).
local function dropdown(key, name, default, choices, tooltip, onChange)
	local setting = register(key, Settings.VarType.String, name, default, onChange)
	local function options()
		local container = Settings.CreateControlTextContainer()
		for _, choice in ipairs(type(choices) == "function" and choices() or choices) do
			container:Add(choice[1], choice[2], choice[3])
		end
		return container:GetData()
	end
	return Settings.CreateDropdown(category, setting, options, tooltip)
end

-- A strip of the texture in the menu, tinted like a bar in the panel.
local function swatch(file)
	local r, g, b = unpack(ns.BAR_TINTS.Blue)
	return ("|T%s:12:84:0:0:8:8:0:8:0:8:%d:%d:%d|t"):format(file, r * 255, g * 255, b * 255)
end

-- Forever's own, then every statusbar texture LibSharedMedia knows that's
-- actually in the client. A saved one whose addon is off stays listed.
local MENU_ROWS = 16
local function barTextureChoices()
	local list = { { "default", "|A:common-stat-bar-blue:12:84|a  Forever", "Forever's own bars, as on the character sheet's Skills tab." } }
	local listed = { default = true }
	if ns.LSM then
		for _, key in ipairs(ns.LSM:List("statusbar") or {}) do
			local file = ns.LSM:Fetch("statusbar", key, true)
			if file and ns.FileKnown(file) then
				list[#list + 1] = { key, swatch(file) .. "  " .. key }
				listed[key] = true
			end
		end
	end
	local saved = ns.db.barTexture
	if saved and not listed[saved] then
		list[#list + 1] = { saved, saved .. " (not loaded)", "From an addon that isn't loaded. Forever's own bars show until it is." }
	end
	return list
end

local function header(text)
	layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
end

local function button(name, text, onClick, tooltip)
	layout:AddInitializer(CreateSettingsButtonInitializer(name, text, onClick, tooltip, true))
end

-- Change an option from code (a slash command), keeping the panel in step.
function ns.SetOption(key, value)
	local setting = settings[key]
	if setting then
		setting:SetValue(value) -- Runs the option's change callback.
	else
		ns.db[key] = value
		if key == "theme" then ns.ApplyLook() end
	end
end

ns.OnLoad(function()
	category, layout = Settings.RegisterVerticalLayoutCategory(ns.TITLE)
	layout = layout or SettingsPanel:GetLayout(category)

	header("Look")

	local themeInit = dropdown("theme", "Theme", "blizzard", {
		{ "blizzard", "Blizzard", "Forever's own window, bars and fonts, as if it came with the game." },
		{ "dial", "Dial", "A modern dial, with every character's raids in one grid." },
		{ "portals", "Portals", "Carved slate. Each entry is a portal that closes when used and reopens an hour later." },
		{ "sandglass", "Sandglass", "Obsidian and bronze. Each entry is an hourglass that drains for an hour." },
	}, "How the panel and minimap button look.", function()
		ns.ApplyLook()
		-- The same text size reads differently in each theme ("12 pt" vs "14 pt").
		for _, role in ipairs(ns.UI.ROLES) do
			local setting = settings["font_" .. role]
			if setting and setting.NotifyUpdate then setting:NotifyUpdate() end
		end
	end)
	-- Indented under Theme, and greyed out unless it's Blizzard.
	local portraitInit = dropdown("portrait", "Portrait", "faction", {
		{ "faction", "Faction crest", "The Alliance lion or the Horde emblem, whichever side you're on." },
		{ "class", "Class", "Your class icon, as on the spellbook." },
		{ "character", "Character", "Your character's face, as on the character sheet." },
	}, "The round picture in the Blizzard theme's top-left corner, and its minimap button.", function()
		ns.UpdatePortraits()
		ns.UpdateMinimap()
	end)
	local barInit = dropdown("barTexture", "Bar texture", "default", barTextureChoices,
		"The fill of the Blizzard theme's bars. Lists LibSharedMedia's textures, including any your other addons add.",
		function() ns.Changed() end)
	if barInit then
		-- A long list from SharedMedia packs scrolls instead of running off the screen.
		barInit.customOptionHandler = function(rootDescription)
			if #barTextureChoices() > MENU_ROWS and rootDescription.SetScrollMode then
				rootDescription:SetScrollMode(MENU_ROWS * 20)
			end
		end
	end
	local function blizzardOnly() return ns.db.theme == "blizzard" end
	for _, init in ipairs({ portraitInit, barInit }) do
		if init and init.SetParentInitializer and themeInit then init:SetParentInitializer(themeInit, blizzardOnly) end
	end
	checkbox("minimapButton", "Minimap button",
		"Show the button on the minimap. /lockout and the addons menu by the minimap open the panel either way.",
		true, function(value) ns.SetMinimapButton(value) end)
	checkbox("tooltips", "Summary tooltip",
		"Show your instance count, next free slot and lockouts when you point at the minimap button.", true)
	slider("scale", "Scale", 100, 70, 150, 5, "%d%%",
		"Make the whole panel bigger or smaller, text and all. To change its shape instead, drag its bottom-right corner.",
		function() ns.ApplyScale() end)
	checkbox("locked", "Lock the panel",
		"Stop the panel from being dragged or resized by accident.", false,
		function() ns.ApplyLock() end)
	button("Reset position and size", "Reset", function() ns.ResetWindow() end,
		"Put the panel back in the middle of the screen, at its normal size and 100% scale.")

	header("Text")

	fontSlider("title", "Title", "The panel's name at the top.")
	fontSlider("heading", "Headings", "Section headers and column labels: This Hour, Raids, Other Characters.")
	fontSlider("body", "Main text", "The rows: dungeon and raid names, your characters, the count of entries.")
	fontSlider("detail", "Details", "Everything secondary: times, \"Resets in\", summaries, notes, the text in bars, the weekly reset.")

	header("Hourly cap")

	slider("cap", "Instances per hour", 5, 1, 10, 1, "%d",
		"How many dungeons the game lets you enter per hour. Forever's cap is 5 since the November 20 hotfix.",
		function()
			ns.Schedule()
			ns.Changed()
		end)
	dropdown("scope", "Count entries", "account", {
		{ "account", "Per account", "Every character's entries count toward one cap." },
		{ "character", "Per character", "Each character has its own cap." },
	}, "Blizzard hasn't said whether the cap is per account or per character. If the game turns you away before Instance Lockout Tracker shows you at the cap, switch to per account.",
		function()
			ns.Schedule()
			ns.Changed()
		end)
	checkbox("warnLast", "Warn on your last instance",
		"Print a line in chat when you zone into your last instance for this hour.", true)
	checkbox("nudge", "Tell me when a slot frees up",
		"Print a line in chat when you're at the cap and an instance slot opens again.", false)

	header("Raids")

	checkbox("showAlts", "Show other characters",
		"List your other characters' raid lockouts under your own. Each character is remembered once you log in on it.",
		true, function() ns.Changed() end)
	button("Forget other characters", "Forget", function()
		ns.ForgetAlts()
		ns.Print("Forgot your other characters. They come back when you log in on them.")
	end, "Clear the saved lockouts of every character but this one.")

	button("Open the panel", "Open", function() ns.ShowPanel() end,
		"Opens it beside this window, so you can see each change as you make it.")

	Settings.RegisterAddOnCategory(category)
end)

function ns.OpenOptions()
	if InCombatLockdown() then
		ns.Print("Settings can't open in combat. Try again after the fight.")
		return
	end
	if category then
		-- Opening Settings closes other windows; the panel stays, beside it.
		local open = ns.IsPanelShown()
		Settings.OpenToCategory(category:GetID())
		if open then ns.ShowPanel() end
	end
end
