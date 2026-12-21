-- Axidev OSK config for killua (deployed to ~/.config/axidev-osk/config.lua by
-- killua/home.nix). Starts from the bundled keyboard and changes:
--   * an action column left of the keys: a scroll box, so it can hold any
--     number of buttons, and it is outside the key grid, so it stays put when
--     the layout/shift state changes. Edit ACTIONS below to add buttons.
--   * docked full-width on the bottom edge, no title bar (dock.patch +
--     AXIDEV_OSK_DOCK* env set by axidev-osk-ctl).
--   * no hot corners (toggled from the DMS bar / `axidev-osk-ctl`).
--   * wvkbd look: flat opaque theme (WVKBD below), no gradients / rounded
--     corners / hover / pointer-glow / Ghost key, keyboard opacity pinned to 1.
--   * control over stdin: `axidev-osk-ctl show|hide|toggle` writes a line into
--     the FIFO the app reads; every visibility change of the keyboard is
--     written to stdout (`shown`/`hidden`), which `axidev-osk-ctl status` reads.
-- Check after editing: `axidev-osk check`.

local axidev_osk = require("axidev_osk")
local std = require("axidev_osk.std")
local default = require("axidev_osk.default_profile")

local windows = std.windows
local themes = std.themes
local KEYBOARD = default.KEYBOARD
local BUTTON = { min_width = 64, min_height = 32 }

local function tap(key, mods)
	return function()
		return { axidev_osk.keyboard.tap(key, mods) }
	end
end

local function run(argv)
	return function()
		return { axidev_osk.process.spawn(argv, "action:" .. argv[1], { detached = true }) }
	end
end

-- wvkbd's palette: black base, flat grey keys, light grey when pressed or latched.
local WVKBD_COLORS = {
	window = "#000000",
	button = "#2d2d2d",
	text = "#ffffff",
	accent = "#646464",
	raised = "#000000",
	hover = "#2d2d2d",
	pressed = "#646464",
	latched = "#646464",
	disabled = "#1a1a1a",
	border = "#000000",
	edge = "#000000",
	muted = "#bbbbbb",
	title_hover = "#000000",
	veil = "#ffffff",
	gap = "#000000",
}

-- Appended after the bundled rules, so these win: solid fills, square, no borders.
local FLAT_QSS = [[
QWidget#rootSurface {
    background: ${window};
    border: none;
    border-radius: 0px;
}
QWidget#keyboard { background: ${window}; border: none; }
QFrame#layerShellTitleBar, QFrame#layerShellTitleBar:hover {
    background: ${window};
    border: none;
    border-radius: 0px;
}
QPushButton#layerShellCloseButton,
QPushButton#layerShellCloseButton:hover { background: ${button}; border: none; border-radius: 0px; }
QPushButton#layerShellCloseButton:pressed { background: ${pressed}; }
QPushButton,
QPushButton:hover,
QWidget[pointerLocatorEnabled="true"] QPushButton,
QWidget[pointerLocatorEnabled="true"] QPushButton:hover {
    background: ${button};
    border: none;
    border-radius: 0px;
}
QPushButton:pressed,
QPushButton[interactionState="pressed"],
QPushButton[interactionState="latched_pressed"],
QPushButton[latched="true"],
QPushButton[latched="true"]:hover,
QWidget[pointerLocatorEnabled="true"] QPushButton:pressed,
QWidget[pointerLocatorEnabled="true"] QPushButton[interactionState="pressed"],
QWidget[pointerLocatorEnabled="true"] QPushButton[interactionState="latched_pressed"],
QWidget[pointerLocatorEnabled="true"] QPushButton[latched="true"] {
    background: ${pressed};
    border: none;
    border-radius: 0px;
}
QPushButton:disabled { background: ${disabled}; border: none; }
QWidget#settingsStrip QPushButton,
QWidget#settingsStrip QPushButton#stripToggle,
QWidget#settingsStrip QPushButton#stripToggle:hover,
QWidget#settingsStrip QPushButton[classes~="menuChoice"],
QWidget#settingsStrip QPushButton[classes~="menuChoice"]:hover {
    background: ${button};
    border: none;
    border-radius: 0px;
}
QWidget#settingsStrip QPushButton#stripToggle[latched="true"],
QWidget#settingsStrip QPushButton[classes~="menuChoice"][latched="true"] {
    background: ${pressed};
}
QWidget#settingsStrip QWidget[classes~="menuPanel"] { background: ${window}; border: none; border-radius: 0px; }
]]

