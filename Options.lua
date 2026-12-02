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

local function slider(key, name, default, min, max, step, format, tooltip, onChange)
	local setting = register(key, Settings.VarType.Number, name, default, onChange)
	local options = Settings.CreateSliderOptions(min, max, step)
	options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
		return format:format(value)
	end)
	return Settings.CreateSlider(category, setting, options, tooltip)
end

-- choices: { { value, label, tooltip }, ... }
local function dropdown(key, name, default, choices, tooltip, onChange)
	local setting = register(key, Settings.VarType.String, name, default, onChange)
	local function options()
		local container = Settings.CreateControlTextContainer()
		for _, choice in ipairs(choices) do
			container:Add(choice[1], choice[2], choice[3])
		end
		return container:GetData()
	end
	return Settings.CreateDropdown(category, setting, options, tooltip)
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

	dropdown("theme", "Theme", "portals", {
		{ "portals", "Portals", "Carved slate. Each entry is a portal that closes when used and reopens an hour later." },
		{ "sandglass", "Sandglass", "Obsidian and bronze. Each entry is an hourglass that drains for an hour." },
		{ "dial", "Dial", "A modern dial, with every character's raids in one grid." },
		{ "blizzard", "Blizzard", "Forever's own window, buttons and fonts, as if it came with the game." },
	}, "How the panel and minimap button look.", function() ns.ApplyLook() end)
	checkbox("minimapButton", "Minimap button",
		"Show the button on the minimap. /lockout and the addons menu by the minimap open the panel either way.",
		true, function(value) ns.SetMinimapButton(value) end)
	checkbox("tooltips", "Summary tooltip",
		"Show your instance count, next free slot and lockouts when you point at the minimap button.", true)
	slider("scale", "Panel size", 100, 70, 150, 5, "%d%%", "Scale the panel up or down.",
		function() ns.ApplyLook() end)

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

	button("Open the panel", "Open", function()
		if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
		ns.ShowPanel()
	end, "Same as typing /lockout.")

	Settings.RegisterAddOnCategory(category)
end)

function ns.OpenOptions()
	if InCombatLockdown() then
		ns.Print("Settings can't open in combat. Try again after the fight.")
		return
	end
	if category then
		Settings.OpenToCategory(category:GetID())
	end
end