-- No Ghost key (it fades the keyboard see-through and passes clicks under it).
for index = #default.SPOTS, 1, -1 do
	if default.SPOTS[index][1] == "ghost" then
		table.remove(default.SPOTS, index)
	end
end

-- The only theme offered, so it's also the fallback for any saved theme id.
default.THEMES = {
	themes.theme("wvkbd", axidev_osk.merge(WVKBD_COLORS, { id = "wvkbd", qss = FLAT_QSS })),
}

-- { id, label, on_release }. Top to bottom; the column scrolls when it overflows.
local ACTIONS = {
	{ "hide", "✕", function()
		return { axidev_osk.window.hide(KEYBOARD) }
	end },
	{ "copy", "Copy", tap("C", { "Ctrl" }) },
	{ "paste", "Paste", tap("V", { "Ctrl" }) },
	{ "cut", "Cut", tap("X", { "Ctrl" }) },
	{ "select-all", "Sel all", tap("A", { "Ctrl" }) },
	{ "undo", "Undo", tap("Z", { "Ctrl" }) },
	{ "term-copy", "T-Copy", tap("C", { "Ctrl", "Shift" }) },
	{ "term-paste", "T-Paste", tap("V", { "Ctrl", "Shift" }) },
	{ "next-window", "Win ⇥", run({ "hyprctl", "dispatch", "cyclenext" }) },
	{ "close-window", "Close", run({ "hyprctl", "dispatch", "killactive" }) },
	{ "fullscreen", "Full", run({ "hyprctl", "dispatch", "fullscreen", "0" }) },
}

local function action_column()
	local buttons = {}
	for _, action in ipairs(ACTIONS) do
		local id, label, on_release = table.unpack(action)
		buttons[#buttons + 1] = axidev_osk.button(axidev_osk.merge({
			id = "action:" .. id,
			label = label,
			on_release = on_release,
		}, BUTTON))
	end
	return axidev_osk.scroll({
		id = "action-column",
		direction = "vertical",
		spacing = 4,
		scrollbar = "never",
		-- Don't let the column's full height set the dock height: it scrolls instead.
		min_height = 32,
		children = buttons,
	})
end

-- The bundled keyboard window with the action column put beside its key grid.
local bundled_keyboard_window = default.keyboard_window
default.keyboard_window = function()
	local window = bundled_keyboard_window()
	local children = window.content.children
	children[1] = axidev_osk.box({
		id = "keyboard-row",
		direction = "horizontal",
		spacing = 8,
		children = { action_column(), axidev_osk.merge(children[1], { stretch = 1 }) },
	})
	window.overlay = { placement = "bottom", screen_margin = 0 }
	-- No title bar: docked by dock.patch, closed with the ✕ in the action column.
	window.chrome = { enabled = false }
	-- No see-through: ignore the saved opacity setting (and the ghost mode that lowers it).
	window.opacity = 1.0
	return window
end

local function on_stdin(ctx, event)
	local command = tostring(event.message):match("^%s*(%S+)")
	if command == "show" then
		return windows.reveal(ctx.state, KEYBOARD)
	elseif command == "hide" then
		return { axidev_osk.window.hide(KEYBOARD) }
	elseif command == "toggle" then
		return windows.toggle(ctx.state, KEYBOARD)
	end
	return { axidev_osk.log.warn("axidev-osk-ctl: unknown command " .. tostring(event.message)) }
end

local function on_window_state(_, event)
	if event.window ~= KEYBOARD then
		return {}
	end
	return { axidev_osk.stdio.send(event.visible and "shown" or "hidden") }
end

local config = default.build_default_config()
config.stdio = "text"
for _, profile in pairs(config.profiles) do
	-- Drop the hot corners (20 px layer surfaces in every screen corner)
	local kept = {}
	for _, attachment in ipairs(profile.attachments or {}) do
		-- and the pointer glow (keyboard-locator) that lights keys near the cursor.
		if attachment.id ~= "hot-corners" and attachment.id ~= "keyboard-locator" then
			kept[#kept + 1] = attachment
		end
	end
	profile.attachments = kept
	profile.on["stdio.received"] = { on_stdin }
	profile.on["window.state_changed"] = profile.on["window.state_changed"] or {}
	table.insert(profile.on["window.state_changed"], on_window_state)
end
return config
