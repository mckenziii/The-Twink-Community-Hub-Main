--[[
The Twink Community Hub
Required Notice: Copyright (c) 2026 Synfulfox__ and Vertxxy
Required Notice: TTCH Src by Synfulfox__ and Vertxxy
PolyForm Noncommercial License 1.0.0: https://polyformproject.org/licenses/noncommercial/1.0.0
Free to use, change and share, but not to sell. Keep the notices above in every copy.
]]

-- LocalScript (StarterPlayerScripts)
-- Script Hub: CFrame Speed + Gravity
-- K = hide/show GUI
-- test

-- H is the ONE chunk-level local in this file. Everything else lives inside a
-- do..end block and reaches across via H, so Lua's 200-locals-per-function cap
-- applies per BLOCK, not to the file. Adding a section costs zero permanent locals.
--
-- Convention: each block starts by aliasing what it needs out of H into real locals
-- (fast register access, no H. lookups in per-frame loops), and ends by publishing
-- its public surface back onto H.
local H = {}

do -- ===== CORE: services, theme, widgets, the main window, tabs =====
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")


function checkForFile(file, text)
	if isfile(file) then
		return true
	end

	writefile(file, text)
	return false
end

function checkForFile(file, text)
	if isfile(file) then
		return true
	end

	writefile(file, text)
	return false
end

-- everything the hub writes lives under twinkhub/; make it before the first writefile,
-- which won't create the parent folder on its own
if makefolder and isfolder and not isfolder("twinkhub") then
	pcall(makefolder, "twinkhub")
end

if checkForFile("twinkhub/prefix.txt", "!") == true then
	_G.prefix = readfile("twinkhub/prefix.txt")
else
	_G.prefix = readfile("twinkhub/prefix.txt")
end

local player = Players.LocalPlayer
_G.CFrameSpeed = _G.CFrameSpeed or 0.09

-- clean up a previous run so movement/connections never double up
if _G.ScriptHubCleanup then
	pcall(_G.ScriptHubCleanup)
end

local conns = {}
local function connect(sig, fn)
	local c = sig:Connect(fn)
	conns[#conns + 1] = c
	return c
end

local VERSION = "Unknown"

local req = (syn and syn.request) or http_request or request

-- the main repo first; the old public repo covers us while the main one is private (404)
for _, base in ipairs({
	"https://raw.githubusercontent.com/mckenziii/The-Twink-Community-Hub-Main-Privated/refs/heads/main/",
	"https://raw.githubusercontent.com/mckenziii/ttch-reanim-and-version-validator/refs/heads/main/",
}) do
	local ok, response = pcall(req, { Url = base .. "version.txt?t=" .. os.time(), Method = "GET" })
	if ok and response and response.Body and (response.StatusCode or 200) == 200 and not response.Body:find("^404") then
		VERSION = response.Body:match("^%s*(.-)%s*$") -- trim the ends only; keeps "v3.0 (note)" spaced
		break
	end
end

print("Loaded Version:", VERSION)

local waitingForToggleKey = false
H.keyChangeCooldown = false

-- Keybind labels. Anything in the UI that prints a key registers a refresher here;
-- H.refreshKeys() re-runs them all. Called after ANY rebind (the key chip, the fly key
-- button, <prefix>bind / <prefix>unbind, or a config load) so no label can show a stale key.
H.keyRefreshers = {}
H.refreshKeys = function()
	for _, f in ipairs(H.keyRefreshers) do
		pcall(f)
	end
end

-- what key currently triggers `action` ("-" if none)
H.keyFor = function(action)
	for keyName, boundCmd in pairs(H.Binds or {}) do
		if boundCmd == action then
			return keyName
		end
	end
	return "-"
end

-- Rebind `action` to keyName (nil to just clear it). Drops whatever the action was on
-- before, so an action never ends up on two keys and keyFor stays deterministic.
H.setBind = function(action, keyName)
	for k, v in pairs(H.Binds) do
		if v == action then
			H.Binds[k] = nil
		end
	end
	if keyName then
		H.Binds[keyName] = action
	end
	H.refreshKeys()
end

-- Same character as the original (dark, blue accent) with a little more depth: the bg
-- sits lower so panels read as raised, and stroke doubles as the tab hover colour.
-- NOTE: these are DEFAULTS. A saved twinkhub/config.json overrides them on load, so an
-- existing config keeps the old palette until you hit Reset in Settings.
local COL = {
	bg = Color3.fromRGB(19, 20, 26),
	element = Color3.fromRGB(38, 41, 52),
	stroke = Color3.fromRGB(55, 60, 74),
	accent = Color3.fromRGB(108, 128, 255),
	on = Color3.fromRGB(235, 76, 76),
	text = Color3.fromRGB(238, 241, 248),
	sub = Color3.fromRGB(139, 146, 165),
	off = Color3.fromRGB(70, 75, 90),
}

-- ESP drawing colours. Deliberately a separate table from COL: `make` auto-registers any
-- Color3 prop matching a COL role for live re-theming, so putting the ESP name colour
-- (white) in COL would silently capture every Color3.new(1, 1, 1) knob and tab label too.
-- The ESP render loop reads these live each frame, so edits apply with no repaint step.
local ESPCOL = {
	box = Color3.fromRGB(230, 68, 68),
	name = Color3.fromRGB(255, 255, 255),
	skeleton = Color3.fromRGB(230, 68, 68),
	tracer = Color3.fromRGB(230, 68, 68),
	chams = Color3.fromRGB(230, 68, 68),
}

-- Click TP settings live out here, not inside the <prefix>clicktp builder, so closing the window
-- keeps them: the builder reads these on open and writes them as you change them.
-- Also saved to the config file, so they survive a rejoin too.
local ClickTp = {
	enabled = false,
	modifier = Enum.KeyCode.LeftControl,
	key = Enum.KeyCode.R,
}

-- THE keybind system. [KeyCode.Name] = command name; pressing the key feeds that command
-- back through hubRunCommand, so anything the command bar can do is bindable.
--
-- These four used to be hard-wired in two other places (K/C/G in their own InputBegan
-- handler, X inside the Fly tab). That meant `<prefix>bind fly x` fired BOTH X handlers and the
-- toggle cancelled itself out -- binds looked broken for any default key. One table, one
-- listener, no double-fire. Saved to the config file.
local Binds = {
	K = "menu",
	C = "cframe",
	G = "gravity",
	X = "fly",
}


-- Theming. Any Color3 prop whose value came from COL is remembered here, so changing a
-- role later can restyle every existing instance without touching each call site.
-- themeRefreshers holds redraw callbacks for things whose colour depends on live state
-- (switch on/off, selected tab) and so can't be restored from creation values alone.
local themedRefs = {}
local themeRefreshers = {}

local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		o[k] = v
		if typeof(v) == "Color3" then
			for role, c in pairs(COL) do
				if c == v then
					themedRefs[#themedRefs + 1] = { obj = o, prop = k, role = role }
					break
				end
			end
		end
	end
	o.Parent = parent
	return o
end

local function round(o, r)
	make("UICorner", { CornerRadius = UDim.new(0, r) }, o)
end

local function tween(o, props)
	TweenService:Create(o, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props):Play()
end

-- easing preset helper for one-off tweens that want a different curve/length than the default
local function tweenE(o, time, style, dir, props)
	TweenService:Create(o, TweenInfo.new(time, style, dir), props):Play()
end

-- ---------------- micro-animations ----------------
-- Hover/press feedback as a soft white outline that fades in. It's a UIStroke, so it never
-- intercepts clicks (a child Frame overlay would), follows the button's UICorner automatically,
-- and never touches the button's BackgroundColor3 -- so it can't fight the theme system.
H.animate = function(btn)
	if not (btn:IsA("TextButton") or btn:IsA("ImageButton")) then
		return btn -- MouseButton1Down/hover glow only makes sense on buttons
	end
	if btn:FindFirstChild("HoverGlow") or btn:GetAttribute("NoAnim") then
		return btn -- already animated, or explicitly opted out (e.g. tabs)
	end
	local glow = make("UIStroke", {
		Name = "HoverGlow",
		Color = Color3.new(1, 1, 1),
		Thickness = 0,
		Transparency = 0.35,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, btn)
	local hovering = false
	connect(btn.MouseEnter, function()
		hovering = true
		tween(glow, { Thickness = 1.5 })
	end)
	connect(btn.MouseLeave, function()
		hovering = false
		tween(glow, { Thickness = 0 })
	end)
	connect(btn.MouseButton1Down, function()
		tween(glow, { Thickness = 3 })
	end)
	connect(btn.MouseButton1Up, function()
		tween(glow, { Thickness = hovering and 1.5 or 0 })
	end)
	return btn
end

-- Apply the hover glow to every button under `root` in one sweep (idempotent -- H.animate
-- skips anything already carrying a HoverGlow). Call it once for the persistent UI and again
-- after building each on-demand window.
H.animateAll = function(root)
	for _, b in ipairs(root:GetDescendants()) do
		if b:IsA("TextButton") or b:IsA("ImageButton") then
			H.animate(b)
		end
	end
end

-- Open/close animations scale the window's existing resize UIScale (Roblox honours only one
-- UIScale per object, so a second would be ignored). UIScale scales from the top-left anchor,
-- so to collapse toward the CENTRE we tween Position in lockstep: at scale s the top-left must
-- sit at rest + size/2*(base - s). Both tweens share the same TweenInfo, so the centre stays
-- mathematically fixed the whole way. `base` is the window's resting/resize scale. The current
-- Position is always the resting one -- popOut restores it after collapsing, so a hide/re-open
-- (or a window whose spot is set fresh each open, like the picker) always reads it correctly.
local function shiftedPos(rest, w, h, base, s)
	local k = (base - s) * 0.5
	return UDim2.new(rest.X.Scale, rest.X.Offset + w * k, rest.Y.Scale, rest.Y.Offset + h * k)
end

H.popIn = function(frame)
	local sc = frame:FindFirstChildOfClass("UIScale")
	if not sc then
		return
	end
	local base = H.scales[frame.Name] or 1
	local rest = frame.Position
	local w, h = frame.Size.X.Offset, frame.Size.Y.Offset
	local startS = base * 0.7
	sc.Scale = startS
	frame.Position = shiftedPos(rest, w, h, base, startS)
	local info = TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	TweenService:Create(sc, info, { Scale = base }):Play()
	TweenService:Create(frame, info, { Position = rest }):Play()
end

-- Close: collapse toward centre, then run `done` (destroy or hide). Restores the resting
-- position (leaving the scale collapsed for popIn to reset) so re-opens land in the right spot.
-- Guarded against a double-click.
H.popOut = function(frame, done)
	if frame:GetAttribute("Closing") then
		return
	end
	frame:SetAttribute("Closing", true)
	local sc = frame:FindFirstChildOfClass("UIScale")
	if not sc then
		frame:SetAttribute("Closing", false)
		if done then
			done()
		end
		return
	end
	local base = H.scales[frame.Name] or sc.Scale or 1
	local rest = frame.Position
	local w, h = frame.Size.X.Offset, frame.Size.Y.Offset
	local target = base * 0.01
	local info = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	TweenService:Create(sc, info, { Scale = target }):Play()
	local tw = TweenService:Create(frame, info, { Position = shiftedPos(rest, w, h, base, target) })
	tw:Play()
	tw.Completed:Connect(function()
		frame.Position = rest -- put it back (still at collapsed scale) for the next open
		frame:SetAttribute("Closing", false)
		if done then
			done()
		end
	end)
end

-- ========== GUI ==========
-- Where our ScreenGuis live. Roblox draws CoreGui (topbar, chat, backpack, emote wheel) above
-- EVERYTHING in PlayerGui -- they're two separate layers, not one sorted list -- so no
-- DisplayOrder on a PlayerGui ScreenGui can climb over the Roblox UI. Sitting on top means
-- leaving PlayerGui. Best to worst:
--   gethui()   executor's hidden CoreGui-level container; also invisible to a CoreGui scan
--   CoreGui    needs elevated identity, so probe it with a throwaway rather than assume
--   PlayerGui  fallback: still above the game's own UI, just under Roblox's
local guiHost = player:WaitForChild("PlayerGui")
do
	local getHidden = gethui or get_hidden_gui
	local ok, hidden = false, nil
	if getHidden then
		ok, hidden = pcall(getHidden)
	end
	if ok and typeof(hidden) == "Instance" then
		guiHost = hidden
	elseif pcall(function()
		local probe = Instance.new("Folder")
		probe.Parent = game:GetService("CoreGui")
		probe:Destroy()
	end) then
		guiHost = game:GetService("CoreGui")
	end
end

-- Orders ScreenGuis WITHIN one container. Maxed on purpose: another script that also wanted
-- to be on top has almost certainly picked a round number like 999 or 100000.
local DISPLAY_ORDER = 2147483647

local gui = make("ScreenGui", {
	Name = "ScriptHub",
	ResetOnSpawn = false,
	DisplayOrder = DISPLAY_ORDER,
}, guiHost)
-- syn-era executors need the GUI registered or CoreGui housekeeping eats it; no-op elsewhere
pcall(function()
	if syn and syn.protect_gui then
		syn.protect_gui(gui)
	end
end)

-- toggle click sound (built-in asset, always loads; swap SoundId for any catalog sound)
local clickSound = make("Sound", { SoundId = "rbxassetid://88442833509532", Volume = 0.6 }, gui)
local function click()
	clickSound:Play()
end

local main = make("Frame", {
	Size = UDim2.new(0, 380, 0, 254), -- 254 = 210 + a 44px bottom bar (cog / command bar / unload)
	Position = UDim2.new(0, 16, 0.5, -127),
	BackgroundColor3 = COL.bg,
	BorderSizePixel = 0,
	Active = true,
}, gui)
round(main, 12)
make("UIStroke", { Color = COL.stroke, Thickness = 1 }, main)

-- ---------------- resizing ----------------
-- Every window is laid out with absolute pixel offsets (rows at y=0,24,48..., boxes at
-- 1,-78). Roblox has no layout engine, so genuinely reflowing that would mean rewriting
-- every element's geometry. A UIScale does what's actually wanted: it scales the frame,
-- its children AND their text together.
--
-- One scale per window, keyed by frame name, so you can size the hub and the settings
-- panel differently. Persisted in the config.
H.scales = {}
local liveScales = {}

H.setScale = function(name, v)
	v = math.clamp(tonumber(v) or 1, 0.6, 2.5)
	H.scales[name] = v
	local s = liveScales[name]
	if s and s.Parent then
		s.Scale = v
	end
	return v
end

-- Adds the UIScale + a drag grip in the bottom-right corner.
-- baseW/baseH are the frame's design size: dragging that many pixels = +1.0 scale, so
-- the drag feels the same on a small popup as on the main panel.
H.makeResizable = function(frame, baseW, baseH)
	local name = frame.Name
	local scale = Instance.new("UIScale")
	scale.Scale = H.scales[name] or 1
	scale.Parent = frame
	liveScales[name] = scale

	local grip = make("Frame", {
		Name = "ResizeGrip",
		Size = UDim2.new(0, 14, 0, 14),
		Position = UDim2.new(1, -15, 1, -15),
		BackgroundTransparency = 1,
		Active = true, -- so it catches the drag
		ZIndex = 50, -- above whatever the window puts in that corner
	}, frame)

	-- The classic corner dots, built from Frames rather than a glyph like "◢" -- Gotham
	-- has no such character and a missing glyph renders as a blank box.
	-- They're COL.sub, so make() registers them and they follow the theme.
	for _, d in ipairs({ { 9, 3 }, { 9, 6 }, { 6, 6 }, { 9, 9 }, { 6, 9 }, { 3, 9 } }) do
		make("Frame", {
			Size = UDim2.new(0, 2, 0, 2),
			Position = UDim2.new(0, d[1], 0, d[2]),
			BackgroundColor3 = COL.sub,
			BorderSizePixel = 0,
			ZIndex = 51,
		}, grip)
	end

	local dragging, startPos, startScale
	connect(grip.InputBegan, function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging, startPos, startScale = true, i.Position, scale.Scale
		end
	end)
	connect(UIS.InputChanged, function(i)
		if not dragging or i.UserInputType ~= Enum.UserInputType.MouseMovement then
			return
		end
		local d = i.Position - startPos
		-- average both axes so a diagonal drag tracks the corner
		H.setScale(name, startScale + ((d.X / baseW) + (d.Y / baseH)) / 2)
	end)
	connect(UIS.InputEnded, function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 and dragging then
			dragging = false
			if H.saveConfig then
				pcall(H.saveConfig) -- keep the size across reloads
			end
		end
	end)
	return scale
end

-- Effective UIScale for a descendant (walks up to the window's UIScale). Canvas sizing must
-- divide AbsoluteContentSize -- which is already scaled -- by this, or a resized window sizes
-- its scroll canvas scale-times-too-tall and you get blank space at the bottom.
H.scaleOf = function(obj)
	-- product of every UIScale in the ancestry (normally just the one resize scale, which the
	-- open/close animation drives); content scales with it, so canvas sizing stays correct
	local s = 1
	local o = obj
	while o do
		for _, ch in ipairs(o:GetChildren()) do
			if ch:IsA("UIScale") then
				s *= ch.Scale
			end
		end
		o = o.Parent
	end
	return s
end

main.Name = "Main" -- keyed by name, so it needs one
H.makeResizable(main, 380, 254)

-- ---------------- dragging ----------------
-- Move `frame` by dragging `handle` (the frame itself if you don't pass one).
-- Every window used to carry its own near-identical copy of this; one of them had the
-- bug where rebuilding the position dropped the Scale component and snapped the panel
-- to the top -- hence carrying X.Scale/Y.Scale through here rather than assuming 0.
-- `conn` lets a caller supply its own connector: windows that get destroyed and rebuilt
-- (Click TP) track their connections separately so they can disconnect them, and using
-- the hub's `connect` there would leak two listeners per open.
H.makeDraggable = function(frame, handle, conn)
	handle = handle or frame
	conn = conn or connect
	handle.Active = true
	local dragging, startPos, framePos

	local function isDrag(i)
		return i.UserInputType == Enum.UserInputType.MouseButton1
			or i.UserInputType == Enum.UserInputType.Touch
	end

	conn(handle.InputBegan, function(i)
		if isDrag(i) then
			dragging, startPos, framePos = true, i.Position, frame.Position
		end
	end)
	conn(UIS.InputChanged, function(i)
		if not dragging then
			return
		end
		if i.UserInputType == Enum.UserInputType.MouseMovement
			or i.UserInputType == Enum.UserInputType.Touch
		then
			local d = i.Position - startPos
			frame.Position = UDim2.new(
				framePos.X.Scale,
				framePos.X.Offset + d.X,
				framePos.Y.Scale,
				framePos.Y.Offset + d.Y
			)
		end
	end)
	conn(UIS.InputEnded, function(i)
		if isDrag(i) then
			dragging = false
		end
	end)
	return frame
end

-- Board-style window chrome: a round yellow "minimize" pill and a round red "close" pill in
-- the top-right, matching the standalone scripts. Minimize HIDES every other child of the
-- frame (recording which were visible so it restores exactly) and shrinks the frame to its
-- header; that also hides the resize grip, so a minimized window can't be resized. Unminimize
-- puts everything back. Close runs opts.onClose if given, else destroys the frame. Applied to
-- every secondary window; the main UI keeps its own bottom-bar controls.
--   opts.header   collapsed height in px (default 38)
--   opts.onClose  custom close (default frame:Destroy())
--   opts.minimize set false to show only the close pill
--   opts.title    a child (the title label) to keep visible while minimized
H.chrome = function(frame, opts)
	opts = opts or {}
	local headerH = opts.header or 38

	-- close pill first so the minimize handler below can exclude it from the hide sweep
	local closeBtn = make("TextButton", {
		Name = "Close",
		Size = UDim2.new(0, 18, 0, 18),
		Position = UDim2.new(1, -27, 0, 9),
		BackgroundColor3 = Color3.fromRGB(225, 65, 65),
		Text = "",
		AutoButtonColor = false,
		BorderSizePixel = 0,
		ZIndex = 10,
	}, frame)
	round(closeBtn, 9)
	H.animate(closeBtn)
	connect(closeBtn.MouseButton1Click, function()
		click()
		H.popOut(frame, function()
			if opts.onClose then
				opts.onClose()
			else
				frame:Destroy()
			end
		end)
	end)

	local minBtn
	if opts.minimize ~= false then
		minBtn = make("TextButton", {
			Name = "Minimize",
			Size = UDim2.new(0, 18, 0, 18),
			Position = UDim2.new(1, -49, 0, 9),
			BackgroundColor3 = Color3.fromRGB(235, 190, 45),
			Text = "",
			AutoButtonColor = false,
			BorderSizePixel = 0,
			ZIndex = 10,
		}, frame)
		round(minBtn, 9)
		H.animate(minBtn)

		local collapsed, saved, hidden = false, nil, {}
		connect(minBtn.MouseButton1Click, function()
			click()
			collapsed = not collapsed
			if collapsed then
				saved = frame.Size
				hidden = {}
				-- hide every visible GuiObject child except the two pills and the title label
				-- (UICorner/UIStroke aren't GuiObjects, so the rounded border stays); remember
				-- what we hid so unminimize restores exactly those
				for _, ch in ipairs(frame:GetChildren()) do
					if ch ~= minBtn and ch ~= closeBtn and ch ~= opts.title
						and ch:IsA("GuiObject") and ch.Visible
					then
						hidden[#hidden + 1] = ch
						ch.Visible = false
					end
				end
				frame.Size = UDim2.new(frame.Size.X.Scale, frame.Size.X.Offset, 0, headerH)
			else
				for _, ch in ipairs(hidden) do
					ch.Visible = true
				end
				hidden = {}
				frame.Size = saved
			end
		end)
	end

	return minBtn, closeBtn
end


-- title bar
local titleBar = make("Frame", { Size = UDim2.new(1, 0, 0, 36), BackgroundTransparency = 1 }, main)

-- small accent pip: gives the title a spot of colour and reads as the theme's swatch
round(make("Frame", {
	Size = UDim2.new(0, 7, 0, 7),
	Position = UDim2.new(0, 13, 0, 15),
	BackgroundColor3 = COL.accent,
	BorderSizePixel = 0,
}, titleBar), 4)

make("TextLabel", {
	Size = UDim2.new(1, -100, 1, 0),
	Position = UDim2.new(0, 26, 0, 0),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	TextSize = 14,
	TextColor3 = COL.text,
	Text = "The Twink Community Hub",
	TextXAlignment = Enum.TextXAlignment.Left,
}, titleBar)

-- search icon: opens the script search palette (built in the command-bar scope as
-- H.openSearch, which exists by the time anyone clicks). Sits just left of the key chip.
local searchBtn = make("TextButton", {
	Size = UDim2.new(0, 24, 0, 20),
	Position = UDim2.new(1, -66, 0, 8),
	BackgroundColor3 = COL.element,
	Text = "",
	BorderSizePixel = 0,
	AutoButtonColor = false,
}, titleBar)
round(searchBtn, 6)
-- magnifier drawn from a ring + a handle so it needs no image asset
local lens = make("Frame", {
	Size = UDim2.new(0, 9, 0, 9),
	Position = UDim2.new(0, 6, 0, 4),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
}, searchBtn)
round(lens, 5)
local lensStroke = make("UIStroke", { Color = COL.sub, Thickness = 1.5 }, lens)
local handle = make("Frame", {
	Size = UDim2.new(0, 5, 0, 2),
	Position = UDim2.new(0, 14, 0, 13),
	BackgroundColor3 = COL.sub,
	BorderSizePixel = 0,
	Rotation = 45,
}, searchBtn)
round(handle, 1)
connect(searchBtn.MouseEnter, function()
	tween(searchBtn, { BackgroundColor3 = COL.stroke })
	lensStroke.Color = COL.text
	handle.BackgroundColor3 = COL.text
end)
connect(searchBtn.MouseLeave, function()
	tween(searchBtn, { BackgroundColor3 = COL.element })
	lensStroke.Color = COL.sub
	handle.BackgroundColor3 = COL.sub
end)
connect(searchBtn.MouseButton1Click, function()
	click()
	if H.openSearch then
		H.openSearch()
	end
end)

local keyChip = make("TextButton", {
	Size = UDim2.new(0, 28, 0, 20),
	Position = UDim2.new(1, -36, 0, 8),
	BackgroundColor3 = COL.element,
	Font = Enum.Font.Gotham,
	TextSize = 11,
	TextColor3 = COL.sub,
	Text = "K", -- placeholder; H.refreshKeys() paints the real bind at startup
	BorderSizePixel = 0,
	AutoButtonColor = false,
}, titleBar)

round(keyChip, 6)

-- the chip always reads live: a <prefix>bind on `menu` shows here too
H.keyRefreshers[#H.keyRefreshers + 1] = function()
	if not waitingForToggleKey then
		keyChip.Text = H.keyFor("menu")
	end
end

connect(keyChip.MouseButton1Click, function()
	if waitingForToggleKey then
		return
	end

	waitingForToggleKey = true
	keyChip.Text = "..."

	local bind
	bind = UIS.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end

		if input.UserInputType == Enum.UserInputType.Keyboard then
			H.setBind("menu", input.KeyCode.Name) -- refreshes labels itself

			waitingForToggleKey = false
			H.keyChangeCooldown = true

			bind:Disconnect()

			task.delay(0.25, function()
				H.keyChangeCooldown = false
			end)
		end
	end)
end)

make("Frame", {
	Size = UDim2.new(1, -16, 0, 1),
	Position = UDim2.new(0, 8, 0, 36),
	BackgroundColor3 = COL.stroke,
	BorderSizePixel = 0,
}, main)

-- tabs live in a horizontal scroll strip, so adding tabs never shrinks the existing ones
local pages, tabs = {}, {}
local selectTab
local currentTab

local TAB_WIDTH = 62

local tabStrip = make("ScrollingFrame", {
	Size = UDim2.new(1, -16, 0, 30),
	Position = UDim2.new(0, 8, 0, 44),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 3,
	ScrollBarImageColor3 = COL.sub,
	ScrollingDirection = Enum.ScrollingDirection.X,
	CanvasSize = UDim2.new(0, 0, 0, 0),
}, main)

local tabLayout = make("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	Padding = UDim.new(0, 5),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, tabStrip)
make("UIPadding", { PaddingLeft = UDim.new(0, 4) }, tabStrip)

local tabOrder = 0
-- name    : unique key into pages/tabs (what selectTab/showTab address)
-- onClick : optional override; without it the tab just shows its own page
-- display : optional button label when it should differ from the key (game tabs use this)
local function makeTab(name, onClick, display)
	tabOrder += 1
	local btn = make("TextButton", {
		Size = UDim2.new(0, TAB_WIDTH, 0, 26),
		BackgroundColor3 = COL.element,
		Font = Enum.Font.GothamMedium,
		TextSize = 11,
		TextColor3 = COL.sub,
		Text = display or name,
		AutoButtonColor = false,
		BorderSizePixel = 0,
		LayoutOrder = tabOrder,
	}, tabStrip)
	round(btn, 7)
	btn:SetAttribute("NoAnim", true) -- tabs use the underline animation below, not the hover glow
	-- animated white underline: grows on hover, fills when the tab is selected. White so it
	-- reads on both the accent (selected) and dark (hover) backgrounds; centered, so it grows
	-- symmetrically without touching the horizontal tab layout.
	local underline = make("Frame", {
		Name = "Underline",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -3),
		Size = UDim2.new(0, 0, 0, 2),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
	}, btn)
	round(underline, 1)
	local page = make("Frame", {
		Size = UDim2.new(1, -24, 1, -132), -- keeps the 122px page height; the extra goes to the bottom bar
		Position = UDim2.new(0, 12, 0, 80),
		BackgroundTransparency = 1,
		Visible = false,
	}, main)
	pages[name], tabs[name] = page, btn

	-- hover only applies to inactive tabs; the selected one keeps its accent + full underline
	connect(btn.MouseEnter, function()
		if currentTab ~= name then
			tween(btn, { BackgroundColor3 = COL.stroke, TextColor3 = COL.text })
			tween(underline, { Size = UDim2.new(0.45, 0, 0, 2) })
		end
	end)
	connect(btn.MouseLeave, function()
		if currentTab ~= name then
			tween(btn, { BackgroundColor3 = COL.element, TextColor3 = COL.sub })
			tween(underline, { Size = UDim2.new(0, 0, 0, 2) })
		end
	end)

	connect(btn.MouseButton1Click, function()
		click()
		if onClick then
			onClick(name)
		else
			selectTab(name)
		end
	end)
	return page
end

local speedPage = makeTab("Speed")
local gravPage = makeTab("Gravity")
local espPage = makeTab("ESP")
local hitboxPage = makeTab("Hitbox")
local playerPage = makeTab("Player")
local flyPage = makeTab("Fly")
local movePage = makeTab("Movement")
-- the World tab holds ALL its state (page, funcs, originals) in this one table:
-- the chunk is near Lua's 200-local-per-function cap, so it can't spare loose locals
local world = {}
world.page = makeTab("World")
local toolsPage = makeTab("Tools")
H.larpPage = makeTab("Larp") -- straight onto H: the core chunk can't spare another local
H.autoPage = makeTab("Auto")
H.logPage = makeTab("Logging")
H.universalPage = makeTab("Universal")

-- The Debug tab is gated to specific user IDs: for anyone else it's never even created, so
-- there's no UI to find.
local ADMIN_IDS = { [11038273559] = true, [7776113959] = true }
local isAdmin = ADMIN_IDS[player.UserId] == true
local debugPage
if isAdmin then
	debugPage = makeTab("Debug")
end

-- keep the strip's canvas as wide as the tab row
local function sizeTabCanvas()
	tabStrip.CanvasSize = UDim2.new(0, tabLayout.AbsoluteContentSize.X / H.scaleOf(tabStrip) + 8, 0, 0)
end
connect(tabLayout:GetPropertyChangedSignal("AbsoluteContentSize"), sizeTabCanvas)
sizeTabCanvas()

-- the wheel only drives CanvasPosition.Y by default, so map it sideways here
connect(tabStrip.InputChanged, function(i)
	if i.UserInputType == Enum.UserInputType.MouseWheel then
		local maxX = math.max(tabStrip.CanvasSize.X.Offset - tabStrip.AbsoluteSize.X, 0)
		local x = math.clamp(tabStrip.CanvasPosition.X - i.Position.Z * 40, 0, maxX)
		tabStrip.CanvasPosition = Vector2.new(x, 0)
	end
end)

function selectTab(name)
	currentTab = name
	for n, page in pairs(pages) do
		local active = n == name
		page.Visible = active
		if active then
			-- subtle slide-up as the page appears
			page.Position = UDim2.new(0, 12, 0, 88)
			tween(page, { Position = UDim2.new(0, 12, 0, 80) })
		end
		tween(tabs[n], {
			BackgroundColor3 = active and COL.accent or COL.element,
			TextColor3 = active and Color3.new(1, 1, 1) or COL.sub,
		})
		local ul = tabs[n]:FindFirstChild("Underline")
		if ul then
			tween(ul, { Size = UDim2.new(active and 0.7 or 0, 0, 0, 2) })
		end
	end
end

-- reusable widgets
local function row(parent, y, text)
	return make("TextLabel", {
		Size = UDim2.new(1, -60, 0, 22),
		Position = UDim2.new(0, 0, 0, y),
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		TextSize = 13,
		TextColor3 = COL.text,
		Text = text,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, parent)
end

local function makeSwitch(parent, y, initial, onChanged)
	local btn = make("TextButton", {
		Size = UDim2.new(0, 40, 0, 22),
		Position = UDim2.new(1, -40, 0, y),
		BackgroundColor3 = initial and COL.on or COL.off,
		Text = "",
		AutoButtonColor = false,
		BorderSizePixel = 0,
	}, parent)
	round(btn, 11)
	H.animate(btn)
	local knob = make("Frame", {
		Size = UDim2.new(0, 16, 0, 16),
		Position = initial and UDim2.new(1, -19, 0.5, -8) or UDim2.new(0, 3, 0.5, -8),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
	}, btn)
	round(knob, 8)
	local state = initial
	local function render()
		tween(btn, { BackgroundColor3 = state and COL.on or COL.off })
		tween(knob, { Position = state and UDim2.new(1, -19, 0.5, -8) or UDim2.new(0, 3, 0.5, -8) })
	end
	themeRefreshers[#themeRefreshers + 1] = render -- re-assert on/off colour after a theme change
	local function toggle()
		click()
		state = not state
		render()
		onChanged(state)
	end
	connect(btn.MouseButton1Click, toggle)
	-- returns: setter to sync visuals without firing the callback, and toggle (same as clicking)
	return function(newState)
		if newState ~= state then
			state = newState
			render()
		end
	end, toggle
end

-- ===== game-specific tab modes =====
-- A "Game Specific" tab sits in the normal strip. Clicking it hides the default tabs and
-- reveals the game tabs (MicUp for now) plus a Back tab that restores the defaults. Each game
-- tab is an ordinary page filled with sections + buttons. Toggled through the tab buttons'
-- .Visible -- UIListLayout skips invisible items, so the strip reflows with no gaps -- while
-- selectTab still drives which page shows. Wrapped in do..end so its locals free their
-- registers afterwards (see the World-tab note about Lua's 200-local cap).
do
	local Games = { default = {}, tabs = {} } -- tabs = ordered list of game tab keys

	-- snapshot the current tabs as the default set (game tabs are added below)
	for n in pairs(pages) do
		Games.default[n] = true
	end

	local function showTab(name, vis)
		local b = tabs[name]
		if b then
			b.Visible = vis
		end
	end

	function Games.enter()
		for n in pairs(Games.default) do
			showTab(n, false)
		end
		showTab("Back", true)
		for _, n in ipairs(Games.tabs) do
			showTab(n, true)
		end
		if Games.tabs[1] then
			selectTab(Games.tabs[1])
		end
		tabStrip.CanvasPosition = Vector2.new(0, 0)
	end

	function Games.exit()
		showTab("Back", false)
		for _, n in ipairs(Games.tabs) do
			showTab(n, false)
		end
		for n in pairs(Games.default) do
			showTab(n, true)
		end
		selectTab("Speed") -- the first default tab
		tabStrip.CanvasPosition = Vector2.new(0, 0)
	end

	-- Back tab: hidden until you enter game mode; pinned leftmost when shown
	makeTab("Back", function()
		Games.exit()
	end)
	tabs["Back"].Visible = false
	tabs["Back"].LayoutOrder = -1

	-- "Game Specific" entry tab: lives in the default strip and opens game mode on click
	makeTab("Games", function()
		Games.enter()
	end)
	Games.default["Games"] = true

	-- Register a game tab from a place ID. The tab name is pulled off that ID at runtime
	-- (MarketplaceService) so it always matches the real game; the fetch runs in task.spawn
	-- so it never blocks hub load. `fallback` is the label shown until/unless the name
	-- resolves. Returns the page to build on. The tab's key is the place ID as a string.
	function Games.add(placeId, fallback)
		local key = tostring(placeId)
		local page = makeTab(key, nil, fallback or ("Game " .. key))
		tabs[key].Visible = false
		tabs[key].TextTruncate = Enum.TextTruncate.AtEnd -- long game names don't overflow the tab
		Games.tabs[#Games.tabs + 1] = key
		if tonumber(placeId) and tonumber(placeId) > 0 then
			task.spawn(function()
				local ok, info = pcall(function()
					return game:GetService("MarketplaceService"):GetProductInfo(placeId)
				end)
				if ok and type(info) == "table" and info.Name and tabs[key] then
					tabs[key].Text = info.Name
				end
			end)
		end
		return page
	end

	-- Build a scrolling, sectioned list on a page: sec("Header") then btn("Label", fn).
	-- Same look as the Tools tab, so game pages match the rest of the hub.
	local function sectioned(page)
		local scroll = make("ScrollingFrame", {
			Size = UDim2.new(1, 0, 1, 0),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScrollBarThickness = 4,
			ScrollBarImageColor3 = COL.sub,
			CanvasSize = UDim2.new(0, 0, 0, 0),
		}, page)
		local layout = make("UIListLayout", {
			Padding = UDim.new(0, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}, scroll)
		make("UIPadding", {
			PaddingTop = UDim.new(0, 4),
			PaddingLeft = UDim.new(0, 4),
			PaddingRight = UDim.new(0, 4),
		}, scroll)
		connect(layout:GetPropertyChangedSignal("AbsoluteContentSize"), function()
			scroll.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y / H.scaleOf(scroll) + 6)
		end)
		local ord = 0
		local function sec(text)
			ord += 1
			make("TextLabel", {
				Size = UDim2.new(1, -6, 0, 18),
				BackgroundTransparency = 1,
				Font = Enum.Font.GothamBold,
				TextSize = 11,
				TextColor3 = COL.sub,
				Text = string.upper(text),
				TextXAlignment = Enum.TextXAlignment.Left,
				LayoutOrder = ord,
			}, scroll)
		end
		local function btn(text, fn)
			ord += 1
			local b = make("TextButton", {
				Size = UDim2.new(1, -6, 0, 28),
				BackgroundColor3 = COL.element,
				Font = Enum.Font.GothamMedium,
				TextSize = 13,
				TextColor3 = COL.text,
				Text = text,
				AutoButtonColor = true,
				BorderSizePixel = 0,
				LayoutOrder = ord,
			}, scroll)
			round(b, 6)
			connect(b.MouseButton1Click, function()
				click()
				if fn then
					local ok, err = pcall(fn)
					if not ok then
						warn("[MicUp] " .. tostring(err))
					end
				end
			end)
			return b
		end
		return sec, btn
	end

	-- ---- game tabs ----
	-- Supply each game's place ID here; the tab is named from it (see Games.add). The fallback
	-- label shows until the name resolves, or if the ID is left at 0.
	local MICUP_PLACE_ID = 6884319169 -- TODO: set to MIC UP's place ID
	do
		local sec, btn = sectioned(Games.add(MICUP_PLACE_ID, "MicUp"))

		sec("Misc")
		btn("Board Watcher", function()
			H.runCommand("boardnotifier") -- toggles the themed board notifier
		end)

		sec("Main")
		btn("Example button", function()
			H.notify({ title = "MicUp", text = "Example button pressed", kind = "success" })
		end)
	end

	local DOGS_PLACE_ID = 0 -- TODO: set to Dogs' place ID (0 = tab keeps the "Dogs" label)
	do
		local sec, btn = sectioned(Games.add(DOGS_PLACE_ID, "Dogs"))

		sec("Main (anti-cheat can ban, use at own risk)")
		btn("Open Dogs menu (Inf Stamina + Scan)", function()
			H.runCommand("dogs") -- runs the bundled Games/dogs.lua, see the Scripts commands
		end)
	end

	-- keyed by name, not place ID, so the tab always reads "Ninja Legends"
	do
		local sec, btn = sectioned(Games.add("ninjalegends", "Ninja Legends"))
		tabs["ninjalegends"].Size = UDim2.new(0, 86, 0, 26) -- wide enough for the whole name

		sec("Main (made by Stizzyyy)")
		btn("Open Ninja Legends", function()
			H.runCommand("ninjalegends") -- shows its own toast
		end)
	end

	local CAR_OBBY_PLACE_ID = 77929214972048
	do
		local sec, btn = sectioned(Games.add(CAR_OBBY_PLACE_ID, "Car obby!"))

		-- ---- state ----
		local co = {}
		co.speedEnabled = false
		co.speedValue = 32
		co.speedStep = 8
		co.noclipEnabled = false
		co.noclipSavedY = nil
		co.noclipBodyForce = nil
		co.espEnabled = false
		co.espObjects = {}
		co.checkpointsExpanded = false
		co.expandedSize = Vector3.new(500, 500, 500)
		co.originalSizes = {}
		co.expandChunkConn = nil
		co.autoDriving = false
		co.noclipDriving = false
		co.autoPickingPumpkins = false
		co.autoLobbyEnabled = false

		local function getPhysicsBody()
			local ignore = Workspace:FindFirstChild("Ignore")
			if not ignore then return nil end
			return ignore:FindFirstChild(player.Name)
		end

		-- speed
		local function applySpeed()
			local char = player.Character
			if char then
				local hum = char:FindFirstChildOfClass("Humanoid")
				if hum then hum.WalkSpeed = co.speedEnabled and co.speedValue or 16 end
			end
			pcall(function()
				local cv = game:GetService("ReplicatedStorage"):FindFirstChild("ClientVariables")
				if cv then
					local sc = cv:FindFirstChild("speedCoilOn")
					if sc then sc.Value = co.speedEnabled end
				end
			end)
			local ignore = Workspace:FindFirstChild("Ignore")
			if ignore then
				local scooter = ignore:FindFirstChild(player.Name .. "Scooter")
				if scooter then
					local sm = scooter:FindFirstChild("SpeedMultiplier")
					if sm and sm:IsA("ValueBase") then
						sm.Value = co.speedEnabled and (co.speedValue / 16) or 1
					end
				end
			end
		end

		-- noclip
		local function enableNoclip()
			if co.noclipEnabled then return end
			co.noclipEnabled = true
			local ignore = Workspace:FindFirstChild("Ignore")
			if ignore then
				local pb = ignore:FindFirstChild(player.Name)
				if pb and pb:IsA("BasePart") then
					co.noclipSavedY = pb.Position.Y
					local existing = pb:FindFirstChild("NoclipAntiGrav")
					if existing then existing:Destroy() end
					local bf = Instance.new("BodyForce")
					bf.Name = "NoclipAntiGrav"
					bf.Force = Vector3.new(0, pb:GetMass() * Workspace.Gravity, 0)
					bf.Parent = pb
					co.noclipBodyForce = bf
				end
			end
		end

		local function disableNoclip()
			co.noclipEnabled = false
			if co.noclipBodyForce then
				co.noclipBodyForce:Destroy()
				co.noclipBodyForce = nil
			end
			local ignore = Workspace:FindFirstChild("Ignore")
			if ignore then
				local pb = ignore:FindFirstChild(player.Name)
				if pb and pb:IsA("BasePart") then
					pb.CanCollide = true
					local ag = pb:FindFirstChild("NoclipAntiGrav")
					if ag then ag:Destroy() end
				end
				local scooter = ignore:FindFirstChild(player.Name .. "Scooter")
				if scooter then
					for _, p in ipairs(scooter:GetDescendants()) do
						if p:IsA("BasePart") then p.CanCollide = true end
					end
				end
			end
			local char = player.Character
			if char then
				for _, p in ipairs(char:GetDescendants()) do
					if p:IsA("BasePart") then p.CanCollide = true end
				end
			end
			co.noclipSavedY = nil
		end

		connect(RunService.Stepped, function()
			if not co.noclipEnabled then return end
			local char = player.Character
			if char then
				for _, p in ipairs(char:GetDescendants()) do
					if p:IsA("BasePart") then p.CanCollide = false end
				end
			end
			local ignore = Workspace:FindFirstChild("Ignore")
			if ignore then
				local pb = ignore:FindFirstChild(player.Name)
				if pb and pb:IsA("BasePart") then
					pb.CanCollide = false
					if co.noclipSavedY then
						if co.autoDriving then
							co.noclipSavedY = pb.Position.Y
						else
							local vel = pb.Velocity
							if vel.Y < -5 then
								pb.Velocity = Vector3.new(vel.X, 0, vel.Z)
							end
							local pos = pb.Position
							if pos.Y < co.noclipSavedY - 3 then
								pb.CFrame = CFrame.new(pos.X, co.noclipSavedY, pos.Z) * (pb.CFrame - pb.CFrame.Position)
							end
						end
					end
				end
				local scooter = ignore:FindFirstChild(player.Name .. "Scooter")
				if scooter then
					for _, p in ipairs(scooter:GetDescendants()) do
						if p:IsA("BasePart") then p.CanCollide = false end
					end
				end
			end
		end)

		-- checkpoints
		local function getCheckpoints()
			local cps = {}
			local cm = Workspace:FindFirstChild("CurrentMap")
			if not cm then return cps end
			local order = 1
			local finishPart = nil
			for _, child in ipairs(cm:GetChildren()) do
				if child.Name:match("^Chunk%d+$") and (child:IsA("Folder") or child:IsA("Model")) then
					local build = child:FindFirstChild("Build")
					if build then
						local checkpoint = build:FindFirstChild("Checkpoint")
						if checkpoint then
							local collider = checkpoint:FindFirstChild("Collider")
							if collider and collider:IsA("BasePart") then
								table.insert(cps, {part = collider, index = order, name = child.Name})
								order += 1
							else
								local marker = checkpoint:FindFirstChild("CheckpointMarker")
								if marker and marker:IsA("BasePart") then
									table.insert(cps, {part = marker, index = order, name = child.Name})
									order += 1
								end
							end
						end
						for _, n in ipairs({"EndPoint", "LastEndPoint", "FirstEndPoint", "FinishLine"}) do
							local ep = build:FindFirstChild(n)
							if ep and ep:IsA("BasePart") then finishPart = ep end
						end
					end
				end
			end
			if finishPart then
				table.insert(cps, {part = finishPart, index = order, name = "Finish"})
				order += 1
			end
			local endTile = Workspace:FindFirstChild("EndTile") or (cm and cm:FindFirstChild("EndTile"))
			if endTile then
				for _, desc in ipairs(endTile:GetDescendants()) do
					if (desc:IsA("BasePart") or desc:IsA("UnionOperation")) and desc:FindFirstChild("TouchInterest") then
						table.insert(cps, {part = desc, index = order, name = "Finish"})
						break
					end
				end
			end
			return cps
		end

		local function expandCheckpoint(part)
			if part and part:IsA("BasePart") and not co.originalSizes[part] then
				co.originalSizes[part] = part.Size
				part.Size = co.expandedSize
				part.Transparency = 0.9
				part.CanTouch = true
			end
		end

		local function expandAllCurrent()
			local cps = getCheckpoints()
			local count = 0
			for _, cp in ipairs(cps) do
				expandCheckpoint(cp.part)
				count += 1
			end
			local cm = Workspace:FindFirstChild("CurrentMap")
			local endTile = Workspace:FindFirstChild("EndTile") or (cm and cm:FindFirstChild("EndTile"))
			if endTile then
				for _, desc in ipairs(endTile:GetDescendants()) do
					if (desc:IsA("BasePart") or desc:IsA("UnionOperation")) and desc:FindFirstChild("TouchInterest") then
						expandCheckpoint(desc)
					end
				end
			end
			return count
		end

		local function enableExpand()
			if co.checkpointsExpanded then return end
			co.checkpointsExpanded = true
			expandAllCurrent()
			local cm = Workspace:FindFirstChild("CurrentMap")
			if cm then
				co.expandChunkConn = connect(cm.ChildAdded, function(child)
					if not co.checkpointsExpanded then return end
					task.wait(0.5)
					if child.Name:match("^Chunk%d+$") then
						local build = child:FindFirstChild("Build")
						if build then
							local checkpoint = build:FindFirstChild("Checkpoint")
							if checkpoint then
								local collider = checkpoint:FindFirstChild("Collider")
								if collider then expandCheckpoint(collider)
								else
									local marker = checkpoint:FindFirstChild("CheckpointMarker")
									if marker then expandCheckpoint(marker) end
								end
							end
						end
					end
				end)
			end
		end

		local function disableExpand()
			co.checkpointsExpanded = false
			if co.expandChunkConn then
				co.expandChunkConn:Disconnect()
				co.expandChunkConn = nil
			end
			for part, size in pairs(co.originalSizes) do
				if part and part.Parent then
					part.Size = size
					part.Transparency = 1
				end
			end
			co.originalSizes = {}
		end

		-- teleport
		local function teleportTo(position)
			local pb = getPhysicsBody()
			local char = player.Character
			if not char then return end
			local tgt = position + Vector3.new(0, 5, 0)
			if pb and pb:IsA("BasePart") then
				pb.CFrame = CFrame.new(tgt)
				pb.Velocity = Vector3.new(0, 0, 0)
			else
				local root = char:FindFirstChild("HumanoidRootPart")
				if root then root.CFrame = CFrame.new(tgt) end
			end
		end

		local function getLobbyPosition()
			local lobby = Workspace:FindFirstChild("Lobby")
			if not lobby then return nil end
			for _, obj in ipairs(lobby:GetDescendants()) do
				if obj:IsA("SpawnLocation") then return obj.Position + Vector3.new(0, 5, 0) end
			end
			for _, obj in ipairs(lobby:GetDescendants()) do
				if obj:IsA("BasePart") then return obj.Position + Vector3.new(0, 5, 0) end
			end
			return nil
		end

		-- ESP
		local function clearESP()
			for _, obj in pairs(co.espObjects) do
				if obj then obj:Destroy() end
			end
			co.espObjects = {}
		end

		local function createESP(p)
			if p == player then return end
			local char = p.Character
			if not char then return end
			local head = char:FindFirstChild("Head")
			if not head then return end
			local bb = Instance.new("BillboardGui")
			bb.Name = "ESP_" .. p.Name
			bb.Adornee = head
			bb.Size = UDim2.new(0, 150, 0, 40)
			bb.StudsOffset = Vector3.new(0, 3, 0)
			bb.AlwaysOnTop = true
			bb.Parent = head
			local nl = Instance.new("TextLabel")
			nl.Size = UDim2.new(1, 0, 0.5, 0)
			nl.BackgroundTransparency = 1
			nl.Text = p.DisplayName .. " (@" .. p.Name .. ")"
			nl.TextColor3 = Color3.fromRGB(255, 80, 80)
			nl.TextSize = 13
			nl.Font = Enum.Font.GothamBold
			nl.TextStrokeTransparency = 0.5
			nl.Parent = bb
			local dl = Instance.new("TextLabel")
			dl.Name = "Dist"
			dl.Size = UDim2.new(1, 0, 0.5, 0)
			dl.Position = UDim2.new(0, 0, 0.5, 0)
			dl.BackgroundTransparency = 1
			dl.Text = "0m"
			dl.TextColor3 = Color3.fromRGB(255, 200, 100)
			dl.TextSize = 12
			dl.Font = Enum.Font.Gotham
			dl.TextStrokeTransparency = 0.5
			dl.Parent = bb
			local hl = Instance.new("Highlight")
			hl.FillColor = Color3.fromRGB(255, 50, 50)
			hl.FillTransparency = 0.7
			hl.OutlineColor = Color3.fromRGB(255, 100, 100)
			hl.OutlineTransparency = 0
			hl.Parent = char
			table.insert(co.espObjects, bb)
			table.insert(co.espObjects, hl)
		end

		local function refreshESP()
			clearESP()
			if not co.espEnabled then return end
			for _, p in ipairs(Players:GetPlayers()) do createESP(p) end
		end

		connect(RunService.Heartbeat, function()
			if not co.espEnabled then return end
			local myChar = player.Character
			if not myChar then return end
			local myRoot = myChar:FindFirstChild("HumanoidRootPart")
			if not myRoot then return end
			for _, obj in pairs(co.espObjects) do
				if obj and obj:IsA("BillboardGui") and obj.Adornee then
					local dist = (myRoot.Position - obj.Adornee.Position).Magnitude
					local dl = obj:FindFirstChild("Dist")
					if dl then dl.Text = math.floor(dist) .. "m" end
				end
			end
		end)

		-- auto W loop
		task.spawn(function()
			local VIM = game:GetService("VirtualInputManager")
			while true do
				if co.autoDriving then
					pcall(function() VIM:SendKeyEvent(true, Enum.KeyCode.W, false, game) end)
					pcall(function()
						local char = player.Character
						if char then
							local hum = char:FindFirstChildOfClass("Humanoid")
							if hum then
								local look = Workspace.CurrentCamera.CFrame.LookVector
								hum:Move(Vector3.new(look.X, 0, look.Z).Unit)
							end
						end
					end)
				end
				task.wait(0.1)
			end
		end)

		-- respawn handler
		connect(player.CharacterAdded, function(char)
			char:WaitForChild("Humanoid")
			task.wait(0.5)
			if co.speedEnabled then applySpeed() end
		end)

		-- ---- full cleanup ----
		local function unloadAll()
			co.autoDriving = false
			co.noclipDriving = false
			co.autoPickingPumpkins = false
			co.autoLobbyEnabled = false
			co.speedEnabled = false
			co.espEnabled = false
			clearESP()
			disableNoclip()
			disableExpand()
			pcall(function()
				local cv = game:GetService("ReplicatedStorage"):FindFirstChild("ClientVariables")
				if cv then
					local sc = cv:FindFirstChild("speedCoilOn")
					if sc then sc.Value = false end
				end
			end)
			local ignore = Workspace:FindFirstChild("Ignore")
			if ignore then
				local scooter = ignore:FindFirstChild(player.Name .. "Scooter")
				if scooter then
					local sm = scooter:FindFirstChild("SpeedMultiplier")
					if sm and sm:IsA("ValueBase") then sm.Value = 1 end
				end
			end
			local char = player.Character
			if char then
				local hum = char:FindFirstChildOfClass("Humanoid")
				if hum then hum.WalkSpeed = 16 end
			end
		end

		-- ---- buttons ----
		sec("Speed")
		local speedBtn = btn("Speed: OFF [32] (Q/E to adjust)", function() end)
		local function updateSpeedBtn()
			speedBtn.Text = (co.speedEnabled and "Speed: ON [" or "Speed: OFF [") .. co.speedValue .. "] (Q/E)"
			speedBtn.BackgroundColor3 = co.speedEnabled and COL.on or COL.element
		end
		connect(speedBtn.MouseButton1Click, function()
			co.speedEnabled = not co.speedEnabled
			updateSpeedBtn()
			applySpeed()
		end)
		connect(UIS.InputBegan, function(input, processed)
			if processed then return end
			if input.KeyCode == Enum.KeyCode.Q then
				co.speedValue = math.max(16, co.speedValue - co.speedStep)
				updateSpeedBtn()
				if co.speedEnabled then applySpeed() end
			elseif input.KeyCode == Enum.KeyCode.E then
				co.speedValue = math.min(500, co.speedValue + co.speedStep)
				updateSpeedBtn()
				if co.speedEnabled then applySpeed() end
			end
		end)

		sec("Vision")
		local espBtn = btn("Player ESP: OFF", function() end)
		connect(espBtn.MouseButton1Click, function()
			co.espEnabled = not co.espEnabled
			espBtn.Text = co.espEnabled and "Player ESP: ON" or "Player ESP: OFF"
			espBtn.BackgroundColor3 = co.espEnabled and COL.on or COL.element
			refreshESP()
		end)

		sec("Movement")
		local noclipBtn = btn("Noclip: OFF", function() end)
		connect(noclipBtn.MouseButton1Click, function()
			if co.noclipEnabled then
				disableNoclip()
			else
				enableNoclip()
			end
			noclipBtn.Text = co.noclipEnabled and "Noclip: ON" or "Noclip: OFF"
			noclipBtn.BackgroundColor3 = co.noclipEnabled and COL.on or COL.element
		end)

		local expandBtn = btn("Expand Checkpoints", function() end)
		connect(expandBtn.MouseButton1Click, function()
			if co.checkpointsExpanded then
				disableExpand()
			else
				enableExpand()
			end
			expandBtn.Text = co.checkpointsExpanded and "Checkpoints: Expanded" or "Expand Checkpoints"
			expandBtn.BackgroundColor3 = co.checkpointsExpanded and COL.on or COL.element
		end)

		sec("Driving")
		local autoDriveBtn = btn("Auto Drive: OFF", function() end)
		connect(autoDriveBtn.MouseButton1Click, function()
			if co.autoDriving then
				co.autoDriving = false
				autoDriveBtn.Text = "Auto Drive: OFF"
				autoDriveBtn.BackgroundColor3 = COL.element
				disableNoclip()
				noclipBtn.Text = "Noclip: OFF"
				noclipBtn.BackgroundColor3 = COL.element
				return
			end
			co.autoDriving = true
			autoDriveBtn.Text = "Auto Drive: ON"
			autoDriveBtn.BackgroundColor3 = COL.on
			enableNoclip()
			noclipBtn.Text = "Noclip: ON"
			noclipBtn.BackgroundColor3 = COL.on
			enableExpand()
			expandBtn.Text = "Checkpoints: Expanded"
			expandBtn.BackgroundColor3 = COL.on
			co.speedEnabled = true
			co.speedValue = 200
			updateSpeedBtn()
			applySpeed()
		end)

		local noclipDriveBtn = btn("Noclip Drive: OFF", function() end)
		connect(noclipDriveBtn.MouseButton1Click, function()
			co.noclipDriving = not co.noclipDriving
			if co.noclipDriving then
				noclipDriveBtn.Text = "Noclip Drive: Hold W!"
				noclipDriveBtn.BackgroundColor3 = COL.on
				enableNoclip()
				noclipBtn.Text = "Noclip: ON"
				noclipBtn.BackgroundColor3 = COL.on
				enableExpand()
				expandBtn.Text = "Checkpoints: Expanded"
				expandBtn.BackgroundColor3 = COL.on
				co.speedEnabled = true
				co.speedValue = 200
				updateSpeedBtn()
				applySpeed()
			else
				noclipDriveBtn.Text = "Noclip Drive: OFF"
				noclipDriveBtn.BackgroundColor3 = COL.element
			end
		end)

		sec("Automation")
		local autoPumpkinBtn = btn("Auto Pumpkins: OFF", function() end)
		connect(autoPumpkinBtn.MouseButton1Click, function()
			if co.autoPickingPumpkins then
				co.autoPickingPumpkins = false
				autoPumpkinBtn.Text = "Auto Pumpkins: OFF"
				autoPumpkinBtn.BackgroundColor3 = COL.element
				return
			end
			co.autoPickingPumpkins = true
			autoPumpkinBtn.Text = "Auto Pumpkins: ON"
			autoPumpkinBtn.BackgroundColor3 = COL.on
			task.spawn(function()
				while co.autoPickingPumpkins do
					local pumpkins = {}
					local cm = Workspace:FindFirstChild("CurrentMap")
					if cm then
						for _, desc in ipairs(cm:GetDescendants()) do
							if desc.Name == "PumpkinCoin" and desc:IsA("BasePart") then
								table.insert(pumpkins, desc)
							end
						end
					end
					local lobby = Workspace:FindFirstChild("Lobby")
					if lobby then
						for _, desc in ipairs(lobby:GetDescendants()) do
							if desc.Name == "PumpkinCoin" and desc:IsA("BasePart") then
								table.insert(pumpkins, desc)
							end
						end
					end
					if #pumpkins == 0 then
						autoPumpkinBtn.Text = "No pumpkins found"
						task.wait(3)
						if co.autoPickingPumpkins then autoPumpkinBtn.Text = "Auto Pumpkins: ON" end
					else
						local collected = 0
						for _, pk in ipairs(pumpkins) do
							if not co.autoPickingPumpkins then break end
							if pk and pk.Parent then
								collected += 1
								autoPumpkinBtn.Text = "Pumpkin " .. collected .. "/" .. #pumpkins
								teleportTo(pk.Position)
								task.wait(0.3)
							end
						end
						if co.autoPickingPumpkins then
							autoPumpkinBtn.Text = "Got " .. collected .. "! Scanning..."
							task.wait(3)
						end
					end
				end
				autoPumpkinBtn.Text = "Auto Pumpkins: OFF"
				autoPumpkinBtn.BackgroundColor3 = COL.element
			end)
		end)

		local autoLobbyBtn = btn("Auto Lobby: OFF", function() end)
		connect(autoLobbyBtn.MouseButton1Click, function()
			co.autoLobbyEnabled = not co.autoLobbyEnabled
			if co.autoLobbyEnabled then
				autoLobbyBtn.Text = "Auto Lobby: ON"
				autoLobbyBtn.BackgroundColor3 = COL.on
				task.spawn(function()
					local wasInRound = false
					local cm = Workspace:FindFirstChild("CurrentMap")
					if cm and #cm:GetChildren() > 0 then wasInRound = true end
					while co.autoLobbyEnabled do
						cm = Workspace:FindFirstChild("CurrentMap")
						local hasChunks = cm and #cm:GetChildren() > 0
						if wasInRound and not hasChunks then
							wasInRound = false
							autoLobbyBtn.Text = "Auto Lobby: WAITING"
							if co.autoDriving then
								co.autoDriving = false
								autoDriveBtn.Text = "Auto Drive: OFF"
								autoDriveBtn.BackgroundColor3 = COL.element
							end
							disableNoclip()
							noclipBtn.Text = "Noclip: OFF"
							noclipBtn.BackgroundColor3 = COL.element
							disableExpand()
							expandBtn.Text = "Expand Checkpoints"
							expandBtn.BackgroundColor3 = COL.element
							local lobbyPos = getLobbyPosition()
							if lobbyPos then teleportTo(lobbyPos) end
							while co.autoLobbyEnabled and not wasInRound do
								cm = Workspace:FindFirstChild("CurrentMap")
								hasChunks = cm and #cm:GetChildren() > 0
								if hasChunks then
									wasInRound = true
									autoLobbyBtn.Text = "Auto Lobby: ON"
								else
									local pos = getLobbyPosition()
									if pos then
										local char = player.Character
										if char then
											local hrp = char:FindFirstChild("HumanoidRootPart")
											if hrp and (hrp.Position - pos).Magnitude > 50 then
												teleportTo(pos)
											end
										end
									end
									task.wait(1)
								end
							end
						elseif not wasInRound and hasChunks then
							wasInRound = true
							autoLobbyBtn.Text = "Auto Lobby: ON"
						end
						task.wait(0.5)
					end
				end)
			else
				autoLobbyBtn.Text = "Auto Lobby: OFF"
				autoLobbyBtn.BackgroundColor3 = COL.element
			end
		end)

		sec("Teleport")
		btn("TP to Lobby", function()
			local pos = getLobbyPosition()
			if pos then
				teleportTo(pos)
				H.notify({ title = "Car Obby", text = "Teleported to Lobby", kind = "success" })
			else
				H.notify({ title = "Car Obby", text = "Lobby not found", kind = "error" })
			end
		end)

		sec("Danger Zone")
		btn("Unload All Car Obby Effects", function()
			unloadAll()
			-- reset all button visuals
			updateSpeedBtn()
			espBtn.Text = "Player ESP: OFF"; espBtn.BackgroundColor3 = COL.element
			noclipBtn.Text = "Noclip: OFF"; noclipBtn.BackgroundColor3 = COL.element
			expandBtn.Text = "Expand Checkpoints"; expandBtn.BackgroundColor3 = COL.element
			autoDriveBtn.Text = "Auto Drive: OFF"; autoDriveBtn.BackgroundColor3 = COL.element
			noclipDriveBtn.Text = "Noclip Drive: OFF"; noclipDriveBtn.BackgroundColor3 = COL.element
			autoPumpkinBtn.Text = "Auto Pumpkins: OFF"; autoPumpkinBtn.BackgroundColor3 = COL.element
			autoLobbyBtn.Text = "Auto Lobby: OFF"; autoLobbyBtn.BackgroundColor3 = COL.element
			H.notify({ title = "Car Obby", text = "All effects removed", kind = "success" })
		end)
	end

	-- share so later feature blocks can add game tabs / switch modes:
	--   local page = H.Games.add(placeId, "Fallback"); then build sections/buttons on `page`
	H.Games = Games
end

-- ---- publish the core surface ----
H.Players, H.RunService, H.UIS = Players, RunService, UIS
H.TweenService, H.HttpService = TweenService, HttpService
H.player, H.conns, H.connect = player, conns, connect
H.VERSION = VERSION
H.COL, H.ESPCOL, H.ClickTp, H.Binds = COL, ESPCOL, ClickTp, Binds
H.themedRefs, H.themeRefreshers = themedRefs, themeRefreshers
H.make, H.round, H.tween = make, round, tween
H.gui, H.click, H.main, H.titleBar, H.keyChip = gui, click, main, titleBar, keyChip
-- anything that makes its OWN ScreenGui (the FPS overlay) parents here too, or it'd end up
-- back in PlayerGui and render under the hub
H.guiHost, H.DISPLAY_ORDER = guiHost, DISPLAY_ORDER
H.pages, H.tabs, H.selectTab, H.makeTab = pages, tabs, selectTab, makeTab
H.isAdmin, H.ADMIN_IDS = isAdmin, ADMIN_IDS
H.debugPage = debugPage
H.row, H.makeSwitch = row, makeSwitch
-- Debug "unlock values" pulls the guard rails off user-entered numbers. Off (the default) this is
-- exactly math.clamp; on, it hands the raw value straight through. Only *input* clamps route here.
-- UI scale, colour-picker normalisation, camera pitch and the tab-strip scroll keep their real
-- clamps on purpose: those feed geometry, not gameplay, and unbounded values there just break the
-- hub itself rather than doing anything interesting. Engine limits (FOV's 1-120, for one) still
-- apply underneath -- this only removes OUR ceiling, it can't raise Roblox's.
H.unlockValues = false
H.clampV = function(v, lo, hi)
	if H.unlockValues then
		return v
	end
	return math.clamp(v, lo, hi)
end
H.titleBar, H.conns = titleBar, conns
H.speedPage, H.gravPage, H.espPage, H.hitboxPage = speedPage, gravPage, espPage, hitboxPage
H.playerPage, H.flyPage, H.movePage, H.toolsPage = playerPage, flyPage, movePage, toolsPage
H.world = world
-- currentTab is block-local; hand out a re-assert instead of the variable
H.reselectTab = function()
	if currentTab then
		selectTab(currentTab)
	end
end
end -- CORE scope

-- ========== NOTIFICATIONS ==========
-- A small in-GUI toast stack, themed from COL, that replaces Roblox's SetCore notifications.
-- Toasts pile up top-right, slide + fade in, auto-dismiss, and can be clicked away. Every
-- feature block reaches it through H.notify and nothing depends back on it, so it's safe to
-- call from anywhere after this point.
--
-- Call styles:
--   H.notify("Title", "body text")
--   H.notify("Title", "body", 6)                   -- 6 seconds on screen
--   H.notify{ title=, text=, duration=, kind= }    -- kind: info | success | warn | error
do
local gui, COL, make, round, connect = H.gui, H.COL, H.make, H.round, H.connect
local TweenService = H.TweenService
local TextService = game:GetService("TextService")

local WIDTH, LEFT, RIGHT = 250, 12, 12
local BODY_W = WIDTH - LEFT - RIGHT
local MAX = 6 -- keep the stack bounded; oldest is retired past this

local host = make("Frame", {
	Name = "Toasts",
	Size = UDim2.new(0, WIDTH, 1, -20),
	Position = UDim2.new(1, -(WIDTH + 12), 0, 10),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ZIndex = 50,
}, gui)
make("UIListLayout", {
	Padding = UDim.new(0, 8),
	HorizontalAlignment = Enum.HorizontalAlignment.Right,
	VerticalAlignment = Enum.VerticalAlignment.Top,
	SortOrder = Enum.SortOrder.LayoutOrder,
}, host)

-- accent colour per kind; the two off-theme colours are picked to read on any background
local KIND = {
	info = function() return COL.accent end,
	success = function() return Color3.fromRGB(60, 190, 110) end,
	warn = function() return Color3.fromRGB(232, 178, 58) end,
	error = function() return COL.on end, -- COL.on is the reddish "toggle on" colour
}

local live = {} -- open toasts, oldest first: { dismiss = fn }
local seq = 0

local function measure(text)
	if text == "" then
		return 0
	end
	local ok, v = pcall(function()
		return TextService:GetTextSize(text, 12, Enum.Font.Gotham, Vector2.new(BODY_W, 100000)).Y
	end)
	return ok and v or 14
end

local function notify(a, b, c)
	local o = type(a) == "table" and a or { title = a, text = b, duration = c }
	local title = tostring(o.title or "")
	local text = tostring(o.text or "")
	local duration = tonumber(o.duration) or 4
	local accent = (KIND[o.kind] or KIND.info)()

	local titleH = title ~= "" and 16 or 0
	local gap = (title ~= "" and text ~= "") and 3 or 0
	local bodyH = measure(text)
	local height = 8 + titleH + gap + bodyH + 8

	seq += 1
	local slot = make("Frame", {
		Name = "ToastSlot",
		Size = UDim2.new(1, 0, 0, height),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		LayoutOrder = seq,
		ZIndex = 50,
	}, host)

	-- CanvasGroup so one GroupTransparency fades the whole card (bar + text) together
	local card = make("CanvasGroup", {
		Size = UDim2.new(1, 0, 1, 0),
		Position = UDim2.new(0, 14, 0, 0),
		BackgroundColor3 = COL.bg,
		GroupTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 50,
	}, slot)
	round(card, 8)
	make("UIStroke", { Color = COL.stroke, Thickness = 1 }, card)

	make("Frame", { -- accent bar down the left
		Size = UDim2.new(0, 3, 1, -12),
		Position = UDim2.new(0, 5, 0, 6),
		BackgroundColor3 = accent,
		BorderSizePixel = 0,
		ZIndex = 51,
	}, card)

	if title ~= "" then
		make("TextLabel", {
			Size = UDim2.new(1, -(LEFT + RIGHT), 0, 16),
			Position = UDim2.new(0, LEFT, 0, 8),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamBold,
			TextSize = 13,
			TextColor3 = COL.text,
			Text = title,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 51,
		}, card)
	end
	if text ~= "" then
		make("TextLabel", {
			Size = UDim2.new(1, -(LEFT + RIGHT), 0, bodyH),
			Position = UDim2.new(0, LEFT, 0, 8 + titleH + gap),
			BackgroundTransparency = 1,
			Font = Enum.Font.Gotham,
			TextSize = 12,
			TextColor3 = COL.sub,
			Text = text,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			ZIndex = 51,
		}, card)
	end

	local closeBtn = make("TextButton", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 52,
	}, card)

	TweenService:Create(card, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = UDim2.new(0, 0, 0, 0),
		GroupTransparency = 0,
	}):Play()

	local entry = {}
	local dismissed = false
	local function dismiss()
		if dismissed then
			return
		end
		dismissed = true
		for i, e in ipairs(live) do
			if e == entry then
				table.remove(live, i)
				break
			end
		end
		TweenService:Create(card, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Position = UDim2.new(0, 24, 0, 0),
			GroupTransparency = 1,
		}):Play()
		-- collapse the reserved slot so the toasts above slide up into the gap
		TweenService:Create(slot, TweenInfo.new(0.2), { Size = UDim2.new(1, 0, 0, 0) }):Play()
		task.delay(0.24, function()
			slot:Destroy()
		end)
	end
	entry.dismiss = dismiss

	connect(closeBtn.MouseButton1Click, dismiss)
	live[#live + 1] = entry
	while #live > MAX do
		live[1].dismiss()
	end
	if duration > 0 then
		task.delay(duration, dismiss)
	end
	return entry
end

H.notify = notify
end -- Notifications scope

-- ========== CREDITS ==========
-- Centered splash: shown once on load for ~5s, and any time via the `credits` command. Pops
-- in from the middle of the screen, fades out on its own, and can be clicked away early.
-- Exposed as H.credits(duration). The same card also backs H.fabCredits(fabName, duration),
-- the credits popup the Fab tools show when they load.
do
local gui, COL, make, round, connect = H.gui, H.COL, H.make, H.round, H.connect
local TweenService = H.TweenService
local VERSION = H.VERSION

local current -- the live splash, if one is up

-- t = { title, line1, line2, footer }: the four text rows of the card
local function splash(t, duration)
	duration = tonumber(duration) or 5
	if current then
		current:Destroy()
		current = nil
	end

	local W, HT = 440, 178
	-- CanvasGroup so one GroupTransparency fades the whole panel; centred via AnchorPoint so
	-- the UIScale pop grows from the middle
	local card = make("CanvasGroup", {
		Name = "Credits",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		Size = UDim2.new(0, W, 0, HT),
		BackgroundColor3 = COL.bg,
		GroupTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 60,
	}, gui)
	current = card
	round(card, 14)
	make("UIStroke", { Color = COL.accent, Thickness = 1.5 }, card)
	local scale = make("UIScale", { Scale = 0.9 }, card)

	make("TextLabel", {
		Size = UDim2.new(1, -24, 0, 30),
		Position = UDim2.new(0, 12, 0, 26),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextSize = 23,
		TextColor3 = COL.text,
		Text = t.title,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 61,
	}, card)

	-- divider under the title
	make("Frame", {
		Size = UDim2.new(1, -180, 0, 1),
		Position = UDim2.new(0, 90, 0, 66),
		BackgroundColor3 = COL.stroke,
		BorderSizePixel = 0,
		ZIndex = 61,
	}, card)

	make("TextLabel", {
		Size = UDim2.new(1, -24, 0, 20),
		Position = UDim2.new(0, 12, 0, 78),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		TextSize = 15,
		TextColor3 = COL.accent,
		Text = t.line1,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 61,
	}, card)
	make("TextLabel", {
		Size = UDim2.new(1, -16, 0, 18),
		Position = UDim2.new(0, 8, 0, 104),
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		TextSize = 12,
		TextColor3 = COL.sub,
		Text = t.line2,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 61,
	}, card)
	make("TextLabel", {
		Size = UDim2.new(1, -24, 0, 16),
		Position = UDim2.new(0, 12, 1, -26),
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		TextSize = 11,
		TextColor3 = COL.sub,
		Text = t.footer,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 61,
	}, card)

	-- full-panel click target so tapping it anywhere dismisses early
	local btn = make("TextButton", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 62,
	}, card)

	-- pop in
	TweenService:Create(card, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		GroupTransparency = 0,
	}):Play()
	TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Scale = 1,
	}):Play()

	local dismissed = false
	local function dismiss()
		if dismissed then
			return
		end
		dismissed = true
		if current == card then
			current = nil
		end
		TweenService:Create(card, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			GroupTransparency = 1,
		}):Play()
		TweenService:Create(scale, TweenInfo.new(0.25), { Scale = 0.92 }):Play()
		task.delay(0.28, function()
			card:Destroy()
		end)
	end

	connect(btn.MouseButton1Click, dismiss)
	if duration > 0 then
		task.delay(duration, dismiss)
	end
	return card
end

local function credits(duration)
	return splash({
		title = "The Twink Community Hub",
		line1 = "Made by synfulfox & Vertxxy",
		line2 = "discord:  Syn - @synfulfox__	Vertxxy - @vertxxy",
		footer = VERSION,
	}, duration)
end

-- Fab builds are made by unicorn.man; their Roblox profile link gets copied alongside
local function fabCredits(fabName, duration)
	return splash({
		title = fabName or "Fab",
		line1 = "Fab Credits: unicorn.man",
		line2 = "discord:  @unicorn.man	Roblox profile link copied to clipboard",
		footer = "click to dismiss",
	}, duration)
end

H.credits = credits
H.fabCredits = fabCredits
end -- Credits scope

-- ========== SOURCE CREDIT + LICENSE ==========
-- Two lines under the hub's bottom-left corner: who wrote it, and the license (click to read it).
-- The hub only runs while both are there and unedited. Checked before every command, every
-- 5 seconds, and once per run against credits.txt in the credits repo.
do
local gui, main, COL, make, round, click, connect = H.gui, H.main, H.COL, H.make, H.round, H.click, H.connect

-- Plain text only: it's compared, never run, so this link can't put code in anyone's game.
local CREDITS_URL = "https://raw.githubusercontent.com/mckenziii/TTCH-Src-tampering-checker/main/credits.txt"

local credit = make("TextLabel", {
	Name = "SourceCredit",
	Size = UDim2.new(1, -20, 0, 14),
	Position = UDim2.new(0, 10, 1, 4),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamMedium,
	TextSize = 11,
	TextColor3 = COL.text,
	TextStrokeTransparency = 0.6, -- readable over the game
	Text = "TTCH Src by Synfulfox__ and Vertxxy",
	TextXAlignment = Enum.TextXAlignment.Left,
}, main)

local license = make("TextButton", {
	Name = "SourceLicense",
	Size = UDim2.new(1, -20, 0, 13),
	Position = UDim2.new(0, 10, 1, 18),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	TextSize = 10,
	TextColor3 = COL.text,
	TextStrokeTransparency = 0.6,
	Text = "PolyForm Noncommercial 1.0.0: free to use and change, not to sell",
	TextXAlignment = Enum.TextXAlignment.Left,
	AutoButtonColor = false,
}, main)
license:SetAttribute("NoAnim", true) -- no hover outline, it's a line of text

local LICENSE_TEXT = [==[
Required Notice: Copyright (c) 2026 Synfulfox__ and Vertxxy
Required Notice: TTCH Src by Synfulfox__ and Vertxxy

PolyForm Noncommercial License 1.0.0

https://polyformproject.org/licenses/noncommercial/1.0.0

Acceptance

In order to get any license under these terms, you must agree to them as both strict obligations and conditions to all your licenses.

Copyright License

The licensor grants you a copyright license for the software to do everything you might do with the software that would otherwise infringe the licensor's copyright in it for any permitted purpose. However, you may only distribute the software according to Distribution License and make changes or new works based on the software according to Changes and New Works License.

Distribution License

The licensor grants you an additional copyright license to distribute copies of the software. Your license to distribute covers distributing the software with changes and new works permitted by Changes and New Works License.

Notices

You must ensure that anyone who gets a copy of any part of the software from you also gets a copy of these terms or the URL for them above, as well as copies of any plain-text lines beginning with `Required Notice:` that the licensor provided with the software. For example:

Required Notice: Copyright Yoyodyne, Inc. (http://example.com)

Changes and New Works License

The licensor grants you an additional copyright license to make changes and new works based on the software for any permitted purpose.

Patent License

The licensor grants you a patent license for the software that covers patent claims the licensor can license, or becomes able to license, that you would infringe by using the software.

Noncommercial Purposes

Any noncommercial purpose is a permitted purpose.

Personal Uses

Personal use for research, experiment, and testing for the benefit of public knowledge, personal study, private entertainment, hobby projects, amateur pursuits, or religious observance, without any anticipated commercial application, is use for a permitted purpose.

Noncommercial Organizations

Use by any charitable organization, educational institution, public research organization, public safety or health organization, environmental protection organization, or government institution is use for a permitted purpose regardless of the source of funding or obligations resulting from the funding.

Fair Use

You may have "fair use" rights for the software under the law. These terms do not limit them.

No Other Rights

These terms do not allow you to sublicense or transfer any of your licenses to anyone else, or prevent the licensor from granting licenses to anyone else. These terms do not imply any other licenses.

Patent Defense

If you make any written claim that the software infringes or contributes to infringement of any patent, your patent license for the software granted under these terms ends immediately. If your company makes such a claim, your patent license ends immediately for work on behalf of your company.

Violations

The first time you are notified in writing that you have violated any of these terms, or done anything with the software not covered by your licenses, your licenses can nonetheless continue if you come into full compliance with these terms, and take practical steps to correct past violations, within 32 days of receiving notice. Otherwise, all your licenses end immediately.

No Liability

As far as the law allows, the software comes as is, without any warranty or condition, and the licensor will not be liable to you for any damages arising out of these terms or the use or nature of the software, under any kind of legal claim.

Definitions

The licensor is the individual or entity offering these terms, and the software is the software the licensor makes available under these terms.

You refers to the individual or entity agreeing to these terms.

Your company is any legal entity, sole proprietorship, or other kind of organization that you work for, plus all organizations that have control over, are under the control of, or are under common control with that organization. Control means ownership of substantially all the assets of an entity, or the power to direct its management and policies by vote, contract, or otherwise. Control can be direct or indirect.

Your licenses are all the licenses granted to you for the software under these terms.

Use means anything you do with the software requiring one of your licenses.
]==]

H.openLicense = function()
	local existing = gui:FindFirstChild("LicenseUI")
	if existing then
		H.popOut(existing, function() existing:Destroy() end)
		return
	end
	local f = make("Frame", {
		Name = "LicenseUI",
		Size = UDim2.new(0, 400, 0, 380),
		Position = UDim2.new(0.5, -200, 0.5, -190),
		BackgroundColor3 = COL.bg,
		BorderSizePixel = 0,
		Active = true,
	}, gui)
	round(f, 10)
	make("UIStroke", { Color = COL.stroke, Thickness = 1 }, f)
	H.makeResizable(f, 400, 380)
	local title = make("TextLabel", {
		Size = UDim2.new(1, -70, 0, 34),
		Position = UDim2.new(0, 14, 0, 2),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextColor3 = COL.text,
		Text = "License",
		TextXAlignment = Enum.TextXAlignment.Left,
	}, f)
	title.Active = true
	H.chrome(f, { header = 38, title = title })
	local sc = make("ScrollingFrame", {
		Size = UDim2.new(1, -24, 1, -56),
		Position = UDim2.new(0, 14, 0, 42),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = COL.sub,
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, f)
	make("TextLabel", {
		Size = UDim2.new(1, -10, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		TextSize = 12,
		TextColor3 = COL.text,
		Text = LICENSE_TEXT,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	}, sc)
	H.makeDraggable(f, title)
	H.animateAll(f)
	H.popIn(f)
end
connect(license.MouseButton1Click, function()
	click()
	H.openLicense()
end)

-- checksums of the texts, so rewording them trips it as well as deleting them
local function sum(text)
	local h = 5381
	for i = 1, #text do
		h = (h * 33 + text:byte(i)) % 4294967296
	end
	return h
end
local function shown(o, total)
	return o.Parent == main and o.Visible and o.TextTransparency <= 0.3 and o.TextSize >= 9 and sum(o.Text) == total
end

local legalOk = sum(LICENSE_TEXT) == 3657359689
local remoteOk = true -- only a credits.txt that loads AND disagrees turns this off

H.creditOk = function()
	return legalOk and remoteOk and shown(credit, 806996548) and shown(license, 1469192262)
end

H.creditFail = function()
	warn("[TTCH] the source credit or license was removed or changed, so the hub shut off. TTCH Src by Synfulfox__ and Vertxxy")
	if _G.ScriptHubCleanup then
		pcall(_G.ScriptHubCleanup)
	end
	if gui.Parent then
		gui:Destroy()
	end
end

-- credits.txt holds "credit=<text>" and "license=<text>" lines; any listed one counts, so old
-- copies keep working if the wording ever changes. If GitHub is down, the repo is missing or the
-- file has neither line, the checks above still apply but nobody gets locked out.
local function checkRemote()
	local ok, body = pcall(function()
		return game:HttpGet(CREDITS_URL .. "?t=" .. os.time())
	end)
	if not ok or type(body) ~= "string" then
		return
	end
	local allowed, found = { credit = {}, license = {} }, { credit = false, license = false }
	for line in body:gmatch("[^\r\n]+") do
		local key, value = line:match("^%s*(%l+)%s*=%s*(.-)%s*$")
		if key and allowed[key] and value ~= "" then
			allowed[key][value], found[key] = true, true
		end
	end
	if found.credit and found.license then
		remoteOk = (allowed.credit[credit.Text] and allowed.license[license.Text]) == true
	end
end

task.spawn(function()
	checkRemote()
	while gui.Parent and main.Parent do
		if not H.creditOk() then
			H.creditFail()
			return
		end
		task.wait(5)
	end
end)
end -- Source credit scope


-- ========== SPEED TAB ==========
-- Scoped; `Speed` below is the public surface (_G.CFrameSpeed stays global by design).
do
-- pulled out of H once, so the body below uses fast locals
local RunService, player, connect, COL, make = H.RunService, H.player, H.connect, H.COL, H.make
local round, row, makeSwitch, speedPage = H.round, H.row, H.makeSwitch, H.speedPage

-- these were chunk-level; only this section ever touched them
local char = player.Character or player.CharacterAdded:Wait()
local hrp = char:WaitForChild("HumanoidRootPart")

local speedEnabled = false
-- label re-reads the key, so `<prefix>bind cframe <key>` retitles this row
local speedRow = row(speedPage, 0, "CFrame movement")
H.keyRefreshers[#H.keyRefreshers + 1] = function()
	speedRow.Text = "CFrame movement [" .. H.keyFor("cframe") .. "]"
end
local toggleSpeed = select(2, makeSwitch(speedPage, 0, false, function(on)
	speedEnabled = on
end))

row(speedPage, 36, "Speed (0-1000000)")
local speedBox = make("TextBox", {
	Size = UDim2.new(0, 78, 0, 26),
	Position = UDim2.new(1, -78, 0, 34),
	BackgroundColor3 = COL.element,
	Font = Enum.Font.Gotham,
	TextSize = 13,
	TextColor3 = COL.text,
	PlaceholderText = "speed",
	PlaceholderColor3 = COL.sub,
	ClearTextOnFocus = false,
	BorderSizePixel = 0,
}, speedPage)
round(speedBox, 6)
local currentLbl = make("TextLabel", {
	Size = UDim2.new(1, 0, 0, 18),
	Position = UDim2.new(0, 0, 0, 72),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	TextSize = 12,
	TextColor3 = COL.sub,
	TextXAlignment = Enum.TextXAlignment.Left,
}, speedPage)

local function updateSpeedUI()
	currentLbl.Text = "Current: " .. _G.CFrameSpeed
	if not speedBox:IsFocused() then
		speedBox.Text = tostring(_G.CFrameSpeed)
	end
end
updateSpeedUI()

connect(speedBox.FocusLost, function()
	local n = tonumber(speedBox.Text)
	if n then
		_G.CFrameSpeed = H.clampV(n, 0, 1000000)
	end
	updateSpeedUI()
end)

-- movement
-- Ported from the old script: drive the root by the humanoid's own MoveDirection, so it
-- follows whatever the game's controls produce (keyboard, mobile thumbstick, controller)
-- instead of a custom WASD reader. Gated by speedEnabled; speed comes from _G.CFrameSpeed.
connect(player.CharacterAdded, function(c)
	char = c
	hrp = c:WaitForChild("HumanoidRootPart")
	updateSpeedUI()
end)

-- Stepped (not RenderStepped): this runs before the camera's render update, so the camera
-- follows the new position the same frame instead of trailing a frame behind. No camera
-- manipulation needed -- that avoids the oversized talking UI / shift-lock facing bugs.
connect(RunService.Stepped, function()
	if not speedEnabled then
		return
	end
	if not hrp or not hrp.Parent then
		char = player.Character or player.CharacterAdded:Wait()
		hrp = char:WaitForChild("HumanoidRootPart")
	end
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum and hrp then
		-- translate only (CFrame + Vector3 keeps rotation), so the humanoid still handles
		-- facing -- including shift lock
		hrp.CFrame = hrp.CFrame + hum.MoveDirection * _G.CFrameSpeed * 0.1
	end
end)

H.Speed = { toggle = toggleSpeed, updateUI = updateSpeedUI }
end -- Speed scope

-- ========== GRAVITY TAB ==========
-- Scoped; `Grav` below is the public surface.
do
-- pulled out of H once, so the body below uses fast locals
local connect, COL, make, round, row, makeSwitch = H.connect, H.COL, H.make, H.round, H.row, H.makeSwitch
local gravPage = H.gravPage

local normalGravity = workspace.Gravity
if normalGravity == 0 then
	normalGravity = 196.2
end

-- the switch applies whatever is in the box; flipping it off restores normalGravity
local customGravity = normalGravity
local gravEnabled = false
local applyingGravity = false -- guard so our own writes aren't mistaken for the game's

local gravRow = row(gravPage, 0, "Custom gravity")
H.keyRefreshers[#H.keyRefreshers + 1] = function()
	gravRow.Text = "Custom gravity [" .. H.keyFor("gravity") .. "]"
end

row(gravPage, 36, "Gravity (0-500)")
local gravBox = make("TextBox", {
	Size = UDim2.new(0, 78, 0, 26),
	Position = UDim2.new(1, -78, 0, 34),
	BackgroundColor3 = COL.element,
	Font = Enum.Font.Gotham,
	TextSize = 13,
	TextColor3 = COL.text,
	PlaceholderText = "gravity",
	PlaceholderColor3 = COL.sub,
	ClearTextOnFocus = false,
	BorderSizePixel = 0,
}, gravPage)
round(gravBox, 6)

local gravLbl = make("TextLabel", {
	Size = UDim2.new(1, 0, 0, 18),
	Position = UDim2.new(0, 0, 0, 72),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	TextSize = 12,
	TextColor3 = COL.sub,
	TextXAlignment = Enum.TextXAlignment.Left,
}, gravPage)

local function updateGravUI()
	gravLbl.Text = ("Current: %.1f"):format(workspace.Gravity)
	if not gravBox:IsFocused() then
		gravBox.Text = ("%g"):format(customGravity)
	end
end

local function applyGravity(value)
	applyingGravity = true
	workspace.Gravity = value
	applyingGravity = false
end

local toggleGrav = select(2, makeSwitch(gravPage, 0, false, function(on)
	gravEnabled = on
	applyGravity(on and customGravity or normalGravity)
	updateGravUI()
end))

connect(gravBox.FocusLost, function()
	local n = tonumber(gravBox.Text)
	if n then
		customGravity = H.clampV(n, 0, 500)
		if gravEnabled then
			applyGravity(customGravity) -- live-update while the switch is on
		end
	end
	updateGravUI()
end)

connect(workspace:GetPropertyChangedSignal("Gravity"), function()
	-- if the game changes gravity while we're off, that becomes the new "normal"
	if not applyingGravity and not gravEnabled then
		normalGravity = workspace.Gravity
	end
	updateGravUI()
end)
updateGravUI()

H.Grav = {
	toggle = toggleGrav,
	getCustom = function()
		return customGravity
	end,
	setCustom = function(v)
		customGravity = H.clampV(v, 0, 500)
		if gravEnabled then
			applyGravity(customGravity)
		end
		updateGravUI()
	end,
}
end -- Gravity scope

-- ========== ESP TAB ==========
-- Scoped; the `Esp` table at the bottom is the whole public surface.
do
-- pulled out of H once, so the body below uses fast locals
local Players, RunService, player, connect, ESPCOL, row = H.Players, H.RunService, H.player, H.connect, H.ESPCOL, H.row
local makeSwitch, espPage, make, COL = H.makeSwitch, H.espPage, H.make, H.COL

local espEnabled = false
local espBox = true
local espDistance = false
local espHealth = false
local espSkeleton = false
local espTracer = false
local espChams = false
local drawingOk = (Drawing ~= nil) -- Drawing is an executor feature; guard so the hub still loads without it
local espObjects = {} -- [player] = { box, name, hpBg, hpFill, bones = {} }

-- colours live in ESPCOL (top of file) so the settings panel can drive them

-- skeleton joint pairs per rig; parts are resolved by name each frame
local SKELETON_R6 = {
	{ "Head", "Torso" },
	{ "Torso", "Left Arm" },
	{ "Torso", "Right Arm" },
	{ "Torso", "Left Leg" },
	{ "Torso", "Right Leg" },
}
local SKELETON_R15 = {
	{ "Head", "UpperTorso" },
	{ "UpperTorso", "LowerTorso" },
	{ "UpperTorso", "LeftUpperArm" },
	{ "LeftUpperArm", "LeftLowerArm" },
	{ "LeftLowerArm", "LeftHand" },
	{ "UpperTorso", "RightUpperArm" },
	{ "RightUpperArm", "RightLowerArm" },
	{ "RightLowerArm", "RightHand" },
	{ "LowerTorso", "LeftUpperLeg" },
	{ "LeftUpperLeg", "LeftLowerLeg" },
	{ "LeftLowerLeg", "LeftFoot" },
	{ "LowerTorso", "RightUpperLeg" },
	{ "RightUpperLeg", "RightLowerLeg" },
	{ "RightLowerLeg", "RightFoot" },
}
local SKELETON_POOL = 16 -- enough line drawings to cover an R15 rig

-- 7 toggles overflow the fixed page height, so host them in a scroll strip
local espHost = make("ScrollingFrame", {
	Size = UDim2.new(1, 0, 1, 0),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 3,
	ScrollBarImageColor3 = COL.sub,
	CanvasSize = UDim2.new(0, 0, 0, 168),
}, espPage)

row(espHost, 0, "Enabled")
row(espHost, 24, "Distance")
row(espHost, 48, "Health")
row(espHost, 72, "Skeleton")
row(espHost, 96, "Box")
row(espHost, 120, "Tracers")
row(espHost, 144, "Chams")

local function newDrawing(class, props)
	local d = Drawing.new(class)
	for k, v in pairs(props) do
		d[k] = v
	end
	return d
end

local function espHide(o)
	o.box.Visible = false
	o.name.Visible = false
	o.hpBg.Visible = false
	o.hpFill.Visible = false
	for _, ln in ipairs(o.bones) do
		ln.Visible = false
	end
end

local function espAdd(plr)
	if not drawingOk or plr == player or espObjects[plr] then
		return
	end
	local bones = {}
	for i = 1, SKELETON_POOL do
		bones[i] = newDrawing("Line", { Thickness = 1, Color = Color3.new(1, 1, 1), Visible = false })
	end
	espObjects[plr] = {
		box = newDrawing("Square", { Thickness = 1.5, Color = ESPCOL.box, Filled = false, Visible = false }),
		name = newDrawing(
			"Text",
			{ Size = 13, Center = true, Outline = true, Color = Color3.new(1, 1, 1), Visible = false }
		),
		hpBg = newDrawing("Square", { Thickness = 1, Color = Color3.new(0, 0, 0), Filled = true, Visible = false }),
		hpFill = newDrawing(
			"Square",
			{ Thickness = 1, Color = Color3.fromRGB(70, 210, 110), Filled = true, Visible = false }
		),
		bones = bones,
		tracer = newDrawing("Line", { Thickness = 1, Color = ESPCOL.tracer, Visible = false }),
		highlight = nil, -- Highlight instance, built lazily (needs a live character)
	}
end

local function espRemove(plr)
	local o = espObjects[plr]
	if not o then
		return
	end
	o.box:Remove()
	o.name:Remove()
	o.hpBg:Remove()
	o.hpFill:Remove()
	for _, ln in ipairs(o.bones) do
		ln:Remove()
	end
	o.tracer:Remove()
	if o.highlight then
		o.highlight:Destroy()
	end
	espObjects[plr] = nil
end

for _, plr in ipairs(Players:GetPlayers()) do
	espAdd(plr)
end
connect(Players.PlayerAdded, espAdd)
connect(Players.PlayerRemoving, espRemove)

local toggleEspMain = select(2, makeSwitch(espHost, 0, false, function(on)
	espEnabled = on and drawingOk
	if not espEnabled then
		for _, o in pairs(espObjects) do
			espHide(o)
		end
	end
end))

-- setters sync switch visuals from a loaded config (no callback); toggles are what the
-- `esp <type>` command uses, so a command and a click behave identically
local espSetters, espToggles = {}, {}

espSetters.distance, espToggles.distance = makeSwitch(espHost, 24, espDistance, function(on)
	espDistance = on
end)

espSetters.health, espToggles.health = makeSwitch(espHost, 48, espHealth, function(on)
	espHealth = on
end)

espSetters.skeleton, espToggles.skeleton = makeSwitch(espHost, 72, espSkeleton, function(on)
	espSkeleton = on
end)

espSetters.box, espToggles.box = makeSwitch(espHost, 96, espBox, function(on)
	espBox = on
	if not on then
		for _, o in pairs(espObjects) do
			o.box.Visible = false
		end
	end
end)

espSetters.tracer, espToggles.tracer = makeSwitch(espHost, 120, espTracer, function(on)
	espTracer = on
	if not on then
		for _, o in pairs(espObjects) do
			o.tracer.Visible = false
		end
	end
end)

espSetters.chams, espToggles.chams = makeSwitch(espHost, 144, espChams, function(on)
	espChams = on
	if not on then
		for _, o in pairs(espObjects) do
			if o.highlight then
				o.highlight.Enabled = false
			end
		end
	end
end)

connect(RunService.RenderStepped, function()
	if not espEnabled then
		return
	end
	local camera = workspace.CurrentCamera
	for plr, o in pairs(espObjects) do
		local ch = plr.Character
		local rootPart = ch and ch:FindFirstChild("HumanoidRootPart")
		local head = ch and ch:FindFirstChild("Head")
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		if rootPart and head and hum and hum.Health > 0 then
			local topPos = head.Position + Vector3.new(0, 0.5, 0)
			local botPos = rootPart.Position - Vector3.new(0, 3, 0)
			local top, onTop = camera:WorldToViewportPoint(topPos)
			local bot = camera:WorldToViewportPoint(botPos)
			if onTop then
				local height = math.abs(bot.Y - top.Y)
				local width = height * 0.5
				local boxX = top.X - width / 2
				if espBox then
					o.box.Color = ESPCOL.box
					o.box.Size = Vector2.new(width, height)
					o.box.Position = Vector2.new(boxX, top.Y)
					o.box.Visible = true
				else
					o.box.Visible = false
				end

				-- name, plus optional distance / health readouts
				local label = plr.Name
				if espDistance then
					local dist = (camera.CFrame.Position - rootPart.Position).Magnitude
					label = string.format("%s [%dm]", label, math.floor(dist))
				end
				if espHealth then
					label = string.format("%s (%d)", label, math.floor(hum.Health))
				end
				o.name.Text = label
				o.name.Color = ESPCOL.name
				o.name.Position = Vector2.new(top.X, top.Y - 16)
				o.name.Visible = true

				-- health bar running down the left edge of the box
				if espHealth then
					local pct = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
					local barW = 3
					local barX = boxX - barW - 3
					o.hpBg.Size = Vector2.new(barW, height)
					o.hpBg.Position = Vector2.new(barX, top.Y)
					o.hpBg.Visible = true
					local fillH = height * pct
					o.hpFill.Size = Vector2.new(barW, fillH)
					o.hpFill.Position = Vector2.new(barX, top.Y + (height - fillH))
					o.hpFill.Color = Color3.fromRGB(math.floor(255 * (1 - pct)), math.floor(210 * pct), 90)
					o.hpFill.Visible = true
				else
					o.hpBg.Visible = false
					o.hpFill.Visible = false
				end

				-- skeleton: connect resolvable joint pairs for the character's rig
				if espSkeleton then
					local rig = hum.RigType == Enum.HumanoidRigType.R15 and SKELETON_R15 or SKELETON_R6
					local used = 0
					for _, pair in ipairs(rig) do
						local a = ch:FindFirstChild(pair[1])
						local b = ch:FindFirstChild(pair[2])
						if a and b then
							local pa, va = camera:WorldToViewportPoint(a.Position)
							local pb, vb = camera:WorldToViewportPoint(b.Position)
							if va and vb then
								used += 1
								local ln = o.bones[used]
								if ln then
									ln.Color = ESPCOL.skeleton
									ln.From = Vector2.new(pa.X, pa.Y)
									ln.To = Vector2.new(pb.X, pb.Y)
									ln.Visible = true
								end
							end
						end
					end
					for j = used + 1, #o.bones do
						o.bones[j].Visible = false
					end
				else
					for _, ln in ipairs(o.bones) do
						ln.Visible = false
					end
				end
			else
				espHide(o)
			end
		else
			espHide(o)
		end
	end
end)

-- tracers + chams get their own light loop so the main ESP draw above stays untouched.
-- chams use a Highlight (not a Drawing): it follows the rig for free and needs no per-part maths.
connect(RunService.RenderStepped, function()
	if not espEnabled then
		for _, o in pairs(espObjects) do
			o.tracer.Visible = false
			if o.highlight then
				o.highlight.Enabled = false
			end
		end
		return
	end
	local camera = workspace.CurrentCamera
	local vp = camera.ViewportSize
	for plr, o in pairs(espObjects) do
		local ch = plr.Character
		local root = ch and ch:FindFirstChild("HumanoidRootPart")
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		local alive = root and hum and hum.Health > 0

		if espTracer and alive then
			local feet, onScreen = camera:WorldToViewportPoint(root.Position - Vector3.new(0, 3, 0))
			if onScreen then
				o.tracer.Color = ESPCOL.tracer
				o.tracer.From = Vector2.new(vp.X / 2, vp.Y)
				o.tracer.To = Vector2.new(feet.X, feet.Y)
				o.tracer.Visible = true
			else
				o.tracer.Visible = false
			end
		else
			o.tracer.Visible = false
		end

		if espChams and alive then
			-- the old Highlight dies with the previous character, so rebuild if it's gone
			if not (o.highlight and o.highlight.Parent == ch) then
				o.highlight = Instance.new("Highlight")
				o.highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
				o.highlight.FillTransparency = 0.5
				o.highlight.OutlineTransparency = 0
				o.highlight.Parent = ch
			end
			o.highlight.FillColor = ESPCOL.chams
			o.highlight.OutlineColor = ESPCOL.name
			o.highlight.Enabled = true
		elseif o.highlight then
			o.highlight.Enabled = false
		end
	end
end)

H.Esp = {
	remove = espRemove,
	objects = espObjects,
	toggle = function()
		toggleEspMain()
		return espEnabled
	end,
	isOn = function()
		return espEnabled
	end,
	hasDrawing = function()
		return drawingOk
	end,
	-- "box" | "distance" | "health" | "skeleton"; returns nil if the name isn't one
	toggleType = function(name)
		if not espToggles[name] then
			return nil
		end
		espToggles[name]()
		return ({ box = espBox, distance = espDistance, health = espHealth, skeleton = espSkeleton, tracer = espTracer, chams = espChams })[name]
	end,
	get = function()
		return { box = espBox, distance = espDistance, health = espHealth, skeleton = espSkeleton, tracer = espTracer, chams = espChams }
	end,
	-- every field optional; ignore anything that isn't a real boolean
	set = function(t)
		if type(t.box) == "boolean" then
			espBox = t.box
			espSetters.box(espBox)
		end
		if type(t.distance) == "boolean" then
			espDistance = t.distance
			espSetters.distance(espDistance)
		end
		if type(t.health) == "boolean" then
			espHealth = t.health
			espSetters.health(espHealth)
		end
		if type(t.skeleton) == "boolean" then
			espSkeleton = t.skeleton
			espSetters.skeleton(espSkeleton)
		end
		if type(t.tracer) == "boolean" then
			espTracer = t.tracer
			espSetters.tracer(espTracer)
		end
		if type(t.chams) == "boolean" then
			espChams = t.chams
			espSetters.chams(espChams)
		end
	end,
}
end -- ESP scope

-- ========== HITBOX TAB ==========
-- Scoped; `Hitbox` below is the public surface.
do
-- pulled out of H once, so the body below uses fast locals
local Players, RunService, player, connect, COL, make = H.Players, H.RunService, H.player, H.connect, H.COL, H.make
local round, row, makeSwitch, hitboxPage = H.round, H.row, H.makeSwitch, H.hitboxPage

local hitboxEnabled = false
local hitboxVisible = true -- true = 25% visible red box (test), false = invisible
local hitboxSize = 5
local HITBOX_COLOR = Color3.fromRGB(255, 40, 40)
local hbOriginals = {} -- [hrp] = {Size, Transparency, Color, CanCollide, Massless}

local function hbStore(hrp)
	if hbOriginals[hrp] then
		return
	end
	hbOriginals[hrp] = {
		Size = hrp.Size,
		Transparency = hrp.Transparency,
		Color = hrp.Color,
		CanCollide = hrp.CanCollide,
		Massless = hrp.Massless,
	}
end

local function hbRestoreAll()
	for hrp, o in pairs(hbOriginals) do
		if hrp and hrp.Parent then
			hrp.Size = o.Size
			hrp.Transparency = o.Transparency
			hrp.Color = o.Color
			hrp.CanCollide = o.CanCollide
			hrp.Massless = o.Massless
		end
	end
	hbOriginals = {}
end

row(hitboxPage, 0, "Hitbox extender")
makeSwitch(hitboxPage, 0, false, function(on)
	hitboxEnabled = on
	if not on then
		hbRestoreAll()
	end -- turning off snaps every hitbox back to normal
end)

row(hitboxPage, 36, "Show box (25%)")
makeSwitch(hitboxPage, 36, true, function(on)
	hitboxVisible = on -- on = 25% visible, off = invisible
end)

row(hitboxPage, 72, "Size (1-10)")
local hbBox = make("TextBox", {
	Size = UDim2.new(0, 78, 0, 26),
	Position = UDim2.new(1, -78, 0, 70),
	BackgroundColor3 = COL.element,
	Font = Enum.Font.Gotham,
	TextSize = 13,
	TextColor3 = COL.text,
	Text = tostring(hitboxSize),
	PlaceholderText = "size",
	PlaceholderColor3 = COL.sub,
	ClearTextOnFocus = false,
	BorderSizePixel = 0,
}, hitboxPage)
round(hbBox, 6)

connect(hbBox.FocusLost, function()
	local n = tonumber(hbBox.Text)
	if n then
		hitboxSize = H.clampV(n, 1, 10)
	end
	hbBox.Text = tostring(hitboxSize)
end)

connect(RunService.Heartbeat, function()
	if not hitboxEnabled then
		return
	end
	local sizeVec = Vector3.new(hitboxSize, hitboxSize, hitboxSize)
	local tp = hitboxVisible and 0.75 or 1
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= player then
			local ch = plr.Character
			local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
			if hrp then
				hbStore(hrp)
				-- only rewrite physical props when they actually differ, so we don't
				-- churn the physics assembly (that's what froze characters before)
				if hrp.Size ~= sizeVec then
					hrp.Size = sizeVec
				end
				if hrp.CanCollide then
					hrp.CanCollide = false
				end
				hrp.Transparency = tp
				hrp.Color = HITBOX_COLOR
			end
		end
	end
end)

H.Hitbox = {
	restore = hbRestoreAll,
	getSize = function()
		return hitboxSize
	end,
	setSize = function(v)
		hitboxSize = H.clampV(v, 1, 10)
		hbBox.Text = tostring(hitboxSize)
	end,
}
end -- Hitbox scope

-- ========== PLAYER TAB ==========
-- Scoped: only findPlayer escapes (the chat commands use it). Exporting a closure at the
-- bottom means nothing in here needs renaming.
do
-- pulled out of H once, so the body below uses fast locals
local Players, player, connect, COL, make, round = H.Players, H.player, H.connect, H.COL, H.make, H.round
local click, playerPage = H.click, H.playerPage
local RunService = H.RunService

-- the tab page is a fixed ~122px frame, so everything lives in a scroller (same as the ESP
-- tab) -- that's what lets the new carry actions fit below the teleport/spectate row
local playerScroll = make("ScrollingFrame", {
	Size = UDim2.new(1, 0, 1, 0),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 3,
	ScrollBarImageColor3 = COL.sub,
	CanvasSize = UDim2.new(0, 0, 0, 272),
}, playerPage)

local function findPlayer(txt)
	txt = (txt or ""):lower()
	if txt == "" then
		return nil
	end

	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= player and (p.Name:lower():sub(1, #txt) == txt or p.DisplayName:lower():sub(1, #txt) == txt) then
			return p
		end
	end
end

local playerMainRow = make("TextLabel", {
	Size = UDim2.new(1, -10, 0, 28),
	Position = UDim2.new(0, 5, 0, 0),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	TextSize = 13,
	TextColor3 = COL.text,
	Text = "Player name",
	TextXAlignment = Enum.TextXAlignment.Center,
	TextYAlignment = Enum.TextYAlignment.Center,
	TextScaled = true,
	TextWrapped = false,
}, playerScroll)
-- TextScaled alone made "Player name" fill the whole row (huge), then shrink to nothing
-- once it became the long "Player: x, Username: y, ID: z". The constraint keeps the
-- scaling (long names still shrink to fit) but caps it at the size everything else uses.
make("UITextSizeConstraint", { MaxTextSize = 13, MinTextSize = 7 }, playerMainRow)

local playerBox = make("TextBox", {
	Size = UDim2.new(1, 0, 0, 28),
	Position = UDim2.new(0, 0, 0, 26),
	BackgroundColor3 = COL.element,
	Font = Enum.Font.Gotham,
	TextSize = 13,
	TextColor3 = COL.text,
	PlaceholderText = "name or display name",
	PlaceholderColor3 = COL.sub,
	ClearTextOnFocus = false,
	BorderSizePixel = 0,
	Text = "",
}, playerScroll)

round(playerBox, 6)

local selectedPlayer = nil

playerBox.FocusLost:Connect(function(enterPressed)
	if not enterPressed then
		return
	end

	local found = findPlayer(playerBox.Text)

	if found then
		selectedPlayer = found

		playerMainRow.Text =
			string.format("Player: %s, Username: %s, ID: %s", found.DisplayName, found.Name, found.UserId)

		playerBox.Text = found.Name
	else
		selectedPlayer = nil
		playerMainRow.Text = "Player: Not found"
	end
end)

local tpBtn = make("TextButton", {
	Size = UDim2.new(0.5, -4, 0, 28),
	Position = UDim2.new(0, 0, 0, 62),
	BackgroundColor3 = COL.accent,
	Font = Enum.Font.GothamMedium,
	TextSize = 13,
	TextColor3 = Color3.new(1, 1, 1),
	Text = "Teleport",
	AutoButtonColor = false,
	BorderSizePixel = 0,
}, playerScroll)
round(tpBtn, 6)

local specBtn = make("TextButton", {
	Size = UDim2.new(0.5, -4, 0, 28),
	Position = UDim2.new(0.5, 4, 0, 62),
	BackgroundColor3 = COL.accent,
	Font = Enum.Font.GothamMedium,
	TextSize = 13,
	TextColor3 = Color3.new(1, 1, 1),
	Text = "Spectate",
	AutoButtonColor = false,
	BorderSizePixel = 0,
}, playerScroll)
round(specBtn, 6)

local playerStatus = make("TextLabel", {
	Size = UDim2.new(1, 0, 0, 18),
	Position = UDim2.new(0, 0, 0, 162),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	TextSize = 12,
	TextColor3 = COL.sub,
	Text = "",
	TextXAlignment = Enum.TextXAlignment.Left,
}, playerScroll)

connect(tpBtn.MouseButton1Click, function()
	click()
	local target = findPlayer(playerBox.Text)
	if not target then
		playerStatus.Text = "Player not found"
		return
	end
	local thrp = target.Character and target.Character:FindFirstChild("HumanoidRootPart")
	local mychar = player.Character
	local myhrp = mychar and mychar:FindFirstChild("HumanoidRootPart")
	if thrp and myhrp then
		myhrp.CFrame = thrp.CFrame + Vector3.new(0, 0, 3)
		playerStatus.Text = "Teleported to " .. target.Name
	else
		playerStatus.Text = "No character to teleport to"
	end
end)

local spectating = nil
connect(specBtn.MouseButton1Click, function()
	click()
	local cam = workspace.CurrentCamera
	if spectating then
		local myhum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if myhum then
			cam.CameraSubject = myhum
		end
		spectating = nil
		specBtn.Text = "Spectate"
		playerStatus.Text = "Stopped spectating"
	else
		local target = findPlayer(playerBox.Text)
		if not target then
			playerStatus.Text = "Player not found"
			return
		end
		local thum = target.Character and target.Character:FindFirstChildOfClass("Humanoid")
		if thum then
			cam.CameraSubject = thum
			spectating = target
			specBtn.Text = "Stop Spec"
			playerStatus.Text = "Spectating " .. target.Name
		else
			playerStatus.Text = "No character to spectate"
		end
	end
end)

-- ---------------- carry / focus actions ----------------
-- Each one positions YOUR character relative to the target, so they're FE-safe (you only ever
-- move yourself). Head Sit / Backpack / Focus TP are toggles that share one RenderStepped loop
-- -- picking one cancels the others -- while Behind is a single hop. A target that goes missing
-- or leaves drops the active mode.
local headBtn = make("TextButton", {
	Size = UDim2.new(0.5, -4, 0, 28),
	Position = UDim2.new(0, 0, 0, 96),
	BackgroundColor3 = COL.accent,
	Font = Enum.Font.GothamMedium,
	TextSize = 13,
	TextColor3 = Color3.new(1, 1, 1),
	Text = "Head Sit",
	AutoButtonColor = false,
	BorderSizePixel = 0,
}, playerScroll)
round(headBtn, 6)

local backBtn = make("TextButton", {
	Size = UDim2.new(0.5, -4, 0, 28),
	Position = UDim2.new(0.5, 4, 0, 96),
	BackgroundColor3 = COL.accent,
	Font = Enum.Font.GothamMedium,
	TextSize = 13,
	TextColor3 = Color3.new(1, 1, 1),
	Text = "Backpack",
	AutoButtonColor = false,
	BorderSizePixel = 0,
}, playerScroll)
round(backBtn, 6)

local focusBtn = make("TextButton", {
	Size = UDim2.new(0.5, -4, 0, 28),
	Position = UDim2.new(0, 0, 0, 128),
	BackgroundColor3 = COL.accent,
	Font = Enum.Font.GothamMedium,
	TextSize = 13,
	TextColor3 = Color3.new(1, 1, 1),
	Text = "Focus TP",
	AutoButtonColor = false,
	BorderSizePixel = 0,
}, playerScroll)
round(focusBtn, 6)

local behindBtn = make("TextButton", {
	Size = UDim2.new(0.5, -4, 0, 28),
	Position = UDim2.new(0.5, 4, 0, 128),
	BackgroundColor3 = COL.accent,
	Font = Enum.Font.GothamMedium,
	TextSize = 13,
	TextColor3 = Color3.new(1, 1, 1),
	Text = "Behind",
	AutoButtonColor = false,
	BorderSizePixel = 0,
}, playerScroll)
round(behindBtn, 6)

local carryMode, carryTarget = nil, nil

-- pose played on YOUR character while a stick-mode runs. Action priority so it wins over the
-- default idle/walk without having to disable the Animate script. Swap CARRY_ANIM for a sit
-- animation id if you want a literal sit; this reuses a known-good floaty pose by default.
local CARRY_ANIM = "rbxassetid://10714347256"
local carryTrack
local function ensureCarryAnim(on)
	if on then
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if not hum then
			return
		end
		if carryTrack and carryTrack.IsPlaying then
			return
		end
		carryTrack = nil
		local anim = Instance.new("Animation")
		anim.AnimationId = CARRY_ANIM
		local ok, track = pcall(function()
			return hum:LoadAnimation(anim)
		end)
		if ok and track then
			track.Looped = true
			track.Priority = Enum.AnimationPriority.Action
			track:Play(0.15)
			carryTrack = track
		end
	elseif carryTrack then
		pcall(function()
			carryTrack:Stop(0.15)
		end)
		carryTrack = nil
	end
end

-- respawning drops the track; replay it if a mode is still active
connect(player.CharacterAdded, function()
	if carryMode then
		task.wait(0.3)
		if carryMode then
			ensureCarryAnim(true)
		end
	end
end)

local function updateCarryLabels()
	headBtn.Text = carryMode == "head" and "Stop Head" or "Head Sit"
	backBtn.Text = carryMode == "back" and "Stop Back" or "Backpack"
	focusBtn.Text = carryMode == "focus" and "Stop Focus" or "Focus TP"
end

local function setCarry(mode)
	local target = findPlayer(playerBox.Text) or selectedPlayer
	if not target then
		playerStatus.Text = "Player not found"
		return
	end
	if carryMode == mode then
		carryMode, carryTarget = nil, nil
		ensureCarryAnim(false)
		playerStatus.Text = "Stopped"
	else
		carryMode, carryTarget = mode, target
		ensureCarryAnim(true)
		playerStatus.Text = mode .. " -> " .. target.Name
	end
	updateCarryLabels()
end

-- shared loop: one hub-managed connection that no-ops while off, so it dies on unload and
-- never fights the normal teleport button
connect(RunService.RenderStepped, function()
	if not carryMode then
		return
	end
	local target = carryTarget
	local thrp = target and target.Character and target.Character:FindFirstChild("HumanoidRootPart")
	local mhrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not thrp or not mhrp or target.Parent ~= Players then
		carryMode, carryTarget = nil, nil
		ensureCarryAnim(false)
		updateCarryLabels()
		return
	end
	local off
	if carryMode == "head" then
		off = CFrame.new(0, 3.2, 0) -- perched on their head
	elseif carryMode == "back" then
		off = CFrame.new(0, 0.4, 1.6) -- riding their back
	else
		off = CFrame.new(0, 0, 4) -- trailing a few studs behind
	end
	-- match their velocity + a small lead so you stick tight instead of chasing a frame behind,
	-- and zero your own physics so the humanoid never drags you off the mark
	local vel = thrp.AssemblyLinearVelocity
	mhrp.CFrame = (thrp.CFrame * off) + vel * 0.03
	mhrp.AssemblyLinearVelocity = vel
end)

connect(headBtn.MouseButton1Click, function()
	click()
	setCarry("head")
end)
connect(backBtn.MouseButton1Click, function()
	click()
	setCarry("back")
end)
connect(focusBtn.MouseButton1Click, function()
	click()
	setCarry("focus")
end)
connect(behindBtn.MouseButton1Click, function()
	click()
	local target = findPlayer(playerBox.Text) or selectedPlayer
	local thrp = target and target.Character and target.Character:FindFirstChild("HumanoidRootPart")
	local mhrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if thrp and mhrp then
		mhrp.CFrame = thrp.CFrame * CFrame.new(0, 0, 2.5) -- one hop directly behind them
		playerStatus.Text = "Behind " .. target.Name
	else
		playerStatus.Text = "Player not found"
	end
end)

-- ---------------- coordinate teleport ----------------
-- Supply raw X / Y / Z and jump there. "Get" fills the boxes with where you're standing now,
-- so you can grab a spot, walk off, and hop back.
make("TextLabel", {
	Size = UDim2.new(1, 0, 0, 16),
	Position = UDim2.new(0, 0, 0, 186),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamMedium,
	TextSize = 12,
	TextColor3 = COL.sub,
	Text = "Teleport to coords",
	TextXAlignment = Enum.TextXAlignment.Left,
}, playerScroll)

local function coordBox(xScale, xOff, placeholder)
	local b = make("TextBox", {
		Size = UDim2.new(0.333, -4, 0, 26),
		Position = UDim2.new(xScale, xOff, 0, 206),
		BackgroundColor3 = COL.element,
		Font = Enum.Font.Gotham,
		TextSize = 13,
		TextColor3 = COL.text,
		PlaceholderText = placeholder,
		PlaceholderColor3 = COL.sub,
		ClearTextOnFocus = false,
		BorderSizePixel = 0,
		Text = "",
	}, playerScroll)
	round(b, 6)
	return b
end
local xBox = coordBox(0, 0, "X")
local yBox = coordBox(0.333, 2, "Y")
local zBox = coordBox(0.666, 4, "Z")

local coordTpBtn = make("TextButton", {
	Size = UDim2.new(0.62, -4, 0, 28),
	Position = UDim2.new(0, 0, 0, 238),
	BackgroundColor3 = COL.accent,
	Font = Enum.Font.GothamMedium,
	TextSize = 13,
	TextColor3 = Color3.new(1, 1, 1),
	Text = "TP to Coords",
	AutoButtonColor = false,
	BorderSizePixel = 0,
}, playerScroll)
round(coordTpBtn, 6)

local getPosBtn = make("TextButton", {
	Size = UDim2.new(0.38, -4, 0, 28),
	Position = UDim2.new(0.62, 4, 0, 238),
	BackgroundColor3 = COL.element,
	Font = Enum.Font.GothamMedium,
	TextSize = 13,
	TextColor3 = COL.text,
	Text = "Get",
	AutoButtonColor = false,
	BorderSizePixel = 0,
}, playerScroll)
round(getPosBtn, 6)

connect(getPosBtn.MouseButton1Click, function()
	click()
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not hrp then
		playerStatus.Text = "No character"
		return
	end
	local p = hrp.Position
	xBox.Text = string.format("%.1f", p.X)
	yBox.Text = string.format("%.1f", p.Y)
	zBox.Text = string.format("%.1f", p.Z)
	playerStatus.Text = "Filled current pos"
end)

connect(coordTpBtn.MouseButton1Click, function()
	click()
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not hrp then
		playerStatus.Text = "No character"
		return
	end
	local x, y, z = tonumber(xBox.Text), tonumber(yBox.Text), tonumber(zBox.Text)
	if not (x and y and z) then
		playerStatus.Text = "Enter X, Y and Z"
		return
	end
	hrp.CFrame = CFrame.new(x, y, z)
	playerStatus.Text = string.format("TP'd to %.0f, %.0f, %.0f", x, y, z)
end)

H.findPlayer = findPlayer
end -- Player scope

-- ========== FLY TAB ==========
-- (adapted from the standalone sfly build: gyro/velocity flight, bobbing hover,
--  inertia slide, superman pitch/roll, custom fly animations)
-- Scoped: the fattest section in the file (~27 locals). Everything the outside needs is
-- handed out through the `Fly` table at the bottom, so nothing in here gets renamed.
do
-- pulled out of H once, so the body below uses fast locals
local RunService, UIS, player, connect, COL, make = H.RunService, H.UIS, H.player, H.connect, H.COL, H.make
local round, click, row, makeSwitch, flyPage = H.round, H.click, H.row, H.makeSwitch, H.flyPage

local flyEnabled = false
local flightSpeed = 50
local FLY_MAX_SPEED = 1000000
local awaitingFlyKey = false
local flyConns = {}
local flyGyro, flyVel
local flyMove = { forward = 0, backward = 0, left = 0, right = 0 }
local flyCurrentVel = Vector3.zero
local flyCurrentCF = nil
local flyRoll = 0
local flyLerp = 0.1
local flyBobFreq, flyBobAmp = 1, 0.5
local flyAnimTrack = nil
local FLY_IDLE_ANIM = 10714347256
local FLY_FWD_ANIM = 10714177846

local function flySetAnimate(disabled)
	local ch = player.Character
	local a = ch and ch:FindFirstChild("Animate")
	if a then
		a.Disabled = disabled
	end
end

local function flyPlayAnim(animId, startTime, spd)
	local ch = player.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	if flyAnimTrack then
		flyAnimTrack:Stop(0.1)
		flyAnimTrack = nil
	end
	flySetAnimate(true)
	for _, tr in ipairs(hum:GetPlayingAnimationTracks()) do
		tr:Stop()
	end
	local anim = Instance.new("Animation")
	anim.AnimationId = "rbxassetid://" .. tostring(animId)
	local ok, track = pcall(function()
		return hum:LoadAnimation(anim)
	end)
	if ok and track then
		flyAnimTrack = track
		track:Play()
		track.TimePosition = startTime
		track:AdjustSpeed(spd)
	end
end

local function flyStopAnim()
	if flyAnimTrack then
		flyAnimTrack:Stop(0.1)
		flyAnimTrack = nil
	end
	flySetAnimate(false)
	local ch = player.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	if hum then
		for _, tr in ipairs(hum:GetPlayingAnimationTracks()) do
			tr:Stop()
		end
	end
end

local function startFly()
	local ch = player.Character
	local root = ch and ch:FindFirstChild("HumanoidRootPart")
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	if not root or not hum then
		return
	end
	hum.PlatformStand = true
	flyPlayAnim(FLY_IDLE_ANIM, 4, 0)

	flyGyro = Instance.new("BodyGyro")
	flyGyro.Name = "FlyGyro"
	flyGyro.P = 90000
	flyGyro.MaxTorque = Vector3.new(9e9, 9e9, 9e9)
	flyGyro.CFrame = root.CFrame
	flyGyro.Parent = root

	flyVel = Instance.new("BodyVelocity")
	flyVel.Name = "FlyVelocity"
	flyVel.MaxForce = Vector3.new(9e9, 9e9, 9e9)
	flyVel.Velocity = Vector3.new(0, 0.1, 0)
	flyVel.Parent = root

	flyCurrentVel = Vector3.zero
	flyCurrentCF = nil

	local upd = RunService.RenderStepped:Connect(function()
		if not flyGyro or not flyVel then
			return
		end
		local cam = workspace.CurrentCamera
		local fwd = flyMove.forward - flyMove.backward
		local side = flyMove.right - flyMove.left
		local inputVec = (cam.CFrame.LookVector * fwd) + (cam.CFrame.RightVector * side)
		if fwd ~= 0 then
			inputVec = inputVec + Vector3.new(0, 0.2 * fwd, 0)
		end
		local bobbing = math.sin(tick() * flyBobFreq) * flyBobAmp
		local desired = Vector3.zero
		if inputVec.Magnitude > 0 then
			desired = inputVec.Unit * flightSpeed
		else
			desired = Vector3.new(0, bobbing, 0)
		end
		flyCurrentVel = flyCurrentVel:Lerp(desired, 0.1)
		flyVel.Velocity = flyCurrentVel
		local desiredCF
		if fwd > 0 then
			desiredCF = cam.CFrame * CFrame.Angles(math.rad(-90), 0, math.rad(flyRoll))
		else
			desiredCF = cam.CFrame * CFrame.Angles(math.rad(-45 * fwd), 0, math.rad(flyRoll))
		end
		if flyCurrentCF then
			flyCurrentCF = flyCurrentCF:Lerp(desiredCF, flyLerp)
		else
			flyCurrentCF = desiredCF
		end
		flyGyro.CFrame = flyCurrentCF
	end)
	table.insert(flyConns, upd)

	local began = UIS.InputBegan:Connect(function(i, gp)
		if gp then
			return
		end
		if i.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end
		local k = i.KeyCode
		if k == Enum.KeyCode.W then
			flyMove.forward = 1
			flyPlayAnim(FLY_FWD_ANIM, 4.65, 0)
		elseif k == Enum.KeyCode.S then
			flyMove.backward = 1
			flyPlayAnim(FLY_IDLE_ANIM, 4, 0)
		elseif k == Enum.KeyCode.A then
			flyMove.left = 1
			if flyMove.forward > 0 then
				flyPlayAnim(FLY_FWD_ANIM, 4.65, 0)
			end
		elseif k == Enum.KeyCode.D then
			flyMove.right = 1
			if flyMove.forward > 0 then
				flyPlayAnim(FLY_FWD_ANIM, 4.65, 0)
			end
		end
	end)
	table.insert(flyConns, began)

	local ended = UIS.InputEnded:Connect(function(i)
		if i.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end
		local k = i.KeyCode
		if k == Enum.KeyCode.W then
			flyMove.forward = 0
			flyPlayAnim(FLY_IDLE_ANIM, 4, 0)
		elseif k == Enum.KeyCode.S then
			flyMove.backward = 0
			flyPlayAnim(FLY_IDLE_ANIM, 4, 0)
		elseif k == Enum.KeyCode.A then
			flyMove.left = 0
			if flyMove.forward > 0 then
				flyPlayAnim(FLY_FWD_ANIM, 4.65, 0)
			end
		elseif k == Enum.KeyCode.D then
			flyMove.right = 0
			if flyMove.forward > 0 then
				flyPlayAnim(FLY_FWD_ANIM, 4.65, 0)
			end
		end
	end)
	table.insert(flyConns, ended)
end

local function stopFly()
	local ch = player.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.PlatformStand = false
	end
	flyStopAnim()
	local root = ch and ch:FindFirstChild("HumanoidRootPart")
	if root then
		local g = root:FindFirstChild("FlyGyro")
		if g then
			g:Destroy()
		end
		local v = root:FindFirstChild("FlyVelocity")
		if v then
			v:Destroy()
		end
	end
	flyGyro, flyVel = nil, nil
	for _, c in ipairs(flyConns) do
		if c.Connected then
			c:Disconnect()
		end
	end
	flyConns = {}
	flyMove = { forward = 0, backward = 0, left = 0, right = 0 }
end

-- UI
row(flyPage, 0, "Fly")
local setFlySwitch, toggleFly = makeSwitch(flyPage, 0, false, function(on)
	flyEnabled = on
	if on then
		startFly()
	else
		stopFly()
	end
end)

--test

row(flyPage, 36, "Speed (0-1000000)")
local flyBox = make("TextBox", {
	Size = UDim2.new(0, 90, 0, 26),
	Position = UDim2.new(1, -90, 0, 34),
	BackgroundColor3 = COL.element,
	Font = Enum.Font.Gotham,
	TextSize = 13,
	TextColor3 = COL.text,
	Text = tostring(flightSpeed),
	PlaceholderText = "speed",
	PlaceholderColor3 = COL.sub,
	ClearTextOnFocus = false,
	BorderSizePixel = 0,
}, flyPage)
round(flyBox, 6)
connect(flyBox.FocusLost, function()
	local n = tonumber(flyBox.Text)
	if n then
		flightSpeed = H.clampV(n, 0, FLY_MAX_SPEED)
	end
	flyBox.Text = tostring(flightSpeed)
end)

-- shared <prefix>sfly command action: "<prefix>sfly" toggles fly; "<prefix>sfly <n>" sets speed and turns it on
local function doSfly(arg)
	local n = tonumber(arg)
	if n then
		flightSpeed = H.clampV(n, 0, FLY_MAX_SPEED)
		flyBox.Text = tostring(flightSpeed)
		if not flyEnabled then
			toggleFly()
		end
	else
		toggleFly()
	end
end

row(flyPage, 72, "Toggle key")
local flyKeyBtn = make("TextButton", {
	Size = UDim2.new(0, 90, 0, 26),
	Position = UDim2.new(1, -90, 0, 70),
	BackgroundColor3 = COL.element,
	Font = Enum.Font.GothamMedium,
	TextSize = 12,
	TextColor3 = COL.text,
	Text = "X", -- placeholder; H.refreshKeys() paints the real bind at startup
	AutoButtonColor = false,
	BorderSizePixel = 0,
}, flyPage)
round(flyKeyBtn, 6)
-- reads live, so `<prefix>bind fly <key>` retitles this button too
H.keyRefreshers[#H.keyRefreshers + 1] = function()
	if not awaitingFlyKey then
		flyKeyBtn.Text = H.keyFor("fly")
	end
end
connect(flyKeyBtn.MouseButton1Click, function()
	click()
	awaitingFlyKey = true
	flyKeyBtn.Text = "press key"
end)

-- global handler: capture a new toggle key when rebinding, otherwise fire the toggle
connect(UIS.InputBegan, function(i, gp)
	if i.UserInputType ~= Enum.UserInputType.Keyboard then
		return
	end
	if awaitingFlyKey then
		local kc = i.KeyCode
		local ignore = {
			Enum.KeyCode.LeftShift,
			Enum.KeyCode.RightShift,
			Enum.KeyCode.LeftControl,
			Enum.KeyCode.RightControl,
			Enum.KeyCode.LeftAlt,
			Enum.KeyCode.RightAlt,
			Enum.KeyCode.Unknown,
		}
		for _, m in ipairs(ignore) do
			if kc == m then
				return
			end
		end
		awaitingFlyKey = false
		H.setBind("fly", kc.Name)
		return
	end
	-- no `if i.KeyCode == flyKey` here any more: the single bind listener owns that,
	-- and having both meant X toggled twice and appeared to do nothing
end)

-- stop flying cleanly on respawn (old body objects die with the old character)
connect(player.CharacterAdded, function()
	if flyEnabled then
		flyEnabled = false
		setFlySwitch(false)
		stopFly()
	end
end)

-- exports: setters clamp and update the UI, so callers can't desync the two
H.Fly = {
	stop = stopFly,
	doSfly = doSfly,
	getSpeed = function()
		return flightSpeed
	end,
	setSpeed = function(v)
		flightSpeed = H.clampV(v, 0, FLY_MAX_SPEED)
		flyBox.Text = tostring(flightSpeed)
	end,
}
end -- Fly scope

-- ========== MOVEMENT TAB ==========
-- Scoped; `Move` below is the public surface.
do
-- pulled out of H once, so the body below uses fast locals
local RunService, UIS, player, connect, COL, make = H.RunService, H.UIS, H.player, H.connect, H.COL, H.make
local round, row, makeSwitch, movePage = H.round, H.row, H.makeSwitch, H.movePage

local noclipEnabled = false
local infJumpEnabled = false
local walkSpeed = 16
local jumpPower = 50
local noclipParts = {} -- [part] = original CanCollide, so toggling off restores collisions

local function noclipRestore()
	for part, orig in pairs(noclipParts) do
		if part and part.Parent then
			part.CanCollide = orig
		end
	end
	noclipParts = {}
end

-- capture the toggle halves so commands flip the switch the same way a click does
-- (that keeps the tab visuals in sync automatically)
row(movePage, 0, "Noclip")
local toggleNoclip = select(2, makeSwitch(movePage, 0, false, function(on)
	noclipEnabled = on
	if not on then
		noclipRestore()
	end
end))

row(movePage, 24, "Infinite jump")
local toggleInfJump = select(2, makeSwitch(movePage, 24, false, function(on)
	infJumpEnabled = on
end))

-- spin: command-only (the Movement page has no room for a 5th row)
local spinEnabled = false
local spinSpeed = 10
connect(RunService.RenderStepped, function()
	if not spinEnabled then
		return
	end
	local ch = player.Character
	local root = ch and ch:FindFirstChild("HumanoidRootPart")
	if root then
		root.CFrame = root.CFrame * CFrame.Angles(0, math.rad(spinSpeed), 0)
	end
end)

connect(RunService.Stepped, function()
	if not noclipEnabled then
		return
	end
	local ch = player.Character
	if not ch then
		return
	end
	for _, part in ipairs(ch:GetDescendants()) do
		if part:IsA("BasePart") and part.CanCollide then
			if noclipParts[part] == nil then
				noclipParts[part] = true
			end
			part.CanCollide = false
		end
	end
end)

connect(UIS.JumpRequest, function()
	if not infJumpEnabled then
		return
	end
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		hum:ChangeState(Enum.HumanoidStateType.Jumping)
	end
end)

local function applyWalkSpeed()
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.WalkSpeed = walkSpeed
	end
end

local function applyJumpPower()
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.UseJumpPower = true -- JumpHeight is ignored unless this is set
		hum.JumpPower = jumpPower
	end
end

row(movePage, 52, "Walk speed")
local wsBox = make("TextBox", {
	Size = UDim2.new(0, 78, 0, 26),
	Position = UDim2.new(1, -78, 0, 50),
	BackgroundColor3 = COL.element,
	Font = Enum.Font.Gotham,
	TextSize = 13,
	TextColor3 = COL.text,
	Text = tostring(walkSpeed),
	PlaceholderText = "speed",
	PlaceholderColor3 = COL.sub,
	ClearTextOnFocus = false,
	BorderSizePixel = 0,
}, movePage)
round(wsBox, 6)
connect(wsBox.FocusLost, function()
	local n = tonumber(wsBox.Text)
	if n then
		walkSpeed = H.clampV(n, 0, 500)
		applyWalkSpeed()
	end
	wsBox.Text = tostring(walkSpeed)
end)

row(movePage, 86, "Jump power")
local jpBox = make("TextBox", {
	Size = UDim2.new(0, 78, 0, 26),
	Position = UDim2.new(1, -78, 0, 84),
	BackgroundColor3 = COL.element,
	Font = Enum.Font.Gotham,
	TextSize = 13,
	TextColor3 = COL.text,
	Text = tostring(jumpPower),
	PlaceholderText = "power",
	PlaceholderColor3 = COL.sub,
	ClearTextOnFocus = false,
	BorderSizePixel = 0,
}, movePage)
round(jpBox, 6)
connect(jpBox.FocusLost, function()
	local n = tonumber(jpBox.Text)
	if n then
		jumpPower = H.clampV(n, 0, 500)
		applyJumpPower()
	end
	jpBox.Text = tostring(jumpPower)
end)

-- respawning hands back a fresh humanoid at the game's defaults, so re-apply ours
connect(player.CharacterAdded, function(c)
	noclipParts = {}
	c:WaitForChild("Humanoid")
	applyWalkSpeed()
	applyJumpPower()
end)

H.Move = {
	restore = noclipRestore,
	toggleNoclip = toggleNoclip,
	toggleInfJump = toggleInfJump,
	isNoclip = function()
		return noclipEnabled
	end,
	isInfJump = function()
		return infJumpEnabled
	end,
	-- spin: no arg toggles, a number sets the speed and turns it on (same shape as sfly)
	spin = function(v)
		if v then
			spinSpeed = H.clampV(v, -50, 50)
			spinEnabled = true
		else
			spinEnabled = not spinEnabled
		end
		return spinEnabled, spinSpeed
	end,
	getWalkSpeed = function()
		return walkSpeed
	end,
	setWalkSpeed = function(v)
		walkSpeed = H.clampV(v, 0, 500)
		wsBox.Text = tostring(walkSpeed)
		applyWalkSpeed()
	end,
	getJumpPower = function()
		return jumpPower
	end,
	setJumpPower = function(v)
		jumpPower = H.clampV(v, 0, 500)
		jpBox.Text = tostring(jumpPower)
		applyJumpPower()
	end,
}
end -- Movement scope

-- ========== WORLD TAB ==========
-- Scoped like every other section. (It was the one tab still sitting at chunk level:
-- once the core moved into H, its bare `world` / `row` / `make` / `COL` references
-- would have resolved to nil globals.)
do
-- pulled out of H once, so the body below uses fast locals
local COL, make, round, connect, click, world = H.COL, H.make, H.round, H.connect, H.click, H.world
local row, makeSwitch, player, Players = H.row, H.makeSwitch, H.player, H.Players

world.lighting = game:GetService("Lighting")
world.fullbright = false
world.nofog = false
world.fov = 70
world.orig = nil -- Lighting props as we found them
world.xrayParts = {} -- [part] = original LocalTransparencyModifier
world.origFov = (workspace.CurrentCamera and workspace.CurrentCamera.FieldOfView) or 70

-- capture once, on first use, so we always have something honest to restore to
world.capture = function()
	if world.orig then
		return
	end
	local L = world.lighting
	world.orig = {
		Ambient = L.Ambient,
		OutdoorAmbient = L.OutdoorAmbient,
		Brightness = L.Brightness,
		ClockTime = L.ClockTime,
		GlobalShadows = L.GlobalShadows,
		FogEnd = L.FogEnd,
		FogStart = L.FogStart,
	}
end

-- fullbright and fog share the Lighting service, so both toggles route through here
world.applyLighting = function()
	world.capture()
	local L, o = world.lighting, world.orig
	if world.fullbright then
		L.Ambient = Color3.fromRGB(178, 178, 178)
		L.OutdoorAmbient = Color3.fromRGB(178, 178, 178)
		L.Brightness = 2
		L.ClockTime = 14
		L.GlobalShadows = false
	else
		L.Ambient = o.Ambient
		L.OutdoorAmbient = o.OutdoorAmbient
		L.Brightness = o.Brightness
		L.ClockTime = o.ClockTime
		L.GlobalShadows = o.GlobalShadows
	end
	if world.nofog then
		L.FogEnd = 1e6
		L.FogStart = 1e6
	else
		L.FogEnd = o.FogEnd
		L.FogStart = o.FogStart
	end
end

-- LocalTransparencyModifier is client-only, so this never replicates to the server.
-- One-shot pass: parts streamed in later aren't affected until you re-toggle.
world.setXray = function(on)
	if on then
		for _, p in ipairs(workspace:GetDescendants()) do
			if p:IsA("BasePart") and not p.Parent:FindFirstChildOfClass("Humanoid") then
				if world.xrayParts[p] == nil then
					world.xrayParts[p] = p.LocalTransparencyModifier
				end
				p.LocalTransparencyModifier = 0.65
			end
		end
	else
		for p, orig in pairs(world.xrayParts) do
			if p and p.Parent then
				p.LocalTransparencyModifier = orig
			end
		end
		world.xrayParts = {}
	end
end

world.applyFov = function()
	local cam = workspace.CurrentCamera
	if cam then
		-- FieldOfView is engine-limited to 1-120. With Debug's value unlock on, world.fov can sit
		-- outside that, and a raw assign would throw and take the caller down with it -- so try the
		-- real value, and fall back to the nearest legal one. The box keeps showing what you typed.
		local ok = pcall(function()
			cam.FieldOfView = world.fov
		end)
		if not ok then
			cam.FieldOfView = math.clamp(world.fov, 1, 120)
		end
	end
end

-- brightness/time also write world.orig so switching fullbright off restores the value
-- you asked for, not the one the game started with
world.setBrightness = function(v)
	world.capture()
	v = H.clampV(v, 0, 1000000)
	world.orig.Brightness = v
	world.lighting.Brightness = v
	return v
end

world.setTime = function(v)
	world.capture()
	v = H.clampV(v, 0, 24) % 24
	world.orig.ClockTime = v
	world.lighting.ClockTime = v
	return v
end

-- Infinite baseplate: tiles a grid of anchored parts out to TARGET_RADIUS, matching the
-- existing baseplate's height/material/colour when it can find one. Toggles: a second call
-- tears the folder back down. The <prefix>infbaseplate chat command routes through here too.
world.toggleInfBaseplate = function()
	local existing = workspace:FindFirstChild("InfBaseplate")
	if existing then
		existing:Destroy()
		return
	end

	local TILE_SIZE = 2048
	local TARGET_RADIUS = 50000
	local MAX_TILES_PER_AXIS = 25
	local THICKNESS = 16

	if _G.InfBaseplateCleanup then
		pcall(_G.InfBaseplateCleanup)
	end

	local bp = workspace:FindFirstChild("Baseplate")
		or workspace:FindFirstChild("Base")
		or workspace:FindFirstChild("Ground")
	if bp and not bp:IsA("BasePart") then
		bp = nil
	end

	local floorY = 0
	local mat = Enum.Material.Plastic
	local col = Color3.fromRGB(110, 110, 110)

	if bp then
		floorY = bp.Position.Y + bp.Size.Y / 2 - THICKNESS / 2
		mat = bp.Material
		col = bp.Color
	end

	local n = math.min(math.ceil(TARGET_RADIUS / TILE_SIZE), MAX_TILES_PER_AXIS)

	local folder = Instance.new("Folder")
	folder.Name = "InfBaseplate"
	folder.Parent = workspace

	local parts = {}
	local cf = {}
	local index = 1

	for x = -n, n do
		for z = -n, n do
			local p = Instance.new("Part")

			p.Anchored = true
			p.CanCollide = true
			p.Size = Vector3.new(TILE_SIZE, THICKNESS, TILE_SIZE)

			p.Material = mat
			p.Color = col

			p.TopSurface = Enum.SurfaceType.Smooth
			p.BottomSurface = Enum.SurfaceType.Smooth

			parts[index] = p
			cf[index] = CFrame.new(x * TILE_SIZE, floorY, z * TILE_SIZE)

			index += 1
		end
	end

	-- parent after creation to reduce replication/update spam
	for _, p in ipairs(parts) do
		p.Parent = folder
	end

	-- move everything in one operation
	workspace:BulkMoveTo(parts, cf, Enum.BulkMoveMode.FireCFrameChanged)

	print(("[infbaseplate] %d tiles loaded (~%d studs)"):format(#parts, n * TILE_SIZE))

	_G.InfBaseplateCleanup = function()
		if folder then
			folder:Destroy()
		end

		_G.InfBaseplateCleanup = nil
	end
end

world.restore = function()
	if world.orig then
		world.fullbright, world.nofog = false, false
		pcall(world.applyLighting)
	end
	pcall(world.setXray, false)
	pcall(function()
		if workspace.CurrentCamera then
			workspace.CurrentCamera.FieldOfView = world.origFov
		end
	end)
end

-- The World page outgrew the 122px panel once anti-fling joined it, so everything below
-- lives in a ScrollingFrame. world.page is repointed at that frame *before* any child is
-- added, so every absolute row position below still means what it always did; pages["World"]
-- still holds the outer frame, so selectTab keeps working untouched.
world.scroll = make("ScrollingFrame", {
	Size = UDim2.new(1, -6, 1, 0), -- -6 leaves the scrollbar its own gutter, clear of the switches
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 4,
	ScrollBarImageColor3 = COL.sub,
	CanvasSize = UDim2.new(0, 0, 0, 158), -- tallest row (infBtn at 128) + its 24px + a little slack
}, world.page)
world.page = world.scroll

-- toggle halves captured so the commands drive the same switches the clicks do
row(world.page, 0, "Fullbright")
world.toggleFullbright = select(2, makeSwitch(world.page, 0, false, function(on)
	world.fullbright = on
	world.applyLighting()
end))

row(world.page, 24, "No fog")
world.toggleNofog = select(2, makeSwitch(world.page, 24, false, function(on)
	world.nofog = on
	world.applyLighting()
end))

row(world.page, 48, "X-ray")
world.xrayOn = false
world.toggleXray = select(2, makeSwitch(world.page, 48, false, function(on)
	world.xrayOn = on
	world.setXray(on)
end))

-- Extra.antiflingSet lives in the EXTRAS block, which is built after this one, so the
-- callback reaches through H at click time rather than capturing a nil now.
row(world.page, 72, "Anti-fling")
world.toggleAntifling = select(2, makeSwitch(world.page, 72, false, function(on)
	if H.Extra and H.Extra.antiflingSet then
		H.Extra.antiflingSet(on)
	end
end))

row(world.page, 100, "FOV (1-120)")
world.fovBox = make("TextBox", {
	Size = UDim2.new(0, 78, 0, 26),
	Position = UDim2.new(1, -78, 0, 98),
	BackgroundColor3 = COL.element,
	Font = Enum.Font.Gotham,
	TextSize = 13,
	TextColor3 = COL.text,
	Text = tostring(world.fov),
	PlaceholderText = "fov",
	PlaceholderColor3 = COL.sub,
	ClearTextOnFocus = false,
	BorderSizePixel = 0,
}, world.page)
round(world.fovBox, 6)
connect(world.fovBox.FocusLost, function()
	local n = tonumber(world.fovBox.Text)
	if n then
		world.fov = H.clampV(n, 1, 120)
		world.applyFov()
	end
	world.fovBox.Text = tostring(world.fov)
end)

world.infBtn = make("TextButton", {
	Size = UDim2.new(1, 0, 0, 24),
	Position = UDim2.new(0, 0, 0, 128),
	BackgroundColor3 = COL.accent,
	Font = Enum.Font.GothamMedium,
	TextSize = 13,
	TextColor3 = Color3.new(1, 1, 1),
	Text = "Infbaseplate",
	AutoButtonColor = false,
	BorderSizePixel = 0,
}, world.page)
round(world.infBtn, 6)
connect(world.infBtn.MouseButton1Click, function()
	click()
	world.toggleInfBaseplate()
end)

end -- World scope

-- ========== BUNDLED TOOL SOURCES ==========
-- The Tools tab's tools + Fabs, embedded as source text so the hub no longer fetches them
-- from GitHub at click time (the repos can go private). Run through loadstring exactly like
-- the old HttpGet path, so each one still gets its own fresh scope. The originals are kept
-- where they were (Tools/*.lua here, the Fab repos); re-bundle from them after editing one.
-- Treehouse Fab stays a remote load: it's unicornnmann's script, not ours to embed.
H.toolSources = {
	-- from Tools/jerkoff.lua
	["jerkoff"] = [=[
local P=game:GetService("Players").LocalPlayer
local H=P.Character:FindFirstChildWhichIsA("Humanoid")
local B=P:FindFirstChildWhichIsA("Backpack")
if not H or not B then return end
local function R()
    local h=P.Character and P.Character:FindFirstChildOfClass("Humanoid")
    return h and h.RigType==Enum.HumanoidRigType.R15
end
local T=Instance.new("Tool")
T.Name="Jerk Off"
T.ToolTip='in the stripped club. straight up "jorking it". and by "it", haha, well. lets just say. My peanits.'
T.RequiresHandle=false
T.Parent=B
local J,A=false,nil
local function S()
    J=false
    if A then A:Stop();A=nil end
end
T.Equipped:Connect(function()J=true end)
T.Unequipped:Connect(S)
H.Died:Connect(S)
while task.wait() do
    if J then
        local r=R()
        if not A then
            local a=Instance.new("Animation")
            a.AnimationId=r and "rbxassetid://698251653" or "rbxassetid://72042024"
            A=H:LoadAnimation(a)
        end
        A:Play()
        A:AdjustSpeed(r and .7 or .65)
        A.TimePosition=.6
        task.wait(.1)
        while A and A.TimePosition<(r and .7 or .65) do task.wait(.1) end
        if A then A:Stop();A=nil end
    end
end
]=],
	-- from Tools/tptool.lua
	["tptool"] = [=[
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local speaker = Players.LocalPlayer
local mouse = speaker:GetMouse()

local function getRoot(character)
    if not character then return nil end
    return character:FindFirstChild("HumanoidRootPart")
end

local function breakVelocity()
    local root = getRoot(speaker.Character)
    if root then
        root.AssemblyLinearVelocity = Vector3.zero
        root.AssemblyAngularVelocity = Vector3.zero
    end
end

local TpTool = Instance.new("Tool")
TpTool.Name = "Teleport Tool"
TpTool.RequiresHandle = false
TpTool.CanBeDropped = false
TpTool.Parent = speaker:WaitForChild("Backpack")

TpTool.Activated:Connect(function()
    local root = getRoot(speaker.Character)
    if not root then return end

    local hit = mouse.Hit
    if not hit then return end

    local pos = hit.Position

    root.CFrame = CFrame.new(
        pos.X,
        pos.Y + 3,
        pos.Z,
        select(4, root.CFrame:GetComponents())
    )

    breakVelocity()
end)
]=],
	-- from Tools/noclip.lua
	["noclip"] = [=[
local P,R,S=game:GetService("Players").LocalPlayer,game:GetService("RunService"),game:GetService("StarterGui")
local N,C

local function T(t)
	pcall(S.SetCore,S,"SendNotification",{Title="Noclip Tool",Text=t,Duration=3})
end

local function G()
	local B=P:WaitForChild("Backpack")
	if B:FindFirstChild("Noclip Tool") then B["Noclip Tool"]:Destroy() end
	local X=Instance.new("Tool")
	X.Name="Noclip Tool"
	X.RequiresHandle=false
	X.CanBeDropped=false
	X.Parent=B
	X.Activated:Connect(function()
		local H=P.Character
		if not H then return end
		N=not N
		if C then C:Disconnect() end
		if N then
			C=R.Stepped:Connect(function()
				for _,v in ipairs(H:GetDescendants()) do
					if v:IsA("BasePart") then
						v.CanCollide=false
					end
				end
			end)
			T("Noclip Enabled")
		else
			for _,v in ipairs(H:GetDescendants()) do
				if v:IsA("BasePart") then
					v.CanCollide=true
				end
			end
			T("Noclip Disabled")
		end
	end)
end

if P.Character then G() end
P.CharacterAdded:Connect(function()
	N=false
	if C then C:Disconnect() end
	task.wait(.2)
	G()
end)
]=],
	-- from mckenziii/twin-towers
	["twin-towers"] = [=[
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()

player.CharacterAdded:Connect(function(c)
    character = c
end)

local currentModel = nil
local guiVisible = true

local function getSafePosition()
    local parts = {}
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end

    local spawnPart = nil
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            spawnPart = v
            break
        end
    end

    local spawnPos = spawnPart and spawnPart.Position or Vector3.zero
    local center = Vector3.zero
    if #parts > 0 then
        for _,p in pairs(parts) do
            center += p.Position
        end
        center = center / #parts
    end

    local mid = (spawnPos + center) / 1

    local safeOffset = Vector3.new(
        math.random(-500,500),
        math.random(-500,500),
        math.random(-500,500)
    )

    return mid + safeOffset
end

local function getExtremelyFarPosition()
    local spawnPart = workspace:FindFirstChild("ModelSpawn")
    if spawnPart and spawnPart:IsA("BasePart") then
        return spawnPart.Position
    end
    
    return Vector3.new(-410.25, 150.5, -75.46) -- fallback position
end

local function getAllParts(container)
    local parts = {}
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end
    return parts
end

local function getCenterPart(container)
    local parts = getAllParts(container)
    if #parts == 0 then return nil end

    local total = Vector3.zero
    for _,p in pairs(parts) do
        total += p.Position
    end

    local center = total / #parts
    local closest = parts[1]
    local dist = (closest.Position - center).Magnitude

    for _,p in pairs(parts) do
        local d = (p.Position - center).Magnitude
        if d < dist then
            closest = p
            dist = d
        end
    end

    return closest
end

local function getSpawnPart(container)
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            return v
        end
    end
    return nil
end

local function teleportTo(part)
    if character and character:FindFirstChild("HumanoidRootPart") and part then
        character.HumanoidRootPart.CFrame = part.CFrame + Vector3.new(0,5,0)
    end
end

local function prepareModel(model, position)
    for _,v in pairs(model:GetDescendants()) do
        if v:IsA("BasePart") then
            v.Anchored = true
            v.CanCollide = true
        end
    end

    if model:IsA("Model") then
local spawnPart = workspace:FindFirstChild("ModelSpawn")
if spawnPart then
    model:PivotTo(spawnPart.CFrame)
else
    model:PivotTo(CFrame.new(position))
end
    end
end

local function insertModel(assetId)
    local id = tonumber(assetId)
    if not id then return end

    local success, objects = pcall(function()
        return game:GetObjects("rbxassetid://"..id)
    end)

    if not success or not objects or #objects == 0 then return end

    local model = objects[1]
    model.Parent = workspace
    prepareModel(model, getExtremelyFarPosition())
    currentModel = model
end

insertModel(95328463271667)

--[[
    WARNING: Heads up! This script has not been verified by ScriptBlox. Use at your own risk!
]]
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()

player.CharacterAdded:Connect(function(c)
    character = c
end)

local currentModel = nil
local guiVisible = true

local function getSafePosition()
    local parts = {}
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end

    local spawnPart = nil
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            spawnPart = v
            break
        end
    end

    local spawnPos = spawnPart and spawnPart.Position or Vector3.zero
    local center = Vector3.zero
    if #parts > 0 then
        for _,p in pairs(parts) do
            center += p.Position
        end
        center = center / #parts
    end

    local mid = (spawnPos + center) / 1

    local safeOffset = Vector3.new(
        math.random(-500,500),
        math.random(-500,500),
        math.random(-500,500)
    )

    return mid + safeOffset
end

local function getExtremelyFarPosition()
    local spawnPart = workspace:FindFirstChild("ModelSpawn")
    if spawnPart and spawnPart:IsA("BasePart") then
        return spawnPart.Position
    end
    
    return Vector3.new(-300.25, 150.5, -75.46) -- fallback position
end

local function getAllParts(container)
    local parts = {}
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end
    return parts
end

local function getCenterPart(container)
    local parts = getAllParts(container)
    if #parts == 0 then return nil end

    local total = Vector3.zero
    for _,p in pairs(parts) do
        total += p.Position
    end

    local center = total / #parts
    local closest = parts[1]
    local dist = (closest.Position - center).Magnitude

    for _,p in pairs(parts) do
        local d = (p.Position - center).Magnitude
        if d < dist then
            closest = p
            dist = d
        end
    end

    return closest
end

local function getSpawnPart(container)
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            return v
        end
    end
    return nil
end

local function teleportTo(part)
    if character and character:FindFirstChild("HumanoidRootPart") and part then
        character.HumanoidRootPart.CFrame = part.CFrame + Vector3.new(0,5,0)
    end
end

local function prepareModel(model, position)
    for _,v in pairs(model:GetDescendants()) do
        if v:IsA("BasePart") then
            v.Anchored = true
            v.CanCollide = true
        end
    end

    if model:IsA("Model") then
local spawnPart = workspace:FindFirstChild("ModelSpawn")
if spawnPart then
    model:PivotTo(spawnPart.CFrame)
else
    model:PivotTo(CFrame.new(position))
end
    end
end

local function insertModel(assetId)
    local id = tonumber(assetId)
    if not id then return end

    local success, objects = pcall(function()
        return game:GetObjects("rbxassetid://"..id)
    end)

    if not success or not objects or #objects == 0 then return end

    local model = objects[1]
    model.Parent = workspace
    prepareModel(model, getExtremelyFarPosition())
    currentModel = model
end

insertModel(95328463271667)
]=],
	-- from mckenziii/stage
	["stage"] = [=[
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()

player.CharacterAdded:Connect(function(c)
    character = c
end)

local currentModel = nil
local guiVisible = true

local function getSafePosition()
    local parts = {}
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end

    local spawnPart = nil
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            spawnPart = v
            break
        end
    end

    local spawnPos = spawnPart and spawnPart.Position or Vector3.zero
    local center = Vector3.zero
    if #parts > 0 then
        for _,p in pairs(parts) do
            center += p.Position
        end
        center = center / #parts
    end

    local mid = (spawnPos + center) / 1

    local safeOffset = Vector3.new(
        math.random(-500,500),
        math.random(-500,500),
        math.random(-500,500)
    )

    return mid + safeOffset
end

local function getExtremelyFarPosition()
    local spawnPart = workspace:FindFirstChild("ModelSpawn")
    if spawnPart and spawnPart:IsA("BasePart") then
        return spawnPart.Position
    end
    
    return Vector3.new(-398.31, 34, -483.72) -- fallback position
end

local function getAllParts(container)
    local parts = {}
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end
    return parts
end

local function getCenterPart(container)
    local parts = getAllParts(container)
    if #parts == 0 then return nil end

    local total = Vector3.zero
    for _,p in pairs(parts) do
        total += p.Position
    end

    local center = total / #parts
    local closest = parts[1]
    local dist = (closest.Position - center).Magnitude

    for _,p in pairs(parts) do
        local d = (p.Position - center).Magnitude
        if d < dist then
            closest = p
            dist = d
        end
    end

    return closest
end

local function getSpawnPart(container)
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            return v
        end
    end
    return nil
end

local function teleportTo(part)
    if character and character:FindFirstChild("HumanoidRootPart") and part then
        character.HumanoidRootPart.CFrame = part.CFrame + Vector3.new(0,5,0)
    end
end

local function prepareModel(model, position)
    for _,v in pairs(model:GetDescendants()) do
        if v:IsA("BasePart") then
            v.Anchored = true
            v.CanCollide = true
        end
    end

    if model:IsA("Model") then
local spawnPart = workspace:FindFirstChild("ModelSpawn")
if spawnPart then
    model:PivotTo(spawnPart.CFrame)
else
    model:PivotTo(CFrame.new(position))
end
    end
end

local function insertModel(assetId)
    local id = tonumber(assetId)
    if not id then return end

    local success, objects = pcall(function()
        return game:GetObjects("rbxassetid://"..id)
    end)

    if not success or not objects or #objects == 0 then return end

    local model = objects[1]
    model.Parent = workspace
    prepareModel(model, getExtremelyFarPosition())
    currentModel = model
end

insertModel(86055952988764)

--[[
    WARNING: Heads up! This script has not been verified by ScriptBlox. Use at your own risk!
]]
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()

player.CharacterAdded:Connect(function(c)
    character = c
end)

local currentModel = nil
local guiVisible = true

local function getSafePosition()
    local parts = {}
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end

    local spawnPart = nil
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            spawnPart = v
            break
        end
    end

    local spawnPos = spawnPart and spawnPart.Position or Vector3.zero
    local center = Vector3.zero
    if #parts > 0 then
        for _,p in pairs(parts) do
            center += p.Position
        end
        center = center / #parts
    end

    local mid = (spawnPos + center) / 1

    local safeOffset = Vector3.new(
        math.random(-500,500),
        math.random(-500,500),
        math.random(-500,500)
    )

    return mid + safeOffset
end

local function getExtremelyFarPosition()
    local spawnPart = workspace:FindFirstChild("ModelSpawn")
    if spawnPart and spawnPart:IsA("BasePart") then
        return spawnPart.Position
    end
    
    return Vector3.new(-268.31, 20, -482.72) -- fallback position
end

local function getAllParts(container)
    local parts = {}
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end
    return parts
end

local function getCenterPart(container)
    local parts = getAllParts(container)
    if #parts == 0 then return nil end

    local total = Vector3.zero
    for _,p in pairs(parts) do
        total += p.Position
    end

    local center = total / #parts
    local closest = parts[1]
    local dist = (closest.Position - center).Magnitude

    for _,p in pairs(parts) do
        local d = (p.Position - center).Magnitude
        if d < dist then
            closest = p
            dist = d
        end
    end

    return closest
end

local function getSpawnPart(container)
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            return v
        end
    end
    return nil
end

local function teleportTo(part)
    if character and character:FindFirstChild("HumanoidRootPart") and part then
        character.HumanoidRootPart.CFrame = part.CFrame + Vector3.new(0,5,0)
    end
end

local function prepareModel(model, position)
    for _,v in pairs(model:GetDescendants()) do
        if v:IsA("BasePart") then
            v.Anchored = true
            v.CanCollide = true
        end
    end

    if model:IsA("Model") then
local spawnPart = workspace:FindFirstChild("ModelSpawn")
if spawnPart then
    model:PivotTo(spawnPart.CFrame)
else
    model:PivotTo(CFrame.new(position))
end
    end
end

local function insertModel(assetId)
    local id = tonumber(assetId)
    if not id then return end

    local success, objects = pcall(function()
        return game:GetObjects("rbxassetid://"..id)
    end)

    if not success or not objects or #objects == 0 then return end

    local model = objects[1]
    model.Parent = workspace
    prepareModel(model, getExtremelyFarPosition())
    currentModel = model
end

insertModel(43228316)
]=],
	-- from mckenziii/dance-floor
	["dance-floor"] = [=[
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()

player.CharacterAdded:Connect(function(c)
    character = c
end)

local currentModel = nil
local guiVisible = true

local function getSafePosition()
    local parts = {}
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end

    local spawnPart = nil
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            spawnPart = v
            break
        end
    end

    local spawnPos = spawnPart and spawnPart.Position or Vector3.zero
    local center = Vector3.zero
    if #parts > 0 then
        for _,p in pairs(parts) do
            center += p.Position
        end
        center = center / #parts
    end

    local mid = (spawnPos + center) / 1

    local safeOffset = Vector3.new(
        math.random(-500,500),
        math.random(-500,500),
        math.random(-500,500)
    )

    return mid + safeOffset
end

local function getExtremelyFarPosition()
    local spawnPart = workspace:FindFirstChild("ModelSpawn")
    if spawnPart and spawnPart:IsA("BasePart") then
        return spawnPart.Position
    end
    
    return Vector3.new(-446.24, 0, -940.21) -- fallback position
end

local function getAllParts(container)
    local parts = {}
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end
    return parts
end

local function getCenterPart(container)
    local parts = getAllParts(container)
    if #parts == 0 then return nil end

    local total = Vector3.zero
    for _,p in pairs(parts) do
        total += p.Position
    end

    local center = total / #parts
    local closest = parts[1]
    local dist = (closest.Position - center).Magnitude

    for _,p in pairs(parts) do
        local d = (p.Position - center).Magnitude
        if d < dist then
            closest = p
            dist = d
        end
    end

    return closest
end

local function getSpawnPart(container)
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            return v
        end
    end
    return nil
end

local function teleportTo(part)
    if character and character:FindFirstChild("HumanoidRootPart") and part then
        character.HumanoidRootPart.CFrame = part.CFrame + Vector3.new(0,5,0)
    end
end

local function prepareModel(model, position)
    for _,v in pairs(model:GetDescendants()) do
        if v:IsA("BasePart") then
            v.Anchored = true
            v.CanCollide = true
        end
    end

    if model:IsA("Model") then
local spawnPart = workspace:FindFirstChild("ModelSpawn")
if spawnPart then
    model:PivotTo(spawnPart.CFrame)
else
    model:PivotTo(CFrame.new(position))
end
    end
end

local function insertModel(assetId)
    local id = tonumber(assetId)
    if not id then return end

    local success, objects = pcall(function()
        return game:GetObjects("rbxassetid://"..id)
    end)

    if not success or not objects or #objects == 0 then return end

    local model = objects[1]
    model.Parent = workspace
    prepareModel(model, getExtremelyFarPosition())
    currentModel = model
end

insertModel(121767741767413)

--[[
    WARNING: Heads up! This script has not been verified by ScriptBlox. Use at your own risk!
]]
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()

player.CharacterAdded:Connect(function(c)
    character = c
end)

local currentModel = nil
local guiVisible = true

local function getSafePosition()
    local parts = {}
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end

    local spawnPart = nil
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            spawnPart = v
            break
        end
    end

    local spawnPos = spawnPart and spawnPart.Position or Vector3.zero
    local center = Vector3.zero
    if #parts > 0 then
        for _,p in pairs(parts) do
            center += p.Position
        end
        center = center / #parts
    end

    local mid = (spawnPos + center) / 1

    local safeOffset = Vector3.new(
        math.random(-500,500),
        math.random(-500,500),
        math.random(-500,500)
    )

    return mid + safeOffset
end

local function getExtremelyFarPosition()
    local spawnPart = workspace:FindFirstChild("ModelSpawn")
    if spawnPart and spawnPart:IsA("BasePart") then
        return spawnPart.Position
    end
    
    return Vector3.new(-403.24, 0, -940.21) -- fallback position
end

local function getAllParts(container)
    local parts = {}
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end
    return parts
end

local function getCenterPart(container)
    local parts = getAllParts(container)
    if #parts == 0 then return nil end

    local total = Vector3.zero
    for _,p in pairs(parts) do
        total += p.Position
    end

    local center = total / #parts
    local closest = parts[1]
    local dist = (closest.Position - center).Magnitude

    for _,p in pairs(parts) do
        local d = (p.Position - center).Magnitude
        if d < dist then
            closest = p
            dist = d
        end
    end

    return closest
end

local function getSpawnPart(container)
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            return v
        end
    end
    return nil
end

local function teleportTo(part)
    if character and character:FindFirstChild("HumanoidRootPart") and part then
        character.HumanoidRootPart.CFrame = part.CFrame + Vector3.new(0,5,0)
    end
end

local function prepareModel(model, position)
    for _,v in pairs(model:GetDescendants()) do
        if v:IsA("BasePart") then
            v.Anchored = true
            v.CanCollide = true
        end
    end

    if model:IsA("Model") then
local spawnPart = workspace:FindFirstChild("ModelSpawn")
if spawnPart then
    model:PivotTo(spawnPart.CFrame)
else
    model:PivotTo(CFrame.new(position))
end
    end
end

local function insertModel(assetId)
    local id = tonumber(assetId)
    if not id then return end

    local success, objects = pcall(function()
        return game:GetObjects("rbxassetid://"..id)
    end)

    if not success or not objects or #objects == 0 then return end

    local model = objects[1]
    model.Parent = workspace
    prepareModel(model, getExtremelyFarPosition())
    currentModel = model
end

insertModel(121767741767413)

--[[
    WARNING: Heads up! This script has not been verified by ScriptBlox. Use at your own risk!
]]
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()

player.CharacterAdded:Connect(function(c)
    character = c
end)

local currentModel = nil
local guiVisible = true

local function getSafePosition()
    local parts = {}
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end

    local spawnPart = nil
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            spawnPart = v
            break
        end
    end

    local spawnPos = spawnPart and spawnPart.Position or Vector3.zero
    local center = Vector3.zero
    if #parts > 0 then
        for _,p in pairs(parts) do
            center += p.Position
        end
        center = center / #parts
    end

    local mid = (spawnPos + center) / 1

    local safeOffset = Vector3.new(
        math.random(-500,500),
        math.random(-500,500),
        math.random(-500,500)
    )

    return mid + safeOffset
end

local function getExtremelyFarPosition()
    local spawnPart = workspace:FindFirstChild("ModelSpawn")
    if spawnPart and spawnPart:IsA("BasePart") then
        return spawnPart.Position
    end
    
    return Vector3.new(-403.24, 0, -904.21) -- fallback position
end

local function getAllParts(container)
    local parts = {}
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end
    return parts
end

local function getCenterPart(container)
    local parts = getAllParts(container)
    if #parts == 0 then return nil end

    local total = Vector3.zero
    for _,p in pairs(parts) do
        total += p.Position
    end

    local center = total / #parts
    local closest = parts[1]
    local dist = (closest.Position - center).Magnitude

    for _,p in pairs(parts) do
        local d = (p.Position - center).Magnitude
        if d < dist then
            closest = p
            dist = d
        end
    end

    return closest
end

local function getSpawnPart(container)
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            return v
        end
    end
    return nil
end

local function teleportTo(part)
    if character and character:FindFirstChild("HumanoidRootPart") and part then
        character.HumanoidRootPart.CFrame = part.CFrame + Vector3.new(0,5,0)
    end
end

local function prepareModel(model, position)
    for _,v in pairs(model:GetDescendants()) do
        if v:IsA("BasePart") then
            v.Anchored = true
            v.CanCollide = true
        end
    end

    if model:IsA("Model") then
local spawnPart = workspace:FindFirstChild("ModelSpawn")
if spawnPart then
    model:PivotTo(spawnPart.CFrame)
else
    model:PivotTo(CFrame.new(position))
end
    end
end

local function insertModel(assetId)
    local id = tonumber(assetId)
    if not id then return end

    local success, objects = pcall(function()
        return game:GetObjects("rbxassetid://"..id)
    end)

    if not success or not objects or #objects == 0 then return end

    local model = objects[1]
    model.Parent = workspace
    prepareModel(model, getExtremelyFarPosition())
    currentModel = model
end

insertModel(121767741767413)

--[[
    WARNING: Heads up! This script has not been verified by ScriptBlox. Use at your own risk!
]]
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()

player.CharacterAdded:Connect(function(c)
    character = c
end)

local currentModel = nil
local guiVisible = true

local function getSafePosition()
    local parts = {}
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end

    local spawnPart = nil
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            spawnPart = v
            break
        end
    end

    local spawnPos = spawnPart and spawnPart.Position or Vector3.zero
    local center = Vector3.zero
    if #parts > 0 then
        for _,p in pairs(parts) do
            center += p.Position
        end
        center = center / #parts
    end

    local mid = (spawnPos + center) / 1

    local safeOffset = Vector3.new(
        math.random(-500,500),
        math.random(-500,500),
        math.random(-500,500)
    )

    return mid + safeOffset
end

local function getExtremelyFarPosition()
    local spawnPart = workspace:FindFirstChild("ModelSpawn")
    if spawnPart and spawnPart:IsA("BasePart") then
        return spawnPart.Position
    end
    
    return Vector3.new(-446.24, 0, -904.21) -- fallback position
end

local function getAllParts(container)
    local parts = {}
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end
    return parts
end

local function getCenterPart(container)
    local parts = getAllParts(container)
    if #parts == 0 then return nil end

    local total = Vector3.zero
    for _,p in pairs(parts) do
        total += p.Position
    end

    local center = total / #parts
    local closest = parts[1]
    local dist = (closest.Position - center).Magnitude

    for _,p in pairs(parts) do
        local d = (p.Position - center).Magnitude
        if d < dist then
            closest = p
            dist = d
        end
    end

    return closest
end

local function getSpawnPart(container)
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            return v
        end
    end
    return nil
end

local function teleportTo(part)
    if character and character:FindFirstChild("HumanoidRootPart") and part then
        character.HumanoidRootPart.CFrame = part.CFrame + Vector3.new(0,5,0)
    end
end

local function prepareModel(model, position)
    for _,v in pairs(model:GetDescendants()) do
        if v:IsA("BasePart") then
            v.Anchored = true
            v.CanCollide = true
        end
    end

    if model:IsA("Model") then
local spawnPart = workspace:FindFirstChild("ModelSpawn")
if spawnPart then
    model:PivotTo(spawnPart.CFrame)
else
    model:PivotTo(CFrame.new(position))
end
    end
end

local function insertModel(assetId)
    local id = tonumber(assetId)
    if not id then return end

    local success, objects = pcall(function()
        return game:GetObjects("rbxassetid://"..id)
    end)

    if not success or not objects or #objects == 0 then return end

    local model = objects[1]
    model.Parent = workspace
    prepareModel(model, getExtremelyFarPosition())
    currentModel = model
end

insertModel(121767741767413)

--[[
    WARNING: Heads up! This script has not been verified by ScriptBlox. Use at your own risk!
]]
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()

player.CharacterAdded:Connect(function(c)
    character = c
end)

local currentModel = nil
local guiVisible = true

local function getSafePosition()
    local parts = {}
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end

    local spawnPart = nil
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            spawnPart = v
            break
        end
    end

    local spawnPos = spawnPart and spawnPart.Position or Vector3.zero
    local center = Vector3.zero
    if #parts > 0 then
        for _,p in pairs(parts) do
            center += p.Position
        end
        center = center / #parts
    end

    local mid = (spawnPos + center) / 1

    local safeOffset = Vector3.new(
        math.random(-500,500),
        math.random(-500,500),
        math.random(-500,500)
    )

    return mid + safeOffset
end

local function getExtremelyFarPosition()
    local spawnPart = workspace:FindFirstChild("ModelSpawn")
    if spawnPart and spawnPart:IsA("BasePart") then
        return spawnPart.Position
    end
    
    return Vector3.new(-446.24, 0, -868.21) -- fallback position
end

local function getAllParts(container)
    local parts = {}
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end
    return parts
end

local function getCenterPart(container)
    local parts = getAllParts(container)
    if #parts == 0 then return nil end

    local total = Vector3.zero
    for _,p in pairs(parts) do
        total += p.Position
    end

    local center = total / #parts
    local closest = parts[1]
    local dist = (closest.Position - center).Magnitude

    for _,p in pairs(parts) do
        local d = (p.Position - center).Magnitude
        if d < dist then
            closest = p
            dist = d
        end
    end

    return closest
end

local function getSpawnPart(container)
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            return v
        end
    end
    return nil
end

local function teleportTo(part)
    if character and character:FindFirstChild("HumanoidRootPart") and part then
        character.HumanoidRootPart.CFrame = part.CFrame + Vector3.new(0,5,0)
    end
end

local function prepareModel(model, position)
    for _,v in pairs(model:GetDescendants()) do
        if v:IsA("BasePart") then
            v.Anchored = true
            v.CanCollide = true
        end
    end

    if model:IsA("Model") then
local spawnPart = workspace:FindFirstChild("ModelSpawn")
if spawnPart then
    model:PivotTo(spawnPart.CFrame)
else
    model:PivotTo(CFrame.new(position))
end
    end
end

local function insertModel(assetId)
    local id = tonumber(assetId)
    if not id then return end

    local success, objects = pcall(function()
        return game:GetObjects("rbxassetid://"..id)
    end)

    if not success or not objects or #objects == 0 then return end

    local model = objects[1]
    model.Parent = workspace
    prepareModel(model, getExtremelyFarPosition())
    currentModel = model
end

insertModel(121767741767413)

--[[
    WARNING: Heads up! This script has not been verified by ScriptBlox. Use at your own risk!
]]
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()

player.CharacterAdded:Connect(function(c)
    character = c
end)

local currentModel = nil
local guiVisible = true

local function getSafePosition()
    local parts = {}
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end

    local spawnPart = nil
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            spawnPart = v
            break
        end
    end

    local spawnPos = spawnPart and spawnPart.Position or Vector3.zero
    local center = Vector3.zero
    if #parts > 0 then
        for _,p in pairs(parts) do
            center += p.Position
        end
        center = center / #parts
    end

    local mid = (spawnPos + center) / 1

    local safeOffset = Vector3.new(
        math.random(-500,500),
        math.random(-500,500),
        math.random(-500,500)
    )

    return mid + safeOffset
end

local function getExtremelyFarPosition()
    local spawnPart = workspace:FindFirstChild("ModelSpawn")
    if spawnPart and spawnPart:IsA("BasePart") then
        return spawnPart.Position
    end
    
    return Vector3.new(-403.24, 0, -868.21) -- fallback position
end

local function getAllParts(container)
    local parts = {}
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end
    return parts
end

local function getCenterPart(container)
    local parts = getAllParts(container)
    if #parts == 0 then return nil end

    local total = Vector3.zero
    for _,p in pairs(parts) do
        total += p.Position
    end

    local center = total / #parts
    local closest = parts[1]
    local dist = (closest.Position - center).Magnitude

    for _,p in pairs(parts) do
        local d = (p.Position - center).Magnitude
        if d < dist then
            closest = p
            dist = d
        end
    end

    return closest
end

local function getSpawnPart(container)
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            return v
        end
    end
    return nil
end

local function teleportTo(part)
    if character and character:FindFirstChild("HumanoidRootPart") and part then
        character.HumanoidRootPart.CFrame = part.CFrame + Vector3.new(0,5,0)
    end
end

local function prepareModel(model, position)
    for _,v in pairs(model:GetDescendants()) do
        if v:IsA("BasePart") then
            v.Anchored = true
            v.CanCollide = true
        end
    end

    if model:IsA("Model") then
local spawnPart = workspace:FindFirstChild("ModelSpawn")
if spawnPart then
    model:PivotTo(spawnPart.CFrame)
else
    model:PivotTo(CFrame.new(position))
end
    end
end

local function insertModel(assetId)
    local id = tonumber(assetId)
    if not id then return end

    local success, objects = pcall(function()
        return game:GetObjects("rbxassetid://"..id)
    end)

    if not success or not objects or #objects == 0 then return end

    local model = objects[1]
    model.Parent = workspace
    prepareModel(model, getExtremelyFarPosition())
    currentModel = model
end

insertModel(121767741767413)

--[[
    WARNING: Heads up! This script has not been verified by ScriptBlox. Use at your own risk!
]]
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()

player.CharacterAdded:Connect(function(c)
    character = c
end)

local currentModel = nil
local guiVisible = true

local function getSafePosition()
    local parts = {}
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end

    local spawnPart = nil
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            spawnPart = v
            break
        end
    end

    local spawnPos = spawnPart and spawnPart.Position or Vector3.zero
    local center = Vector3.zero
    if #parts > 0 then
        for _,p in pairs(parts) do
            center += p.Position
        end
        center = center / #parts
    end

    local mid = (spawnPos + center) / 1

    local safeOffset = Vector3.new(
        math.random(-500,500),
        math.random(-500,500),
        math.random(-500,500)
    )

    return mid + safeOffset
end

local function getExtremelyFarPosition()
    local spawnPart = workspace:FindFirstChild("ModelSpawn")
    if spawnPart and spawnPart:IsA("BasePart") then
        return spawnPart.Position
    end
    
    return Vector3.new(-360.24, 0, -868.21) -- fallback position
end

local function getAllParts(container)
    local parts = {}
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end
    return parts
end

local function getCenterPart(container)
    local parts = getAllParts(container)
    if #parts == 0 then return nil end

    local total = Vector3.zero
    for _,p in pairs(parts) do
        total += p.Position
    end

    local center = total / #parts
    local closest = parts[1]
    local dist = (closest.Position - center).Magnitude

    for _,p in pairs(parts) do
        local d = (p.Position - center).Magnitude
        if d < dist then
            closest = p
            dist = d
        end
    end

    return closest
end

local function getSpawnPart(container)
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            return v
        end
    end
    return nil
end

local function teleportTo(part)
    if character and character:FindFirstChild("HumanoidRootPart") and part then
        character.HumanoidRootPart.CFrame = part.CFrame + Vector3.new(0,5,0)
    end
end

local function prepareModel(model, position)
    for _,v in pairs(model:GetDescendants()) do
        if v:IsA("BasePart") then
            v.Anchored = true
            v.CanCollide = true
        end
    end

    if model:IsA("Model") then
local spawnPart = workspace:FindFirstChild("ModelSpawn")
if spawnPart then
    model:PivotTo(spawnPart.CFrame)
else
    model:PivotTo(CFrame.new(position))
end
    end
end

local function insertModel(assetId)
    local id = tonumber(assetId)
    if not id then return end

    local success, objects = pcall(function()
        return game:GetObjects("rbxassetid://"..id)
    end)

    if not success or not objects or #objects == 0 then return end

    local model = objects[1]
    model.Parent = workspace
    prepareModel(model, getExtremelyFarPosition())
    currentModel = model
end

insertModel(121767741767413)

--[[
    WARNING: Heads up! This script has not been verified by ScriptBlox. Use at your own risk!
]]
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()

player.CharacterAdded:Connect(function(c)
    character = c
end)

local currentModel = nil
local guiVisible = true

local function getSafePosition()
    local parts = {}
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end

    local spawnPart = nil
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            spawnPart = v
            break
        end
    end

    local spawnPos = spawnPart and spawnPart.Position or Vector3.zero
    local center = Vector3.zero
    if #parts > 0 then
        for _,p in pairs(parts) do
            center += p.Position
        end
        center = center / #parts
    end

    local mid = (spawnPos + center) / 1

    local safeOffset = Vector3.new(
        math.random(-500,500),
        math.random(-500,500),
        math.random(-500,500)
    )

    return mid + safeOffset
end

local function getExtremelyFarPosition()
    local spawnPart = workspace:FindFirstChild("ModelSpawn")
    if spawnPart and spawnPart:IsA("BasePart") then
        return spawnPart.Position
    end
    
    return Vector3.new(-360.24, 0, -904.21) -- fallback position
end

local function getAllParts(container)
    local parts = {}
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end
    return parts
end

local function getCenterPart(container)
    local parts = getAllParts(container)
    if #parts == 0 then return nil end

    local total = Vector3.zero
    for _,p in pairs(parts) do
        total += p.Position
    end

    local center = total / #parts
    local closest = parts[1]
    local dist = (closest.Position - center).Magnitude

    for _,p in pairs(parts) do
        local d = (p.Position - center).Magnitude
        if d < dist then
            closest = p
            dist = d
        end
    end

    return closest
end

local function getSpawnPart(container)
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            return v
        end
    end
    return nil
end

local function teleportTo(part)
    if character and character:FindFirstChild("HumanoidRootPart") and part then
        character.HumanoidRootPart.CFrame = part.CFrame + Vector3.new(0,5,0)
    end
end

local function prepareModel(model, position)
    for _,v in pairs(model:GetDescendants()) do
        if v:IsA("BasePart") then
            v.Anchored = true
            v.CanCollide = true
        end
    end

    if model:IsA("Model") then
local spawnPart = workspace:FindFirstChild("ModelSpawn")
if spawnPart then
    model:PivotTo(spawnPart.CFrame)
else
    model:PivotTo(CFrame.new(position))
end
    end
end

local function insertModel(assetId)
    local id = tonumber(assetId)
    if not id then return end

    local success, objects = pcall(function()
        return game:GetObjects("rbxassetid://"..id)
    end)

    if not success or not objects or #objects == 0 then return end

    local model = objects[1]
    model.Parent = workspace
    prepareModel(model, getExtremelyFarPosition())
    currentModel = model
end

insertModel(121767741767413)

--[[
    WARNING: Heads up! This script has not been verified by ScriptBlox. Use at your own risk!
]]
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()

player.CharacterAdded:Connect(function(c)
    character = c
end)

local currentModel = nil
local guiVisible = true

local function getSafePosition()
    local parts = {}
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end

    local spawnPart = nil
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            spawnPart = v
            break
        end
    end

    local spawnPos = spawnPart and spawnPart.Position or Vector3.zero
    local center = Vector3.zero
    if #parts > 0 then
        for _,p in pairs(parts) do
            center += p.Position
        end
        center = center / #parts
    end

    local mid = (spawnPos + center) / 1

    local safeOffset = Vector3.new(
        math.random(-500,500),
        math.random(-500,500),
        math.random(-500,500)
    )

    return mid + safeOffset
end

local function getExtremelyFarPosition()
    local spawnPart = workspace:FindFirstChild("ModelSpawn")
    if spawnPart and spawnPart:IsA("BasePart") then
        return spawnPart.Position
    end
    
    return Vector3.new(-360.24, 0, -940.21) -- fallback position
end

local function getAllParts(container)
    local parts = {}
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end
    return parts
end

local function getCenterPart(container)
    local parts = getAllParts(container)
    if #parts == 0 then return nil end

    local total = Vector3.zero
    for _,p in pairs(parts) do
        total += p.Position
    end

    local center = total / #parts
    local closest = parts[1]
    local dist = (closest.Position - center).Magnitude

    for _,p in pairs(parts) do
        local d = (p.Position - center).Magnitude
        if d < dist then
            closest = p
            dist = d
        end
    end

    return closest
end

local function getSpawnPart(container)
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            return v
        end
    end
    return nil
end

local function teleportTo(part)
    if character and character:FindFirstChild("HumanoidRootPart") and part then
        character.HumanoidRootPart.CFrame = part.CFrame + Vector3.new(0,5,0)
    end
end

local function prepareModel(model, position)
    for _,v in pairs(model:GetDescendants()) do
        if v:IsA("BasePart") then
            v.Anchored = true
            v.CanCollide = true
        end
    end

    if model:IsA("Model") then
local spawnPart = workspace:FindFirstChild("ModelSpawn")
if spawnPart then
    model:PivotTo(spawnPart.CFrame)
else
    model:PivotTo(CFrame.new(position))
end
    end
end

local function insertModel(assetId)
    local id = tonumber(assetId)
    if not id then return end

    local success, objects = pcall(function()
        return game:GetObjects("rbxassetid://"..id)
    end)

    if not success or not objects or #objects == 0 then return end

    local model = objects[1]
    model.Parent = workspace
    prepareModel(model, getExtremelyFarPosition())
    currentModel = model
end

insertModel(121767741767413)
]=],
	-- from mckenziii/stripclub
	["stripclub"] = [=[
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()

player.CharacterAdded:Connect(function(c)
    character = c
end)

local currentModel = nil
local guiVisible = true

local function getSafePosition()
    local parts = {}
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end

    local spawnPart = nil
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            spawnPart = v
            break
        end
    end

    local spawnPos = spawnPart and spawnPart.Position or Vector3.zero
    local center = Vector3.zero
    if #parts > 0 then
        for _,p in pairs(parts) do
            center += p.Position
        end
        center = center / #parts
    end

    local mid = (spawnPos + center) / 1

    local safeOffset = Vector3.new(
        math.random(-500,500),
        math.random(-500,500),
        math.random(-500,500)
    )

    return mid + safeOffset
end

local function getExtremelyFarPosition()
    local spawnPart = workspace:FindFirstChild("ModelSpawn")
    if spawnPart and spawnPart:IsA("BasePart") then
        return spawnPart.Position
    end
    
    return Vector3.new(428.39, 0, -62.78) -- fallback position
end

local function getAllParts(container)
    local parts = {}
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end
    return parts
end

local function getCenterPart(container)
    local parts = getAllParts(container)
    if #parts == 0 then return nil end

    local total = Vector3.zero
    for _,p in pairs(parts) do
        total += p.Position
    end

    local center = total / #parts
    local closest = parts[1]
    local dist = (closest.Position - center).Magnitude

    for _,p in pairs(parts) do
        local d = (p.Position - center).Magnitude
        if d < dist then
            closest = p
            dist = d
        end
    end

    return closest
end

local function getSpawnPart(container)
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            return v
        end
    end
    return nil
end

local function teleportTo(part)
    if character and character:FindFirstChild("HumanoidRootPart") and part then
        character.HumanoidRootPart.CFrame = part.CFrame + Vector3.new(0,5,0)
    end
end

local function prepareModel(model, position)
    for _,v in pairs(model:GetDescendants()) do
        if v:IsA("BasePart") then
            v.Anchored = true
            v.CanCollide = true
        end
    end

    if model:IsA("Model") then
local spawnPart = workspace:FindFirstChild("ModelSpawn")
if spawnPart then
    model:PivotTo(spawnPart.CFrame)
else
    model:PivotTo(CFrame.new(position))
end
    end
end

local function insertModel(assetId)
    local id = tonumber(assetId)
    if not id then return end

    local success, objects = pcall(function()
        return game:GetObjects("rbxassetid://"..id)
    end)

    if not success or not objects or #objects == 0 then return end

    local model = objects[1]
    model.Parent = workspace
    prepareModel(model, getExtremelyFarPosition())
    currentModel = model
end

insertModel(11909692980)

--[[
    WARNING: Heads up! This script has not been verified by ScriptBlox. Use at your own risk!
]]
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()

player.CharacterAdded:Connect(function(c)
    character = c
end)

local currentModel = nil
local guiVisible = true

local function getSafePosition()
    local parts = {}
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end

    local spawnPart = nil
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            spawnPart = v
            break
        end
    end

    local spawnPos = spawnPart and spawnPart.Position or Vector3.zero
    local center = Vector3.zero
    if #parts > 0 then
        for _,p in pairs(parts) do
            center += p.Position
        end
        center = center / #parts
    end

    local mid = (spawnPos + center) / 1

    local safeOffset = Vector3.new(
        math.random(-500,500),
        math.random(-500,500),
        math.random(-500,500)
    )

    return mid + safeOffset
end

local function getExtremelyFarPosition()
    local spawnPart = workspace:FindFirstChild("ModelSpawn")
    if spawnPart and spawnPart:IsA("BasePart") then
        return spawnPart.Position
    end
    
    return Vector3.new(454.40, 43.5, -47.91) -- fallback position
end

local function getAllParts(container)
    local parts = {}
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end
    return parts
end

local function getCenterPart(container)
    local parts = getAllParts(container)
    if #parts == 0 then return nil end

    local total = Vector3.zero
    for _,p in pairs(parts) do
        total += p.Position
    end

    local center = total / #parts
    local closest = parts[1]
    local dist = (closest.Position - center).Magnitude

    for _,p in pairs(parts) do
        local d = (p.Position - center).Magnitude
        if d < dist then
            closest = p
            dist = d
        end
    end

    return closest
end

local function getSpawnPart(container)
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            return v
        end
    end
    return nil
end

local function teleportTo(part)
    if character and character:FindFirstChild("HumanoidRootPart") and part then
        character.HumanoidRootPart.CFrame = part.CFrame + Vector3.new(0,5,0)
    end
end

local function prepareModel(model, position)
    for _,v in pairs(model:GetDescendants()) do
        if v:IsA("BasePart") then
            v.Anchored = true
            v.CanCollide = true
        end
    end

    if model:IsA("Model") then
local spawnPart = workspace:FindFirstChild("ModelSpawn")
if spawnPart then
    model:PivotTo(spawnPart.CFrame)
else
    model:PivotTo(CFrame.new(position))
end
    end
end

local function insertModel(assetId)
    local id = tonumber(assetId)
    if not id then return end

    local success, objects = pcall(function()
        return game:GetObjects("rbxassetid://"..id)
    end)

    if not success or not objects or #objects == 0 then return end

    local model = objects[1]
    model.Parent = workspace
    prepareModel(model, getExtremelyFarPosition())
    currentModel = model
end

insertModel(99737478617419)

--[[
    WARNING: Heads up! This script has not been verified by ScriptBlox. Use at your own risk!
]]
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()

player.CharacterAdded:Connect(function(c)
    character = c
end)

local currentModel = nil
local guiVisible = true

local function getSafePosition()
    local parts = {}
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end

    local spawnPart = nil
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            spawnPart = v
            break
        end
    end

    local spawnPos = spawnPart and spawnPart.Position or Vector3.zero
    local center = Vector3.zero
    if #parts > 0 then
        for _,p in pairs(parts) do
            center += p.Position
        end
        center = center / #parts
    end

    local mid = (spawnPos + center) / 1

    local safeOffset = Vector3.new(
        math.random(-500,500),
        math.random(-500,500),
        math.random(-500,500)
    )

    return mid + safeOffset
end

local function getExtremelyFarPosition()
    local spawnPart = workspace:FindFirstChild("ModelSpawn")
    if spawnPart and spawnPart:IsA("BasePart") then
        return spawnPart.Position
    end
    
    return Vector3.new(439.39, 10, -55.78) -- fallback position
end

local function getAllParts(container)
    local parts = {}
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end
    return parts
end

local function getCenterPart(container)
    local parts = getAllParts(container)
    if #parts == 0 then return nil end

    local total = Vector3.zero
    for _,p in pairs(parts) do
        total += p.Position
    end

    local center = total / #parts
    local closest = parts[1]
    local dist = (closest.Position - center).Magnitude

    for _,p in pairs(parts) do
        local d = (p.Position - center).Magnitude
        if d < dist then
            closest = p
            dist = d
        end
    end

    return closest
end

local function getSpawnPart(container)
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            return v
        end
    end
    return nil
end

local function teleportTo(part)
    if character and character:FindFirstChild("HumanoidRootPart") and part then
        character.HumanoidRootPart.CFrame = part.CFrame + Vector3.new(0,5,0)
    end
end

local function prepareModel(model, position)
    for _,v in pairs(model:GetDescendants()) do
        if v:IsA("BasePart") then
            v.Anchored = true
            v.CanCollide = true
        end
    end

    if model:IsA("Model") then
local spawnPart = workspace:FindFirstChild("ModelSpawn")
if spawnPart then
    model:PivotTo(spawnPart.CFrame)
else
    model:PivotTo(CFrame.new(position))
end
    end
end

local function insertModel(assetId)
    local id = tonumber(assetId)
    if not id then return end

    local success, objects = pcall(function()
        return game:GetObjects("rbxassetid://"..id)
    end)

    if not success or not objects or #objects == 0 then return end

    local model = objects[1]
    model.Parent = workspace
    prepareModel(model, getExtremelyFarPosition())
    currentModel = model
end

insertModel(9714938555)

--[[
    WARNING: Heads up! This script has not been verified by ScriptBlox. Use at your own risk!
]]
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()

player.CharacterAdded:Connect(function(c)
    character = c
end)

local currentModel = nil
local guiVisible = true

local function getSafePosition()
    local parts = {}
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end

    local spawnPart = nil
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            spawnPart = v
            break
        end
    end

    local spawnPos = spawnPart and spawnPart.Position or Vector3.zero
    local center = Vector3.zero
    if #parts > 0 then
        for _,p in pairs(parts) do
            center += p.Position
        end
        center = center / #parts
    end

    local mid = (spawnPos + center) / 1

    local safeOffset = Vector3.new(
        math.random(-500,500),
        math.random(-500,500),
        math.random(-500,500)
    )

    return mid + safeOffset
end

local function getExtremelyFarPosition()
    local spawnPart = workspace:FindFirstChild("ModelSpawn")
    if spawnPart and spawnPart:IsA("BasePart") then
        return spawnPart.Position
    end
    
    return Vector3.new(476.00, 27, 10.97) -- fallback position
end

local function getAllParts(container)
    local parts = {}
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end
    return parts
end

local function getCenterPart(container)
    local parts = getAllParts(container)
    if #parts == 0 then return nil end

    local total = Vector3.zero
    for _,p in pairs(parts) do
        total += p.Position
    end

    local center = total / #parts
    local closest = parts[1]
    local dist = (closest.Position - center).Magnitude

    for _,p in pairs(parts) do
        local d = (p.Position - center).Magnitude
        if d < dist then
            closest = p
            dist = d
        end
    end

    return closest
end

local function getSpawnPart(container)
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            return v
        end
    end
    return nil
end

local function teleportTo(part)
    if character and character:FindFirstChild("HumanoidRootPart") and part then
        character.HumanoidRootPart.CFrame = part.CFrame + Vector3.new(0,5,0)
    end
end

local function prepareModel(model, position)
    for _,v in pairs(model:GetDescendants()) do
        if v:IsA("BasePart") then
            v.Anchored = true
            v.CanCollide = true
        end
    end

    if model:IsA("Model") then
local spawnPart = workspace:FindFirstChild("ModelSpawn")
if spawnPart then
    model:PivotTo(spawnPart.CFrame)
else
    model:PivotTo(CFrame.new(position))
end
    end
end

local function insertModel(assetId)
    local id = tonumber(assetId)
    if not id then return end

    local success, objects = pcall(function()
        return game:GetObjects("rbxassetid://"..id)
    end)

    if not success or not objects or #objects == 0 then return end

    local model = objects[1]
    model.Parent = workspace
    prepareModel(model, getExtremelyFarPosition())
    currentModel = model
end

insertModel(1740922704)

--[[
    WARNING: Heads up! This script has not been verified by ScriptBlox. Use at your own risk!
]]
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()

player.CharacterAdded:Connect(function(c)
    character = c
end)

local currentModel = nil
local guiVisible = true

local function getSafePosition()
    local parts = {}
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end

    local spawnPart = nil
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            spawnPart = v
            break
        end
    end

    local spawnPos = spawnPart and spawnPart.Position or Vector3.zero
    local center = Vector3.zero
    if #parts > 0 then
        for _,p in pairs(parts) do
            center += p.Position
        end
        center = center / #parts
    end

    local mid = (spawnPos + center) / 1

    local safeOffset = Vector3.new(
        math.random(-500,500),
        math.random(-500,500),
        math.random(-500,500)
    )

    return mid + safeOffset
end

local function getExtremelyFarPosition()
    local spawnPart = workspace:FindFirstChild("ModelSpawn")
    if spawnPart and spawnPart:IsA("BasePart") then
        return spawnPart.Position
    end
    
    return Vector3.new(476.00, 27, 5.97) -- fallback position
end

local function getAllParts(container)
    local parts = {}
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end
    return parts
end

local function getCenterPart(container)
    local parts = getAllParts(container)
    if #parts == 0 then return nil end

    local total = Vector3.zero
    for _,p in pairs(parts) do
        total += p.Position
    end

    local center = total / #parts
    local closest = parts[1]
    local dist = (closest.Position - center).Magnitude

    for _,p in pairs(parts) do
        local d = (p.Position - center).Magnitude
        if d < dist then
            closest = p
            dist = d
        end
    end

    return closest
end

local function getSpawnPart(container)
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            return v
        end
    end
    return nil
end

local function teleportTo(part)
    if character and character:FindFirstChild("HumanoidRootPart") and part then
        character.HumanoidRootPart.CFrame = part.CFrame + Vector3.new(0,5,0)
    end
end

local function prepareModel(model, position)
    for _,v in pairs(model:GetDescendants()) do
        if v:IsA("BasePart") then
            v.Anchored = true
            v.CanCollide = true
        end
    end

    if model:IsA("Model") then
local spawnPart = workspace:FindFirstChild("ModelSpawn")
if spawnPart then
    model:PivotTo(spawnPart.CFrame)
else
    model:PivotTo(CFrame.new(position))
end
    end
end

local function insertModel(assetId)
    local id = tonumber(assetId)
    if not id then return end

    local success, objects = pcall(function()
        return game:GetObjects("rbxassetid://"..id)
    end)

    if not success or not objects or #objects == 0 then return end

    local model = objects[1]
    model.Parent = workspace
    prepareModel(model, getExtremelyFarPosition())
    currentModel = model
end

insertModel(1740922704)

--[[
    WARNING: Heads up! This script has not been verified by ScriptBlox. Use at your own risk!
]]
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()

player.CharacterAdded:Connect(function(c)
    character = c
end)

local currentModel = nil
local guiVisible = true

local function getSafePosition()
    local parts = {}
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end

    local spawnPart = nil
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            spawnPart = v
            break
        end
    end

    local spawnPos = spawnPart and spawnPart.Position or Vector3.zero
    local center = Vector3.zero
    if #parts > 0 then
        for _,p in pairs(parts) do
            center += p.Position
        end
        center = center / #parts
    end

    local mid = (spawnPos + center) / 1

    local safeOffset = Vector3.new(
        math.random(-500,500),
        math.random(-500,500),
        math.random(-500,500)
    )

    return mid + safeOffset
end

local function getExtremelyFarPosition()
    local spawnPart = workspace:FindFirstChild("ModelSpawn")
    if spawnPart and spawnPart:IsA("BasePart") then
        return spawnPart.Position
    end
    
    return Vector3.new(461.00, 17, 10.97) -- fallback position
end

local function getAllParts(container)
    local parts = {}
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end
    return parts
end

local function getCenterPart(container)
    local parts = getAllParts(container)
    if #parts == 0 then return nil end

    local total = Vector3.zero
    for _,p in pairs(parts) do
        total += p.Position
    end

    local center = total / #parts
    local closest = parts[1]
    local dist = (closest.Position - center).Magnitude

    for _,p in pairs(parts) do
        local d = (p.Position - center).Magnitude
        if d < dist then
            closest = p
            dist = d
        end
    end

    return closest
end

local function getSpawnPart(container)
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            return v
        end
    end
    return nil
end

local function teleportTo(part)
    if character and character:FindFirstChild("HumanoidRootPart") and part then
        character.HumanoidRootPart.CFrame = part.CFrame + Vector3.new(0,5,0)
    end
end

local function prepareModel(model, position)
    for _,v in pairs(model:GetDescendants()) do
        if v:IsA("BasePart") then
            v.Anchored = true
            v.CanCollide = true
        end
    end

    if model:IsA("Model") then
local spawnPart = workspace:FindFirstChild("ModelSpawn")
if spawnPart then
    model:PivotTo(spawnPart.CFrame)
else
    model:PivotTo(CFrame.new(position))
end
    end
end

local function insertModel(assetId)
    local id = tonumber(assetId)
    if not id then return end

    local success, objects = pcall(function()
        return game:GetObjects("rbxassetid://"..id)
    end)

    if not success or not objects or #objects == 0 then return end

    local model = objects[1]
    model.Parent = workspace
    prepareModel(model, getExtremelyFarPosition())
    currentModel = model
end

insertModel(1740922704)

--[[
    WARNING: Heads up! This script has not been verified by ScriptBlox. Use at your own risk!
]]
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()

player.CharacterAdded:Connect(function(c)
    character = c
end)

local currentModel = nil
local guiVisible = true

local function getSafePosition()
    local parts = {}
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end

    local spawnPart = nil
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            spawnPart = v
            break
        end
    end

    local spawnPos = spawnPart and spawnPart.Position or Vector3.zero
    local center = Vector3.zero
    if #parts > 0 then
        for _,p in pairs(parts) do
            center += p.Position
        end
        center = center / #parts
    end

    local mid = (spawnPos + center) / 1

    local safeOffset = Vector3.new(
        math.random(-500,500),
        math.random(-500,500),
        math.random(-500,500)
    )

    return mid + safeOffset
end

local function getExtremelyFarPosition()
    local spawnPart = workspace:FindFirstChild("ModelSpawn")
    if spawnPart and spawnPart:IsA("BasePart") then
        return spawnPart.Position
    end
    
    return Vector3.new(461.00, 17, 5.97) -- fallback position
end

local function getAllParts(container)
    local parts = {}
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end
    return parts
end

local function getCenterPart(container)
    local parts = getAllParts(container)
    if #parts == 0 then return nil end

    local total = Vector3.zero
    for _,p in pairs(parts) do
        total += p.Position
    end

    local center = total / #parts
    local closest = parts[1]
    local dist = (closest.Position - center).Magnitude

    for _,p in pairs(parts) do
        local d = (p.Position - center).Magnitude
        if d < dist then
            closest = p
            dist = d
        end
    end

    return closest
end

local function getSpawnPart(container)
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            return v
        end
    end
    return nil
end

local function teleportTo(part)
    if character and character:FindFirstChild("HumanoidRootPart") and part then
        character.HumanoidRootPart.CFrame = part.CFrame + Vector3.new(0,5,0)
    end
end

local function prepareModel(model, position)
    for _,v in pairs(model:GetDescendants()) do
        if v:IsA("BasePart") then
            v.Anchored = true
            v.CanCollide = true
        end
    end

    if model:IsA("Model") then
local spawnPart = workspace:FindFirstChild("ModelSpawn")
if spawnPart then
    model:PivotTo(spawnPart.CFrame)
else
    model:PivotTo(CFrame.new(position))
end
    end
end

local function insertModel(assetId)
    local id = tonumber(assetId)
    if not id then return end

    local success, objects = pcall(function()
        return game:GetObjects("rbxassetid://"..id)
    end)

    if not success or not objects or #objects == 0 then return end

    local model = objects[1]
    model.Parent = workspace
    prepareModel(model, getExtremelyFarPosition())
    currentModel = model
end

insertModel(1740922704)

--[[
    WARNING: Heads up! This script has not been verified by ScriptBlox. Use at your own risk!
]]
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()

player.CharacterAdded:Connect(function(c)
    character = c
end)

local currentModel = nil
local guiVisible = true

local function getSafePosition()
    local parts = {}
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end

    local spawnPart = nil
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            spawnPart = v
            break
        end
    end

    local spawnPos = spawnPart and spawnPart.Position or Vector3.zero
    local center = Vector3.zero
    if #parts > 0 then
        for _,p in pairs(parts) do
            center += p.Position
        end
        center = center / #parts
    end

    local mid = (spawnPos + center) / 1

    local safeOffset = Vector3.new(
        math.random(-500,500),
        math.random(-500,500),
        math.random(-500,500)
    )

    return mid + safeOffset
end

local function getExtremelyFarPosition()
    local spawnPart = workspace:FindFirstChild("ModelSpawn")
    if spawnPart and spawnPart:IsA("BasePart") then
        return spawnPart.Position
    end
    
    return Vector3.new(446.00, 7, 5.97) -- fallback position
end

local function getAllParts(container)
    local parts = {}
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end
    return parts
end

local function getCenterPart(container)
    local parts = getAllParts(container)
    if #parts == 0 then return nil end

    local total = Vector3.zero
    for _,p in pairs(parts) do
        total += p.Position
    end

    local center = total / #parts
    local closest = parts[1]
    local dist = (closest.Position - center).Magnitude

    for _,p in pairs(parts) do
        local d = (p.Position - center).Magnitude
        if d < dist then
            closest = p
            dist = d
        end
    end

    return closest
end

local function getSpawnPart(container)
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            return v
        end
    end
    return nil
end

local function teleportTo(part)
    if character and character:FindFirstChild("HumanoidRootPart") and part then
        character.HumanoidRootPart.CFrame = part.CFrame + Vector3.new(0,5,0)
    end
end

local function prepareModel(model, position)
    for _,v in pairs(model:GetDescendants()) do
        if v:IsA("BasePart") then
            v.Anchored = true
            v.CanCollide = true
        end
    end

    if model:IsA("Model") then
local spawnPart = workspace:FindFirstChild("ModelSpawn")
if spawnPart then
    model:PivotTo(spawnPart.CFrame)
else
    model:PivotTo(CFrame.new(position))
end
    end
end

local function insertModel(assetId)
    local id = tonumber(assetId)
    if not id then return end

    local success, objects = pcall(function()
        return game:GetObjects("rbxassetid://"..id)
    end)

    if not success or not objects or #objects == 0 then return end

    local model = objects[1]
    model.Parent = workspace
    prepareModel(model, getExtremelyFarPosition())
    currentModel = model
end

insertModel(1740922704)

--[[
    WARNING: Heads up! This script has not been verified by ScriptBlox. Use at your own risk!
]]
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()

player.CharacterAdded:Connect(function(c)
    character = c
end)

local currentModel = nil
local guiVisible = true

local function getSafePosition()
    local parts = {}
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end

    local spawnPart = nil
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            spawnPart = v
            break
        end
    end

    local spawnPos = spawnPart and spawnPart.Position or Vector3.zero
    local center = Vector3.zero
    if #parts > 0 then
        for _,p in pairs(parts) do
            center += p.Position
        end
        center = center / #parts
    end

    local mid = (spawnPos + center) / 1

    local safeOffset = Vector3.new(
        math.random(-500,500),
        math.random(-500,500),
        math.random(-500,500)
    )

    return mid + safeOffset
end

local function getExtremelyFarPosition()
    local spawnPart = workspace:FindFirstChild("ModelSpawn")
    if spawnPart and spawnPart:IsA("BasePart") then
        return spawnPart.Position
    end
    
    return Vector3.new(446.00, 7, 10.97) -- fallback position
end

local function getAllParts(container)
    local parts = {}
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end
    return parts
end

local function getCenterPart(container)
    local parts = getAllParts(container)
    if #parts == 0 then return nil end

    local total = Vector3.zero
    for _,p in pairs(parts) do
        total += p.Position
    end

    local center = total / #parts
    local closest = parts[1]
    local dist = (closest.Position - center).Magnitude

    for _,p in pairs(parts) do
        local d = (p.Position - center).Magnitude
        if d < dist then
            closest = p
            dist = d
        end
    end

    return closest
end

local function getSpawnPart(container)
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            return v
        end
    end
    return nil
end

local function teleportTo(part)
    if character and character:FindFirstChild("HumanoidRootPart") and part then
        character.HumanoidRootPart.CFrame = part.CFrame + Vector3.new(0,5,0)
    end
end

local function prepareModel(model, position)
    for _,v in pairs(model:GetDescendants()) do
        if v:IsA("BasePart") then
            v.Anchored = true
            v.CanCollide = true
        end
    end

    if model:IsA("Model") then
local spawnPart = workspace:FindFirstChild("ModelSpawn")
if spawnPart then
    model:PivotTo(spawnPart.CFrame)
else
    model:PivotTo(CFrame.new(position))
end
    end
end

local function insertModel(assetId)
    local id = tonumber(assetId)
    if not id then return end

    local success, objects = pcall(function()
        return game:GetObjects("rbxassetid://"..id)
    end)

    if not success or not objects or #objects == 0 then return end

    local model = objects[1]
    model.Parent = workspace
    prepareModel(model, getExtremelyFarPosition())
    currentModel = model
end

insertModel(1740922704)

--[[
    WARNING: Heads up! This script has not been verified by ScriptBlox. Use at your own risk!
]]
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()

player.CharacterAdded:Connect(function(c)
    character = c
end)

local currentModel = nil
local guiVisible = true

local function getSafePosition()
    local parts = {}
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end

    local spawnPart = nil
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            spawnPart = v
            break
        end
    end

    local spawnPos = spawnPart and spawnPart.Position or Vector3.zero
    local center = Vector3.zero
    if #parts > 0 then
        for _,p in pairs(parts) do
            center += p.Position
        end
        center = center / #parts
    end

    local mid = (spawnPos + center) / 1

    local safeOffset = Vector3.new(
        math.random(-500,500),
        math.random(-500,500),
        math.random(-500,500)
    )

    return mid + safeOffset
end

local function getExtremelyFarPosition()
    local spawnPart = workspace:FindFirstChild("ModelSpawn")
    if spawnPart and spawnPart:IsA("BasePart") then
        return spawnPart.Position
    end
    
    return Vector3.new(431.00, -3, 10.97) -- fallback position
end

local function getAllParts(container)
    local parts = {}
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end
    return parts
end

local function getCenterPart(container)
    local parts = getAllParts(container)
    if #parts == 0 then return nil end

    local total = Vector3.zero
    for _,p in pairs(parts) do
        total += p.Position
    end

    local center = total / #parts
    local closest = parts[1]
    local dist = (closest.Position - center).Magnitude

    for _,p in pairs(parts) do
        local d = (p.Position - center).Magnitude
        if d < dist then
            closest = p
            dist = d
        end
    end

    return closest
end

local function getSpawnPart(container)
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            return v
        end
    end
    return nil
end

local function teleportTo(part)
    if character and character:FindFirstChild("HumanoidRootPart") and part then
        character.HumanoidRootPart.CFrame = part.CFrame + Vector3.new(0,5,0)
    end
end

local function prepareModel(model, position)
    for _,v in pairs(model:GetDescendants()) do
        if v:IsA("BasePart") then
            v.Anchored = true
            v.CanCollide = true
        end
    end

    if model:IsA("Model") then
local spawnPart = workspace:FindFirstChild("ModelSpawn")
if spawnPart then
    model:PivotTo(spawnPart.CFrame)
else
    model:PivotTo(CFrame.new(position))
end
    end
end

local function insertModel(assetId)
    local id = tonumber(assetId)
    if not id then return end

    local success, objects = pcall(function()
        return game:GetObjects("rbxassetid://"..id)
    end)

    if not success or not objects or #objects == 0 then return end

    local model = objects[1]
    model.Parent = workspace
    prepareModel(model, getExtremelyFarPosition())
    currentModel = model
end

insertModel(1740922704)

--[[
    WARNING: Heads up! This script has not been verified by ScriptBlox. Use at your own risk!
]]
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()

player.CharacterAdded:Connect(function(c)
    character = c
end)

local currentModel = nil
local guiVisible = true

local function getSafePosition()
    local parts = {}
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end

    local spawnPart = nil
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            spawnPart = v
            break
        end
    end

    local spawnPos = spawnPart and spawnPart.Position or Vector3.zero
    local center = Vector3.zero
    if #parts > 0 then
        for _,p in pairs(parts) do
            center += p.Position
        end
        center = center / #parts
    end

    local mid = (spawnPos + center) / 1

    local safeOffset = Vector3.new(
        math.random(-500,500),
        math.random(-500,500),
        math.random(-500,500)
    )

    return mid + safeOffset
end

local function getExtremelyFarPosition()
    local spawnPart = workspace:FindFirstChild("ModelSpawn")
    if spawnPart and spawnPart:IsA("BasePart") then
        return spawnPart.Position
    end
    
    return Vector3.new(431.00, -3, 5.97) -- fallback position
end

local function getAllParts(container)
    local parts = {}
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end
    return parts
end

local function getCenterPart(container)
    local parts = getAllParts(container)
    if #parts == 0 then return nil end

    local total = Vector3.zero
    for _,p in pairs(parts) do
        total += p.Position
    end

    local center = total / #parts
    local closest = parts[1]
    local dist = (closest.Position - center).Magnitude

    for _,p in pairs(parts) do
        local d = (p.Position - center).Magnitude
        if d < dist then
            closest = p
            dist = d
        end
    end

    return closest
end

local function getSpawnPart(container)
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            return v
        end
    end
    return nil
end

local function teleportTo(part)
    if character and character:FindFirstChild("HumanoidRootPart") and part then
        character.HumanoidRootPart.CFrame = part.CFrame + Vector3.new(0,5,0)
    end
end

local function prepareModel(model, position)
    for _,v in pairs(model:GetDescendants()) do
        if v:IsA("BasePart") then
            v.Anchored = true
            v.CanCollide = true
        end
    end

    if model:IsA("Model") then
local spawnPart = workspace:FindFirstChild("ModelSpawn")
if spawnPart then
    model:PivotTo(spawnPart.CFrame)
else
    model:PivotTo(CFrame.new(position))
end
    end
end

local function insertModel(assetId)
    local id = tonumber(assetId)
    if not id then return end

    local success, objects = pcall(function()
        return game:GetObjects("rbxassetid://"..id)
    end)

    if not success or not objects or #objects == 0 then return end

    local model = objects[1]
    model.Parent = workspace
    prepareModel(model, getExtremelyFarPosition())
    currentModel = model
end

insertModel(1740922704)

--[[
    WARNING: Heads up! This script has not been verified by ScriptBlox. Use at your own risk!
]]
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()

player.CharacterAdded:Connect(function(c)
    character = c
end)

local currentModel = nil
local guiVisible = true

local function getSafePosition()
    local parts = {}
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end

    local spawnPart = nil
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            spawnPart = v
            break
        end
    end

    local spawnPos = spawnPart and spawnPart.Position or Vector3.zero
    local center = Vector3.zero
    if #parts > 0 then
        for _,p in pairs(parts) do
            center += p.Position
        end
        center = center / #parts
    end

    local mid = (spawnPos + center) / 1

    local safeOffset = Vector3.new(
        math.random(-500,500),
        math.random(-500,500),
        math.random(-500,500)
    )

    return mid + safeOffset
end

local function getExtremelyFarPosition()
    local spawnPart = workspace:FindFirstChild("ModelSpawn")
    if spawnPart and spawnPart:IsA("BasePart") then
        return spawnPart.Position
    end
    
    return Vector3.new(454.95, 44.25, -48.23) -- fallback position
end

local function getAllParts(container)
    local parts = {}
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end
    return parts
end

local function getCenterPart(container)
    local parts = getAllParts(container)
    if #parts == 0 then return nil end

    local total = Vector3.zero
    for _,p in pairs(parts) do
        total += p.Position
    end

    local center = total / #parts
    local closest = parts[1]
    local dist = (closest.Position - center).Magnitude

    for _,p in pairs(parts) do
        local d = (p.Position - center).Magnitude
        if d < dist then
            closest = p
            dist = d
        end
    end

    return closest
end

local function getSpawnPart(container)
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            return v
        end
    end
    return nil
end

local function teleportTo(part)
    if character and character:FindFirstChild("HumanoidRootPart") and part then
        character.HumanoidRootPart.CFrame = part.CFrame + Vector3.new(0,5,0)
    end
end

local function prepareModel(model, position)
    for _,v in pairs(model:GetDescendants()) do
        if v:IsA("BasePart") then
            v.Anchored = true
            v.CanCollide = true
        end
    end

    if model:IsA("Model") then
local spawnPart = workspace:FindFirstChild("ModelSpawn")
if spawnPart then
    model:PivotTo(spawnPart.CFrame)
else
    model:PivotTo(CFrame.new(position))
end
    end
end

local function insertModel(assetId)
    local id = tonumber(assetId)
    if not id then return end

    local success, objects = pcall(function()
        return game:GetObjects("rbxassetid://"..id)
    end)

    if not success or not objects or #objects == 0 then return end

    local model = objects[1]
    model.Parent = workspace
    prepareModel(model, getExtremelyFarPosition())
    currentModel = model
end

insertModel(315702380)
]=],
	-- from mckenziii/city-islands
	["city-islands"] = [=[
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()

player.CharacterAdded:Connect(function(c)
    character = c
end)

local currentModel = nil
local guiVisible = true

local function getSafePosition()
    local parts = {}
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end

    local spawnPart = nil
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            spawnPart = v
            break
        end
    end

    local spawnPos = spawnPart and spawnPart.Position or Vector3.zero
    local center = Vector3.zero
    if #parts > 0 then
        for _,p in pairs(parts) do
            center += p.Position
        end
        center = center / #parts
    end

    local mid = (spawnPos + center) / 1

    local safeOffset = Vector3.new(
        math.random(-500,500),
        math.random(-500,500),
        math.random(-500,500)
    )

    return mid + safeOffset
end

local function getExtremelyFarPosition()
    local spawnPart = workspace:FindFirstChild("ModelSpawn")
    if spawnPart and spawnPart:IsA("BasePart") then
        return spawnPart.Position
    end
    
    return Vector3.new(-1561, 80, -551.5) -- fallback position
end

local function getAllParts(container)
    local parts = {}
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end
    return parts
end

local function getCenterPart(container)
    local parts = getAllParts(container)
    if #parts == 0 then return nil end

    local total = Vector3.zero
    for _,p in pairs(parts) do
        total += p.Position
    end

    local center = total / #parts
    local closest = parts[1]
    local dist = (closest.Position - center).Magnitude

    for _,p in pairs(parts) do
        local d = (p.Position - center).Magnitude
        if d < dist then
            closest = p
            dist = d
        end
    end

    return closest
end

local function getSpawnPart(container)
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            return v
        end
    end
    return nil
end

local function teleportTo(part)
    if character and character:FindFirstChild("HumanoidRootPart") and part then
        character.HumanoidRootPart.CFrame = part.CFrame + Vector3.new(0,5,0)
    end
end

local function prepareModel(model, position)
    for _,v in pairs(model:GetDescendants()) do
        if v:IsA("BasePart") then
            v.Anchored = true
            v.CanCollide = true
        end
    end

    if model:IsA("Model") then
local spawnPart = workspace:FindFirstChild("ModelSpawn")
if spawnPart then
    model:PivotTo(spawnPart.CFrame)
else
    model:PivotTo(CFrame.new(position))
end
    end
end

local function insertModel(assetId)
    local id = tonumber(assetId)
    if not id then return end

    local success, objects = pcall(function()
        return game:GetObjects("rbxassetid://"..id)
    end)

    if not success or not objects or #objects == 0 then return end

    local model = objects[1]
    model.Parent = workspace
    prepareModel(model, getExtremelyFarPosition())
    currentModel = model
end

insertModel(11486778910)
]=],
	-- from mckenziii/racetrack
	["racetrack"] = [=[
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()

player.CharacterAdded:Connect(function(c)
    character = c
end)

local currentModel = nil
local guiVisible = true

local function getSafePosition()
    local parts = {}
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end

    local spawnPart = nil
    for _,v in pairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            spawnPart = v
            break
        end
    end

    local spawnPos = spawnPart and spawnPart.Position or Vector3.zero
    local center = Vector3.zero
    if #parts > 0 then
        for _,p in pairs(parts) do
            center += p.Position
        end
        center = center / #parts
    end

    local mid = (spawnPos + center) / 1

    local safeOffset = Vector3.new(
        math.random(-500,500),
        math.random(-500,500),
        math.random(-500,500)
    )

    return mid + safeOffset
end

local function getExtremelyFarPosition()
    local spawnPart = workspace:FindFirstChild("ModelSpawn")
    if spawnPart and spawnPart:IsA("BasePart") then
        return spawnPart.Position
    end
    
    return Vector3.new(1473.5, -70.97, -1120.5) -- fallback position
end

local function getAllParts(container)
    local parts = {}
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") then
            table.insert(parts,v)
        end
    end
    return parts
end

local function getCenterPart(container)
    local parts = getAllParts(container)
    if #parts == 0 then return nil end

    local total = Vector3.zero
    for _,p in pairs(parts) do
        total += p.Position
    end

    local center = total / #parts
    local closest = parts[1]
    local dist = (closest.Position - center).Magnitude

    for _,p in pairs(parts) do
        local d = (p.Position - center).Magnitude
        if d < dist then
            closest = p
            dist = d
        end
    end

    return closest
end

local function getSpawnPart(container)
    for _,v in pairs(container:GetDescendants()) do
        if v:IsA("BasePart") and string.find(string.lower(v.Name),"spawn") then
            return v
        end
    end
    return nil
end

local function teleportTo(part)
    if character and character:FindFirstChild("HumanoidRootPart") and part then
        character.HumanoidRootPart.CFrame = part.CFrame + Vector3.new(0,5,0)
    end
end

local function prepareModel(model, position)
    for _,v in pairs(model:GetDescendants()) do
        if v:IsA("BasePart") then
            v.Anchored = true
            v.CanCollide = true
        end
    end

    if model:IsA("Model") then
local spawnPart = workspace:FindFirstChild("ModelSpawn")
if spawnPart then
    model:PivotTo(spawnPart.CFrame)
else
    model:PivotTo(CFrame.new(position))
end
    end
end

local function insertModel(assetId)
    local id = tonumber(assetId)
    if not id then return end

    local success, objects = pcall(function()
        return game:GetObjects("rbxassetid://"..id)
    end)

    if not success or not objects or #objects == 0 then return end

    local model = objects[1]
    model.Parent = workspace
    prepareModel(model, getExtremelyFarPosition())
    currentModel = model
end

insertModel(115595982148147)
]=],
	-- from mckenziii/smoke-your-lungs-out
	["smoke-your-lungs-out"] = [=[
--[[ smoke break ]] return(function(...)local o={"\086\083\088\080\049\105\061\061";"\080\121\098\061","\106\118\051\106\066\104\115\084\072\110\061\061","\069\048\077\112","\107\065\122\072\099\116\122\080\079\109\061\061","\108\088\101\079\121\049\070\116\084\099\050\101\104\053\097\078\048\118\050\108";"\108\113\110\119\122\122\070\074\080\105\061\061","\113\065\109\111\048\084\110\112\053\122\104\067\106\087\051\116";"\098\053\043\082\083\049\116\103\072\057\069\075";"\105\081\052\068\055\106\122\105";"\100\099\086\083\114\081\109\061";"\108\076\048\106\098\120\068\047\049\122\050\073";"\073\055\110\114\097\048\086\102\083\109\061\061","\047\112\074\101\113\075\083\089\109\052\101\061","\065\105\084\086\103\068\069\106\122\072\097\090\088\104\057\087\053\078\066\110\082\113\107\098\114\066\073\086\098\097\061\061","\049\113\082\071\051\111\070\065";"\057\101\112\114";"\090\104\113\079\049\113\070\111\072\097\117\070\107\108\082\072\054\053\049\051\083\097\061\061","\068\081\070\073","\105\116\118\080\110\112\101\085\043\082\104\108","\065\120\089\106\073\083\047\050\112\081\052\061";"\053\112\067\075\108\101\048\104\048\054\070\118\086\111\115\104","\077\066\071\047\105\105\061\061","\104\100\050\057","\077\120\108\043\121\101\099\066\103\110\061\061";"\067\047\053\089\047\106\053\081\112\115\043\047\047\072\113\071\076\107\110\061";"\074\106\113\078\066\103\054\088\066\104\110\111\114\056\048\049\119\076\050\051\116\105\061\061";"\048\101\110\053","\086\073\047\107","\118\102\106\050\103\110\061\061";"\076\073\069\106\056\109\061\061";"\099\119\117\075\073\070\116\111\076\047\080\081\079\057\097\079\100\116\082\113\049\088\119\057\085\087\113\088\085\053\075\076\090\071\119\112\053\074\075\086\090\043\119\074\082\072\047\065\102\080\087\117";"\084\080\053\115","\074\051\069\082\112\119\114\105\072\117\055\120\107\097\061\061","\082\086\080\097\082\113\099\067\090\075\079\121","\119\071\081\043\068\057\084\071\047\106\088\047\119\057\048\087\068\109\061\061","\050\055\119\054\100\107\053\076\076\107\054\087\112\080\100\066\076\082\114\061";"\116\085\048\079\109\079\122\081\050\079\051\115";"\076\113\084\048\083\072\101\050\070\068\075\115\099\111\043\101\101\048\081\097\099\110\061\061","\099\048\117\088\079\100\109\057\114\110\061\061";"\070\043\081\107\109\115\090\117\068\100\108\114\049\055\052\073\119\097\061\061";"\098\066\075\109\067\109\061\061","\056\114\054\049\120\090\076\085\112\116\079\086\102\053\071\100\083\070\069\068\116\054\114\061","\065\120\090\078\116\106\108\089\109\122\115\061";"\049\111\097\057\080\109\061\061","\107\111\043\110\075\080\098\061","\090\051\102\052\083\105\061\061","\079\051\110\052","\089\085\050\069\084\074\106\117\113\047\101\107\074\073\118\075\099\069\079\049\071\105\061\061","\072\052\056\106";"\113\054\052\066\072\056\071\112\112\117\055\052\099\088\054\049\052\106\055\101\043\110\061\061","\103\109\114\068","\076\075\075\088\090\105\061\061","\076\067\118\077\049\048\110\074";"\056\103\104\049\098\077\105\061","\110\104\047\114";"\066\097\051\081","\051\087\087\114\078\066\071\097\071\075\086\079\116\090\116\049\048\101\118\100\098\109\061\061","\116\081\084\076\055\065\065\090\054\097\061\061";"\050\052\100\082","\119\069\050\061","\097\107\108\050\065\048\080\085\068\048\108\120\097\105\061\061","\083\102\053\102\103\120\075\117\106\110\061\061","\073\120\083\109\083\120\070\061","\100\073\114\108\106\121\047\103\121\052\077\107\103\074\110\061","\079\088\098\101\097\098\071\054\049\109\061\061","\102\116\073\114\115\068\122\071\104\051\101\103\107\105\061\061";"\109\100\098\098\068\076\112\105\051\114\089\061";"\117\057\088\048\082\105\051\120\076\065\075\043\107\109\061\061","\068\051\047\099\077\068\118\061";"\084\087\120\089\055\072\111\113\083\100\070\089\108\105\061\061";"\055\068\114\110\107\110\072\110\110\110\105\080\119\109\061\061";"\087\078\078\086\090\101\051\061";"\084\053\103\089\090\103\069\073\055\069\051\061";"\071\101\098\061";"\084\117\101\085\118\048\105\061","\070\114\055\056\068\055\081\088\076\075\055\102\070\080\049\100\108\115\097\061";"\089\043\078\097","\081\086\074\068","\057\047\069\099\068\067\078\051\097\098\116\073","\070\068\087\087\076\090\119\056\108\068\090\070\112\057\121\111\067\097\061\061";"\120\107\108\065\106\105\061\061";"\108\072\121\066\108\047\043\078\053\071\052\061","\120\121\052\074";"\088\043\085\122\079\079\082\069\057\054\118\122\105\122\089\061","\082\071\122\097";"\103\070\119\077\112\070\090\120\102\070\085\106\087\080\105\061","\086\106\099\109\119\114\048\104\116\053\101\122\082\082\054\102\121\111\078\116","\119\049\090\056\107\054\098\114\056\068\119\081","\107\054\072\113\109\104\118\057\119\120\090\083";"\105\048\070\076\066\080\089\061";"\101\122\047\080\074\118\110\061","\102\115\120\070\043\097\061\061","\120\078\099\088";"\054\073\106\053\118\099\070\118\051\074\049\112\118\118\112\085","\097\071\088\102";"\043\069\074\055\082\066\108\080\052\056\105\081\098\105\061\061","\074\043\103\069\118\120\073\051\098\105\061\061","\049\112\053\051\048\048\086\097\049\089\115\061";"\069\065\088\088\051\055\057\112","\076\051\051\068\074\081\050\061";"\104\097\065\110\105\109\061\061","\119\076\120\090";"\117\101\090\087\047\072\113\115\119\071\108\107\116\114\043\116";"\050\047\108\107\117\082\119\107\117\101\053\075\109\075\121\088";"\053\075\043\088\108\072\119\089","\068\120\109\077";"\112\097\067\111";"\118\116\065\050\082\080\116\078\066\105\061\061","\098\104\075\111\122\047\105\061";"\116\047\113\090\098\071\119\111\049\072\108\055\068\075\115\101\100\109\061\061","\067\047\090\101\117\110\061\061","\112\078\101\089\055\071\052\073\082\079\106\047\048\085\120\101\118\111\072\053\048\097\061\061";"\072\100\102\047\079\074\081\105\066\050\120\088\070\049\047\069\080\086\104\100\054\097\061\061";"\081\083\077\090\057\048\084\085\107\110\061\061";"\107\119\070\072\052\051\118\061";"\049\072\100\107\108\080\087\056\112\109\061\061","\050\083\098\053\121\114\119\067\107\054\108\111\047\109\120\082\114\098\085\117\102\107\074\074\113\113\073\087\098\087\076\051\104\109\061\061","\115\080\055\114\100\115\121\047\067\057\113\076\076\099\108\105\047\097\061\061","\097\090\073\098","\102\109\122\087\072\109\061\061";"\071\043\121\113\053\071\049\088\108\072\090\078\067\072\115\061";"\112\100\098\102\074\105\061\061";"\104\084\088\104","\111\049\085\066","\068\050\090\055\113\101\121\099\121\097\061\061";"\105\048\108\103\101\051\109\073\051\056\116\057\107\117\103\088\051\066\118\074";"\099\047\090\087\090\056\099\048\079\109\061\061","\069\076\105\074\078\109\105\083","\112\122\122\078\101\110\117\107\076\097\061\061";"\081\121\119\070\120\049\071\075\080\049\077\114\116\105\061\061","\119\088\077\105";"\055\119\120\086\065\114\114\061";"\043\074\065\085\089\105\061\061","\071\066\052\056\048\105\061\061";"\115\075\100\101\109\075\121\073\053\109\061\061";"\047\108\075\056\121\105\061\061";"\074\088\108\075","\071\049\066\072\057\110\050\061","\053\100\097\108\112\090\071\090\066\069\080\121\087\067\053\107\055\047\053\116","\109\076\054\108\082\052\118\068\065\113\056\084\076\107\076\120\071\049\084\098\077\049\111\056\057\117\109\097\110\109\061\061","\083\086\099\116\104\110\061\061","\105\115\097\079\085\116\113\085\102\114\108\099","\057\074\068\105";"\090\052\079\075\079\119\079\097\057\117\105\061";"\098\082\054\049\076\068\108\078\067\107\049\073\070\101\055\082";"\117\114\087\069\049\107\108\076\067\101\090\119\108\055\108\106\070\109\061\061";"\054\116\119\082","\047\081\120\103\068\109\106\076\067\114\056\115\090\118\114\118\087\100\075\079\108\055\098\061";"\043\119\112\106\079\105\052\054\105\106\090\051","\116\057\100\051\116\110\061\061";"\072\043\085\099\119\084\081\117\048\071\086\089\116\079\112\073\047\113\097\069\080\116\114\061";"\066\065\119\102";"\110\051\106\107\099\097\061\061","\115\053\115\048\055\088\114\061","\053\115\049\109\068\090\054\071\047\103\053\056\115\106\090\068\100\110\061\061","\107\069\090\071\113\057\108\072\107\080\071\074\118\105\061\061","\087\111\066\055\080\071\102\067\122\068\075\086","\049\057\055\073\053\100\119\055\098\103\053\055\098\097\061\061";"\100\090\100\050\112\071\053\088\108\106\087\109\100\099\119\055\119\071\106\061","\067\072\100\066";"\117\083\085\107","\102\097\108\052\109\043\098\071\106\114\080\101\122\110\055\051","\057\120\076\090\106\082\087\055\105\084\110\061";"\107\115\117\115\122\113\114\111\102\085\070\061","\105\077\074\056\087\055\083\102\065\105\061\061";"\117\099\115\066\086\043\120\077\105\097\061\061","\054\088\089\111\109\121\105\056\068\057\074\085";"\103\100\054\119\102\117\107\099\120\121\089\090\099\051\087\052\103\081\075\101\079\110\061\061","\050\057\121\088\051\080\088\121\076\104\087\111\057\107\054\106";"\049\077\106\104\105\109\105\105\073\117\112\052\102\105\080\116\073\113\119\099";"\051\084\111\112\110\105\061\061","\085\085\070\103\120\114\065\065\097\047\100\107\098\117\069\056\104\071\086\098\120\088\107\100\105\066\056\073\073\074\043\110\075\050\106\061","\114\065\081\119";"\118\100\106\106\086\105\061\061","\050\047\113\076\089\106\070\075\070\050\101\110\106\105\057\117\087\109\061\061","\073\081\086\106\119\118\066\084\088\088\115\061";"\113\066\115\069\111\120\098\115\111\097\061\061","\119\101\067\079\122\099\097\061","\043\114\109\115\098\121\100\104\069\112\107\048","\098\072\119\088\067\072\105\061","\055\075\088\122\118\082\114\083\122\097\061\061","\108\115\106\051\072\108\052\061","\120\099\112\108";"\104\056\114\061","\056\109\049\043\114\066\108\078\073\101\118\061","\073\103\047\070\112\090\073\073\102\105\061\061","\104\109\111\100\043\073\108\105\051\069\104\107\100\115\072\097\084\116\053\047\113\119\076\076\050\085\055\098\107\113\097\109\103\076\120\077\067\105\113\086\078\050\085\051\055\107\101\107\099\098\087\101\077\054\043\120\068\087\089\061","\052\066\051\055\076\050\052\061","\112\112\076\101\090\102\070\085\068\097\061\061";"\079\043\099\056\047\085\070\108\048\110\061\061";"\115\108\057\122\097\110\061\061";"\107\104\119\111\074\066\121\069\075\097\061\061";"\122\054\118\082\072\069\075\050\106\080\103\113\114\051\088\084";"\104\047\114\055\115\072\107\111\057\076\106\085\050\083\069\088";"\111\099\114\122\097\105\061\061";"\050\090\120\054","\108\072\090\107\117\105\061\061";"\079\100\090\101\111\110\061\061";"\053\085\115\053","\073\043\084\054\080\105\061\061","\071\072\043\074\077\105\061\061";"\099\101\049\051\109\090\048\050\050\107\100\071\099\055\053\099\052\113\088\050\075\083\086\051\109\086\078\089\043\074\107\122\114\081\049\088\084\122\073\114\105\049\120\083\116\085\081\100\100\097\110\081\080\105\055\072\085\052\048\120\075\075\118\061";"\070\043\108\117\050\103\053\050\068\082\088\109\050\057\084\069\070\110\061\061";"\119\052\116\115\086\048\085\061";"\084\081\089\083","\122\057\067\102\084\109\061\061";"\102\055\067\066","\100\049\071\107","\053\071\119\050\050\103\055\073\117\106\043\057\076\057\097\084","\111\075\073\105\053\104\098\047\076\065\114\061";"\109\103\119\078\119\071\055\081\053\072\090\118\109\055\119\079\117\097\061\061","\087\098\072\122\078\105\061\061","\057\097\099\122\067\085\101\074\068\056\080\118\050\054\084\101\102\105\061\061";"\101\070\083\098","\090\103\047\048\106\105\061\061","\056\107\109\061","\118\053\068\071\106\066\115\117\057\056\079\049";"\053\082\119\043\050\097\061\061";"\049\103\081\043\100\089\065\121\116\107\122\075\088\110\061\061","\100\104\107\114\108\110\061\061","\080\076\052\087\110\069\110\081\099\109\061\061","\051\118\102\069","\069\116\102\082\105\105\061\061";"\088\050\103\104\073\107\073\057\052\100\054\069","\122\056\043\049","\106\113\057\087\078\083\112\112\069\079\101\055\071\097\061\061";"\067\110\121\067\084\097\061\061";"\075\072\052\052";"\100\075\090\081\108\110\061\061","\049\101\081\055\047\102\049\101\119\103\087\076\050\071\049\100","\077\051\118\113\043\079\104\119\080\081\078\081\077\089\097\107\113\097\061\061","\043\121\074\087\107\074\067\105\122\110\061\061","\077\077\078\104\087\105\061\061","\085\085\052\105\106\090\051\083\056\078\068\110\043\121\097\116\102\070\108\101\116\082\081\047\086\101\114\112\108\110\061\061";"\078\114\068\102\100\102\055\106\072\109\114\049\055\118\077\067\049\118\088\053\113\047\115\088\116\118\073\090\089\109\061\061";"\109\098\067\109\104\108\110\061","\077\101\051\067\120\055\054\109\110\068\056\103\098\105\076\117\102\086\075\121\057\110\061\061","\050\054\120\080\053\097\061\061";"\119\098\089\054";"\086\057\067\079\066\102\088\120","\049\049\108\099\114\079\073\073\082\097\101\061";"\108\112\107\120\081\086\088\083\052\111\115\082\079\104\087\049";"\054\110\109\099\100\087\120\088\120\072\074\122","\082\109\108\086\085\098\050\090\099\105\061\061";"\051\053\089\116\055\070\084\117\076\098\106\085","\053\105\055\055\122\120\069\103\073\105\061\061";"\117\082\116\098\119\053\051\111\057\099\076\103";"\100\115\049\081\067\109\061\061";"\074\080\084\112\101\118\112\114";"\075\079\069\070\105\090\106\049\050\110\061\061","\079\098\043\114\116\105\061\061","\081\105\057\107\077\052\087\051\074\109\061\061","\121\083\052\107\102\110\061\061";"\078\079\077\066\121\110\061\061";"\109\106\089\067","\054\052\122\119\119\101\049\053\082\105\061\061";"\101\090\077\120","\054\081\076\076\115\122\082\120\086\117\098\061","\116\053\111\073\121\105\100\072\080\111\069\068\119\098\078\067","\102\072\052\065\082\111\051\061";"\072\120\098\113\100\076\068\056\080\081\077\086\081\110\057\075","\069\109\043\076\043\057\105\072\122\070\104\112\112\097\061\061";"\100\072\090\113\098\072\100\073\052\114\049\055\108\072\100\099\108\072\100\106\052\109\061\061";"\101\104\114\105\115\097\061\061","\106\083\075\074\055\076\090\113\085\067\107\113\112\050\110\061","\100\101\097\098\088\050\083\101";"\050\051\112\069\115\067\111\047\082\097\061\061";"\107\068\073\082";"\076\099\050\084","\049\072\097\043\117\080\100\117\070\055\053\055\116\072\052\075","\108\073\048\071\090\105\061\061","\072\055\043\072\108\110\061\061","\077\068\101\051","\115\081\049\111\088\066\105\103\082\067\072\118\081\108\053\078\054\079\049\078";"\048\100\077\050\054\118\098\099\054\075\101\103\049\109\061\061";"\089\114\099\113\066\065\099\057\051\122\048\121\117\110\061\061","\050\075\121\066\050\075\090\101","\119\076\110\109\106\065\066\072\090\080\054\066\117\054\050\057\090\086\090\047\043\081\081\075\090\109\061\061","\068\100\075\098\077\080\077\081\086\119\051\061","\086\083\115\074","\075\120\120\071\118\110\061\061","\108\071\043\114\103\120\071\068\068\043\114\070\090\057\072\078\077\047\117\050\054\109\061\061";"\080\067\086\074\102\056\119\080\053\110\061\061","\081\065\089\077\065\065\104\079","\052\097\052\069\083\053\101\072\065\118\082\054\099\116\051\078\051\114\073\098\067\113\084\083\076\052\121\082\085\080\110\066\077\102\079\122","\073\070\120\066\087\109\061\061","\054\076\071\104\057\050\052\079\080\111\081\117\112\086\111\051";"\107\066\119\101";"\076\047\084\107\108\072\090\066\050\075\115\061";"\081\043\079\119\107\053\112\111\097\068\085\061","\081\107\066\108\102\066\109\054\075\109\061\061";"\115\082\049\056\098\110\061\061";"\098\080\087\081\067\103\109\061";"\076\082\079\047\112\086\078\087\075\115\097\055\066\072\074\081\047\055\086\053\120\105\061\061";"\116\121\057\047\116\110\061\061","\055\088\087\052\116\115\047\113\070\051\077\084\081\105\061\061","\074\085\047\052\069\110\061\061","\050\068\103\049\066\097\061\061";"\055\076\080\080\118\074\118\061";"\112\052\109\066";"\070\099\119\055\119\043\053\118\049\043\088\055\053\103\049\071\053\075\085\061";"\115\085\074\051\115\075\082\113\104\109\061\061","\112\078\048\122\118\105\061\061";"\115\107\049\075\119\043\054\080\049\106\119\078\098\075\081\101";"\113\050\079\121\056\105\061\061";"\107\085\073\118","\119\112\054\043\101\048\089\061","\121\054\074\080\120\072\114\111\090\043\110\061","\080\112\107\050\070\070\051\061","\087\110\052\098\102\070\048\043\089\070\105\085\117\097\061\061";"\098\116\088\075\052\053\069\085\069\053\118\056\089\109\061\061","\055\113\114\061";"\074\056\069\116\115\110\061\061","\114\043\112\074\052\066\101\061","\103\106\068\104";"\107\112\049\056\104\048\077\089\113\068\117\111\100\078\080\082\109\083\085\061";"\077\101\114\108\052\085\098\061";"\080\073\090\067\113\110\061\061";"\117\085\071\082\111\120\112\057\119\098\120\116\109\098\115\061";"\077\087\074\111","\071\043\121\085\053\047\118\061";"\119\047\089\077\098\109\061\061","\117\077\055\071\097\099\043\098\107\109\110\061","\070\106\070\113\085\121\056\108\100\050\053\057\074\087\109\075";"\079\078\075\097";"\070\110\083\051\076\097\061\061","\098\080\100\101\068\082\100\101";"\112\070\068\051\122\065\088\108\117\106\112\043\073\083\071\088\050\065\085\107\054\052\118\101";"\107\089\120\055";"\112\079\050\097";"\107\116\053\119\080\084\087\051\051\056\051\061","\116\090\070\118\076\090\081\080\116\114\090\090\067\047\121\116\068\102\098\061";"\071\074\121\052";"\079\101\107\051\114\050\115\061","\071\099\083\079\119\049\089\107\084\073\118\061";"\101\103\118\047\074\069\083\057\119\111\050\061","\077\071\116\054\115\101\105\061","\051\086\082\113\105\122\113\077\098\097\083\076\084\122\112\050";"\085\117\115\081\077\106\088\071\112\107\098\110\103\103\089\061";"\115\085\071\113\107\105\061\061","\113\101\107\110\082\065\088\103\056\050\115\061";"\080\067\049\066\116\072\098\061";"\108\068\074\082\112\119\047\066\086\097\061\061","\072\117\069\047";"\057\088\086\109\120\111\083\113\104\043\106\078\079\052\112\050\120\084\052\061";"\097\110\118\113\109\068\069\048\104\073\080\047";"\100\054\086\085\079\078\110\061";"\043\107\082\050";"\103\048\106\116\057\120\101\084\072\110\061\061";"\115\043\100\114\108\057\052\048\076\100\087\049\067\055\049\118\119\107\109\061","\057\081\097\053\088\075\053\075\104\097\061\061";"\049\114\119\120\108\072\118\061","\052\081\070\105","\117\069\118\067\112\065\055\055\080\112\115\081\050\068\089\061";"\098\066\072\081\107\105\061\061";"\049\097\085\082\079\053\085\054\086\097\061\061","\071\089\069\098","\054\097\077\120\097\083\066\102\099\066\102\119\054\057\068\067\052\107\072\090\052\077\115\061";"\121\069\122\050\069\110\056\085\072\109\115\110\106\080\102\116\090\089\121\078\087\078\122\120\057\109\053\106\104\110\061\061","\069\082\106\112\057\047\119\118\065\121\101\086\068\082\075\083\114\066\069\122\073\047\098\073\075\109\061\061","\043\097\051\055\054\074\110\061";"\083\069\120\047\054\105\061\061";"\081\071\118\080\047\121\085\061";"\116\051\089\076\099\053\049\121\099\109\061\061","\057\085\082\086\067\049\085\110\104\087\121\066\107\087\113\067\104\120\099\100\082\105\061\061";"\049\098\112\085\066\071\112\076\118\047\051\061","\057\120\076\082\079\097\088\079\118\109\061\061";"\080\112\100\109\085\119\043\099\117\100\110\061";"\084\054\118\057\107\103\119\120\110\113\115\088","\068\057\113\071\119\103\089\043\068\082\049\115\068\043\081\106","\110\104\048\099\103\119\089\061","\097\106\105\051\053\105\061\061";"\081\088\069\098\109\097\121\083\076\081\109\061","\084\104\051\101\097\080\113\119\089\086\097\116\066\051\113\047\114\053\050\061","\049\100\087\107\076\043\088\076\076\106\109\105\098\114\049\101\076\082\110\061";"\116\097\061\061","\050\082\049\081\119\107\110\105\049\071\119\076\100\114\087\120","\121\055\065\073\090\084\053\078\069\090\110\061","\122\069\072\065\066\066\117\072\110\090\080\084\066\109\065\118\098\075\116\078\075\118\114\061";"\111\104\097\053\083\086\082\108\112\051\101\050";"\109\115\114\084\100\101\088\109\070\043\049\073\067\047\088\056\109\075\101\061","\074\112\057\098\047\109\061\061";"\085\065\097\122\106\110\061\061","\054\085\086\097\066\077\078\090\116\108\098\061";"\086\055\112\078\120\072\082\111\105\071\110\061";"\070\066\108\104\097\079\105\061","\115\069\086\111\088\054\117\078\070\109\061\061","\049\119\054\102";"\110\081\105\047\049\076\119\115";"\121\122\102\085\069\054\114\099\117\072\117\073","\079\099\066\082\079\088\079\068\104\120\114\050\056\117\050\061";"\085\082\088\078\074\110\061\061","\076\043\054\104\067\103\090\106\070\100\088\109\053\055\049\056\068\082\109\061","\089\054\069\080","\043\086\050\077\090\110\061\061";"\068\077\071\117\105\066\070\103";"\098\075\100\101\067\047\100\101\050\071\049\088\050\057\048\055";"\048\075\079\069\098\090\098\112\116\099\115\061","\055\085\117\043\054\109\061\061";"\083\074\099\113\082\117\086\122\065\097\061\061";"\072\052\079\076\106\067\114\043\120\050\085\061";"\108\075\121\073\117\082\119\105\050\047\119\055";"\053\119\080\100\085\104\097\057\057\073\103\071\074\078\067\087\086\114\097\118\069\105\061\061";"\075\102\108\122\114\090\056\102";"\056\122\101\081","\079\070\079\108\090\084\116\076\069\105\061\061","\043\097\057\075";"\051\043\052\104\053\056\090\090\065\104\109\108\047\110\061\061","\057\120\078\100\103\098\067\043\077\047\047\066";"\067\047\088\082\053\115\088\068\047\047\121\105\049\100\100\084","\115\043\097\101\108\102\053\054\068\047\043\074\100\075\084\049\108\110\061\061","\098\113\114\101","\118\086\071\083\106\066\049\107\078\109\061\061","\097\111\097\054\117\112\056\080\065\090\067\114\071\089\077\121\052\057\076\119\108\097\061\061","\115\070\049\077\104\069\110\051\075\053\105\077";"\068\103\100\113\050\057\100\073\115\075\100\048\108\047\100\066\050\075\115\061";"\111\054\098\068","\056\087\106\043\054\073\050\065\050\118\102\111\078\069\115\061","\068\106\053\069\049\043\088\066\098\103\053\054\116\100\054\102","\071\072\082\076\099\054\052\061","\109\075\121\085\067\082\087\068\053\071\090\043\053\047\084\099\053\109\061\061";"\080\106\081\047\116\086\114\102\116\109\109\084\087\106\082\072\105\082\090\116\104\113\048\069\084\089\075\106\067\075\070\081\085\070\097\112\089\105\061\061";"\052\077\102\056\117\073\086\111\121\110\061\061","\074\043\056\104\077\087\117\084\078\109\061\061";"\112\109\051\081\053\074\098\061","\050\103\055\101\053\109\061\061","\106\112\071\081\090\053\078\118\074\105\061\061","\082\116\087\076\112\105\054\049\056\113\114\074\067\110\061\061","\073\067\075\121\053\068\104\090\102\049\118\061";"\082\081\050\065\066\073\105\115\043\068\049\053\079\051\114\061";"\121\087\066\089\043\078\049\069\048\097\061\061","\082\099\110\106","\120\073\047\048\119\085\108\109\068\113\105\075\105\089\043\117\083\110\061\061";"\098\121\051\072";"\088\048\048\099\055\089\079\102\090\057\103\107\106\083\083\120\069\122\099\072\100\066\051\072\111\121\121\101\057\105\061\061","\043\118\103\047\104\055\097\056\050\109\061\061";"\050\071\072\109","\048\083\112\081\107\115\082\086\114\102\097\049\068\100\065\087\066\120\097\061";"\053\106\090\069\117\106\088\047\108\071\054\099\076\057\048\069\098\043\089\061";"\070\099\099\066\077\097\061\061";"\106\071\116\084\089\088\051\087\078\082\056\109\086\053\052\061","\071\121\086\043\074\087\105\107\103\071\084\051\048\068\065\053\088\073\105\110\109\110\061\061";"\090\080\090\048\100\119\073\049\049\115\120\117";"\065\081\052\073\078\114\119\072\077\068\111\057\049\054\089\122","\072\088\090\087\072\053\084\081\113\110\061\061","\079\057\065\121\121\052\066\048\120\105\061\061";"\088\119\066\105\075\097\061\061";"\103\107\103\119\111\047\089\069\049\121\106\118\101\084\110\118\052\051\084\050\107\105\061\061","\109\065\097\061";"\088\111\043\078\109\069\117\087\079\051\099\065\098\109\061\061","\047\075\072\051\050\053\069\103\087\049\086\051\086\110\061\061","\113\099\122\057\110\119\053\098\089\066\066\056\084\105\061\061","\082\079\078\088\109\114\050\115\052\074\119\119\121\121\056\078\088\108\066\100\077\075\097\080\082\079\121\107\071\052\102\076\074\088\105\061","\074\114\074\111\077\083\122\104\098\116\109\061";"\075\056\075\121\088\047\118\085\114\097\061\061","\121\117\113\100\108\109\061\061","\122\069\117\090";"\057\057\114\083\047\110\061\061","\067\069\057\078\114\105\061\061";"\101\119\119\116\050\090\074\075","\068\069\099\049","\081\068\112\048\104\117\081\067\078\105\110\049\121\082\098\072\099\075\054\078\077\066\115\061";"\071\043\121\103\050\105\061\061";"\068\103\100\113\050\057\100\073\115\057\090\066\053\075\115\061","\116\114\081\075\112\057\121\109\050\047\115\073\119\071\087\118\070\105\061\061","\047\050\110\098\105\113\121\097\109\080\097\086\106\072\098\061";"\109\075\121\066\067\057\100\099\108\110\061\061";"\121\066\099\076","\106\117\109\067\102\121\102\120\071\097\065\088\065\086\048\099","\070\071\083\068\049\099\107\081\104\097\113\101";"\050\103\049\087\068\071\100\070\067\100\119\107\119\047\053\107\116\109\061\061","\117\109\075\108\098\053\067\114\072\079\090\116\097\097\061\061";"\083\110\071\109\082\110\061\061";"\098\084\052\099\052\105\114\061";"\111\075\071\047";"\072\073\097\070\114\114\076\082\107\110\061\061";"\116\047\049\050\050\047\087\055\109\055\081\120\119\107\049\075\050\097\061\061","\114\101\120\051\099\085\101\061";"\076\106\050\073\049\107\049\105\117\099\100\119\098\057\049\109";"\066\121\085\079","\078\099\078\071\081\090\107\110";"\108\072\121\107\108\080\087\081\067\057\098\061","\083\055\109\068";"\111\086\118\101";"\082\108\120\055\122\109\061\061","\054\056\098\073\049\080\101\077\090\097\061\061";"\100\110\090\083\109\101\113\080\051\051\110\078\079\105\087\119\108\090\108\050\111\084\089\112\057\116\116\112\113\097\061\061","\108\114\043\082\076\107\088\071\053\047\090\109\100\090\087\053\049\110\061\061";"\056\056\068\119\066\097\061\061","\048\050\117\086\069\065\054\084\071\073\054\077";"\111\056\119\098\088\110\071\055","\072\057\100\122\068\090\120\069\070\051\098\061";"\103\099\118\103\112\115\098\100\109\117\101\084\099\077\112\119\105\074\117\055";"\078\122\048\055\114\057\106\082\066\110\108\114\071\106\119\089";"\054\107\119\080\085\066\056\081\076\119\053\098\074\053\049\065\086\097\061\061";"\047\110\116\053\070\056\113\074\078\071\110\065\051\100\102\052\048\088\048\078\108\115\051\061";"\104\118\056\117\087\049\119\070\085\097\061\061","\067\049\114\066\067\075\054\072\098\053\087\043","\049\057\055\066\053\114\053\081\098\103\119\101\109\075\088\081\067\072\109\061","\084\067\120\043\068\122\078\081\104\105\108\118\072\074\108\071\074\103\090\097\109\110\061\061";"\072\111\113\088\109\111\068\089","\113\073\121\086\082\082\079\087","\113\088\072\087";"\075\109\047\049";"\081\112\116\113\072\107\065\116\098\109\061\061","\056\097\056\116";"\070\069\078\077\086\120\070\061";"\098\115\083\100\077\099\081\043\111\105\061\061";"\050\085\075\121\049\119\118\070\075\105\061\061","\054\105\043\076\086\105\061\061";"\117\099\104\120\055\097\061\061";"\082\055\108\076\120\065\057\074\113\102\098\061","\053\118\110\105\076\066\121\119\088\105\114\061";"\047\111\097\050\048\085\105\061";"\107\114\077\050\083\097\107\102\053\054\052\115\079\097\061\061","\067\090\116\105\078\048\079\114";"\055\111\090\068\100\090\090\083\115\070\056\050","\114\119\047\057\079\098\047\068\075\083\118\073\101\050\050\056\120\115\081\079\098\097\061\061";"\065\076\069\116\087\051\065\068";"\119\114\079\084\099\101\089\061";"\101\121\105\104\072\117\114\061","\117\086\081\111","\053\089\111\109","\098\056\056\097","\065\090\080\073";"\106\076\101\108";"\108\066\086\114\055\073\053\066\065\097\061\061","\048\087\114\114\087\043\055\097\078\110\061\061","\051\080\055\090\078\119\054\077\072\051\080\052\084\110\061\061","\053\057\048\056\067\082\052\061","\048\051\100\104\118\074\114\117\100\054\052\052\107\083\065\119\054\117\074\067\081\115\054\055\112\083\081\078\082\081\109\061","\072\119\104\084\048\088\077\057\104\121\111\106\107\099\055\118\105\057\065\077\089\110\061\061","\090\047\051\081\069\050\086\122\122\105\061\061";"\050\104\103\107";"\069\114\052\097\122\084\103\057","\110\075\106\052\080\099\113\077\067\112\057\113\073\122\099\109\107\109\061\061";"\115\106\055\049\076\072\055\048\067\099\088\071\108\101\114\043\070\043\106\061","\098\057\090\066\053\072\121\113";"\104\115\084\109\071\086\085\089","\068\115\084\079\067\100\053\122\098\101\048\100\119\068\049\049\117\105\061\061";"\098\057\100\113\067\082\053\055","\101\056\074\104\069\106\100\067\114\077\111\082\073\048\118\061","\073\073\043\067\047\116\073\050\084\050\076\047\056\090\115\112\085\087\089\083\054\079\110\066\084\099\047\079\072\119\053\057\120\105\061\061";"\065\112\078\103\055\111\121\074\076\108\079\075\119\109\061\061","\077\065\076\056\083\043\085\082";"\047\110\050\117\073\078\106\061","\070\065\050\061";"\089\051\110\118","\071\110\071\069\053\105\061\061";"\089\077\107\101\075\084\083\083\112\115\098\066\083\102\055\109\073\051\074\116\051\049\071\049\115\066\121\119\116\111\114\055\072\051\047\097\089\110\061\061";"\079\112\051\043\113\069\052\075\119\115\109\061";"\119\097\056\057","\050\107\100\074\112\072\049\114\047\102\100\057\067\047\121\068";"\099\073\082\077\116\075\122\116\087\105\061\061","\052\115\051\067\047\047\051\078\101\077\078\088\108\077\116\088\065\119\078\111\065\080\097\121\098\081\056\075\070\053\088\107\074\049\051\116\105\108\076\086\113\078\074\083\086\088\110\051\077\078\118\083\109\103\099\105\097\098\110\088\069\122\056\100\073\122\109\121\049\079\106\061","\109\074\052\101\077\068\119\121\117\097\104\104\068\098\116\065\119\071\070\101\109\077\106\078\048\082\069\115\047\102\065\099\057\114\079\102\069\052\112\077\050\105\061\061";"\112\047\108\103\067\071\054\120\115\106\108\099\053\099\090\078","\111\079\070\068\066\102\119\086\065\097\061\061","\112\088\055\080";"\057\097\049\082\057\109\061\061","\073\067\106\107\103\086\117\103\114\052\048\072\081\073\115\115\053\117\080\115\052\069\113\049\121\053\111\047\056\054\114\070\087\052\076\070\050\100\115\102\112\087\088\103";"\073\111\080\110\101\081\109\056\088\109\061\061","\073\050\088\097";"\097\068\074\065\082\087\075\068\121\076\050\061","\101\047\100\122\108\105\061\061","\074\107\115\049";"\099\066\107\053\077\114\073\078\074\105\061\061","\068\114\102\113\067\050\097\061","\079\068\053\065\078\088\074\054\109\053\070\061";"\076\056\114\067";"\083\099\109\080\078\074\103\069\116\077\056\113\047\057\075\052\089\084\073\100\115\105\061\061","\049\075\100\101\115\075\100\073\108\057\055\099\053\109\061\061";"\084\122\106\061";"\088\098\049\115";"\097\098\084\051\113\110\061\061";"\088\084\122\077";"\104\051\104\107\088\070\043\048\118\053\098\073\055\105\061\061","\076\071\119\054";"\103\056\049\108";"\112\107\051\109\104\071\113\074\048\050\073\065\117\080\051\069\098\097\061\061";"\107\052\081\089\102\088\118\049\098\111\118\077\043\083\115\065\115\066\105\066\105\075\050\061";"\079\065\052\057";"\085\081\071\055";"\099\070\120\083","\047\073\120\047\089\050\119\065\111\113\073\054\090\070\078\116","\097\107\108\081","\105\056\111\108\072\048\083\087\081\072\090\113\098\097\061\061";"\113\078\070\050\116\121\068\067","\072\102\090\098\066\083\085\090\103\087\103\051\069\085\085\061";"\104\087\085\069\056\055\119\090\090\112\054\051\120\105\100\086\072\097\061\061";"\111\055\108\099\051\054\065\048\098\082\070\061","\097\087\079\109\087\105\118\061","\119\080\056\082\098\115\108\114\071\069\086\078","\075\076\067\106\109\050\089\079\084\097\061\061";"\104\113\050\084\106\081\088\120\047\110\061\061";"\106\085\076\086\110\055\049\071\068\070\072\070\079\082\085\053\117\099\075\109","\120\080\104\122\086\115\111\098\082\111\083\103\117\085\068\104\065\119\071\051\075\105\061\061";"\074\043\070\099\047\078\050\073\068\108\114\061";"\082\054\116\115\099\109\061\061","\068\073\113\056\077\109\061\061","\119\066\105\105\121\085\076\070\052\113\090\076\089\109\061\061","\083\100\097\112\113\109\061\061","\079\084\088\101\120\074\106\061","\119\103\112\048\077\119\083\117\116\109\061\061","\100\080\081\066\100\115\081\055\098\047\100\056\108\047\053\078\047\106\101\061","\103\086\120\056\080\076\109\061";"\082\054\108\116\080\090\067\073\055\108\120\113";"\070\048\109\097\050\080\098\061";"\090\121\071\055\078\110\061\061";"\111\098\067\083\077\081\048\104\090\078\071\121\117\077\090\053\043\097\061\061";"\100\047\085\075\070\101\048\079\067\071\108\105\068\075\055\102","\112\057\121\082\106\105\076\080\107\115\097\061","\112\083\106\118\075\078\087\050\111\051\055\051\090\097\061\061";"\055\114\102\082\079\116\057\053\113\082\055\082","\098\075\100\101\050\075\048\081\098\072\087\056\050\071\087\106","\080\117\070\066\054\122\109\061";"\065\101\083\067\055\054\050\108";"\115\101\084\105\076\100\090\053\049\106\113\084\112\072\097\073\049\110\061\061","\070\066\087\050\053\100\071\049\084\097\061\061";"\083\076\073\116\114\069\056\070\105\098\057\119\113\049\109\061","\043\114\069\075\082\051\051\075\056\071\067\102\107\099\113\069\070\086\076\053\043\110\061\061","\109\078\053\049\114\104\080\079\101\057\103\073\054\079\105\097\082\110\061\061";"\111\097\088\068\108\079\065\114\111\072\098\074\085\104\053\119\117\049\116\043\076\110\061\061";"\098\078\067\057\053\109\061\061","\066\098\109\084\088\110\061\061";"\073\080\054\083\088\121\068\070\050\112\082\098\070\085\068\086\076\072\084\122\107\105\061\061","\055\076\065\057","\079\077\089\065\116\087\116\073";"\065\108\118\072\082\057\067\069\122\100\120\073","\072\111\068\052\105\076\077\068\050\109\061\061";"\078\098\085\122";"\111\113\099\080\070\089\120\119\080\119\066\065";"\073\089\114\090\107\105\061\061","\053\090\114\056\077\071\049\088\100\050\107\047";"\102\097\086\111";"\067\103\081\102\108\057\100\117\116\115\049\073\050\068\090\101";"\122\103\106\050\043\105\114\061";"\049\075\100\101\109\075\088\081\067\072\049\073\053\047\118\061";"\065\077\103\051\069\054\079\120","\071\100\100\106\069\122\098\061","\051\052\056\119\102\122\070\074\111\109\061\061","\072\070\056\089\081\111\075\079\047\083\120\120\080\110\115\071\114\083\116\098\070\065\114\061";"\054\089\106\066\071\120\049\079\100\077\055\120\105\107\103\054\043\075\072\117\067\057\115\089\105\043\090\072\053\081\081\056\068\054\106\077\107\112\073\100\073\082\051\053\072\075\053\071\120\110\061\061","\068\106\074\107\066\075\103\057\084\115\103\103\113\048\121\088\071\066\043\115\104\098\112\112\111\114\122\080";"\050\043\122\102\047\065\109\106\099\097\061\061","\081\108\052\061";"\052\090\098\048\054\072\104\086\109\090\083\106\067\085\100\120\067\117\069\085\071\047\069\053\077\097\061\061";"\078\084\051\109\052\050\067\050";"\109\112\108\053","\118\115\078\078\081\120\067\117\110\082\056\080\075\055\085\086\074\073\101\087\115\115\054\072\089\100\114\116\105\097\086\043\117\072\114\072\065\053\105\099\122\078\109\112\076\043\075\043\114\088\082\073\111\049\072\074\110\054\053\074\119\067\078\070\100\105\061\061","\108\049\121\075","\109\101\053\073\050\047\043\055";"\068\116\051\052\100\079\048\111\109\110\061\061","\070\115\121\089\070\068\049\120\053\047\108\122\109\055\081\054\098\075\097\061";"\079\099\112\082\053\105\061\061";"\089\109\097\068\097\085\100\111\101\105\109\103\072\107\050\061","\109\043\108\114\067\043\090\118\053\072\055\090\067\102\108\081\100\115\106\061";"\071\085\072\114","\109\118\048\074\073\097\061\061";"\108\072\090\078\067\072\115\061";"\120\052\048\115\118\086\115\053\088\057\050\061","\079\043\116\070","\122\053\066\084\083\085\122\116\065\105\049\097\057\105\061\061","\054\055\085\110\117\080\073\085\055\097\061\061","\101\056\066\048\100\082\117\103\079\074\074\052\100\066\100\066\068\072\101\061","\067\113\055\076","\100\080\108\055\053\047\084\087\067\057\053\056","\102\098\043\111\050\109\061\061";"\102\081\118\117\085\109\061\061";"\099\048\065\117\074\072\079\105\122\109\061\061","\068\068\048\106\048\073\090\079\108\111\101\108","","\108\101\081\072\116\047\088\122\115\082\090\052\109\057\113\050","\113\114\098\054\043\098\066\110\103\097\061\061";"\055\051\078\081\073\055\089\061";"\104\120\106\117","\053\071\087\073\067\082\052\061";"\109\099\110\101\068\080\055\048\119\047\088\099";"\071\043\121\081\067\057\049\055\112\110\061\061","\108\069\089\116\082\109\061\061";"\122\073\119\066\082\120\048\052\109\119\110\061";"\052\084\119\074\077\110\061\061","\049\109\103\089\069\111\071\076";"\052\103\097\116\049\054\049\088","\054\087\073\054\071\069\077\080\069\114\115\061";"\070\080\119\117\049\099\088\117\116\090\119\054\112\080\119\057","\057\066\082\043\075\110\061\061","\098\114\080\051\082\107\065\072","\072\067\083\121\120\054\121\053\072\104\101\113\056\086\090\068\115\050\074\087\115\054\047\113\065\120\081\066\111\078\083\068\109\114\100\087\087\097\061\061";"\068\112\115\061";"\087\086\107\104\120\101\085\108\108\050\099\099\080\049\102\053\105\073\047\067\043\097\061\061","\115\089\068\084\111\081\109\061";"\097\078\122\102\100\098\051\061","\102\115\077\078";"\070\122\074\118\073\112\049\121\081\053\070\075","\074\122\112\053\106\105\078\067\090\105\061\061","\053\068\055\076\119\057\084\069\050\047\121\118\067\072\053\105\108\110\061\061";"\102\067\120\068\052\054\081\053\066\103\047\068\104\113\075\112\101\051\067\079\114\109\061\061","\108\047\084\105\050\047\119\122","\068\072\121\088\053\114\090\066\117\047\043\088\108\072\055\056\067\097\061\061","\120\100\069\080";"\089\105\120\115\114\086\085\056\083\105\073\050\047\117\074\122\055\085\071\048","\109\082\087\055\050\071\049\055","\108\072\055\099\117\105\061\061";"\109\109\097\069\081\085\047\116\100\118\077\114";"\102\101\053\054\049\054\083\073\122\107\106\061","\099\077\071\050\071\090\075\090\057\109\061\061","\115\068\069\122\055\109\110\107\066\117\049\115\110\104\113\050\082\076\111\101\054\050\078\120\090\049\081\089\113\100\086\118\108\109\051\061","\103\115\120\099\107\069\047\117\112\077\051\061";"\069\097\110\079\102\084\070\101","\100\115\049\081\067\068\052\061","\077\075\120\116\118\105\061\061";"\065\105\074\077\067\113\116\086\085\102\050\120\097\097\061\061","\104\097\056\111";"\099\079\047\119";"\049\068\077\117\117\090\106\061";"\067\102\052\061","\071\054\101\050\098\082\115\061";"\068\050\122\116\077\115\081\102\065\089\121\068\104\097\047\116\121\076\101\055\052\056\119\120\065\105\113\115\112\109\061\061","\049\069\117\103\067\111\118\061","\043\090\079\103\122\082\079\121\115\111\118\100\072\081\106\061","\048\112\072\056\112\109\061\061";"\097\116\099\051\089\071\084\068\109\051\088\056\068\097\114\056";"\109\108\069\084\105\085\049\065\087\112\051\061","\087\121\106\090\121\108\100\087\084\114\071\053\052\075\110\051\066\087\100\107\072\097\061\061","\071\074\043\048\121\118\054\098","\098\072\090\081\098\103\070\061";"\078\069\121\071\066\097\061\061","\056\109\049\082\043\097\061\061";"\109\109\111\099\108\054\081\118";"\065\048\050\084\108\068\043\069\076\069\120\120\104\072\118\121\121\051\102\081\051\068\100\076\112\098\051\081\067\105\061\061","\075\114\050\069\102\085\101\061","\054\051\112\048\078\074\105\061";"\074\100\066\109\057\049\099\122\076\100\083\066\121\122\098\061";"\053\066\103\083","\053\043\081\088\119\071\053\055\115\072\081\106\068\071\119\082\070\075\118\061";"\098\051\066\075\048\105\112\056\076\085\085\070\118\067\052\069\108\105\086\049","\100\082\115\107\072\110\048\052\106\053\080\087","\054\117\109\109","\104\066\073\106\101\110\055\090\051\049\086\100\102\068\089\061","\087\071\089\118\067\118\070\061";"\053\100\107\050";"\107\112\080\075\081\080\104\120\117\097\061\061";"\076\072\108\078\070\043\108\087\067\055\053\122\112\047\114\107\076\097\061\061";"\108\090\069\055\087\102\052\088\089\110\061\061";"\115\103\117\106\070\114\106\122\077\101\073\052\105\109\055\108\043\102\052\086\077\105\061\061";"\089\109\071\109\117\097\061\061";"\087\108\086\114\109\055\089\114\074\111\099\113";"\071\089\087\115\084\111\089\055","\073\076\050\104\121\066\081\099\053\077\082\103","\079\080\087\106\048\111\084\068\087\097\078\050\106\112\107\090","\111\071\082\075\111\069\069\115\075\048\085\061";"\069\043\066\104\070\103\116\111\083\049\068\088\070\107\076\057\053\069\085\104\065\049\070\097\047\106\090\106\089\107\114\122\079\076\068\070\066\110\061\061";"\073\086\118\090\048\122\076\072\079\105\061\061","\074\114\098\052\078\105\061\061","\121\076\076\048\100\080\119\102\087\104\099\108\069\086\101\061","\074\049\103\084","\111\055\114\120\105\083\072\105\114\114\070\097\105\077\114\099\106\067\117\043","\085\105\054\118","\109\114\087\043\072\048\074\105\114\070\068\065\078\105\087\083\070\081\112\067\065\073\118\115\104\089\072\070\088\109\061\061";"\071\057\049\079";"\049\047\084\043\067\109\061\061";"\111\075\047\086\078\110\061\061","\110\087\084\111";"\087\047\112\105\051\077\085\061","\054\067\075\053\053\117\085\112\108\069\089\074\074\057\055\118\078\049\102\119\098\105\116\079\089\106\099\104\075\108\113\048\105\086\112\081","\076\122\074\113\047\055\109\108\057\100\116\097\113\050\113\065\101\110\061\061";"\084\082\116\104\071\097\061\061";"\084\075\113\105\112\097\061\061";"\080\069\087\071\071\073\047\108\112\079\089\061";"\109\068\078\048";"\102\078\055\109\057\109\061\061","\057\113\049\069";"\070\043\081\051\087\109\061\061";"\050\078\067\119\121\051\099\048\052\055\084\075","\080\090\078\101\115\079\110\088\119\109\061\061","\047\048\116\066\047\108\057\043\050\073\118\110\065\098\068\097\117\112\100\047\101\077\054\049\051\057\112\121\083\053\112\120\080\104\053\068\099\105\061\061","\102\078\113\054\072\056\054\043\073\106\109\100\056\111\073\049\118\053\081\070\076\105\061\061";"\122\076\097\086\069\111\080\086\103\105\061\061","\066\111\114\090\048\121\103\113\078\085\050\061";"\090\113\086\097\097\111\070\078\099\078\098\061","\067\066\072\057\070\070\088\069\122\114\109\061","\047\101\117\116\065\065\057\056\114\105\061\061","\110\076\065\118","\084\111\087\054\052\089\100\098\106\081\050\053\101\109\061\061","\055\112\047\100\066\116\122\087\057\074\102\054\057\110\061\061";"\121\112\079\101\082\099\071\114\108\110\061\061","\084\043\043\047\089\067\070\049";"\098\122\098\079\081\098\098\101\065\105\061\061";"\112\117\115\101","\066\115\115\067\086\080\106\113\113\105\061\061","\100\057\100\099\108\072\121\073\070\105\061\061";"\047\048\106\090\089\109\061\061","\049\118\107\114\102\122\110\090\043\067\075\043";"\103\076\077\122\057\097\061\061","\117\075\081\088\115\100\090\089\117\090\100\047\053\072\053\105\100\047\070\061","\117\099\087\048\070\068\070\118\116\072\100\117\068\103\053\057";"\112\118\053\051\114\105\061\061";"\102\047\075\082";"\071\077\113\072";"\056\049\072\076\098\085\076\066\090\067\108\070\087\114\101\051\122\090\107\100\122\070\109\100\117\101\055\113\043\097\108\111\080\112\078\055\107\116\069\048\080\119\118\107\111\097\061\061";"\080\097\117\109\055\109\061\061";"\050\070\120\100\052\109\061\061";"\110\118\122\105\052\050\085\061","\119\057\043\088","\118\054\072\121\122\052\082\106","\116\114\081\083\066\111\067\078","\109\075\121\085\067\082\052\107","\116\083\084\049\105\109\075\079","\073\090\112\109\121\065\102\099\054\114\106\061";"\112\087\100\090";"\107\074\089\061","\117\107\090\101\117\101\089\082\117\114\098\084\070\090\087\099";"\080\069\056\122\112\110\061\061","\069\113\122\090\102\073\068\083\043\101\112\106\111\073\051\122\102\101\076\090\089\067\119\100\048\113\114\061","\047\087\085\105\073\084\050\104\068\098\097\079","\080\076\052\120\073\104\047\075\099\109\061\061","\074\118\090\102\076\056\103\090\073\115\090\048\120\087\115\081\065\052\090\104\080\099\057\121\069\120\048\084\051\110\061\061";"\100\100\082\098\072\108\118\072\116\104\114\061";"\048\052\099\090\101\087\104\071\105\109\061\061";"\050\075\088\088\098\097\061\061","\097\084\048\048";"\069\050\114\108\071\047\078\115\082\076\099\114\055\072\065\112\116\051\072\057","\085\103\098\086\054\073\111\079\081\088\083\071\048\115\051\083\057\085\080\087","\090\099\099\068\109\105\061\061","\120\102\109\112\121\105\061\061";"\088\067\102\053\055\073\114\066\057\081\098\050\111\066\057\071\052\102\051\077\084\114\106\102\077\119\055\101\103\054\120\056\112\068\082\109\116\118\085\061","\072\080\070\048\079\109\061\061","\066\043\066\119\072\084\101\072\043\110\114\061";"\114\086\069\074","\103\086\084\110\057\097\109\065\116\106\108\117\047\100\057\115";"\098\082\049\073\117\047\084\103","\053\070\083\107\122\109\061\061";"\089\119\100\050\056\083\066\078\076\105\061\061";"\108\113\056\075\082\048\050\061";"\112\081\088\111\048\119\109\075\119\100\115\061","\099\066\052\053\072\109\061\061","\049\072\055\107\050\075\121\066\067\057\100\099\108\110\061\061","\113\043\075\067\113\053\077\097","\118\112\075\051\113\065\085\085\121\107\098\110\072\081\101\061","\049\072\113\052\109\104\084\051\107\068\065\105\071\078\047\113\049\118\049\074\078\087\117\076\113\099\072\053";"\110\048\097\114\077\069\080\051\083\105\054\057\101\110\061\061","\100\103\120\107","\074\054\066\065\088\065\070\090\108\043\097\053\082\054\048\069\102\101\077\104\054\113\085\061";"\049\051\098\055\049\105\099\106\071\105\061\061","\115\106\109\105\116\047\109\084\117\114\098\105\100\075\049\114\076\110\061\061";"\107\067\109\068\050\081\072\057\047\113\067\084\101\105\061\061";"\108\102\088\109\108\107\088\081\098\090\050\048\112\090\052\118","\067\102\114\061","\053\075\090\113\053\109\061\061","\116\081\104\106\055\097\121\066\057\106\053\057\071\110\061\061","\047\067\068\088\043\115\101\099\065\073\106\084\119\113\115\120\057\054\083\076\121\109\061\061","\102\078\097\054\113\105\061\061","\119\055\054\105\068\115\053\082\108\106\108\115\108\103\055\084","\056\057\084\048","\078\089\109\109\117\106\074\104\098\065\084\106\099\053\114\061";"\117\103\089\048\115\101\121\070\053\107\087\111\070\080\088\111\098\075\070\061","\081\071\098\051\081\115\080\048\103\097\061\061";"\043\067\051\067";"\050\113\106\049\110\100\047\081\048\110\070\061";"\110\066\083\100\120\049\085\061","\066\110\116\073\068\110\061\061";"\116\114\043\085\112\071\087\116\108\099\054\079\108\114\081\081","\098\071\049\087\100\047\100\085\108\101\053\080\100\099\054\104\049\105\061\061","\111\073\110\114\080\105\061\061";"\055\098\097\078\065\119\102\076\112\110\061\061","\109\075\088\088\108\110\061\061","\119\075\118\082\049\055\054\101\116\102\087\085\108\068\053\074\076\109\061\061";"\110\108\087\119";"\071\071\057\070";"\052\122\117\057\057\065\098\061";"\100\057\100\099\108\072\121\073\070\097\061\061","\114\105\108\079\102\065\073\109\080\049\085\061";"\116\078\097\055\053\120\089\081\116\097\061\061","\116\089\047\074\077\097\061\061","\089\054\051\089";"\116\112\090\081\085\082\055\099\090\121\088\065\047\054\121\066\082\108\082\083\084\099\097\053\107\105\098\061","\049\065\069\097\097\076\051\050\116\097\061\061";"\117\107\090\116\049\115\055\075\067\114\084\120\049\057\121\080\053\106\109\061","\115\110\076\117\113\074\088\107";"\100\075\090\081\108\114\053\056\098\106\119\089\117\047\048\106";"\100\082\118\077","\098\090\090\113\109\101\121\100\049\072\085\048\047\102\090\103\098\082\115\061";"\106\050\071\043\121\119\087\122\082\079\119\076\105\118\117\078\089\114\065\122\097\110\061\061","\082\049\108\076\084\109\061\061";"\068\103\100\113\050\057\100\073\115\075\100\048\108\047\100\066\050\075\100\079\053\071\055\105\067\075\055\066\108\110\061\061","\083\082\097\102\053\051\075\056\083\097\050\061";"\115\071\081\107\053\075\048\101\119\075\087\101\070\106\049\113\115\110\061\061","\050\081\071\069\068\109\061\061","\049\057\055\066\053\114\053\081\098\103\119\101\109\075\088\081\067\072\049\111\053\106\119\085\050\071\119\107","\115\072\048\088\112\109\061\061";"\103\082\069\111\120\109\055\121\089\087\102\083\068\121\070\100\116\072\106\065\049\083\120\085\104\113\075\076\089\065\114\074\070\082\104\055\069\074\112\074\048\090\106\071\121\050\112\079\106\105\055\117\049\105\115\053";"\086\076\101\054\054\110\082\074\101\089\070\076\111\113\088\084\066\106\071\056\098\109\061\061","\111\119\071\083","\112\100\082\117\090\115\108\115\052\101\083\111\052\110\061\061","\086\119\077\121\070\082\053\077\089\052\052\061","\067\118\107\117";"\056\104\055\083\083\065\066\043\112\100\052\061","\108\117\069\103"}for S,p in ipairs({{-284648+284649,140128+-139228};{-44464+44465;840571-839937},{895997+-895362;38943-38043}})do while p[-395300-(-395301)]<p[-333793-(-333795)]do o[p[-301450-(-301451)]],o[p[-51027-(-51029)]],p[-972554-(-972555)],p[451598-451596]=o[p[-291832-(-291834)]],o[p[836568-836567]],p[-32820-(-32821)]+(-133805-(-133806)),p[762041-762039]-(663858-663857)end end local function S(S)return o[S+(-41159+101433)]end do local S=o local p=table.insert local f=string.char local r=string.len local m=math.floor local a={["\052"]=-167103-(-167111),X=955408+-955375;l=-488896+488925;u=488345-488319,k=-383188-(-383239),R=-602014+602069;H=77436-77430,["\049"]=-199569-(-199586);i=-1043153+1043201,o=711627+-711612;G=928875-928852;D=-437338+437357,N=-646403-(-646437),O=369098-369087;Z=-560491-(-560496),P=-103178+103185,Q=-460470-(-460511),b=70933-70905,C=87165-87138,p=551908-551878;y=782223+-782162;c=-188459-(-188494),A=-713540-(-713603),["\055"]=119345-119308;x=273305+-273303;g=391073-391034;U=-778075-(-778119),I=-952167+952217;["\048"]=-694583+694632,V=-213560+213619;s=1036069+-1036049,["\054"]=-878037-(-878038),W=-375108-(-375117);["\051"]=-926576+926636;["\047"]=20100+-20078,T=350038-349981;j=837921+-837885,f=-652317-(-652320),S=-54127+54158;q=951172+-951127,Y=762917+-762877;["\056"]=109013-108966,J=595153-595111;K=-293307+293361;B=-771062-(-771108),F=140308+-140296,v=-57063-(-57119),d=479031-479010;t=532822+-532808,["\057"]=-478388-(-478426);L=-303736+303754,a=626482-626450;r=-815172-(-815176);e=353110-353058,w=-43569-(-43582),M=-414148+414210,["\050"]=893112-893088;["\043"]=270718-270665;h=962330-962272,n=-100569-(-100569);z=-575103-(-575146);m=-912294+912310,["\053"]=-442893-(-442918),E=703199+-703189}local y=type local t=string.sub local c=table.concat for o=515939+-515938,#S,358-357 do local M=S[o]if y(M)=="\115\116\114\105\110\103"then local y=r(M)local z={}local j=289798-289797 local T=-415474+415474 local I=-355550-(-355550)while j<=y do local o=t(M,j,j)local S=a[o]if S then T=T+S*(-908869-(-908933))^((723009+-723006)-I)I=I+(-702464-(-702465))if I==228305+-228301 then I=-507250+507250 local o=m(T/(-962528+1028064))local S=m((T%(473655-408119))/(322727+-322471))local r=T%(161113+-160857)p(z,f(o,S,r))T=-738924-(-738924)end elseif o=="\061"then p(z,f(m(T/(-159218+224754))))if j>=y or t(M,j+(-204578-(-204579)),j+(-113775+113776))~="\061"then p(z,f(m((T%(547115+-481579))/(-606995+607251))))end break end j=j+(-610832+610833)end S[o]=c(z)end end end return(function(o,f,r,m,a,y,t,V,h,J,c,p,A,j,z,I,C,D,H,k,U,T,M)U,H,p,M,I,A,D,C,T,J,z,V,c,h,k,j=function(o,S)local f=T(S)local r=function()return p(o,{},S,f)end return r end,function(o,S)local f=T(S)local r=function(r)return p(o,{r},S,f)end return r end,function(p,r,m,a)local I4={}local UR,yR,G,a4,lR,BR,TR,DR,XR,j,I,pR,aR,e,oR,HR,YR,hR,i,xR,g,PR,Y,VR,d,AR,KR,F,t,j4,mR,N,k,T,nR,RR,b,GR,z4,v,IR,QR,iR,fR,qR,l,r4,LR,n,NR,t4,CR,FR,P,B,MR,q,ER,kR,WR,R,zR,M,SR,eR,p4,tR,bR,m4,T4,ZR,y4,M4,Z,jR,S4,vR,Q,w,X,uR,L,x,s,gR,cR,dR,OR,E,O,sR,f4,JR,wR,c4,o4,u,W,rR,K while p do if p<7933392-(-695104)then if p<4598041-88024 then if p<1872582-(-83593)then if p<-455311+1684566 then if p<1589810-1046479 then if p<587559-211250 then if p<-420019+725149 then if p<-570335+834488 then if p<512800+-327817 then j=c[m[-894151+894152]]M=not j t=M p=M and 15717411-(-882516)or 444504+1761860 else t=S(465618-525307)p=o[t]j=c[m[-571531-(-571532)]]T=c[m[-522442+522444]]k=S(-566924-(-507536))t=S(-609656+549689)g=7629883718719-585311 t=p[t]I=T(k,g)N=-489831+13862626988702 M=j[I]X=S(-5339-54099)t=t(p,M)M=c[m[446222+-446219]]I=c[m[673206+-673205]]k=c[m[633898+-633896]]j=S(937073-997113)g=k(X,N)j=M[j]T=I[g]j=j(M,T)T=c[m[157100-157099]]g=S(784890+-844916)I=c[m[728605-728603]]O=S(847338+-906810)X=20106752313901-(-23141)k=I(g,X)Z=1791168395131-(-609223)M=T[k]p=S(-1007484+947812)g=S(709813-769590)k=o[g]X=c[m[-513788-(-513789)]]N=c[m[-178396-(-178398)]]P=N(O,Z)g=X[P]I=k[g]g=c[m[-16712-(-16713)]]X=c[m[598837-598835]]P=S(-399700-(-340170))O=32530227991204-448376 N=X(P,O)p=t[p]k=g[N]T=I[k]p=p(t,j,M,T)t={}p=o[S(-35892+-24170)]end else I,g=j(T,I)p=I and 323559+13686611 or 12675175-173397 end else if p<-877527+1220026 then p=c[m[784122-784113]]p=p and 6553693-(-295964)or 8683832-(-350536)else N=S(923121-983187)T=c[m[-826378+826396]]w=-474540+34862031420693 k=c[m[186776+-186769]]P=12348702628327-(-64655)Z=S(439455-499124)g=c[m[22300-22292]]X=g(N,P)I=k[X]X=S(-634740-(-574912))g=o[X]N=c[m[-424095+424102]]P=c[m[-160080+160088]]O=P(Z,w)P=81477+-81476 X=N[O]p=2595387-863432 k=g[X]O=-458858+458858 N=1000332-1000332 X=-34407+34408 g=k(X,N,P,O)T[I]=g end end else if p<1024695+-532012 then if p<-145171+581063 then if p<660083+-232085 then g=c[m[268182-268181]]P=S(899704-959322)O=28931462735611-717403 p=602471+5988972 X=c[m[695295-695293]]N=X(P,O)k=g[N]T=k else M=nil p=-643395+15229007 c[m[1012160-1012155]]=t end else p=o[S(916917-976401)]t={}end else if p<1172697-629687 then I=S(-543928-(-483678))T=o[I]k=c[m[1033818-1033817]]g=c[m[-525506+525508]]P=27294552350509-699783 N=S(-907641+847422)X=g(N,P)P=-931689+29359762566352 I=k[X]N=S(-803132-(-742924))p=197044+10278752 j=T[I]k=c[m[-986845+986846]]g=c[m[659737-659735]]X=g(N,P)I=k[X]k=c[m[-493151+493154]]T=j(I,k)t=T else P=z()c[P]=t p=c[X]Z=-520870+520935 L=S(-105554+46095)s=S(-390030+329973)O=-33499-(-33502)t=p(O,Z)p=164146+-164146 G=U(3735745-861535,{})O=z()Z=p c[O]=t p=775876-775876 t=o[L]L={t(G)}w=p p={f(L)}t=345578+-345576 L=p p=L[t]t=S(750589-810146)G=p p=o[t]Y=c[T]x=o[s]s=x(G)x=S(-20084-39581)B=Y(s,x)Y={B()}t=p(f(Y))p=-635829+2106237 Y=z()c[Y]=t t=-1033391-(-1033392)B=c[O]x=B B=402457+-402456 s=B B=736326-736326 F=s<B B=t-s end end end else if p<-225039+1065376 then if p<579052-(-173084)then if p<1480142-830417 then if p<1365860-757173 then X=c[m[883274+-883269]]p=X and-876049+9278649 or 867941+4838929 else j=z()t=212259+-212229 p=816882+-816822 M=z()c[M]=p c[j]=t T=668892+-668892 p=-661678+8899491 I=T t=c[M]T=440458-440459 k=T T=683930+-683930 g=k<T T=t-k end else j=S(-786721-(-727193))g=S(-217826+158324)X=4033731695819-(-782987)t=o[j]T=c[m[-690102-(-690105)]]I=c[m[-317903+317907]]k=I(g,X)j=T[k]p=t[j]j=c[m[860012+-860007]]I=c[m[218983+-218977]]g=c[m[983813+-983806]]k=g*M T=I-k t=p(j,T)c[m[424030+-424024]]=t p=c[m[190120+-190112]]j=p()j=c[m[-220745-(-220751)]]T=c[m[569955+-569950]]p=j<=T p=p and-315329+17019566 or 7249858-(-565648)end else if p<988490+-160959 then x=c[j]p=x and 703985+13605495 or-444988+14313163 B=x else N=S(-22589-37325)u=2577795324194-529522 P=731545994224-180892 p=I k=c[m[-1032718-(-1032720)]]g=c[m[-469969-(-469972)]]O=18572353309284-(-382820)X=g(N,P)I=t P=S(-541177+481575)t=k[X]g=c[m[-25767-(-25769)]]X=c[m[-512001-(-512004)]]N=X(P,O)k=g[N]Z=10234876495360-(-953501)O=S(-850000+790410)I[t]=k P=23466770230627-328372 N=S(95499-155044)k=c[m[-844968+844970]]g=c[m[591480+-591477]]X=g(N,P)t=k[X]g=S(-335740+275490)k=false I[t]=k k=o[g]X=c[m[85615-85613]]N=c[m[124049+-124046]]P=N(O,Z)g=X[P]t=k[g]O=S(462279-522297)Z=1582067954784-930176 w=-59167+5827802952120 X=c[m[-35867+35869]]N=c[m[592681-592678]]P=N(O,Z)Z=4245296779337-(-554863)g=X[P]k=t(g,I)g=z()G=764732+1556129306520 c[g]=k t=c[g]O=S(-647422-(-587630))X=c[m[662182-662180]]N=c[m[467329+-467326]]P=N(O,Z)k=X[P]N=c[m[-525099+525101]]Z=S(506911-566319)P=c[m[460247+-460244]]O=P(Z,w)L=S(338438-397971)X=N[O]t[k]=X O=S(133193+-193020)t=c[g]Z=18869305053702-552884 X=c[m[-648912-(-648914)]]N=c[m[-279628+279631]]P=N(O,Z)k=X[P]P=S(-46691-13137)N=o[P]O=c[m[222283-222281]]e=16120212683885-106267 Z=c[m[-440992+440995]]w=Z(L,G)P=O[w]X=N[P]P=-874344+874345 Z=443767+-443766 w=522981+-522981 O=-864780+864780 N=X(P,O,Z,w)t[k]=N t=c[g]X=c[m[605764-605762]]G=12414024349383-(-253901)O=S(1046657+-1106855)Z=484729+33284695103250 N=c[m[-656825-(-656828)]]P=N(O,Z)k=X[P]P=S(647916-707744)N=o[P]O=c[m[-101665-(-101667)]]L=S(734323+-794547)Z=c[m[447153+-447150]]w=Z(L,G)P=O[w]X=N[P]G=92671+9243002611409 O=291547+-291547 P=1007556+-1007556 Z=-762962+762962 w=181225+-181225 N=X(P,O,Z,w)t[k]=N t=c[g]Z=745620+15076926208728 O=S(276806+-336277)L=S(104447-164074)X=c[m[-566341-(-566343)]]N=c[m[428356-428353]]P=N(O,Z)k=X[P]P=S(-475904-(-416173))N=o[P]O=c[m[891924+-891922]]Z=c[m[-224398-(-224401)]]w=Z(L,G)Z=349954-349924 P=O[w]O=601129-601099 X=N[P]P=613324-613144 w=-947449+22386105064881 N=X(P,O,Z)t[k]=N t=c[g]O=S(2460-62268)X=c[m[337462+-337460]]Z=97088+8523477521473 N=c[m[-764963+764966]]P=N(O,Z)k=X[P]X=.7 t[k]=X G=S(932393+-992014)t=c[g]X=c[m[-629747+629749]]O=S(102139+-161976)F=S(-448983-(-388910))Z=14785125613436-140440 N=c[m[686281+-686278]]P=N(O,Z)k=X[P]X=755132-755132 t[k]=X O=S(-970416+910686)t=c[g]Z=16872885814312-(-39561)X=c[m[315612-315610]]N=c[m[-538875-(-538878)]]P=N(O,Z)k=X[P]X=153158-153153 Z=S(-645941+586409)t[k]=X X=S(366370-426620)k=o[X]N=c[m[313656+-313654]]P=c[m[672450+-672447]]O=P(Z,w)X=N[O]w=34891878629525-819486 Z=S(-595970+536576)t=k[X]N=c[m[-125368+125370]]P=c[m[-248482+248485]]O=P(Z,w)X=N[O]Z=S(810029+-869576)w=18664054801560-(-56667)k=t(X,I)X=z()c[X]=k t=c[X]Y=19731959262857-(-292187)N=c[m[-122587+122589]]P=c[m[-708827+708830]]O=P(Z,w)k=N[O]O=S(-339672+279844)P=o[O]Z=c[m[-199944-(-199946)]]w=c[m[-847832+847835]]L=w(G,Y)G=S(715269+-775093)O=Z[L]Z=907029-907029 L=-268410-(-268460)w=-640687+640687 N=P[O]O=733617+-733616 Y=-960267+856610875545 P=N(O,Z,w,L)Z=S(833063+-892629)w=416843+9344170800308 t[k]=P t=c[X]N=c[m[-456300-(-456302)]]P=c[m[-566529+566532]]O=P(Z,w)k=N[O]O=S(-448506+388678)P=o[O]Z=c[m[543853-543851]]w=c[m[226580+-226577]]L=w(G,Y)O=Z[L]N=P[O]O=933358+-933358 L=-39726-(-39726)w=.48 Z=826679+-826679 G=S(-501713-(-441965))P=N(O,Z,w,L)t[k]=P w=24073941548813-742211 t=c[X]N=c[m[-1000672+1000674]]Z=S(-20969+-38810)P=c[m[-914558-(-914561)]]O=P(Z,w)k=N[O]L=11166363808719-(-614528)N=549459+-549458 t[k]=N t=c[X]N=c[m[-332451-(-332453)]]P=c[m[-96988-(-96991)]]w=7778393577047-(-931791)Z=S(691977-751494)O=P(Z,w)Y=22304728001549-787323 k=N[O]w=S(-595006+534812)P=c[m[-530513+530515]]O=c[m[566147+-566144]]Z=O(w,L)N=P[Z]t[k]=N t=c[X]Z=S(-742255+682245)w=11731137718465-(-273557)N=c[m[-788420+788422]]P=c[m[-356264-(-356267)]]O=P(Z,w)k=N[O]O=S(-906758-(-847027))P=o[O]Z=c[m[699726+-699724]]w=c[m[363950+-363947]]L=w(G,Y)O=Z[L]G=S(-453041+392999)w=666071+-665891 Z=312149+-311969 N=P[O]O=-920276-(-920531)P=N(O,Z,w)t[k]=P Y=140503+4653186425759 t=c[X]N=c[m[195157+-195155]]P=c[m[-381070-(-381073)]]B=-252364+21699486794052 w=8584335863775-57410 Z=S(-382773-(-322593))O=P(Z,w)k=N[O]N=.3 t[k]=N Z=S(-40952+-18862)t=c[X]N=c[m[1029227+-1029225]]M=nil w=20967940457129-(-271226)P=c[m[675956-675953]]O=P(Z,w)k=N[O]O=S(883646-943377)P=o[O]Z=c[m[327374-327372]]w=c[m[-558957+558960]]L=w(G,Y)O=Z[L]N=P[O]w=585906+-585906 Z=-518016-(-518016)O=-979238+979338 P=N(O,Z,w)t[k]=P t=c[X]w=27358707478472-425477 N=c[m[311623+-311621]]P=c[m[207392-207389]]Z=S(920870+-980487)Y=S(-714319-(-654554))T=V(T)O=P(Z,w)k=N[O]Z=S(-638515-(-578738))p=o[S(-326002+266399)]O=o[Z]w=c[m[-200774+200776]]L=c[m[431725-431722]]G=L(Y,B)Z=w[G]P=O[Z]Z=c[m[-277900-(-277902)]]B=726289+19886401457947 w=c[m[297478-297475]]Y=23225539778294-(-480073)G=S(322300+-382252)L=w(G,Y)Y=S(-745749-(-685876))O=Z[L]Z=S(-970081+909878)N=P[O]t[k]=N t=c[X]N=c[m[-888804-(-888806)]]P=c[m[258989+-258986]]w=734368+15641104115667 O=P(Z,w)k=N[O]w=31934363950327-(-40223)N=-222699+222725 t[k]=N t=c[X]N=c[m[-779355-(-779357)]]P=c[m[-684154+684157]]Z=S(-723897-(-664306))O=P(Z,w)k=N[O]N=85672-85672 Z=S(142868-202379)t[k]=N w=24807606986498-(-296477)t=c[X]N=c[m[-958046-(-958048)]]P=c[m[67267+-67264]]O=P(Z,w)k=N[O]N=281883+-281877 Z=S(-917383+857511)t[k]=N t=c[m[-205516-(-205524)]]N=c[g]O=o[Z]w=c[m[-227822+227824]]L=c[m[236985-236982]]G=L(Y,B)Z=w[G]P=O[Z]Y=S(519283-579060)G=o[Y]Z=1.2 B=c[m[967817+-967815]]x=c[m[-623222+623225]]s=x(F,u)Y=B[s]L=G[Y]F=8492538836075-(-842503)Y=c[m[522487+-522485]]B=c[m[-112281-(-112284)]]s=S(924705-984862)x=B(s,F)G=Y[x]w=L[G]O=P(Z,w)F=S(233156+-293304)w=c[m[274476-274474]]Y=S(-17603+-42118)B=21442532759668-504180 L=c[m[-317031+317034]]G=L(Y,B)Z=w[G]k=S(424550+-484386)w=-568986+568987 P={[Z]=w}k=t[k]k=k(t,N,O,P)t=S(847496+-907144)t=k[t]t=t(k)t=c[m[745285+-745277]]B=-53607+678118331042 Y=S(-452379+392188)Z=S(280098-339970)N=c[X]O=o[Z]I=nil w=c[m[-155931-(-155933)]]L=c[m[-1017662+1017665]]G=L(Y,B)Z=w[G]P=O[Z]Y=S(-605356-(-545579))G=o[Y]B=c[m[404622+-404620]]Z=-189923+189924.5 x=c[m[865991-865988]]u=20906564181978-(-116269)s=x(F,u)k=S(64166+-124002)Y=B[s]L=G[Y]Y=c[m[589028+-589026]]F=593919+1335086510702 s=S(-194763+134893)B=c[m[-726155-(-726158)]]x=B(s,F)G=Y[x]w=L[G]B=9921121662916-681401 Y=S(-919554+860028)j=nil O=P(Z,w)w=c[m[320999-320997]]L=c[m[577567-577564]]G=L(Y,B)Z=w[G]w=-671696+671697 k=t[k]G=c[m[-917037-(-917039)]]u=S(-324331+264775)s=592204+29430041324604 x=S(-120246-(-60459))Y=c[m[-945987+945990]]B=Y(x,s)L=G[B]B=S(428078+-487906)Y=o[B]x=c[m[487940-487938]]s=c[m[-170671-(-170674)]]F=s(u,e)B=x[F]G=Y[B]s=.42 B=296286-296286 F=-479224+479224 x=-599087-(-599087)Y=G(B,x,s,F)P={[Z]=w;[L]=Y}k=k(t,N,O,P)t=S(-50191+-9457)N=S(-603395+543953)t=k[t]t=t(k)k=o[N]L=26794006503458-(-331930)P=c[m[-660723-(-660725)]]O=c[m[-218722+218725]]w=S(518221+-577769)Z=O(w,L)N=P[Z]t=k[N]P=h(10931386-287671,{g;X,m[811943-811942]})g=V(g)X=V(X)N=1.8 k=t(N,P)t={}end end else if p<1504853-408355 then if p<114998+920806 then if p<1792536-934766 then u=V(u)E=V(E)e=V(e)Q=V(Q)q=nil v=V(v)W=V(W)p=371408+1099000 else t=c[m[-268161+268162]]p=not t p=p and 13021108-(-143708)or-676975+7883856 end else M=M+T k=not I t=M<=j t=k and t k=M>=j k=I and k t=k or t k=12977763-(-717499)p=t and k t=2679513-1027788 p=p or t end else if p<1004831-(-163133)then j=c[m[-568087-(-568096)]]p=j and-791873+10749995 or 1005718+1295596 else w=-280914+9236803000863 X=S(-813344+753094)g=o[X]N=c[m[-766044-(-766046)]]P=c[m[-845801-(-845804)]]Z=S(586051+-645819)O=P(Z,w)Z=S(609376+-669322)X=N[O]k=g[X]w=17532830545798-(-911454)N=c[m[1037843+-1037841]]P=c[m[940583-940580]]Y=44726+18774371185520 G=S(-302259-(-242799))O=P(Z,w)X=N[O]p=600890-(-236523)P=c[m[26663-26656]]Z=c[m[-868295+868297]]w=c[m[-944155+944158]]L=w(G,Y)O=Z[L]N=P[O]g=k(X,N)t=g end end end end else if p<1449722-(-253460)then if p<104774+1257526 then if p<-685690+1988153 then if p<939207+344281 then if p<979724-(-277231)then T=328823-328690 j=c[m[623464+-623462]]M=j*T j=200346+30152096131133 t=M+j j=849418-849417 M=336319+35184371752513 p=t%M c[m[-666593-(-666595)]]=p p=-913966+16077536 M=c[m[-690861-(-690864)]]t=M~=j else t=c[m[190045-190036]]M=t()M=p N=S(827278-886775)P=27547153184929-1033862 j=c[m[-584946+584956]]k=c[m[-679704-(-679709)]]g=c[m[-373126-(-373132)]]T=S(262471+-322511)T=j[T]X=g(N,P)I=k[X]T=T(j,I)p=T and 599482+10294869 or 190629+8667132 t=T end else g=c[m[223604+-223577]]X=S(327929+-387969)X=g[X]L=5354355798248-976683 w=S(695933-755501)P=c[m[218234-218227]]O=c[m[-853646+853654]]G=18604380597856-(-488311)Z=O(w,L)N=P[Z]X=X(g,N)g=c[m[524075+-524048]]L=S(-992377-(-932596))N=S(80790+-140830)N=g[N]O=c[m[-515411-(-515418)]]Z=c[m[-86245-(-86253)]]w=Z(L,G)P=O[w]N=N(g,P)p=X and-81452+14290964 or 999562-(-797127)end else if p<489104+827757 then p=true T=D(705767+8700358,{m[-433675-(-433677)];m[-312125+312128]})c[m[-560351-(-560352)]]=p M=S(-827364+767905)t=o[M]I={t(T)}M=I[-61552+61553]j=I[-462641-(-462643)]t=not M p=t and 11487688-(-933590)or 5531675-728392 else p=o[S(-1039290-(-979854))]t={}end end else if p<1348557-(-340691)then if p<601320+883557 then if p<1575691-101442 then u=not F B=B+s t=B<=x t=u and t u=B>=x u=F and u t=u or t u=-2871+2878585 p=t and u t=-135069+954118 p=p or t else p=c[m[-693618+693620]]p=p and 12354+11784768 or 10183634-593958 end else p=c[m[-679569+679573]]M=c[m[412664+-412662]]I=S(-202825+142640)k=22841570336448-1045812 j=c[m[-407379-(-407382)]]T=j(I,k)t=M[T]M=392660-392590 p[t]=M t={}p=o[S(-24217-35857)]end else if p<4676+1688933 then p=U(11017128-(-389300),{I})x={p()}t={f(x)}p=o[S(228735-289004)]else K=p i=683890+-683889 d=q[i]i=false n=d==i l=n p=n and 958672+12472512 or 662411+2308013 end end end else if p<1003338+827402 then if p<-378130+2148522 then if p<2147679-408116 then if p<2313025-579815 then T=c[m[-748789-(-748808)]]p=T and 11154179-486084 or 7895436-(-153067)else t=P p=O p=P and 604463+-61300 or-958219+4529260 end else P=30410113343766-(-529978)N=S(421147-480921)I=S(-4498+-55030)T=o[I]k=c[m[188059+-188053]]g=c[m[585128-585121]]X=g(N,P)I=k[X]j=T[I]X=c[m[350191-350177]]N=c[m[-685533-(-685548)]]g=X-N N=c[m[-245968+245984]]P=c[m[-206897-(-206912)]]X=N-P k=g/X g=324276-324176 I=k*g T=j(I)j=c[m[427467-427450]]p=j and 407143+1487848 or 15513091-553072 end else if p<1987145-169637 then p=N and 10168185-825173 or 8391921-385178 else p=c[m[-968527-(-968529)]]p=p and-260527+15498447 or-680570+6954805 end end else if p<1267695-(-628089)then if p<-912062+2781143 then if p<844044+987931 then p=o[S(879110+-938714)]t={}else Y=#L F=-372785-(-372785)G=Y==F p=G and 4982365-(-506195)or-224077+12713946 end else P=29600225992060-(-530523)j=c[m[-83267+83284]]k=c[m[134173-134167]]N=S(500092+-559909)w=1002853+11600561211316 g=c[m[-419692-(-419699)]]X=g(N,P)I=k[X]Z=S(552477+-612627)X=S(560544+-620251)p=287387+14672632 g=o[X]N=c[m[-126064-(-126070)]]P=c[m[766208+-766201]]O=P(Z,w)X=N[O]k=g[X]w=619904+13958546940899 Z=S(316127-376111)N=c[m[-1046089+1046095]]P=c[m[144406-144399]]O=P(Z,w)X=N[O]g=k(X,T)j[I]=g end else if p<-965769+2862772 then g=c[m[152722+-152719]]X=c[m[-161494-(-161498)]]P=S(-171881-(-112165))O=-500234+25240354328563 N=X(P,O)p=9736960-(-335929)k=g[N]T=k else N=S(309104-368681)P=379461+10590000924926 T=c[m[-965728+965745]]k=c[m[458001-457994]]g=c[m[-508103-(-508111)]]X=g(N,P)I=k[X]k=false T[I]=k p=-670069+11824388 end end end end end else if p<606507+2447920 then if p<-49351+2624976 then if p<382173+1944704 then if p<2607004-423670 then if p<1429919-(-726455)then if p<-960870+3042256 then p=c[m[-516635+516645]]p=p and 8599939-(-684728)or-271058+11902788 else p=c[m[-768844+768845]]p=p and 922856+8728705 or 4569518-915854 end else p=c[m[-124044+124046]]t=p()p=73549+16037338 end else if p<-99291+2316044 then p=16631592-31665 M=c[m[164142-164140]]t=M else t={}p=o[S(815313+-874872)]T=false c[m[1034581-1034571]]=T end end else if p<145887+2271307 then if p<2475717-69904 then if p<3301231-934103 then p=o[S(876270-935930)]t={}else p=c[m[-900606-(-900607)]]p=p and 11092994-755259 or 1349863-(-481929)end else p=-223428+9862864 P=S(-1026065+966542)g=c[m[-564666+564693]]P=g[P]P=P(g)g=nil c[m[-483208+483235]]=g end else if p<-279957+2781861 then I=c[m[-336915+336931]]p=I and 827443+5082639 or 3940749-(-909330)else k=S(434524-494400)t=c[m[698896-698887]]j=c[m[240629-240622]]N=S(229548-289446)T=c[m[-649540+649548]]g=23055335011033-313578 P=-423933+12764994293557 I=T(k,g)M=j[I]k=S(183994-243373)j=236824-236816 t[M]=j t=c[m[498097+-498087]]j=c[m[884034+-884027]]T=c[m[479085+-479077]]g=75450+9283123194408 I=T(k,g)M=j[I]I=S(-214551-(-154820))T=o[I]k=c[m[-476555-(-476562)]]g=c[m[384275-384267]]X=g(N,P)I=k[X]j=T[I]g=-523354+523354 I=-115295+115550 k=-33455-(-33605)T=j(I,k,g)t[M]=T t=c[m[-360241+360252]]j=c[m[-470368+470375]]k=S(83056+-143168)g=3512067756358-314083 T=c[m[404828+-404820]]I=T(k,g)M=j[I]j=true g=-115775+6033115287352 t[M]=j k=S(598765+-658744)t=c[m[28080-28068]]j=c[m[663135+-663128]]T=c[m[879931-879923]]I=T(k,g)g=S(-297401+237762)M=j[I]X=2388228746553-(-300831)j=84705+-84703.5 t[M]=j j=S(-989462-(-930020))M=o[j]T=c[m[-466796+466803]]I=c[m[-118798-(-118806)]]k=I(g,X)j=T[k]t=M[j]j=160804.5-160804 M=t(j)t=c[m[1027651+-1027638]]X=S(476857-537108)M=t()M=S(845273+-905108)t=o[M]T=S(779753+-839281)M=t()c[m[749357+-749343]]=M j=o[T]I=c[m[649218-649211]]N=23398469852889-226378 k=c[m[-923906+923914]]g=k(X,N)T=I[g]t=j[T]T=c[m[813285+-813270]]k=c[m[931001-930985]]g=c[m[304169+-304152]]I=k-g j=t(T,I)c[m[448951-448935]]=j t=c[m[123610+-123592]]T=t()T=c[m[-782317+782333]]I=c[m[760410-760395]]t=T<=I p=t and 7524596-308656 or-74108+6032540 end end end else if p<39002+2835758 then if p<237500+2572470 then if p<40952+2702551 then if p<-217979+2883876 then p=-628172+1724419 M=c[m[-276196-(-276197)]]t=580340+-580339 j=M M=-100011-(-100012)T=M M=-812542-(-812542)I=T<M M=t-T else p=t and 11188237-(-1010466)or-169024+14754636 end else j=p I=c[m[222623+-222621]]T=not I p=T and 12307271-602215 or 13246901-(-145620)M=T end else if p<2939081-96591 then p=c[m[-204552-(-204553)]]p=p and 789929+1546271 or 23194+11894387 else j=S(-632725+573297)t=6316450-211072 T=-385144+10897813 M=j^T p=t-M M=p t=S(932981-992595)p=t/M t={p}p=o[S(-399288+339159)]end end else if p<2666313-(-273466)then if p<-980511+3902812 then if p<2910812-30959 then u=z()W=-895848+895948 e=S(764533-824061)c[u]=B t=o[e]q=988599+-988597 n=S(985394+-1045451)E=-81685-(-81940)e=S(-357625+297624)p=t[e]e=521428+-521427 t=p(e,W)W=-763337-(-763337)e=z()c[e]=t p=c[X]t=p(W,E)W=z()c[W]=t b=966709-956709 p=c[X]E=968547+-968546 Q=c[e]R=-609598+609598 t=p(E,Q)E=z()c[E]=t t=c[X]v=512889-512888 Q=t(v,q)t=-434945-(-434946)p=Q==t q=S(-409634-(-349471))t=S(927320-986985)Q=z()c[Q]=p K=o[n]d=c[X]p=S(-585656-(-526235))p=G[p]i={d(R,b)}n=K(f(i))K=S(146477+-206640)l=n..K v=q..l q=S(779352+-838811)p=p(G,t,v)v=z()l=h(-265089+16104265,{X;u,O;T,j;Y;Q;v;e;E;W,P})c[v]=p t=o[q]q={t(l)}p={f(q)}q=p p=c[Q]p=p and 171763+10334101 or 13301837-(-173733)else p=c[m[415308-415299]]T=c[m[535433-535429]]P=S(854413+-914049)O=33494407174628-777463 I=c[m[823739+-823734]]X=-177214+14204434386452 g=S(869594-929033)k=I(g,X)j=T[k]k=S(136338-196166)I=o[k]g=c[m[602582-602578]]X=c[m[193863+-193858]]w=-898789+13054820454052 N=X(P,O)k=g[N]g=929888+-929887 T=I[k]N=-810387+10123930038269 X=228455+-228455 k=830225-830225 I=T(M,k,g,X)T=S(879626-939154)p[j]=I X=S(250206-310052)j=o[T]I=c[m[-87982+87986]]k=c[m[-338421+338426]]P=-961134+2317242396325 g=k(X,N)N=S(-683016-(-622955))T=I[g]I=-913253+913508 g=578635-578634 p=j[T]k=g-M T=I*k j=p(T)I=S(277976+-337504)T=o[I]k=c[m[1030553-1030549]]g=c[m[803441-803436]]X=g(N,P)I=k[X]k=923398-923198 p=T[I]I=k*M P=7225805106753-106781 T=p(I)p=c[m[-1026387+1026396]]k=c[m[-872462-(-872466)]]g=c[m[-759424+759429]]Z=S(135265+-195185)N=S(-1038538+978622)X=g(N,P)I=k[X]X=S(-51181+-8550)g=o[X]N=c[m[-86115-(-86119)]]P=c[m[66545+-66540]]O=P(Z,w)X=N[O]k=g[X]N=-824718+824768 X=j+N j=nil P=584804-584754 N=T+P P=-565783-(-565803)g=k(X,N,P)T=nil p[I]=g p=-172705+2141195 end else I=c[m[-734438+734453]]O=32707494439985-487603 g=c[m[-890015+890021]]p=233664+2185649 X=c[m[414524+-414517]]P=S(757009-817021)N=X(P,O)k=g[N]g=false I[k]=g end else if p<-863527+3822168 then t={}M=nil p=o[S(419346-479028)]else p=K p=535303+4233372 t=l end end end end else if p<4333492-258209 then if p<-959834+4531682 then if p<-699771+3896052 then if p<2612613-(-494529)then if p<2071132-(-1016862)then p=9895768-844316 N=-470336+23678787213394 X=S(485680+-545810)I=c[m[-111703-(-111704)]]k=c[m[-29041-(-29043)]]g=k(X,N)T=I[g]M=T else p=o[S(-1017163+957478)]t={}end else I=c[m[-13081-(-13096)]]p=I and-50533+2986572 or 1807160-(-612153)end else if p<-862447+4319216 then p=true p=p and 11577399-(-123593)or 7761723-(-583706)else O=S(-842384-(-782544))P=o[O]p=-220804-(-763967)t=P end end else if p<4442056-729619 then if p<-221189+3868017 then if p<4299393-686925 then t={}p=o[S(720925-780616)]else j=S(-194480+134779)M=c[m[-41369+41372]]j=M[j]j=j(M)M=nil c[m[-5374-(-5377)]]=M p=679478+4035511 end else G=30420401728237-(-937064)O=552919+15018298157946 t=c[m[626027-626025]]k=S(577304-637176)P=S(-835377+775861)j=c[m[-38288+38291]]I=o[k]g=c[m[-146845+146849]]X=c[m[259225+-259220]]L=S(-788812+729259)N=X(P,O)k=g[N]T=I[k]P=S(-656064+596287)k=-433559-(-433561)N=o[P]O=c[m[-289859-(-289863)]]Z=c[m[-498690+498695]]w=Z(L,G)P=O[w]L=-96480+11123884887323 p=o[S(-325234+265331)]X=N[P]P=c[m[768732+-768728]]O=c[m[143384+-143379]]M=S(1042595+-1102431)w=S(632984-692768)Z=O(w,L)N=P[Z]g=X[N]I=T(k,g)M=t[M]O=4424116028392-981980 P=S(310138+-369512)g=c[m[726651-726647]]X=c[m[554407+-554402]]N=X(P,O)k=g[N]g=-430052-(-430122)T={[k]=g}M=M(t,j,I,T)t=S(821641+-881289)t=M[t]t=t(M)t={}end else if p<815127+2948427 then t=c[m[186207+-186204]]M=S(705461-765162)p=5491779-925222 M=t[M]M=M(t)t=nil c[m[-711891-(-711894)]]=t else g=S(-67637-(-7539))G=252814+22741958675920 t=c[m[-578054-(-578057)]]X=1001925+24031601205745 P=S(211381+-270909)T=c[m[-58469-(-58473)]]I=c[m[293411+-293406]]k=I(g,X)j=T[k]I=-435302+435372 M=nil N=o[P]L=S(-1004193+944396)O=c[m[651131+-651127]]Z=c[m[892737+-892732]]w=Z(L,G)P=O[w]X=N[P]O=c[m[857949+-857948]]p=o[S(1004436+-1064289)]Z=.4 P=O*Z N=X(P)X=c[m[597857+-597855]]g=N*X X=339468.5-339466 k=g*X T=I+k t[j]=T t={}end end end else if p<4714136-421708 then if p<4132030-(-75733)then if p<-59792+4202826 then if p<3179957-(-926556)then Y=#L F=-749029+749029 p=418867+12071002 G=Y==F else g=nil p=1034806-737518 k=nil end else p=false k=S(-357179-(-297498))g=-432968+15228014589691 c[m[518822-518821]]=p t=c[m[-142071+142073]]j=c[m[-1019977-(-1019980)]]T=c[m[-831430-(-831434)]]I=T(k,g)k=S(-188489-(-128624))M=j[I]g=12782473580947-539219 j=false t[M]=j t=c[m[206780-206775]]j=c[m[1025652-1025649]]T=c[m[-449787+449791]]I=T(k,g)g=-518500+16713734145994 M=j[I]j=false t[M]=j t=c[m[719532-719526]]k=S(-976368+916919)j=c[m[174747-174744]]T=c[m[-729222-(-729226)]]I=T(k,g)M=j[I]j=false t[M]=j t=c[m[563028-563021]]p=t and-37302+14849875 or 13850714-384519 end else if p<639488+3581889 then N=-609918+17088552643987 j=S(-1103812-(-1044284))t=o[j]T=c[m[-100729+100734]]X=-922634+32408693608189 I=c[m[648614-648608]]g=S(88929+-149131)k=I(g,X)j=T[k]p=t[j]I=c[m[-795941+795945]]T=M-I I=647490-647482 j=T/I X=S(-75719-(-15788))P=362341+4275937935458 T=-353730-(-353730)I=141870+-141869 t=p(j,T,I)j=t T=S(-970181+910653)t=o[T]I=c[m[705872+-705867]]k=c[m[235868-235862]]g=k(X,N)T=I[g]L=-304971+14194664046876 p=t[T]X=425210+-425209 k=-80646-(-80901)g=X-j I=k*g g=-41135-(-41180)O=18732806299633-507358 k=g*j T=I+k I=S(320301-379829)t=p(T)T=t t=o[I]k=c[m[-186274+186279]]g=c[m[-165850-(-165856)]]N=S(891561-951580)X=g(N,P)g=624258-624178 I=k[X]p=t[I]N=-3642-(-3643)X=N-j k=g*X w=S(400085+-459478)P=S(-399516-(-339583))X=-715233+715263 g=X*j I=k+g k=S(930706+-990234)t=p(I)I=t t=o[k]g=c[m[114693+-114688]]X=c[m[81125-81119]]N=X(P,O)X=301218-301218 k=g[N]O=846314+11068295457336 p=t[k]P=-821039+821040 N=P-j g=X*N N=-528776-(-528796)X=N*j k=g+X t=p(k)P=S(-1088322-(-1028752))p=c[m[914557+-914550]]g=c[m[-374636-(-374641)]]k=t X=c[m[312902+-312896]]N=X(P,O)t=g[N]N=S(36493+-96224)X=o[N]P=c[m[975608+-975603]]O=c[m[-45473+45479]]Z=O(w,L)N=P[Z]g=X[N]X=g(T,I,k)p[t]=X w=S(81318-141527)O=89045+10107014755981 L=23565192942633-1026380 P=S(-1010940-(-950809))p=c[m[-977847-(-977855)]]g=c[m[-467459+467464]]X=c[m[-209130+209136]]N=X(P,O)t=g[N]N=S(669664-729192)X=o[N]P=c[m[-204617-(-204622)]]O=c[m[565753+-565747]]Z=O(w,L)N=P[Z]g=X[N]w=634820+-634819 O=-177618-(-177621)Z=w-j w=S(-780980+721176)N=50095-50095 P=O*Z X=g(N,P)O=29446183514404-670613 p[t]=X p=c[m[317259+-317250]]g=c[m[897750-897745]]X=c[m[589389-589383]]P=S(160579-220179)N=X(P,O)Y=S(33878-93685)t=g[N]L=32029168360876-(-416918)N=S(-814246-(-754718))X=o[N]P=c[m[211598-211593]]O=c[m[668950+-668944]]Z=O(w,L)N=P[Z]g=X[N]O=.4 L=3693353088884-(-528195)w=-19773-(-19774)Z=w-j N=-1020269-(-1020269)w=S(674585+-734791)P=O*Z X=g(N,P)p[t]=X p=c[m[-533784+533794]]P=S(-218021+158483)O=206827+11423980612828 g=c[m[984711+-984706]]X=c[m[215391+-215385]]N=X(P,O)t=g[N]N=S(837399+-896927)X=o[N]P=c[m[629601+-629596]]O=c[m[552701-552695]]Z=O(w,L)N=P[Z]Z=S(406896+-466424)g=X[N]O=o[Z]w=c[m[-408988-(-408993)]]B=384551+1688109835499 N=-655514-(-655514)L=c[m[979679+-979673]]G=L(Y,B)Z=w[G]P=O[Z]w=662448-662443 G=617678-617677 L=G-j Z=w*L O={P(Z)}X=g(N,f(O))p[t]=X t=-767894+767895 p=j>=t p=p and 9482925-(-677150)or-830174+11509483 else p=876062-(-388547)t=c[m[32249-32245]]j=c[m[-968493-(-968498)]]T=c[m[-799092+799098]]g=18267852613836-(-669806)k=S(-560681-(-500795))I=T(k,g)g=756061923372-(-497972)M=j[I]j=true t[M]=j t=c[m[-313847+313854]]j=c[m[294268+-294263]]T=c[m[-922276-(-922282)]]k=S(361811-421605)I=T(k,g)M=j[I]j=true t[M]=j t=c[m[-767178+767186]]g=27123940686156-(-407562)k=S(683991+-744263)j=c[m[-168095-(-168100)]]T=c[m[727578-727572]]I=T(k,g)M=j[I]j=true t[M]=j end end else if p<4656019-193155 then if p<-573115+5026186 then M=c[m[120443+-120442]]t=M p=M and 5451282-(-260107)or-481738+11904605 else j=c[m[175756-175751]]I=c[m[-878122-(-878128)]]N=405815+24847333456891 X=S(-204145+143889)k=c[m[441056-441049]]g=k(X,N)T=I[g]I=false j[T]=I j=c[m[-152448-(-152453)]]X=S(-678927+618775)N=2540950686032-(-146255)I=c[m[-33641-(-33647)]]k=c[m[671880-671873]]g=k(X,N)T=I[g]I=.4 X=S(757363+-816758)j[T]=I j=c[m[839112+-839104]]N=576467156498-(-1016570)I=c[m[-686904+686910]]k=c[m[-599800-(-599807)]]g=k(X,N)N=33074993846355-(-107478)X=S(-630004-(-570340))T=I[g]I=false j[T]=I j=c[m[-712932-(-712940)]]I=c[m[-539086+539092]]k=c[m[-178025-(-178032)]]g=k(X,N)T=I[g]I=905813-905808 X=S(-138309-(-78859))N=366990+25721350903099 j[T]=I j=c[m[326046+-326037]]I=c[m[6023-6017]]k=c[m[822463+-822456]]g=k(X,N)T=I[g]I=false X=S(-493947-(-434121))j[T]=I j=c[m[70565+-70556]]I=c[m[1010607+-1010601]]k=c[m[-396780-(-396787)]]N=745448+3585989093021 g=k(X,N)T=I[g]O=S(-27609+-32579)N=692315+1961674109750 X=S(722508-782410)I=79871-79868 j[T]=I j=c[m[-440081-(-440091)]]I=c[m[804330+-804324]]k=c[m[388497-388490]]g=k(X,N)T=I[g]g=S(-320422-(-260691))k=o[g]X=c[m[1038200-1038194]]Z=23244473653972-536716 N=c[m[24569+-24562]]P=N(O,Z)g=X[P]I=k[g]N=-755867+755897 X=-1602-(-1642)g=75539+-75489 k=I(g,X,N)j[T]=k N=10442937850075-902621 X=S(-706016-(-646257))j=c[m[-147375+147385]]I=c[m[-375768+375774]]k=c[m[-186579+186586]]g=k(X,N)X=S(923659-983436)T=I[g]g=o[X]N=c[m[266950+-266944]]Z=S(678-60344)w=16314423445712-(-890076)P=c[m[630290-630283]]O=P(Z,w)X=N[O]Z=793032+14568137932983 O=S(-966002-(-906085))k=g[X]X=c[m[689536+-689530]]N=c[m[856691+-856684]]P=N(O,Z)g=X[P]I=k[g]N=-743439+10889587420125 j[T]=I T=S(846604-906169)X=S(455679-515804)j=o[T]I=c[m[398902-398896]]k=c[m[1043641-1043634]]g=k(X,N)T=I[g]I=false j[T]=I j=c[m[-848887+848898]]p=j and-1014718+7166209 or-611957+6608305 end else if p<438243+4058441 then T=.2 p=M<T p=p and 826326+4799416 or 5655228-121421 else j=S(-62935+3123)X=S(-963147-(-903246))t=o[j]p=381099+-83811 k=c[m[1034916+-1034905]]X=k[X]g={X(k)}k={t(f(g))}j=k[-96577+96578]I=k[-13352+13355]T=k[-394023-(-394025)]end end end end end end else if p<6063426-(-414225)then if p<5349097-(-252864)then if p<4833430-(-39155)then if p<3805368-(-927321)then if p<-94249+4724440 then if p<499943+4076112 then if p<5468178-895775 then M=c[m[557698+-557694]]p=M and-278657+5552776 or 771696+3681772 else t=S(-393941-(-334240))p=c[m[393721+-393720]]t=p[t]t=t(p)p=21609+1452835 end else p=c[m[137051+-137050]]p=p and-342640+12019841 or 691243+9775206 end else if p<1043742+3672041 then j=c[m[308457+-308453]]p=j and 7279515-(-861481)or 10148743-284766 else I=S(280727-340255)N=S(-237591+177778)T=o[I]P=110645+16631773834763 k=c[m[-899035-(-899037)]]g=c[m[-453243-(-453246)]]X=g(N,P)I=k[X]j=T[I]T=j()t=T<M p=t and 11637528-(-190848)or-994360+7980318 end end else if p<4102036-(-756277)then if p<4435566-(-372816)then if p<4672962-(-122685)then p=738127-(-103366)c[j]=t else T=z()P=S(-152444+92214)k=S(-228815-(-169373))t=-444065+444073 w=100520+14526332604868 c[T]=t Z=S(-346052+286424)I=o[k]g=c[m[1036649+-1036647]]X=c[m[-834782+834785]]O=-210850+9636665723177 N=X(P,O)k=g[N]t=I[k]k=H(266858+2326947,{T;m[551547+-551545];m[613390-613387];m[-498819-(-498824)],m[-625351-(-625357)]})I=t(k)I=p g=c[m[-71409-(-71416)]]N=c[m[-619351-(-619353)]]P=c[m[-62956-(-62959)]]O=P(Z,w)w=-336516+32602343824849 X=N[O]k=g[X]Z=S(-331994+271870)g=S(-14296+-45744)N=c[m[620260-620258]]g=k[g]P=c[m[-1027041-(-1027044)]]O=P(Z,w)X=N[O]g=g(k,X)t=g p=g and 514157-(-323256)or-656699+1865904 end else B=-222520+29094175578660 Z=14352749823406-289683 k=S(-450927-(-391423))I=c[m[-596850-(-596867)]]Y=26872853963760-586511 X=c[m[-971372+971378]]O=S(-872682+812661)N=c[m[782560+-782553]]G=837831+446648891400 P=N(O,Z)w=S(361921+-421986)g=X[P]L=586197+26508037127778 P=c[m[-516535+516541]]O=c[m[713511-713504]]t={}Z=O(w,L)N=P[Z]O=c[m[896268+-896262]]L=S(916868-976567)Z=c[m[-687380-(-687387)]]w=Z(L,G)P=O[w]G=S(-837168-(-777782))Z=c[m[1027388+-1027382]]w=c[m[-951293-(-951300)]]L=w(G,Y)O=Z[L]p=o[S(-942866-(-882659))]w=c[m[542318+-542312]]L=c[m[307747+-307740]]Y=S(-112435-(-52457))k=I[k]x=1021983+14651082916487 G=L(Y,B)Z=w[G]B=S(839680+-899940)L=c[m[979981-979975]]G=c[m[-316050+316057]]Y=G(B,x)w=L[Y]L=880903+-880899 X={[N]=P;[O]=Z;[w]=L}k=k(I,g,X)end else if p<5147595-276163 then t=c[m[156254-156249]]p=t and-144025+11648670 or 1928392-(-641523)else Z=-817536+817549 T=-264015+264047 j=c[m[-231326-(-231329)]]M=j%T P=765472+-765470 I=c[m[12460+-12456]]X=c[m[729910-729908]]G=c[m[484905-484902]]L=G-M G=-791845+791877 w=L/G O=Z-w N=P^O g=X/N k=I(g)I=4295327383-360087 T=k%I N=83263+-83262 k=-635203+635205 I=k^M j=T/I P=1035352-1035096 I=c[m[979949-979945]]X=j%N N=4295919096-951800 g=X*N k=I(g)I=c[m[403565+-403561]]g=I(j)T=k+g M=nil k=329174+-263638 Z=267200-266944 I=T%k X=1044989-979453 g=T-I k=g/X X=968614+-968358 g=I%X N=I-g T=nil X=N/P P=-1027937+1028193 N=k%P O=k-N P=O/Z p=-918031+7121921 j=nil k=nil I=nil O={g,X;N;P}c[m[135555-135554]]=O g=nil X=nil P=nil N=nil end end end else if p<-717547+5907169 then if p<4550292-(-559922)then if p<285695+4748888 then if p<-673797+5624463 then p=t and 485859+15880680 or 585726+66052 else I=c[m[-316104+316111]]N=20698549490233-(-791405)k=c[m[205157+-205149]]p=-138760+14823058 X=S(476254+-536371)g=k(X,N)T=I[g]M=T end else t=c[m[-645275+645276]]p=not t p=p and 588047+11978840 or 878187+15195616 end else if p<947383+4209496 then p=9821359-(-407022)else Y=S(888870+-948615)N=S(-163014-(-102764))L=9289027986944-(-256741)B=689653+10991716208137 w=S(904380-964119)X=o[N]P=c[m[897043+-897036]]O=c[m[441693-441685]]Z=O(w,L)N=P[Z]w=S(605432-665266)g=X[N]L=31787332339055-(-701539)P=c[m[-10685+10692]]O=c[m[-490922-(-490930)]]Z=O(w,L)N=P[Z]O=c[m[-984908-(-984933)]]p=8276988-698286 w=c[m[180575-180568]]L=c[m[-203341-(-203349)]]G=L(Y,B)Z=w[G]P=O[Z]X=g(N,P)I=X end end else if p<6449098-974790 then if p<6007483-609791 then if p<4863915-(-393367)then p=t and 14342187-(-814172)or 10245042-(-572009)else p=4123552-(-329916)M=c[m[-589400+589404]]j=S(652442-712143)j=M[j]j=j(M)M=nil c[m[-851187+851191]]=M end else p=j p=11964728-541861 t=M end else if p<-432736+5948453 then Y=z()g=nil G={}F=C(9344958-578402,{Y,P,O;k})W={}e=S(338702-398844)T=nil q=S(524090+-583608)u=z()c[Y]=G Q=S(579163+-639023)G=z()X=nil n=nil L=nil c[G]=F F={}c[u]=F F=o[e]v=c[u]E={[Q]=v;[q]=n}e=F(W,E)Z=nil c[j]=e F=C(537128+15532227,{u,Y;w,P,O,G})G=V(G)O=V(O)k=V(k)c[I]=F u=V(u)Z=426201+24150044175124 w=V(w)Y=V(Y)N=nil P=V(P)k=S(-722919+663230)T=o[k]O=S(-387147+327605)w=12283+5211251382655 X=c[j]N=c[I]P=N(O,Z)k=S(553254+-613221)k=T[k]g=X[P]k=k(T,g)g=S(-77011+17322)Y=816205+12667104699069 T=o[g]Z=S(632426-691903)N=c[j]g=S(-1058389-(-998422))P=c[I]O=P(Z,w)L=32818737990827-233721 X=N[O]g=T[g]w=S(-222972-(-162885))g=g(T,X)T=z()X=S(-134390-(-74701))c[T]=g g=o[X]G=28589760961839-(-956114)P=c[j]O=c[I]E=2805721067080-715054 X=S(-920165-(-860198))X=g[X]Z=O(w,L)N=P[Z]X=X(g,N)N=S(493882+-553571)g=z()c[g]=X X=o[N]O=c[j]N=S(-460118+400151)N=X[N]L=S(-464414+404444)Z=c[I]w=Z(L,G)P=O[w]N=N(X,P)P=S(-471195+411506)G=S(-470337+410768)W=S(1030343+-1090365)X=o[P]Z=c[j]w=c[I]P=S(608328-668295)L=w(G,Y)P=X[P]O=Z[L]P=P(X,O)X=z()c[X]=P Z=c[j]G=S(255154+-314937)Y=5327960229453-785564 w=c[I]L=w(G,Y)O=Z[L]P=k[O]Z=p O=z()c[O]=P L=c[O]Y=c[j]F=c[I]u=F(W,E)G=Y[u]w=L[G]p=w and 14078725-(-415362)or 16492827-59809 P=w else p=c[m[-562457-(-562469)]]p=p and 670845+13652267 or 864987+13250222 end end end end else if p<9002+5966062 then if p<4934856-(-886906)then if p<-282696+5990386 then if p<100472+5582398 then if p<6696450-1030975 then X=S(-849670-(-789860))O=S(-19418-40837)N=-230470+9918725658192 p=c[m[-956866-(-956876)]]I=c[m[-257013-(-257017)]]Z=26558580929751-(-211832)k=c[m[-12302+12307]]g=k(X,N)T=I[g]g=S(-436988-(-377281))k=o[g]X=c[m[-1045091+1045095]]N=c[m[44123+-44118]]P=N(O,Z)O=S(917671+-977433)g=X[P]Z=-944429+12496896557032 I=k[g]X=c[m[-835083-(-835087)]]N=c[m[691977+-691972]]P=N(O,Z)g=X[P]k=I(g,j)p[T]=k p=13897619-(-217590)else F=S(838023-897845)p=o[F]F=S(-410695-(-351005))o[F]=p p=796859+13433382 end else X=c[m[-147538-(-147547)]]w=S(303413-363375)B=763466+19509937012019 P=c[m[817261-817254]]O=c[m[604424+-604416]]L=-158607+28910639996965 Z=O(w,L)N=P[Z]P=253810+-253807 X[N]=P X=c[m[229705-229695]]L=1210681295669-(-573182)Y=S(-1012864-(-952748))P=c[m[913527-913520]]O=c[m[809958+-809950]]w=S(-255391+195762)Z=O(w,L)N=P[Z]Z=S(-418263-(-358532))O=o[Z]w=c[m[790991+-790984]]L=c[m[-762940+762948]]G=L(Y,B)Z=w[G]w=953610-953530 P=O[Z]Z=-159069+159324 L=-345937+345937 O=P(Z,w,L)w=S(1017188+-1077063)X[N]=O X=c[m[383755-383744]]L=11610058540516-(-806714)P=c[m[-796043-(-796050)]]O=c[m[1005739+-1005731]]Z=O(w,L)w=S(-273737+213800)N=P[Z]P=false X[N]=P X=c[m[-557696-(-557708)]]L=-776052+7626405274963 P=c[m[-887619+887626]]O=c[m[-507259-(-507267)]]Z=O(w,L)N=P[Z]P=.8 X[N]=P X=c[m[-841489-(-841493)]]p=X and 15032537-381099 or 7441345-126038 end else if p<5916298-161127 then T=c[m[-507723-(-507725)]]M=T j=p p=T and-730035+16104342 or 180682+5241401 else L=not w O=O+Z N=O<=P N=L and N L=O>=P L=w and L N=L or N L=-181316+12807549 p=N and L N=-776392+6632522 p=p or N end end else if p<-870325+6780809 then if p<-444615+6312826 then if p<744595+5101505 then g=c[m[510123+-510116]]X=c[m[-528349+528357]]p=15149380-16225 P=S(-619154+558893)O=346705+5208147935016 N=X(P,O)k=g[N]T=k else X=nil p=12539912-(-108083)I=nil g=nil end else P=S(-835283-(-775035))I=c[m[592240-592224]]g=c[m[-747203-(-747209)]]O=-367576+6856947476561 X=c[m[778015+-778008]]N=X(P,O)k=g[N]p=235070+4615009 g=false I[k]=g end else if p<6190874-238322 then p=c[m[649721+-649720]]p=p and 469570+4103440 or 1715075-240631 else I=S(-809165+749637)T=o[I]P=1043985+8610908922264 N=S(769360-828794)k=c[m[892396+-892389]]g=c[m[334931+-334923]]X=g(N,P)I=k[X]t=T[I]I=-581187+581188 g=c[m[514915+-514895]]X=.35 k=g+X T=t(I,k)c[m[234641+-234621]]=T t=c[m[-555515-(-555536)]]k=c[m[264227-264207]]I=t(k)I=c[m[103995-103973]]t=not I p=t and 482041+8356690 or 12507436-(-420843)end end end else if p<6520012-364334 then if p<-155756+6173798 then if p<5623660-(-383776)then if p<6057715-63886 then X=S(877979+-937666)O=S(548435+-608129)j=c[m[-366192+366205]]I=c[m[37329+-37323]]N=342666+12511674129464 Z=7324624360163-460177 k=c[m[-178860-(-178867)]]g=k(X,N)T=I[g]g=S(678076-737807)k=o[g]X=c[m[14598-14592]]N=c[m[712477+-712470]]P=N(O,Z)g=X[P]p=1442143-(-309463)I=k[g]N=105254-105234 g=-503407+503507 X=-706180+706240 k=I(g,X,N)j[T]=k else j=c[m[-442741-(-442753)]]p=j and-677960+13163525 or 801340+8134800 end else p=413548-413547 M=p p=3796696-(-932860)end else if p<6458414-373259 then p=c[m[-587611-(-587612)]]p=p and-1010426+11633530 or 117766+9657456 else j=c[m[-17639+17650]]I=c[m[480696-480690]]k=c[m[-898070+898077]]N=8002906411334-803512 X=S(-610426-(-551024))g=k(X,N)O=S(-41651+-17982)T=I[g]Z=422884+8477941570439 g=S(-976301+916570)k=o[g]X=c[m[-770433+770439]]N=c[m[-1814-(-1821)]]P=N(O,Z)g=X[P]p=6662635-666287 N=-719099+719119 I=k[g]X=-776867+776927 g=-218379-(-218559)k=I(g,X,N)j[T]=k end end else if p<474175+5730829 then if p<26272+6174231 then if p<7180366-1010003 then p=c[m[-528996+528998]]I=S(-305737+246051)M=c[m[682744-682741]]k=2635890033257-(-361058)j=c[m[-713991-(-713995)]]T=j(I,k)t=M[T]g=7198464688182-(-543970)j=c[m[-721946-(-721949)]]k=S(493290+-553182)T=c[m[680300-680296]]I=T(k,g)M=j[I]p[t]=M t={}p=o[S(906525-966593)]else p=c[m[-688905+688910]]p=p and 15650548-(-532668)or 11328394-387632 end else T=S(-693085+633206)j=o[T]T=S(-445851+385853)M=j[T]T=c[m[-591558+591559]]j={M(T)}t={f(j)}p=o[S(-1103688-(-1043542))]end else if p<6928756-572078 then t={}p=false c[m[33080+-33077]]=p p=o[S(-77982-(-18239))]else I=S(156689+-216403)g=41409+23610711427377 p=c[m[766466+-766464]]M=c[m[-1004565+1004568]]j=c[m[166687-166683]]k=-396965+25766250773891 T=j(I,k)t=M[T]j=c[m[161428-161425]]T=c[m[773409-773405]]k=S(-1048561+988475)I=T(k,g)M=j[I]p[t]=M t={}p=o[S(419915+-479797)]end end end end end else if p<6801609-(-961061)then if p<8113517-905056 then if p<6732216-(-192180)then if p<6170218-(-431125)then if p<509594+6070988 then if p<6012804-(-546855)then M=T p=I p=5715702-293619 else t={}p=o[S(-485262-(-425098))]end else p=I p=T and 496341+8555111 or 2044567-(-1033713)M=T end else if p<7096174-301890 then j=S(-250956+190706)t=o[j]X=33217395507253-(-64567)T=c[m[489985-489982]]N=S(-253451-(-193547))I=c[m[-451079+451083]]g=S(-824071+764190)k=I(g,X)j=T[k]g=S(-711957+651933)p=t[j]T=c[m[-55244-(-55247)]]X=470902+18520370442810 I=c[m[-32790+32794]]k=I(g,X)g=18008588315935-(-209826)j=T[k]t=p(j)k=S(-381110+321624)j=t X=17154564239176-1036308 t=c[m[750511-750508]]T=c[m[-951318+951322]]I=T(k,g)g=S(-332715+273202)p=t[I]T=c[m[-847018-(-847021)]]I=c[m[548469+-548465]]k=I(g,X)t=T[k]k=S(789272+-848891)j[p]=t g=11270500215595-(-649557)P=-750172+21273966680334 t=c[m[461346-461343]]T=c[m[-519395-(-519399)]]I=T(k,g)p=t[I]I=S(-808019-(-748272))T=o[I]k=c[m[73171-73168]]g=c[m[-482399-(-482403)]]X=g(N,P)I=k[X]g=.6 k=.1 t=T[I]I=965085-965085 T=t(I,k,g)j[p]=T t=c[m[-1034914-(-1034917)]]T=c[m[-678146+678150]]k=S(887049+-947322)g=34277524204307-60602 N=16532305410642-105536 I=T(k,g)p=t[I]t=M T=S(877123+-937373)X=S(-414337+354609)j[p]=t O=16209964887448-741404 P=S(-753601+693468)t=o[T]I=c[m[-642805+642808]]G=492900+18499587562562 k=c[m[147703+-147699]]g=k(X,N)T=I[g]p=t[T]I=c[m[-606574+606577]]X=S(-274927+215342)k=c[m[320392+-320388]]N=31863966417177-(-817372)g=k(X,N)T=I[g]t=p(T)T=t X=11441854002104-(-729368)g=S(482947+-543125)t=c[m[59009-59006]]I=c[m[-185925+185929]]k=I(g,X)p=t[k]k=S(-804660+744929)I=o[k]g=c[m[232533-232530]]X=c[m[-336024-(-336028)]]N=X(P,O)k=g[N]t=I[k]g=797316-797086 k=324816-324586 X=-305078+305308 I=t(k,g,X)T[p]=I g=S(-656114+596602)t=c[m[-507641-(-507644)]]I=c[m[-370053+370057]]X=-114600+18870158762491 k=I(g,X)p=t[k]g=S(83363-143458)t=.6 T[p]=t t=c[m[957862+-957859]]X=866129+2564732030297 I=c[m[-421076+421080]]k=I(g,X)p=t[k]P=-233216+17753173716810 g=S(842808-902891)t=230759-230755 T[p]=t t=c[m[339722+-339719]]I=c[m[74198+-74194]]X=21371772958944-(-765440)k=I(g,X)X=511723+31671575505585 p=t[k]t=-487526-(-487529)N=S(-474556-(-414411))O=S(191327-250873)g=S(-1091081-(-1031043))T[p]=t t=c[m[-626230-(-626233)]]I=c[m[-637970+637974]]k=I(g,X)p=t[k]t=j I=S(-86764+26514)T[p]=t t=o[I]k=c[m[-983489+983492]]g=c[m[-66687+66691]]X=g(N,P)I=k[X]P=811537+20398553006857 p=t[I]N=S(-752140-(-692425))k=c[m[338261-338258]]g=c[m[-823221-(-823225)]]X=g(N,P)Z=90124+15585758051405 P=-460345+18667601504301 I=k[X]X=S(-481254+421532)N=-766698+29345658742859 t=p(I)I=t t=c[m[-388915+388918]]k=c[m[538011+-538007]]g=k(X,N)p=t[g]k=c[m[785810+-785807]]w=S(-59283+-661)N=S(505027-564479)g=c[m[262178-262174]]X=g(N,P)Y=991282+16092108422419 t=k[X]I[p]=t t=c[m[-762355-(-762358)]]X=S(347246+-407360)N=24714284400330-(-880170)k=c[m[156116+-156112]]g=k(X,N)p=t[g]g=S(804373-864491)k=o[g]L=489025+6996125308536 X=c[m[-1014442+1014445]]N=c[m[683394+-683390]]P=N(O,Z)g=X[P]N=S(-856703+796972)t=k[g]X=o[N]P=c[m[-372325-(-372328)]]O=c[m[-877525-(-877529)]]Z=O(w,L)N=P[Z]g=X[N]O=-439820-(-440060)P=928770-928530 L=S(814772+-874250)N=483352+-483112 X={g(N,P,O)}k=t(f(X))N=926539+23981928941652 I[p]=k X=S(-828046+768622)t=c[m[-893990+893993]]Z=370858+28117199080059 O=S(453888-513403)k=c[m[-84276-(-84280)]]g=k(X,N)p=t[g]g=S(749439+-809562)k=o[g]X=c[m[-461310+461313]]N=c[m[442654-442650]]P=N(O,Z)g=X[P]P=S(-737129+677476)t=k[g]N=o[P]O=c[m[-799170-(-799173)]]Z=c[m[-183418-(-183422)]]w=Z(L,G)P=O[w]O=1041632+-1041631.5 X=N[P]G=S(830872+-890460)P=734290+-734290 N=X(P,O)O=S(499297+-558950)P=o[O]Z=c[m[990329-990326]]w=c[m[1011484+-1011480]]L=w(G,Y)O=Z[L]Z=444745+-444742.5 X=P[O]O=830798+-830797 P={X(O,Z)}Z=21579605069231-(-465297)O=S(-98609-(-38656))G=850737+3006497901127 X=S(-292959-(-232707))g={N,f(P)}k=t(g)I[p]=k t=c[m[-6562-(-6565)]]N=-790353+22292589770717 k=c[m[24962+-24958]]L=S(-21002-38776)g=k(X,N)p=t[g]g=S(-800523-(-740400))k=o[g]X=c[m[355202+-355199]]N=c[m[396045+-396041]]P=N(O,Z)g=X[P]t=k[g]P=S(138095-197748)N=o[P]Y=502588+21356399344540 O=c[m[563841+-563838]]Z=c[m[-548439+548443]]w=Z(L,G)P=O[w]O=.3 X=N[P]P=282595-282595 G=S(1040069+-1099565)N=X(P,O)O=S(-630654+571001)P=o[O]Z=c[m[-208565+208568]]w=c[m[-279818-(-279822)]]L=w(G,Y)O=Z[L]Z=-623049-(-623050)X=P[O]O=882228+-882227 P={X(O,Z)}g={N,f(P)}k=t(g)I[p]=k X=S(67141+-126910)N=26679114859983-(-338616)Z=-17985+1039522236453 t=c[m[-710112-(-710115)]]O=S(26291+-86486)k=c[m[-468907-(-468911)]]g=k(X,N)p=t[g]g=S(-742388+682313)k=o[g]X=c[m[688713-688710]]N=c[m[-708176+708180]]P=N(O,Z)g=X[P]X=-532435.5-(-532437)t=k[g]g=946043+-946042 k=t(g,X)I[p]=k O=S(-487005-(-427382))X=S(-45303+-14923)N=561817+4692398093808 t=c[m[163923+-163920]]k=c[m[-467847-(-467851)]]g=k(X,N)p=t[g]t=-195871+195901 N=-513086+9503332132231 I[p]=t t=c[m[-899627-(-899630)]]X=S(-958047+897850)Z=18194085513628-75908 k=c[m[-451337-(-451341)]]g=k(X,N)p=t[g]g=S(541809+-601884)k=o[g]X=c[m[467295-467292]]N=c[m[-139278+139282]]P=N(O,Z)g=X[P]t=k[g]O=S(-161489+101475)X=-803849+803854 g=924426-924423 k=t(g,X)N=15962900281866-744705 I[p]=k t=c[m[579927-579924]]k=c[m[901692+-901688]]X=S(-361263-(-301266))g=k(X,N)p=t[g]g=S(-62100-(-2433))k=o[g]X=c[m[-592768-(-592771)]]N=c[m[52710-52706]]Z=30777297564293-14986 P=N(O,Z)g=X[P]Z=32495204597688-(-244579)O=S(464971+-525004)t=k[g]X=-838170+838190 g=861708+-861688 k=t(g,X)N=-700395+17287238176604 I[p]=k X=S(-181034+121326)t=c[m[451746+-451743]]k=c[m[691963+-691959]]g=k(X,N)p=t[g]g=S(797290+-857037)k=o[g]X=c[m[-217368+217371]]N=c[m[409443+-409439]]P=N(O,Z)g=X[P]t=k[g]X=-69393+69395 g=-1011770-(-1011770)N=527480+-527480 k=t(g,X,N)X=S(410417+-470417)I[p]=k t=c[m[-618318+618321]]N=27456893709737-1031096 k=c[m[-490858+490862]]g=k(X,N)p=t[g]t=j I[p]=t t={j}p=j c[m[-57555+57556]]=p p=o[S(-402128-(-342146))]else t=S(834645-894346)p=c[m[519567+-519558]]t=p[t]t=t(p)p=498945+8535423 end end else if p<-453900+7517442 then if p<7706828-665126 then if p<6132028-(-869623)then t={}p=o[S(545887+-605682)]M=nil else p=true p=p and-44528+10870761 or 966321+354468 end else t=S(952172-1011873)p=c[m[-1037676-(-1037686)]]t=p[t]t=t(p)p=-786956+10291927 end else if p<7116417-(-53981)then p=true c[m[-703657-(-703662)]]=p t=c[m[159137+-159130]]j=c[m[469134+-469131]]O=628829+17747595560939 g=27510993516078-(-441308)T=c[m[-1035406-(-1035410)]]k=S(-827806+767907)P=33928352935107-(-102644)I=T(k,g)M=j[I]I=S(-361250+301519)T=o[I]L=19337428830659-(-285033)k=c[m[-811441-(-811444)]]N=S(424168+-483805)g=c[m[794673-794669]]X=g(N,P)I=k[X]g=-687932+687932 P=S(-839508+779630)j=T[I]k=-1009472+1009552 I=-456170+456425 T=j(I,k,g)t[M]=T g=12282993550382-429527 k=S(87796+-147439)t=c[m[-906212-(-906219)]]j=c[m[-854285-(-854288)]]T=c[m[-369126-(-369130)]]I=T(k,g)k=S(-620914+561137)M=j[I]I=o[k]g=c[m[705855+-705852]]Z=-1031829+13086277275 X=c[m[212661-212657]]N=X(P,O)k=g[N]T=I[k]k=c[m[-279926+279929]]N=S(688599+-748840)w=24783600837831-(-706637)g=c[m[49503-49499]]P=9591676741226-726264 X=g(N,P)I=k[X]j=T[I]t[M]=j k=S(-647969-(-587773))t=c[m[-44414+44422]]g=12237769285616-(-964178)P=10139834084847-(-58498)j=c[m[901284-901281]]T=c[m[-954918-(-954922)]]I=T(k,g)M=j[I]k=S(-614529-(-555071))j=true t[M]=j t=c[m[250369-250360]]j=c[m[-411785-(-411788)]]g=-764909+29698424447474 T=c[m[522033-522029]]I=T(k,g)M=j[I]j=true g=1015962+33017191578484 t[M]=j t=c[m[827457-827447]]j=c[m[-539343-(-539346)]]N=S(324760+-384932)T=c[m[-605384-(-605388)]]k=S(-260623-(-201216))I=T(k,g)k=S(387572+-447161)M=j[I]g=9279299314712-463671 j=true t[M]=j t=c[m[148456-148445]]j=c[m[-320564-(-320567)]]T=c[m[581760-581756]]I=T(k,g)M=j[I]I=S(472520+-532251)T=o[I]k=c[m[1017067+-1017064]]g=c[m[477928+-477924]]X=g(N,P)P=7644416832818-(-579765)g=-689806+689826 I=k[X]j=T[I]I=386846-386826 k=-673299+673379 X=17299442344623-213816 T=j(I,k,g)t[M]=T O=170670+34901365433550 t=c[m[899749-899737]]M=t()t=c[m[155542+-155529]]M=t()t=c[m[-52275-(-52289)]]g=S(-747589+688007)T=c[m[110677-110674]]I=c[m[-336942-(-336946)]]N=S(-989666+930165)k=I(g,X)j=T[k]k=c[m[-635867+635870]]g=c[m[-747652-(-747656)]]X=g(N,P)I=k[X]p=o[S(-91311+31508)]g=c[m[-596044-(-596047)]]P=S(745172+-805395)X=c[m[-1002870-(-1002874)]]N=X(P,O)k=g[N]O=S(629986+-689976)X=c[m[45039+-45036]]N=c[m[193840+-193836]]P=N(O,Z)g=X[P]N=c[m[292578+-292575]]P=c[m[-519150+519154]]Z=S(-921388-(-861726))O=P(Z,w)X=N[O]P=c[m[267131-267128]]O=c[m[403768+-403764]]M=S(180254+-239758)w=S(-540291+480476)Z=O(w,L)N=P[Z]M=t[M]P=458378-458375 T={[I]=k,[g]=X;[N]=P}M=M(t,j,T)t={}else j=S(604048+-663613)M=o[j]T=c[m[707017+-707014]]I=c[m[-341552-(-341556)]]g=S(-594020+534398)X=-123973+10857415489540 k=I(g,X)j=T[k]t=M[j]p=not t p=p and 5247723-(-909309)or-477669+6668451 end end end else if p<7162905-(-192414)then if p<7738187-456385 then if p<7036521-(-218918)then if p<6535606-(-697935)then t=c[m[138408-138389]]T=t()p=67571+5890861 else p=X p=t and 9549711-(-68177)or-399316+4506294 end else j=z()X=S(-204207+144748)M=r T=S(200914+-260621)p=true I=z()c[j]=p t=o[T]T=S(435914+-495448)p=t[T]T=z()k=z()c[T]=p p=J(-155220+8644078,{})c[I]=p N=J(8422025-647370,{k})p=false c[k]=p g=o[X]X=g(N)p=X and 14926461-(-606892)or 782281+15583666 t=X end else if p<8233246-895769 then p=o[S(417856+-477532)]X=false c[m[911070-911069]]=X t={}k=V(k)I=nil else I=c[m[-594257-(-594260)]]X=S(557052-616574)k=c[m[-590621-(-590625)]]N=773381+314737767309 g=k(X,N)p=-250626+13021507 T=I[g]M=T end end else if p<-813870+8372981 then if p<7096256-(-455120)then if p<8304316-908550 then p=c[m[178862-178852]]I=c[m[702252+-702248]]X=S(-835431+776046)N=-17152+21508485229087 P=29164116739482-381070 k=c[m[-728455-(-728460)]]g=k(X,N)T=I[g]k=c[m[197928+-197924]]N=S(643462-703200)g=c[m[189043+-189038]]X=g(N,P)I=k[X]p[T]=I p=13563928-(-551281)else T=c[m[-135701+135716]]k=c[m[905237+-905230]]N=S(254616+-314034)g=c[m[57791-57783]]P=364168+12909078497523 X=g(N,P)I=k[X]k=true N=S(-1019204+959107)T[I]=k T=c[m[-286542-(-286557)]]k=c[m[-888095+888102]]g=c[m[-704019+704027]]P=19121540504929-768665 X=g(N,P)Z=S(-446127+386364)I=k[X]X=S(-100611+40880)g=o[X]N=c[m[-304399-(-304406)]]P=c[m[525131-525123]]w=463636+27934501593020 O=P(Z,w)P=-916673-(-916693)X=N[O]k=g[X]X=-884101+884281 p=9302787-634292 N=380030-379970 g=k(X,N,P)T[I]=g end else P=S(-189346-(-129329))k=S(763348-823220)O=34916749566042-712919 F=22611111897977-(-605608)t=S(513721+-573557)L=S(954894-1015094)p=c[m[376316-376315]]M=r[-932154-(-932155)]j=c[m[-261172-(-261174)]]I=o[k]G=10076118854021-(-436431)g=c[m[-550438-(-550441)]]X=c[m[379542+-379538]]t=p[t]N=X(P,O)P=S(690817-750594)k=g[N]T=I[k]N=o[P]B=-459262+16109297262411 O=c[m[-708203-(-708206)]]Z=c[m[760774+-760770]]w=Z(L,G)P=O[w]k=813880-813877 w=S(-292384+232150)X=N[P]e=S(-408403-(-348250))P=c[m[559338-559335]]O=c[m[-855628-(-855632)]]L=-36038+1039085817513 Z=O(w,L)N=P[Z]g=X[N]I=T(k,g)g=c[m[-367097+367100]]X=c[m[-953151-(-953155)]]O=20378662797350-383765 P=S(-696654+637059)N=X(P,O)k=g[N]X=715815-715801 g=M*X T={[k]=g}t=t(p,j,I,T)k=S(-228709+168837)O=34910632829950-(-1006466)p=S(-3596+-56052)p=t[p]P=S(-60564-(-413))p=p(t)p=c[m[-302782-(-302783)]]j=c[m[292241+-292236]]I=o[k]g=c[m[291113+-291110]]X=c[m[-655302-(-655306)]]N=X(P,O)P=S(912889-972666)L=S(945295+-1005245)k=g[N]T=I[k]G=14438304291231-573276 s=S(-299094+239584)k=-396519+396522 N=o[P]O=c[m[-594067+594070]]Z=c[m[816585+-816581]]w=Z(L,G)P=O[w]X=N[P]P=c[m[-165755-(-165758)]]w=S(-225093+165065)t=S(364315-424151)O=c[m[307896+-307892]]L=-552799+19457822905027 Z=O(w,L)N=P[Z]P=S(-935168-(-875367))O=24926650141807-859928 g=X[N]I=T(k,g)g=c[m[568312+-568309]]t=p[t]X=c[m[672985+-672981]]N=X(P,O)X=1.8 k=g[N]P=S(-609559-(-550116))g=M*X T={[k]=g}t=t(p,j,I,T)O=-278417+2238407541667 p=S(-97811+38163)p=t[p]p=p(t)p=c[m[968791-968790]]k=S(208986+-268858)j=c[m[106187-106181]]G=8785593334232-(-529955)I=o[k]g=c[m[1021918-1021915]]W=5050096653035-723388 X=c[m[783361+-783357]]N=X(P,O)P=S(-681288-(-621511))L=S(-47624-12295)k=g[N]T=I[k]k=-931357+931360 N=o[P]O=c[m[-560455-(-560458)]]Z=c[m[694295-694291]]w=Z(L,G)P=O[w]X=N[P]t=S(-1022145+962309)L=20614731419066-(-169925)w=S(-1003827-(-943680))P=c[m[-132497+132500]]O=c[m[872228+-872224]]Z=O(w,L)N=P[Z]g=X[N]O=-948923+20974303502561 t=p[t]I=T(k,g)g=c[m[-423747+423750]]X=c[m[-150639+150643]]P=S(115818+-175449)N=X(P,O)O=7537791757506-171788 X=.15 k=g[N]g=M*X G=-129706+23297179444490 T={[k]=g}t=t(p,j,I,T)p=S(-731415+671767)P=S(310309+-370322)p=t[p]p=p(t)p=c[m[-313058-(-313059)]]j=c[m[-593215-(-593222)]]Y=S(671656-731563)k=S(462811+-522683)I=o[k]g=c[m[397945+-397942]]X=c[m[-152962-(-152966)]]N=X(P,O)k=g[N]T=I[k]L=S(-226618-(-166497))P=S(348296+-408073)N=o[P]k=-440595+440598 O=c[m[136469-136466]]Z=c[m[-336766-(-336770)]]w=Z(L,G)P=O[w]w=S(-172314+112408)L=8915770450384-(-257639)X=N[P]P=c[m[216153-216150]]O=c[m[-820252+820256]]Z=O(w,L)N=P[Z]P=S(-193857-(-134444))g=X[N]Z=S(537674+-597890)I=T(k,g)g=c[m[-921446-(-921449)]]X=c[m[-19010-(-19014)]]O=-224345+2930890551725 w=20174744570622-976460 N=X(P,O)X=.04 k=g[N]g=M*X L=S(-21287+-38708)N=c[m[-13186-(-13189)]]P=c[m[913324-913320]]O=P(Z,w)P=.1 X=N[O]N=M*P O=c[m[-506757-(-506760)]]G=33745+14282680178217 Z=c[m[-1014389-(-1014393)]]w=Z(L,G)Z=.3 t=S(-172352+112516)P=O[w]O=M*Z w=c[m[451049+-451046]]L=c[m[-465853-(-465857)]]G=L(Y,B)Z=w[G]G=S(594521+-654252)L=o[G]Y=c[m[-796184-(-796187)]]B=c[m[-214600-(-214604)]]x=B(s,F)E=-58949+18517151401971 G=Y[x]w=L[G]G=-645625-(-645880)x=S(-293294-(-233766))B=o[x]s=c[m[-1024716-(-1024719)]]F=c[m[-145159-(-145163)]]u=F(e,W)x=s[u]Y=B[x]u=378340-378320 s=-684714-(-684969)F=M*u x=s-F s=S(638254-697782)B=Y(x)x=o[s]W=S(396489+-456295)F=c[m[-790939-(-790942)]]u=c[m[-1048091-(-1048095)]]e=u(W,E)t=p[t]s=F[e]Y=x[s]F=219584-219329 e=-223429-(-223469)u=M*e s=F-u x={Y(s)}M=nil L=w(G,B,f(x))T={[k]=g,[X]=N,[P]=O,[Z]=L}t=t(p,j,I,T)p=S(-621102+561454)p=t[p]p=p(t)p=o[S(188185+-247665)]t={}end else if p<16885+7613454 then P=S(698899-758497)O=585006+19210148640195 p=k g=c[m[44882+-44875]]Z=315157+26033002537029 B=2903655413428-225644 X=c[m[-357516+357524]]N=X(P,O)O=S(690918+-750850)k=g[N]X=c[m[-304351-(-304358)]]N=c[m[894916-894908]]P=N(O,Z)g=X[P]O=-819475+27111930294883 Z=S(411323+-470748)P=S(-260015-(-199970))I[k]=g w=-60885+10819784032643 g=c[m[571463+-571456]]X=c[m[722165+-722157]]N=X(P,O)k=g[N]g=false Y=-368637+21093473945179 X=S(672771-733021)I[k]=g g=o[X]N=c[m[664970+-664963]]P=c[m[-75744+75752]]O=P(Z,w)X=N[O]k=g[X]N=c[m[-103132+103139]]P=c[m[265649+-265641]]G=S(-828337-(-768897))w=7480403751901-(-940478)Z=S(-173007+113387)O=P(Z,w)X=N[O]Z=S(56841+-116242)g=k(X,I)k=z()c[k]=g g=c[k]N=c[m[-16726+16733]]P=c[m[-620814+620822]]w=7755275451827-(-217192)O=P(Z,w)X=N[O]O=S(-164020-(-104192))P=o[O]Z=c[m[436569+-436562]]w=c[m[-529270+529278]]L=w(G,Y)O=Z[L]N=P[O]O=459126+-459125 L=-258456+258516 w=-288352-(-288352)e=-931389+4286450875913 Z=-578280-(-578280)P=N(O,Z,w,L)g[X]=P g=c[k]G=S(-1043029-(-983289))N=c[m[-919151+919158]]w=8659765637110-(-466890)P=c[m[151763-151755]]Z=S(-1031247-(-971137))O=P(Z,w)X=N[O]O=S(-969715+909887)P=o[O]Y=32927165808412-623416 Z=c[m[770266+-770259]]w=c[m[126662+-126654]]L=w(G,Y)w=.42 O=Z[L]L=-735285+735285 Z=-525199-(-525199)N=P[O]O=998898-998898 P=N(O,Z,w,L)g[X]=P F=S(681786+-741341)g=c[k]N=c[m[-914287+914294]]P=c[m[-468060+468068]]Z=S(67697+-127517)w=-145757+32223773242362 O=P(Z,w)L=-26903+30693077131499 X=N[O]N=-160169-(-160170)g[X]=N g=c[k]Z=S(-462008-(-401852))w=-765190+33913069071030 N=c[m[665306+-665299]]P=c[m[-25944+25952]]G=S(941135-1000609)O=P(Z,w)w=S(-201857+142084)X=N[O]P=c[m[-974499-(-974506)]]O=c[m[-367515+367523]]Z=O(w,L)N=P[Z]g[X]=N g=c[k]N=c[m[-72463-(-72470)]]P=c[m[-295566-(-295574)]]Z=S(85513-145756)w=19336065003223-68523 O=P(Z,w)X=N[O]O=S(-575301+515570)P=o[O]Z=c[m[-692911+692918]]w=c[m[423021+-423013]]Y=-1014405+528765320059 L=w(G,Y)O=Z[L]G=S(361118-421171)N=P[O]O=78405+-78225 w=120070+-119910 Z=-884577+884832 P=N(O,Z,w)w=-1007144+15579345140350 g[X]=P Z=S(741355-800760)g=c[k]N=c[m[276045-276038]]P=c[m[891402-891394]]O=P(Z,w)w=15032693364447-785287 X=N[O]N=.4 Z=S(150988-210906)g[X]=N Y=23296774003662-864622 g=c[k]N=c[m[-751945-(-751952)]]P=c[m[-1029156-(-1029164)]]O=P(Z,w)X=N[O]O=S(803839+-863570)P=o[O]Z=c[m[-127784+127791]]w=c[m[-859891+859899]]L=w(G,Y)O=Z[L]Y=S(501685+-561496)N=P[O]w=429548+-429548 Z=-167854+167934 O=311270-311270 P=N(O,Z,w)g[X]=P g=c[k]N=c[m[-209428+209435]]Z=S(-656448-(-596771))P=c[m[-794193+794201]]w=5118797893274-165195 O=P(Z,w)X=N[O]Z=S(-842588+782811)O=o[Z]w=c[m[920908+-920901]]L=c[m[-892854+892862]]G=L(Y,B)Y=-60412+32579896485695 Z=w[G]P=O[Z]Z=c[m[831647+-831640]]B=3428639300948-(-190696)G=S(-873051+812788)w=c[m[-38031+38039]]L=w(G,Y)O=Z[L]w=17883792029462-431759 N=P[O]g[X]=N g=c[k]Z=S(-396840+336986)N=c[m[757783-757776]]P=c[m[-698038-(-698046)]]O=P(Z,w)X=N[O]N=-1023649-(-1023677)g[X]=N Z=S(335920-396177)w=6415722395162-(-234897)g=c[k]Y=S(339825-399317)N=c[m[-681911+681918]]P=c[m[-341969+341977]]O=P(Z,w)X=N[O]N=-662964+662964 Z=S(-189242-(-129370))g[X]=N g=c[m[396218-396212]]N=c[k]O=o[Z]w=c[m[203204+-203197]]L=c[m[-1002214+1002222]]G=L(Y,B)Z=w[G]P=O[Z]Y=S(-656677+596900)Z=-1024149-(-1024152)G=o[Y]B=c[m[-658257-(-658264)]]u=20272020030706-(-630765)x=c[m[90822-90814]]s=x(F,u)u=S(-423123+363041)Y=B[s]s=S(-732476-(-672765))F=29814193148084-875129 L=G[Y]Y=c[m[-523879+523886]]B=c[m[-276587+276595]]x=B(s,F)G=Y[x]w=L[G]O=P(Z,w)B=12039549178486-(-279408)x=S(364203-423632)w=c[m[-856204-(-856211)]]Y=S(-626219+566573)L=c[m[503193-503185]]G=L(Y,B)Z=w[G]G=c[m[-858491+858498]]w=-724797+724798 Y=c[m[226056+-226048]]s=-467638+31152789871456 B=Y(x,s)L=G[B]B=S(477222+-537050)Y=o[B]x=c[m[345554-345547]]s=c[m[-579067+579075]]F=s(u,e)B=x[F]x=326740-326740 F=298254+-298254 s=.35 X=S(-349472+289636)G=Y[B]X=g[X]B=-388675+388675 Y=G(B,x,s,F)P={[Z]=w,[L]=Y}X=X(g,N,O,P)N=S(-129936+70494)g=S(-125394+65746)w=S(-855467+795891)g=X[g]g=g(X)X=o[N]P=c[m[-361476-(-361483)]]O=c[m[872656+-872648]]L=943622+21328576757957 Z=O(w,L)L=243051+27755750096145 N=P[Z]g=X[N]P=C(2556274-180907,{k})N=-639404.5-(-639408)X=g(N,P)N=S(-621865-(-562423))X=o[N]P=c[m[-1004400-(-1004407)]]w=S(468617+-528068)O=c[m[-908070+908078]]Z=O(w,L)N=P[Z]g=X[N]P=U(311593+15619205,{m[-976064-(-976086)];m[662243+-662217]})L=15278166591008-(-251306)N=-248336-(-248381)X=g(N,P)N=S(-795750+736308)X=o[N]P=c[m[315154-315147]]w=S(-625327-(-565397))O=c[m[-936515-(-936523)]]Z=O(w,L)N=P[Z]g=X[N]N=911665.5-911664 X=g(N)g=c[m[937998+-937971]]p=g and 1048381+253089 or 1220898-614843 else p=true M=p c[m[-728317-(-728318)]]=p j=c[m[-653861-(-653863)]]p=j and 10762569-(-599337)or 14001684-323099 t=j end end end end else if p<7184377-(-871854)then if p<1030548+6853930 then if p<7495857-(-324691)then if p<-431517+8241622 then if p<-315107+8093065 then t={}p=true c[m[788391-788390]]=p p=o[S(-940317+880646)]else p=c[m[-554689-(-554693)]]I=S(672597-732818)k=979999+20955462660607 M=c[m[-767006-(-767007)]]j=c[m[-182976-(-182978)]]T=j(I,k)t=M[T]I=p k=c[m[439998+-439993]]j=p T=k p=k and-660194-(-1043821)or-468809+7060252 end else t={}M=nil p=o[S(249949-309870)]end else if p<76348+7765745 then j=c[m[-541386+541388]]T=c[m[-880175+880178]]M=j==T p=3674016-1004158 t=M else p=248859+12582981 j=c[m[145142-145140]]M=not j t=M end end else if p<-522146+8529161 then if p<7904446-(-76586)then if p<-498588+8455877 then p=c[m[-1029284+1029285]]p=p and 15266422-355463 or 401262+901911 else M=S(1673-61923)k=S(-185010+125449)N=S(649583+-709262)t=o[M]j=c[m[-350853-(-350854)]]T=c[m[227660-227658]]g=-431503+21424472702087 I=T(k,g)M=j[I]p=t[M]j=c[m[672067-672066]]g=356708+23512896502113 T=c[m[-765003-(-765005)]]k=S(-600301-(-540510))I=T(k,g)M=j[I]t=p(M)M=t I=S(-1107731-(-1047913))t=c[m[1039430+-1039429]]g=438358+12531440871029 P=-517092+11503462758608 k=34452016822523-146001 j=c[m[666927+-666925]]T=j(I,k)p=t[T]j=c[m[199826-199825]]T=c[m[-838492-(-838494)]]k=S(860056-919754)I=T(k,g)T=S(-603538+543889)t=j[I]M[p]=t j=c[m[-550280-(-550283)]]k=c[m[969131-969130]]T=j[T]g=c[m[-523349-(-523351)]]X=g(N,P)I=k[X]T=T(j,I)p=T and 939376+9536420 or 509146-(-29492)t=T end else O=S(40107-99549)P=o[O]Y=26084785525304-(-269626)G=S(329962+-390229)Z=c[m[702069-702062]]w=c[m[687726+-687718]]L=w(G,Y)O=Z[L]g=P[O]O=-835122+835124 P=g(O)g=c[m[622477-622450]]p=g and 2899574-483292 or 706524+8932912 end else if p<8651747-623383 then p=t and 792582+2309117 or-954974+17639151 else I=S(-715831-(-656266))T=o[I]k=c[m[617163-617156]]P=5161808557520-(-1004435)N=S(-335888-(-276233))g=c[m[-727852-(-727860)]]X=g(N,P)I=k[X]k=false T[I]=k T=c[m[-749496+749516]]p=T and 10798113-998004 or 238158+12620857 end end end else if p<7968326-(-419789)then if p<9184015-943297 then if p<7782164-(-418699)then if p<274886+7812380 then T=T+k j=T<=I X=not g j=X and j X=T>=I X=g and X j=X or j X=9031342-788914 p=j and X j=-711015+16193183 p=p or j else j=c[m[460370+-460366]]T=S(-1024764+965063)T=j[T]T=T(j)j=nil p=528405+9335572 c[m[-668801+668805]]=j end else X=not g T=T+k t=T<=I t=X and t X=T>=I X=g and X t=X or t X=16010640-444801 p=t and X t=13192991-(-347632)p=p or t end else if p<-1045950+9375993 then N=363625-363625 P=32726+-32471 j=T p=c[m[-235504-(-235505)]]X=p(N,P)p=399229+7665558 M[j]=X j=nil else p=o[S(207163+-266699)]t={}end end else if p<8461874-(-34708)then if p<9041935-620864 then X=c[m[-85831-(-85837)]]B=S(-24859+-34811)w=S(-428627-(-368755))P=c[m[-744200+744205]]x=14960999699614-(-198296)Z=o[w]N=S(-384080-(-324244))L=c[m[-424419-(-424426)]]e=-803933+2083241068583 Q=465281+34002011956312 G=c[m[-700303+700311]]W=-325156+12703793302847 Y=G(B,x)w=L[Y]O=Z[w]w=.3 B=S(912642-972419)Y=o[B]x=c[m[981244+-981237]]u=S(-362862-(-302753))s=c[m[-662176-(-662184)]]F=s(u,e)B=x[F]G=Y[B]u=34744552286797-387866 B=c[m[-962374-(-962381)]]x=c[m[472617-472609]]e=S(332320-391954)F=S(-605962-(-546521))s=x(F,u)p=4663241-(-1043629)Y=B[s]L=G[Y]x=S(338120+-397897)B=o[x]s=c[m[-155914-(-155921)]]F=c[m[638115-638107]]u=F(e,W)x=s[u]Y=B[x]N=X[N]u=S(-654639+595239)e=-538325+34307013899580 x=c[m[508218+-508211]]s=c[m[820543-820535]]F=s(u,e)B=x[F]G=Y[B]Z=O(w,L,G)L=c[m[824454-824447]]e=8212498245105-268033 W=18458706972230-781491 B=S(-911351+851458)x=33473249091304-991749 G=c[m[694021-694013]]Y=G(B,x)w=L[Y]B=S(-519640+459753)Y=o[B]x=c[m[127609+-127602]]u=S(425544+-485580)s=c[m[-474915-(-474923)]]E=S(995582+-1055598)F=s(u,e)B=x[F]x=-1.2 G=Y[B]B=-38703+38703 s=490179-490179 Y=G(B,x,s)x=S(-63475+3588)B=o[x]e=S(-665195-(-605495))s=c[m[-585806+585813]]F=c[m[-432725+432733]]u=F(e,W)x=s[u]v=1008913+23791841101365 G=B[x]F=S(-653503+593975)s=o[F]u=c[m[631404+-631397]]e=c[m[-938108-(-938116)]]W=e(E,Q)F=u[W]x=s[F]F=381762+-381762 q=724021+33491398062262 Q=S(328147-387831)s=x(F)u=S(-1064658-(-1005130))F=o[u]e=c[m[103332+-103325]]W=c[m[786156-786148]]E=W(Q,v)v=S(-914123+854323)u=e[E]x=F[u]u=91988+-91898 e=S(-751983-(-692455))F=x(u)u=o[e]W=c[m[-489220+489227]]E=c[m[-538340+538348]]Q=E(v,q)e=W[Q]x=u[e]e=436367+-436367 u={x(e)}B=G(s,F,f(u))L=Y*B O={[w]=L}N=N(X,P,Z,O)X=S(-824316-(-764668))X=N[X]G=-304279+22114413759696 X=X(N)L=S(466479-526202)O=c[m[-860662+860669]]Z=c[m[-797975-(-797983)]]w=Z(L,G)P=O[w]X=N[P]P=S(219975-279385)N=nil P=X[P]P=P(X)else t=S(-868252+808390)M=S(130851+-190227)p=o[t]t=p(M)p=o[S(40504-100155)]t={}end else if p<-647741+9226857 then k=-242636+35184372331468 p={}c[m[381703-381701]]=p p=84415+5715338 N=S(-168839-(-109132))O=-670793-(-670794)X=-864035-(-864290)t=c[m[677713-677710]]I=t t=j%k c[m[72026+-72022]]=t g=j%X Z=O X=-570084-(-570086)k=g+X c[m[-324701-(-324706)]]=k X=o[N]N=S(764323-823802)g=X[N]X=g(M)g=S(761569-821436)P=X N=-582475-(-582476)T[j]=g O=635386-635386 w=Z<O g=-435380-(-435396)O=N-Z else t=c[m[334184-334183]]p=not t p=p and 6892706-477014 or 10596738-(-862472)end end end end end end end else if p<13092361-691100 then if p<94369+10571750 then if p<9839590-167373 then if p<8489206-(-795647)then if p<-864691+9739999 then if p<-856533+9657670 then if p<8317015-(-406938)then if p<9245619-549774 then T=c[m[812397+-812381]]p=T and 13400457-165404 or 14263439-42678 else M=S(367965+-427407)Z=319036+3802361358510 k=S(21455+-80961)t=o[M]N=235397+23186139828903 g=843460+2853307360876 j=c[m[1044649-1044648]]T=c[m[-786106+786108]]I=T(k,g)M=j[I]p=t[M]k=S(-1004619-(-944374))M=478917-478916 t=p(M)p=c[m[484248-484245]]j=c[m[-490930-(-490931)]]g=-987516+24668845260379 T=c[m[495856+-495854]]I=T(k,g)M=j[I]w=26406390645033-53537 X=S(-819174-(-759610))t=S(-337624+278120)I=c[m[43975-43974]]k=c[m[970217+-970215]]g=k(X,N)O=13237764061022-(-237750)N=S(-249419+189461)T=I[g]P=467303+34837944016375 k=c[m[-626846-(-626847)]]g=c[m[-410295+410297]]X=g(N,P)I=k[X]P=S(711996-771767)g=c[m[-966366-(-966367)]]X=c[m[820654+-820652]]N=X(P,O)k=g[N]X=c[m[492343+-492342]]O=S(-218853+159206)N=c[m[-864280+864282]]P=N(O,Z)g=X[P]t=p[t]N=c[m[889112-889111]]Z=S(-581675-(-522294))P=c[m[-971958+971960]]O=P(Z,w)X=N[O]N=372102+-372096 j={[T]=I;[k]=g,[X]=N}t=t(p,M,j)p=o[S(696066+-755741)]t={}end else M=c[m[-360506+360507]]t=#M M=-881600-(-881600)p=t==M p=p and 229572+1022747 or-484315+6688205 end else if p<714405+8128276 then t=true c[m[-641010+641032]]=t I=c[m[-282403+282426]]k=I()p=13359261-430982 else P=-34080+10895896598769 N=S(474605-534020)T=S(-81679+21639)j=c[m[-306167-(-306177)]]k=c[m[-91275-(-91280)]]g=c[m[197602-197596]]T=j[T]X=g(N,P)p=86907+10807444 I=k[X]T=T(j,I)t=T end end else if p<-171988+9229323 then if p<9548127-501934 then if p<8444275-(-543701)then j=c[m[830601+-830588]]p=j and 294471+5686549 or 2629606-878000 else p=c[m[-366749-(-366759)]]p=p and 6030508-(-1023127)or-946569+10451540 end else p=j p[t]=M p=2917631-(-655401)end else if p<9454756-180571 then t=false c[m[-159342-(-159353)]]=t j=c[m[-319384+319396]]T=j()p=-407055+16663891 else N=22491984869402-(-159951)T=S(-117420+57892)j=o[T]I=c[m[-298819-(-298823)]]X=S(299527+-359552)k=c[m[162125+-162120]]g=k(X,N)T=I[g]p=j[T]I=-267871-(-267971)T=M*I j=p(T)p=c[m[-455741+455752]]p=p and 7470178-93032 or 5109919-615747 end end end else if p<-757583+10325548 then if p<10391546-913802 then if p<9354651-1902 then if p<8320812-(-1015336)then M=r[-483407-(-483408)]T=c[m[190546-190545]]j=not T p=j and-798115+5681997 or 1034138+12172331 t=j else P=c[m[187002-186995]]O=c[m[-212751+212759]]w=S(-730183+670431)L=16174138345132-(-448191)Z=O(w,L)g=P[Z]p=-305161+8311904 P=false N[g]=P end else t=S(398670-458359)p=o[t]j=c[m[812065-812064]]g=28729092913863-706181 t=S(612970+-672937)T=c[m[-178402-(-178404)]]k=S(-762858+702698)t=p[t]I=T(k,g)M=j[I]k=S(-595284-(-535030))g=1369+13520796881727 t=t(p,M)p=S(1008279+-1067937)X=34892569763334-(-844146)j=c[m[812517+-812516]]p=t[p]T=c[m[484775+-484773]]I=T(k,g)M=j[I]j=183287-183284 p=p(t,M,j)k=S(500719+-560762)j=c[m[553400+-553399]]g=11142679340879-119563 T=c[m[-737191+737193]]I=T(k,g)t=S(-857535-(-797877))M=j[I]k=S(599199-658851)t=p[t]g=973913+31293824146579 t=t(p,M)p=S(-921286+861805)j=c[m[-151528+151529]]T=c[m[85353-85351]]I=T(k,g)M=j[I]g=S(783932+-843947)T=c[m[934008-934007]]I=c[m[-904894-(-904896)]]k=I(g,X)j=T[k]p=t[p]p=p(t,M,j)t={}p=o[S(-571255+511762)]end else if p<1017787+8541446 then p=false c[m[-400801-(-400812)]]=p p=o[S(-279588-(-220158))]t=295727-295727 c[m[-68561-(-68573)]]=t t={}else j=.1 M=S(-264022-(-204374))T=-932842-(-932843)I=-596749+596750 t=c[m[-140403-(-140407)]]M=t[M]p=547183+4317418 M=M(t,j,T,I)end end else if p<-938058+10560072 then if p<9612773-(-2979)then if p<-156895+9729523 then p=c[m[-615411-(-615413)]]M=c[m[-509054+509057]]j=c[m[541637-541633]]k=-45716+8162102706540 I=S(587025-647278)T=j(I,k)t=M[T]g=-82133+23856653839418 j=c[m[685166-685163]]k=S(-451117-(-390938))T=c[m[929683-929679]]I=T(k,g)M=j[I]p[t]=M p=o[S(324872-384992)]t={}else t=S(-862177-(-802342))p=o[t]t=p()X=25182887711288-42090 c[m[-503809-(-503812)]]=t M=c[m[-202218+202222]]T=c[m[-459871-(-459876)]]g=S(252375+-311771)I=c[m[-458486-(-458492)]]k=I(g,X)j=T[k]p=M[j]M=S(29900+-89972)M=p[M]N=1024715+16968324348946 j=J(8971645-(-316354),{m[176785-176778];m[570149-570141];m[-373306-(-373311)];m[368297+-368291],m[701028-701019];m[-193892+193902],m[-902497-(-902508)],m[512795-512783];m[-34763+34776]})M=M(p,j)c[m[701335+-701334]]=M j=c[m[-312591+312595]]I=c[m[-1025148-(-1025153)]]k=c[m[-1030126+1030132]]t={}X=S(-965274-(-905104))g=k(X,N)T=I[g]p=j[T]T=J(14571837-413023,{m[-734059-(-734066)],m[-368142+368150];m[769919+-769916],m[-511689+511703],m[360416+-360411],m[-383221-(-383227)];m[-770482+770497];m[731413+-731397];m[-877442+877459],m[-599123-(-599141)]})j=S(-40992-19080)j=p[j]j=j(p,T)c[m[-368994-(-368996)]]=j p=o[S(-336166+276232)]end else t=S(-294603+235080)t=g[t]p=205483+3901495 t=t(g)end else if p<-485896+10137097 then p=882611-276556 N=nil X=nil else p=c[m[630576-630575]]t=S(406085-465786)t=p[t]t=t(p)p=nil c[m[190349-190348]]=p p=3815765-162101 end end end end else if p<9804143-(-345448)then if p<10422232-465278 then if p<9292326-(-610619)then if p<10069294-206169 then if p<9270089-(-507073)then p=981284-981284 g=S(51821-111593)c[m[-10441-(-10443)]]=p M=c[m[780302-780299]]X=760999+27213485397209 T=c[m[-420092-(-420096)]]I=c[m[-750981-(-750986)]]p=o[S(854633+-914761)]k=I(g,X)j=T[k]t=M[j]M=S(-958407-(-898335))M=t[M]j=H(10985619-(-651945),{m[511826+-511824],m[117800-117794];m[300529-300522],m[-705405-(-705409)],m[-532580-(-532585)]})M=M(t,j)c[m[-702332+702333]]=M t={}else T=c[m[-615990-(-616010)]]I=S(665396-725097)I=T[I]I=I(T)T=nil c[m[510289+-510269]]=T p=12428254-(-430761)end else T=c[m[772097-772092]]N=S(108162+-168143)k=c[m[-479945-(-479951)]]P=-763227+9431543641730 g=c[m[953156+-953149]]X=g(N,P)I=k[X]P=4843313114834-(-432637)k=false T[I]=k T=c[m[-1035695+1035703]]k=c[m[-252567+252573]]g=c[m[354132-354125]]N=S(-223040+163593)X=g(N,P)I=k[X]P=13423352444182-(-582484)k=false T[I]=k N=S(-977858+918026)T=c[m[-645195-(-645204)]]Z=S(-4201-55776)k=c[m[407656+-407650]]g=c[m[-401056-(-401063)]]X=g(N,P)I=k[X]P=34031970056319-735896 k=false T[I]=k T=c[m[161519+-161509]]k=c[m[620855-620849]]g=c[m[-793015+793022]]N=S(204054-263603)X=g(N,P)I=k[X]X=S(-23282-36449)g=o[X]L=23180399620699-(-800719)N=c[m[889278-889272]]w=34072729228043-(-830191)P=c[m[-605998+606005]]O=P(Z,w)X=N[O]N=424336+-424286 P=-227269+227319 k=g[X]X=480378+-480328 g=k(X,N,P)T[I]=g T=c[m[-446522-(-446532)]]k=c[m[-708295-(-708301)]]N=S(-694267-(-634113))P=982786+8227659108341 g=c[m[245514-245507]]w=S(-141994+82274)X=g(N,P)N=S(-58269+-1508)I=k[X]X=o[N]P=c[m[-678915+678921]]O=c[m[-221264-(-221271)]]Z=O(w,L)N=P[Z]Z=S(397665-457709)g=X[N]w=-325101+3009521990502 N=c[m[187550-187544]]P=c[m[358922+-358915]]O=P(Z,w)X=N[O]k=g[X]T[I]=k T=c[m[997306-997295]]c[m[952388-952376]]=T I=c[m[-907547-(-907560)]]k=I()I=c[m[-30359+30373]]p=I and 921668+13213602 or 638594+2521476 end else if p<-271039+10210712 then G=Y W=G L[G]=W G=nil p=11842467-991127 else p=false j=false t=false w=23750390891699-579968 P=5288951054666-(-297044)Z=S(107155+-166872)c[m[-483403-(-483404)]]=p c[m[-344856-(-344858)]]=t M=c[m[116372+-116369]]c[m[-828446+828450]]=M c[m[-551264+551269]]=j T=c[m[-508577-(-508583)]]k=c[m[-370670-(-370677)]]N=S(-475024-(-414780))g=c[m[253792-253784]]X=g(N,P)I=k[X]X=S(-978922-(-919175))g=o[X]N=c[m[903985-903978]]P=c[m[114735-114727]]O=P(Z,w)X=N[O]w=-135982+30136285350399 P=.15 k=g[X]X=.15 N=c[m[-564873+564876]]g=k(X,N,P)T[I]=g N=S(-30284+-29295)P=22598469945529-647070 T=c[m[918709+-918700]]k=c[m[-129891-(-129898)]]g=c[m[-784758-(-784766)]]X=g(N,P)I=k[X]X=S(-658432+598545)g=o[X]Z=S(739660+-799044)N=c[m[-123043-(-123050)]]P=c[m[-622611-(-622619)]]O=P(Z,w)X=N[O]N=574108+-574107.5 k=g[X]P=-119076+119076 X=679600-679600 Z=S(50709-110843)g=k(X,N,P)P=-91693+26291341235711 T[I]=g T=c[m[-472596-(-472606)]]N=S(-821765+762038)k=c[m[692830+-692823]]g=c[m[333372+-333364]]w=23174937249834-(-238077)X=g(N,P)I=k[X]X=S(721249+-781136)g=o[X]N=c[m[590852+-590845]]P=c[m[-8097+8105]]O=P(Z,w)P=-607637+607637 X=N[O]k=g[X]N=.44 X=143857-143857 g=k(X,N,P)L=29988581376174-(-505310)N=S(-950138+890191)T[I]=g P=713139+28026906366280 T=c[m[920331-920320]]k=c[m[648114-648107]]g=c[m[-953527+953535]]X=g(N,P)I=k[X]Z=S(148329-207782)X=S(-889852-(-830121))g=o[X]N=c[m[-374091-(-374098)]]P=c[m[-895108+895116]]w=-646583+16828320955475 O=P(Z,w)X=N[O]P=-579255-(-579295)N=283471+-283411 k=g[X]X=880684+-880604 g=k(X,N,P)T[I]=g N=S(764816+-824764)T=c[m[992138-992127]]k=c[m[1027541-1027534]]g=c[m[573368+-573360]]P=26760927574316-247935 X=g(N,P)w=S(881719+-941429)N=S(456820+-516597)I=k[X]X=o[N]P=c[m[203797-203790]]O=c[m[-158651+158659]]Z=O(w,L)N=P[Z]Z=S(-453363-(-393899))w=4888420516380-(-804552)g=X[N]N=c[m[-924867-(-924874)]]P=c[m[650676+-650668]]O=P(Z,w)X=N[O]k=g[X]N=S(721761+-781772)T[I]=k P=2019491665353-(-519651)T=c[m[-970840-(-970852)]]k=c[m[-206517-(-206524)]]g=c[m[-706197-(-706205)]]X=g(N,P)N=S(-486574+426399)P=11118633343361-(-785080)I=k[X]k=false T[I]=k T=c[m[-756441+756454]]k=c[m[-168644+168651]]g=c[m[1033685-1033677]]X=g(N,P)P=11513+19456560051819 I=k[X]k=false N=S(684279+-744363)T[I]=k T=c[m[-666643+666657]]k=c[m[-756226-(-756233)]]g=c[m[854085-854077]]X=g(N,P)I=k[X]k=false T[I]=k T=c[m[-445197-(-445212)]]p=T and 797129+6638169 or 226391+8442104 end end else if p<9076923-(-1007124)then if p<236677+9820345 then if p<-618609+10580554 then j=c[m[184750-184741]]T=S(426671-486194)T=j[T]T=T(j)j=nil p=-856806+3158120 c[m[708568+-708559]]=j else O=c[m[-462696+462701]]G=-395054+7197853489 L=S(525559+-585140)p=8005808-753684 Z=c[m[443700-443694]]N=S(-563683-(-503722))w=Z(L,G)P=O[w]N=g[N]N=N(g,P)t=N end else M=T p=I p=T and-504167+13275048 or 6753129-(-592613)end else if p<458937+9676742 then p=6299536-(-713677)else p=13262212-614217 end end end else if p<10973751-505330 then if p<9359490-(-980331)then if p<10575551-268570 then if p<9176089-(-1013689)then t=S(766652+-826864)p=o[t]t=p()p=9682465-(-996844)else N=nil Z=nil w=nil Y=V(Y)P=V(P)G=nil N=S(-630749+570870)P=S(-455800-(-396093))j=V(j)g=nil X=V(X)j=nil g=S(-758213-(-698685))T=V(T)T=nil I=V(I)L=nil I=z()k=V(k)c[I]=j w=z()L={}O=V(O)j=z()O=z()c[j]=T X=S(-301358+241830)k=o[g]G=-349494-(-349495)g=S(838793-898802)T=k[g]k=z()c[k]=T g=o[X]X=S(-510660+450659)T=g[X]Z={}X=o[N]N=S(-668458+608460)g=X[N]N=o[P]P=S(360394-420112)X=N[P]p=-718305+11569645 Y=391855-391599 N=87043-87043 P=z()c[P]=N F=Y Y=-966769-(-966770)N=-705299+705301 u=Y Y=333466-333466 c[O]=N e=u<Y Y=G-u N={}c[w]=Z Z=-857504-(-857504)end else p=c[m[-634545-(-634546)]]t=S(931513-991036)t=p[t]t=t(p)p=2627105-795313 end else if p<10318734-(-110624)then p=false c[m[-349231-(-349232)]]=p t=c[m[-174657+174660]]p=t and 3191718-(-527302)or-246703+4813260 else t=S(787732-847772)g=5099508714854-(-949216)p=c[m[271613+-271611]]j=c[m[-915170-(-915173)]]T=c[m[-656551+656555]]k=S(78251-137976)t=p[t]I=T(k,g)M=j[I]t=t(p,M)M=t p=not M p=p and-641923+11277128 or 407177+6228989 end end else if p<10905041-281895 then if p<-492817+11015695 then if p<10044729-(-457981)then j=t p=S(60063+-119902)p=j[p]w=-964551+22098762407929 p=p(j,M)N=814370+3080016664696 c[m[873098+-873094]]=p t=c[m[-296218-(-296222)]]I=c[m[75406-75405]]X=S(760743+-820284)k=c[m[-760625+760627]]Z=S(-654935+595447)g=k(X,N)X=S(414299+-474076)T=I[g]g=o[X]N=c[m[-188715+188716]]p=o[S(-719779-(-659610))]P=c[m[-845529-(-845531)]]O=P(Z,w)Z=34248183386679-431083 M=nil X=N[O]O=S(165238+-224989)k=g[X]X=c[m[361147-361146]]N=c[m[124087+-124085]]P=N(O,Z)g=X[P]I=k[g]t[T]=I t={}j=nil else l=c[j]p=l and-467611+2163574 or 315870+4452805 t=l end else p=c[m[-665523-(-665524)]]t=S(-370287-(-310586))t=p[t]t=t(p)p=9071193-(-704029)end else if p<-641954+11281501 then p=o[S(684970+-745132)]t={}else p=c[m[-892460-(-892461)]]p=p and 14613399-270348 or 632083+1190434 end end end end end else if p<159019+11341193 then if p<10845846-(-243536)then if p<385290+10436011 then if p<10127382-(-603904)then if p<10264801-(-422157)then if p<-1029148+11704163 then T=c[m[-1039285-(-1039304)]]N=S(-1017109-(-957363))k=c[m[-594311-(-594318)]]O=194694+26307250075476 p=8461759-413256 g=c[m[123004+-122996]]P=22190563059370-(-459187)X=g(N,P)P=S(-437416-(-377364))I=k[X]g=c[m[860131-860124]]X=c[m[-833432+833440]]N=X(P,O)k=g[N]T[I]=k else p=126029+2828430 j=nil T=nil k=nil I=nil end else p=c[m[-894678-(-894683)]]t=p()p=-601926+11795720 end else if p<-948595+11757200 then c[j]=l i=c[E]R=-513308+513309 d=i+R n=q[d]K=Z+n n=-685065+685321 p=K%n Z=p p=-601518+1443011 d=c[W]n=w+d d=-133725-(-133981)K=n%d w=K else p=true c[m[-799065+799066]]=p t=c[m[-734855-(-734859)]]p=t and 9137659-(-429501)or 5356724-492123 end end else if p<9874289-(-1020984)then if p<11077512-191395 then if p<11829643-983237 then p=c[X]F=701383+-701377 s=646745+-646744 x=p(s,F)p=S(370575+-430397)F=S(-232468+172646)o[p]=x s=o[F]F=726192-726190 p=s>F p=p and 12550896-906637 or 6598511-932760 else Y=Y+u W=not e G=Y<=F G=W and G W=Y>=F W=e and W G=W or G W=9891118-(-37857)p=G and W G=623150+3483150 p=p or G end else p=M M=t p=M and 3984749-(-518240)or 269085+11518887 end else if p<-507789+11454231 then p=c[m[229682-229676]]p=p and 591782+8980203 or 909826+6199047 else p=16660372-11257 I=c[m[-474489-(-474510)]]k=S(-53382-6319)k=I[k]k=k(I)I=nil c[m[45078-45057]]=I end end end else if p<-346825+11743405 then if p<-596474+11936692 then if p<191773+11123921 then if p<-38990+11208243 then T=c[m[-377324+377342]]p=T and-275904+649354 or 1089503-(-642452)else p=o[S(-768359+708703)]t={}end else T=c[m[-114501-(-114507)]]j=T==M t=j p=1082015-653362 end else if p<-942073+12290438 then g=c[m[-343195-(-343199)]]k=not g p=741985+5790244 T=k else p=-263243+13941828 T=c[m[-924369+924372]]j=not T t=j end end else if p<12228509-772312 then if p<12165624-744042 then if p<313884+11096066 then p=4262079-858072 else p=true p=2714404-1020812 end else p=t and 10487808-(-243414)or-500341+15296825 end else if p<12446453-983438 then M=S(-551429+491864)g=25420975022569-684972 t=o[M]k=S(-545509-(-485470))j=c[m[186810+-186807]]T=c[m[129868-129864]]I=T(k,g)M=j[I]p=t[M]p=p and 13837476-635938 or 363057+13221552 else t=S(-738429-(-678505))k=S(714039-773751)p=o[t]g=6014161248059-955467 j=c[m[-985421-(-985422)]]T=c[m[215682+-215680]]I=T(k,g)k=901773+7229401959065 M=j[I]I=S(149881-209796)t=p(M)g=5594895318123-(-429506)p=c[m[-443576-(-443579)]]M=c[m[-344787+344788]]j=c[m[407633-407631]]T=j(I,k)t=M[T]j=c[m[12657+-12656]]T=c[m[-940020+940022]]k=S(-879772+819764)I=T(k,g)M=j[I]p[t]=M t=S(-635916-(-575729))N=9865292988378-(-283159)X=S(27599-87571)p=o[t]M=c[m[571364+-571363]]k=-762290+16871576436834 j=c[m[1009332+-1009330]]I=S(-12572+-47029)T=j(I,k)t=M[T]T=S(-342158-(-282427))j=o[T]I=c[m[-947861+947862]]k=c[m[544651-544649]]g=k(X,N)T=I[g]I=715859+-715809 g=12793362019343-1039562 M=j[T]k=-811099+811229 T=-75045+75075 j=M(T,I,k)M=S(679903-739345)p[t]=j t=o[M]k=S(-100866+41043)j=c[m[-545895+545896]]T=c[m[21212-21210]]I=T(k,g)M=j[I]j=U(-138346+12491905,{m[301640-301639];m[908198-908196];m[205691-205687],m[283349-283346];m[1047229+-1047224]})p=t[M]M=-901212-(-901214)t=p(M,j)p=-497896-(-963949)end end end end else if p<12479996-684064 then if p<-531542+12189932 then if p<-60370+11700747 then if p<-908418+12540605 then if p<10666086-(-937112)then k=S(702718-762590)t=c[m[-1043723+1043729]]j=c[m[-79729+79734]]I=o[k]O=10273690144614-539830 g=c[m[98744-98737]]P=S(561552-621018)X=c[m[916283+-916275]]N=X(P,O)L=S(-311688-(-251805))k=g[N]Y=-433605+11130299953667 T=I[k]P=S(864862-924639)G=1179362207373-812136 k=.3 N=o[P]O=c[m[-621120-(-621127)]]Z=c[m[453035+-453027]]w=Z(L,G)P=O[w]G=S(923229-982698)X=N[P]P=c[m[721784+-721777]]w=S(-45468-14141)L=25171889262908-(-253069)O=c[m[549908-549900]]Z=O(w,L)M=S(-882553+822717)O=S(262667+-322444)N=P[Z]g=X[N]P=o[O]Z=c[m[84081-84074]]w=c[m[-68538+68546]]L=w(G,Y)G=-412782+25253302614621 O=Z[L]L=S(883759-943190)N=P[O]O=c[m[678541+-678534]]Z=c[m[968351+-968343]]w=Z(L,G)G=-981094+22296664924404 P=O[w]X=N[P]I=T(k,g,X)p=610180+1959735 O=32950284626017-601202 g=c[m[546032-546025]]B=S(-298470+238859)x=578939+20070638554887 L=S(626573-686398)P=S(-843071+783648)X=c[m[155020-155012]]N=X(P,O)P=S(163487-223374)F=22768008436691-(-396695)k=g[N]N=o[P]O=c[m[748747-748740]]Z=c[m[571099+-571091]]w=Z(L,G)P=O[w]X=N[P]Z=-0.8 O=.3 P=-0.3 N=X(P,O,Z)M=t[M]s=30880998895075-(-854601)O=S(-280969-(-221082))P=o[O]Y=1800068942822-837792 Z=c[m[123423+-123416]]G=S(426970-486964)w=c[m[222561+-222553]]L=w(G,Y)w=S(-533069-(-473541))O=Z[L]X=P[O]Z=o[w]L=c[m[-519884+519891]]G=c[m[-100581+100589]]Y=G(B,x)w=L[Y]O=Z[w]L=S(928795-988323)w=-699758+699648 Z=O(w)w=o[L]G=c[m[808788-808781]]Y=c[m[-877467+877475]]x=S(209687-269599)B=Y(x,s)L=G[B]O=w[L]L=-464134-(-464114)s=S(-157679+97897)w=O(L)G=S(123291+-182819)L=o[G]Y=c[m[996832+-996825]]B=c[m[306240+-306232]]x=B(s,F)G=Y[x]O=L[G]G=-652179+652189 L={O(G)}P=X(Z,w,f(L))g=N*P T={[k]=g}M=M(t,j,I,T)X=24723826439685-739597 t=S(745142-804790)t=M[t]t=t(M)g=S(-1019419+959260)T=c[m[-920849-(-920856)]]I=c[m[213646-213638]]k=I(g,X)j=T[k]t=M[j]j=S(817444-876854)M=nil j=t[j]j=j(t)else p=o[S(-249358-(-189665))]t={}M=nil end else t=c[m[22990-22989]]M=r[-301705-(-301706)]p=t+M c[m[-338752+338753]]=p j=c[m[-537469-(-537471)]]T=1013495-1013495 t=j<=T p=t and 6955256-393186 or 5052944-1042538 end else if p<-1030342+12685715 then s=S(-956269+896212)p=o[s]u=S(395168+-454858)F=o[u]s=p(F)p=S(1016273+-1076095)o[p]=s p=-827814+15058055 else t={}p=o[S(-829149+769264)]end end else if p<12707755-939739 then if p<10735013-(-969145)then if p<474196+11203007 then p=c[m[-66393+66394]]t=S(-996269+936746)t=p[t]t=t(p)p=10183789-(-282660)else t=S(-199029+139207)M=S(-792936-(-733246))p=o[t]t=o[M]M=S(-476749-(-417059))o[M]=p M=S(323234-383056)o[M]=t p=824039+2579968 M=c[m[-1002767+1002768]]j=M()end else t=M p=j p=-599209+5842803 end else if p<11732019-(-55715)then T=11484801-(-424458)t=-632245+14071597 j=S(-547543+487682)M=j^T p=t-M M=p t=S(-534458+474616)p=t/M t={p}p=o[S(-1107499-(-1048090))]else M=nil p=o[S(481802+-541528)]t={}end end end else if p<-195453+12172423 then if p<-803702+12707295 then if p<12068355-239710 then if p<11928745-108125 then t=S(-232383-(-172682))p=c[m[881068-881066]]t=p[t]t=t(p)p=972865+8616811 else T=S(-539370+479928)j=o[T]N=15827719187021-904579 I=c[m[728859+-728857]]X=S(243476-303469)k=c[m[290224-290221]]g=k(X,N)T=I[g]t=j[T]I=c[m[256740+-256736]]p=5948809-(-1037149)T=1.8 j=t(T,I)end else I=S(-542708-(-482856))k=6529562504473-(-450247)p=c[m[422144-422138]]M=c[m[-127906-(-127913)]]j=c[m[-517941+517949]]T=j(I,k)I=p t=M[T]k=c[m[268279+-268275]]j=p T=k p=k and 5688629-(-147730)or 243524+14889631 end else if p<809359+11123448 then t=false p=true c[m[-427906+427907]]=p c[m[30938-30936]]=t M=c[m[710876-710873]]p=M and 4331421-714628 or 635256+4079733 else M=c[m[179981-179980]]j=c[m[-364195-(-364197)]]X=9527093181792-(-332788)O=874579+10281695705696 t=M-j j=c[m[-374902-(-374905)]]T=c[m[411997-411995]]M=j-T p=t/M M=p j=S(-233208+173680)t=o[j]T=c[m[-887205+887209]]g=S(185794-245970)I=c[m[83738-83733]]k=I(g,X)P=S(-1024052+963981)j=T[k]T=-427353+427354 p=t[j]j=-123028-(-123028)g=S(773029+-833271)t=p(M,j,T)p=c[m[-17618+17624]]M=t X=3847425525087-81504 T=c[m[-1016266-(-1016270)]]I=c[m[-907760+907765]]k=I(g,X)j=T[k]k=S(-283295+223548)I=o[k]g=c[m[-751208+751212]]X=c[m[-843958+843963]]N=X(P,O)O=28774073776340-(-949122)k=g[N]X=.15 T=I[k]g=c[m[-211263-(-211264)]]k=.15 I=T(k,g,X)X=101662+28984915765147 p[j]=I p=c[m[431423+-431416]]g=S(99370+-159008)T=c[m[218235-218231]]P=S(421981-481954)I=c[m[69789+-69784]]k=I(g,X)j=T[k]k=S(-669780+609893)I=o[k]g=c[m[-768599+768603]]X=c[m[923405-923400]]N=X(P,O)k=g[N]T=I[k]X=c[m[9014-9013]]N=120795+-120793 k=-778225+778225 g=X/N X=867999+-867999 I=T(k,g,X)X=-961783+12520104805309 p[j]=I p=c[m[654406-654398]]T=c[m[114923+-114919]]g=S(-490340-(-430885))I=c[m[452060+-452055]]k=I(g,X)j=T[k]P=S(-292808+232569)k=S(-500355+440468)I=o[k]g=c[m[-330670+330674]]X=c[m[-158649+158654]]O=2586136646847-(-995317)N=X(P,O)k=g[N]T=I[k]N=c[m[720818+-720817]]k=73357+-73357 P=442707-442705 X=N/P N=.06 g=X-N X=-707887+707887 I=T(k,g,X)p[j]=I p=c[m[904971+-904962]]p=p and-991476+3877575 or-709683+2678173 end end else if p<12035263-(-199212)then if p<-946516+13069392 then j=c[m[767572+-767569]]T=-791755-(-791756)M=j~=T p=M and 188822+4682853 or-282816+15446386 else N=S(981191-1040650)P=D(69529+11717740,{})t=S(-601079-(-541522))p=o[t]I=S(-899665+839608)M=c[m[9+-5]]T=o[I]X=o[N]N={X(P)}X=232591+-232589 g={f(N)}k=g[X]I=T(k)T=S(94299-153964)j=M(I,T)M={j()}t=p(f(M))M=t j=c[m[787355-787350]]t=j p=j and 12275577-936521 or-132589+561242 end else if p<-669857+13046997 then t=S(794079+-854266)k=22836+5074808238087 p=o[t]M=c[m[-601678+601679]]j=c[m[932096+-932094]]I=S(-973799+913792)T=j(I,k)t=M[T]T=S(-380676-(-320945))X=S(-53852+-6093)j=o[T]I=c[m[652670-652669]]N=703714+31352164187173 k=c[m[979806+-979804]]g=k(X,N)T=I[g]M=j[T]k=570580-570420 T=363339+-363299 I=-889837-(-889917)j=M(T,I,k)p[t]=j t=c[m[-919322+919325]]p=not t p=p and-1039529+8836502 or 3040132-(-532900)else L=S(627389-687268)w=o[L]L=S(-752674+692834)p=1594171-(-145277)Z=w[L]P=Z end end end end end end else if p<903313+13409587 then if p<13582978-150314 then if p<12740870-(-105209)then if p<-985397+13570507 then if p<12988083-486826 then if p<12393512-(-95048)then if p<12902107-471428 then p=560679+4242604 T=S(-1096812-(-1037353))t=o[T]I=U(786528-543594,{m[192655-192653],m[-960379+960382];m[-100311+100315]})T=t(I)else Z=33185792307335-(-986070)j=c[m[498076+-498064]]p=8899544-(-36596)N=25540670092261-(-539280)I=c[m[86355-86349]]k=c[m[-650992-(-650999)]]X=S(754229-814365)g=k(X,N)T=I[g]g=S(-113561-(-53830))k=o[g]O=S(-351119+291250)X=c[m[-746899+746905]]N=c[m[41218+-41211]]P=N(O,Z)N=697909-697859 g=X[P]I=k[g]X=-687458+687578 g=253533+-253483 k=I(g,X,N)j[T]=k end else F=#L Y=-612869+612870 G=T(Y,F)W=596256-596255 Y=g(L,G)F=c[w]p=2124260-291747 e=Y-W u=X(e)F[Y]=u G=nil Y=nil end else if p<-915170+13438731 then N=-500762+10612890564456 T=S(602894-663144)j=o[T]I=c[m[516063+-516058]]k=c[m[-925511+925517]]X=S(-405991+346295)w=3451245172096-462649 g=k(X,N)N=9252095632201-(-748939)P=29950318660969-(-518417)T=I[g]X=S(-762271+702163)t=j[T]I=c[m[-1002542-(-1002547)]]G=S(-7057+-52709)k=c[m[351410+-351404]]g=k(X,N)T=I[g]N=-368627+24790799371531 X=S(-194603-(-135114))j=t(T)c[m[-628065+628077]]=j t=c[m[631584+-631572]]I=c[m[323882+-323877]]k=c[m[-244372+244378]]g=k(X,N)N=S(-887183+827339)T=I[g]k=c[m[199179+-199174]]g=c[m[509463+-509457]]X=g(N,P)B=-482346+10680648052631 N=736406+3136505415966 I=k[X]t[T]=I t=c[m[527585+-527573]]Z=S(386667-446247)I=c[m[129682+-129677]]X=S(912515+-972334)k=c[m[834675+-834669]]g=k(X,N)N=-908867+28925602124512 L=-636632+32024130154776 T=I[g]I=M t[T]=I t=c[m[-766058+766070]]X=S(-61893+1861)I=c[m[107915-107910]]k=c[m[-199995-(-200001)]]g=k(X,N)T=I[g]I=c[m[114865+-114854]]X=S(217284+-277374)t[T]=I Y=26020460616290-(-595186)t=c[m[-537424+537436]]N=20006300565216-(-337284)I=c[m[-250073-(-250078)]]k=c[m[27228-27222]]g=k(X,N)X=S(-645797+585910)T=I[g]g=o[X]N=c[m[638231-638226]]P=c[m[60460-60454]]O=P(Z,w)p=-920577+12708549 X=N[O]k=g[X]P=1008320-1008320 X=-945812+945812 N=-1.2 g=k(X,N,P)w=S(-545414-(-485563))N=S(-13257+-46630)X=o[N]P=c[m[-957695+957700]]O=c[m[-813062+813068]]Z=O(w,L)N=P[Z]k=X[N]O=S(319697+-379225)P=o[O]Z=c[m[-808414-(-808419)]]w=c[m[832564-832558]]L=w(G,Y)O=Z[L]N=P[O]Y=S(953021-1012977)O=-845725+845725 Z=S(472194-531722)P=N(O)O=o[Z]w=c[m[-763625+763630]]L=c[m[657139-657133]]G=L(Y,B)Z=w[G]N=O[Z]Z=781685+-781595 B=S(557727-617854)O=N(Z)w=S(-528176-(-468648))Z=o[w]L=c[m[-433221-(-433226)]]x=-998929+2434654159486 G=c[m[-981492+981498]]Y=G(B,x)w=L[Y]N=Z[w]w=-263283+263283 Z={N(w)}X=k(P,O,f(Z))I=g*X t[T]=I X=S(255222+-315031)N=737058+7707664043747 t=c[m[-490653+490665]]I=c[m[-885168+885173]]k=c[m[-160310+160316]]g=k(X,N)T=I[g]I=c[m[-759985+759996]]t[T]=I else p=c[m[1041951+-1041949]]k=4134801749808-(-446549)M=c[m[170941-170938]]I=S(547575-607656)j=c[m[274456-274452]]T=j(I,k)I=p t=M[T]j=p k=c[m[515548-515543]]T=k p=k and 949679-(-947293)or 883108+9189781 end end else if p<11800267-(-984297)then if p<893667+11762110 then if p<13407165-777384 then s=S(-664271-(-604564))x=o[s]s=S(347135+-407248)B=x[s]N=O x=B(M,N)B=c[m[140648-140642]]s=B()N=nil p=1017689+4782064 Y=x+s G=Y+g Y=906205+-905949 L=G%Y Y=T[j]g=L s=639540-639539 x=g+s B=I[x]G=Y..B T[j]=G else p=o[S(115141-175379)]t={j}end else p=j p[t]=M t={}p=o[S(812488+-872487)]end else if p<838147+11959887 then M=c[m[615062+-615060]]p=-693283+8705563 t=M else p=t and-41190+11872774 or 11905270-711476 end end end else if p<13469768-266886 then if p<-319128+13418792 then if p<13951086-971303 then if p<12525212-(-381775)then I=c[m[-937976-(-937997)]]p=I and-506306+11548123 or 17226876-577761 else I=c[m[383736+-383712]]k=I()X=c[m[-670572+670597]]k=p L=10880767824986-(-917360)P=c[m[-764241+764248]]w=S(634784+-694573)O=c[m[-485841-(-485849)]]Z=O(w,L)N=P[Z]g=X[N]L=237097+9656629539687 P=c[m[-334675+334682]]w=S(62164+-122089)X=S(-985241+925201)O=c[m[603120-603112]]Z=O(w,L)N=P[Z]X=g[X]X=X(g,N)I=X p=X and 444904+7133798 or 5339545-181736 end else p=c[m[-815387+815388]]t=p()p=o[S(343793+-403535)]t={}end else if p<13239547-70650 then I=S(-540500+480798)p=c[m[-184534-(-184536)]]M=c[m[420876+-420873]]k=561920+6914663758227 j=c[m[714408+-714404]]T=j(I,k)t=M[T]g=2496366535957-(-892789)k=S(459218+-518685)j=c[m[-448190+448193]]T=c[m[-55304-(-55308)]]I=T(k,g)M=j[I]p[t]=M p=o[S(-982355-(-922489))]t={}else p=c[m[-400865+400867]]g=945749+35139148288405 M=c[m[1016230-1016227]]j=c[m[-733582+733586]]k=-248812+10847695331239 I=S(214817+-275085)T=j(I,k)t=M[T]j=c[m[80327+-80324]]T=c[m[939150+-939146]]k=S(262615-322339)I=T(k,g)M=j[I]p[t]=M p=o[S(339675-399910)]t={}end end else if p<147757+13185059 then if p<-239283+13525026 then if p<-548390+13779925 then p=5212138-328256 j=c[m[760127-760125]]t=j else P=394416+3265376993600 N=S(-234477+174772)T=c[m[648773+-648757]]k=c[m[343324+-343317]]g=c[m[363109+-363101]]w=-472506+5261804896076 X=g(N,P)Z=S(-89929+29739)I=k[X]k=true T[I]=k T=c[m[735865+-735849]]k=c[m[-486493+486500]]P=-848233+17122961772686 g=c[m[903615+-903607]]N=S(930041+-989983)X=g(N,P)I=k[X]X=S(-15725+-44006)g=o[X]N=c[m[-983595-(-983602)]]P=c[m[301288-301280]]O=P(Z,w)X=N[O]k=g[X]P=742145-742095 p=1045415+13175346 N=-130014+130134 X=768135+-768085 g=k(X,N,P)T[I]=g end else p=c[m[-730489-(-730492)]]M=c[m[76147+-76146]]k=972510+19699443600631 I=S(-239204+179798)j=c[m[-193343-(-193345)]]T=j(I,k)t=M[T]k=S(-362213+302217)j=c[m[480591-480590]]g=6030082959499-(-74348)T=c[m[398171+-398169]]I=T(k,g)M=j[I]p[t]=M p=1343732-877679 end else if p<14332073-906347 then T=c[m[360786-360783]]M=T p=1000313+10704743 else i=451229+-451227 p=3617936-647512 d=q[i]i=c[v]n=d==i l=n end end end end else if p<591565+13323173 then if p<560597+13003682 then if p<450943+13016638 then if p<13533550-76577 then if p<260447+13186333 then n=-648607-(-648608)p=329617+10417521 K=q[n]l=K else M=c[m[-647176+647177]]t=M p=M and 430956+4812638 or-322087+3081120 end else M=c[m[382622+-382614]]p=M and 225538+14505266 or 817281-(-283080)end else if p<13628339-94245 then K=c[j]p=K and-696289+14135810 or 11299606-552468 l=K else M=V(M)j=V(j)p=o[S(852841+-912370)]t={}end end else if p<120236+13614150 then if p<12839278-(-853524)then if p<243680+13366165 then I=S(518493+-578254)t=S(302124-361689)k=11950828368071-875274 p=o[t]X=S(-123285+63182)g=908871+32225899797591 M=c[m[-109842-(-109845)]]j=c[m[132394+-132390]]T=j(I,k)k=23425516634673-55189 t=M[T]M=true p[t]=M p=c[m[1002392-1002390]]M=c[m[-683761-(-683764)]]I=S(377156-437369)j=c[m[-144357-(-144361)]]T=j(I,k)t=M[T]j=c[m[396711-396708]]k=S(-273678-(-214178))T=c[m[-743098+743102]]I=T(k,g)M=j[I]p[t]=M p=c[m[66586+-66581]]M=c[m[387016-387013]]k=15625782213087-(-336525)I=S(-51068-8456)j=c[m[-290444+290448]]T=j(I,k)N=19466622193870-552294 t=M[T]T=S(-910744+851013)j=o[T]I=c[m[140818+-140815]]k=c[m[-356734-(-356738)]]g=k(X,N)k=-651819-(-651819)T=I[g]I=794021+-793821 M=j[T]g=215697+17898015004157 T=276195+-275940 j=M(T,I,k)p[t]=j p=c[m[862929+-862923]]I=S(-170285-(-110754))k=589921+33549490060453 M=c[m[688590+-688587]]j=c[m[782504+-782500]]T=j(I,k)k=856734+24761530604140 t=M[T]M=true p[t]=M p=c[m[235807-235801]]M=c[m[630712+-630709]]j=c[m[132119-132115]]I=S(-358691-(-298938))T=j(I,k)t=M[T]M=265578-265576 p[t]=M M=S(353617-413059)k=S(-932092+872589)t=o[M]j=c[m[-135930+135933]]T=c[m[-154645+154649]]I=T(k,g)M=j[I]p=t[M]I=S(265100-324898)k=17139184739573-607688 M=.3 N=1045365+19620434571323 t=p(M)p=c[m[-585699+585704]]M=c[m[-421519-(-421522)]]X=S(396253+-456188)j=c[m[-623053+623057]]T=j(I,k)t=M[T]T=S(-220901+161170)j=o[T]I=c[m[1022526+-1022523]]k=c[m[1039294-1039290]]g=k(X,N)k=-846754-(-846794)T=I[g]I=620009-619949 M=j[T]g=317086+5902924395550 T=163804-163724 j=M(T,I,k)p[t]=j I=S(-889875+829981)p=c[m[-227650+227656]]k=29055697296320-665318 M=c[m[-444006-(-444009)]]j=c[m[861300+-861296]]T=j(I,k)t=M[T]M=false p[t]=M N=34148098300999-89642 I=S(-609655-(-550187))p=c[m[-1021875+1021877]]M=c[m[191389-191386]]j=c[m[-941298+941302]]k=-884006+14535573641110 T=j(I,k)t=M[T]j=c[m[204709-204706]]T=c[m[555884-555880]]X=S(-1061892-(-1001858))k=S(248901+-308890)I=T(k,g)M=j[I]p[t]=M I=S(109140-169314)p=c[m[329123-329116]]k=6430328754043-(-15415)M=c[m[682823-682820]]j=c[m[695653+-695649]]T=j(I,k)t=M[T]T=S(154908-214639)j=o[T]I=c[m[-645325-(-645328)]]k=c[m[775649+-775645]]g=k(X,N)k=-836144+836164 T=I[g]I=754307+-754267 M=j[T]T=-742381+742461 j=M(T,I,k)p[t]=j t={}p=o[S(-403515-(-343464))]else p=M p=t and 3653359-(-612599)or 748755+515854 end else k=M g=S(-618389-(-558861))t=o[g]X=c[m[206569-206567]]Z=17376927286720-140837 O=S(-936851-(-876744))N=c[m[-718245-(-718248)]]P=N(O,Z)g=X[P]p=t[g]G=S(-64098-(-4249))O=S(-248772+189244)N=c[m[-16973-(-16974)]]X=k/N Y=-625781+4341981860954 P=o[O]Z=c[m[-803985-(-803987)]]w=c[m[209860-209857]]L=w(G,Y)O=Z[L]Y=.3 N=P[O]Z=601122+33618594779396 g=X*N t=p(g)g=t p=c[m[244387-244383]]O=S(-477402+417827)w=662076-662075 X=c[m[-14192+14194]]N=c[m[996643-996640]]P=N(O,Z)Z=815402+-815398 N=444578+-444508 t=X[P]O=g*Z g=nil G=c[m[-781818-(-781823)]]L=G*Y Z=w-L w=10309755463214-955246 P=O*Z X=N+P p[t]=X X=S(176348+-235790)t=o[X]N=c[m[672994+-672992]]P=c[m[815395-815392]]Z=S(-400561+340848)k=nil O=P(Z,w)X=N[O]p=t[X]X=.05 t=p(X)p=822495+273752 end else if p<14908319-1026003 then c[j]=B p=c[j]p=p and 854219+4301526 or 11543237-127862 else T=-348486+348486 M=S(543249+-603111)p=o[M]j=c[m[-1779-(-1787)]]M=p(j,T)p=17197722-939262 end end end else if p<192497+13971556 then if p<355885+13768271 then if p<13722528-(-337084)then if p<13050037-(-919270)then I=r[-551733+551737]T=r[12864+-12861]M=r[268264+-268263]k=r[1018438-1018433]g=S(-663341+603091)O=S(-874944-(-814987))L=19396851313292-(-669884)t=o[g]j=r[-545285-(-545287)]X=c[m[918066-918065]]N=c[m[929778+-929776]]Z=432855+22357512801748 P=N(O,Z)g=X[P]Z=-774082+24802613722335 p=t[g]O=S(14723+-74415)X=c[m[92499-92498]]N=c[m[-585791-(-585793)]]P=N(O,Z)g=X[P]t=p(g,M)g=t t=c[m[-127394-(-127395)]]X=c[m[-694489+694491]]O=471091+23141661932005 P=S(-954479+894295)N=X(P,O)p=t[N]N=S(248211+-308039)w=S(-107151+47376)X=o[N]P=c[m[-290328-(-290329)]]O=c[m[1047427-1047425]]Z=O(w,L)N=P[Z]t=X[N]P=23090+-23090 L=250100+11528437515268 O=329007-328975 N=-201823-(-201823)X=t(N,I,P,O)w=S(-196737+137095)g[p]=X O=560707+20265816250010 P=S(-220114+160488)t=c[m[-863466+863467]]X=c[m[594913-594911]]N=X(P,O)p=t[N]N=S(-861428+801600)X=o[N]P=c[m[-534661+534662]]O=c[m[201161-201159]]Z=O(w,L)O=-417060+417156 w=S(520760+-580545)N=P[Z]t=X[N]N=729780+-729780 P=-489074+489074 X=t(N,T,P,O)P=S(198694-258535)g[p]=X t=c[m[-485536+485537]]X=c[m[-974566-(-974568)]]O=21714225698669-438254 L=31225477617517-466593 N=X(P,O)G=-546597+9135749441475 p=t[N]P=S(242800+-302352)O=12577821960463-463406 t=k g[p]=t t=c[m[8807+-8806]]X=c[m[-653359+653361]]N=X(P,O)p=t[N]t=385614+-385614 O=32271124415448-854309 g[p]=t t=c[m[175665-175664]]P=S(-296447+236928)X=c[m[-360520-(-360522)]]N=X(P,O)p=t[N]t=j O=3674955845488-788673 P=S(-956768+897348)g[p]=t t=c[m[83198-83197]]X=c[m[830513-830511]]N=X(P,O)p=t[N]N=S(-910844+851113)X=o[N]P=c[m[693526-693525]]O=c[m[220778-220776]]Z=O(w,L)O=496571-496316 N=P[Z]L=S(-240365-(-180166))t=X[N]P=-104118-(-104373)N=207383+-207128 X=t(N,P,O)P=S(-514583-(-454416))O=1323590405684-461772 g[p]=X t=c[m[799097-799096]]X=c[m[-258866+258868]]N=X(P,O)p=t[N]P=S(-335240-(-275463))N=o[P]O=c[m[-933528+933529]]Z=c[m[-577603-(-577605)]]w=Z(L,G)P=O[w]L=33615765792270-108777 X=N[P]w=S(-674379-(-614896))P=c[m[-563452-(-563453)]]O=c[m[-488900-(-488902)]]Z=O(w,L)N=P[Z]O=18774066544162-957436 t=X[N]g[p]=t Z=S(608128+-667712)t=c[m[-79779-(-79780)]]X=c[m[773490-773488]]P=S(229974-290223)N=X(P,O)p=t[N]t=-448541-(-448552)g[p]=t X=S(-159950-(-99700))w=30043276482690-221661 t=o[X]N=c[m[41503+-41502]]P=c[m[-969385-(-969387)]]O=P(Z,w)G=1034399+21466860166765 X=N[O]w=11157681537446-126299 p=t[X]Z=S(-83695+24219)N=c[m[-477756+477757]]P=c[m[216230+-216228]]O=P(Z,w)X=N[O]t=p(X,g)O=S(-261878-(-202090))X=c[m[947787+-947786]]N=c[m[-214025-(-214027)]]Z=-522957+32580761237008 P=N(O,Z)L=S(179403-239585)p=X[P]P=S(-1027189+967798)N=o[P]O=c[m[903283-903282]]Z=c[m[418628+-418626]]w=Z(L,G)P=O[w]O=-270230-(-270238)X=N[P]P=755364+-755364 N=X(P,O)t[p]=N t={g}p=o[S(-954933+894833)]else k=I X=p G=9239010510787-(-608523)O=c[m[-2509+2514]]N=S(-436149-(-376188))L=S(743334+-803273)Z=c[m[-516981+516987]]N=g[N]w=Z(L,G)P=O[w]N=N(g,P)p=N and-238999+7491123 or 9036650-(-1013825)t=N end else p=1026970+10604760 j=nil end else if p<15104448-959707 then O=4071053261865-308418 I=c[m[492029-492015]]P=S(1013464+-1073224)g=c[m[510544+-510538]]p=-558362+3718432 X=c[m[205295-205288]]N=X(P,O)k=g[N]g=true I[k]=g else j=c[m[-444027-(-444028)]]M=not j p=M and 743107+7269173 or 127352+12659549 t=M end end else if p<-705277+14943225 then if p<-91046+14317084 then if p<272799+13945002 then L=7205723332395-(-896496)P=c[m[-882265-(-882272)]]p=1038358+758331 O=c[m[785906+-785898]]w=S(171694-231444)Z=O(w,L)g=P[Z]P=false X[g]=P else T=c[m[866326+-866309]]p=T and 2624179-727167 or 11307960-153641 end else p=-193834+7207047 end else if p<-856635+15133862 then M=S(161947+-221389)t=o[M]g=30547945012243-132227 k=S(179842-239816)w=S(-353603-(-294146))j=c[m[-111701-(-111702)]]L=717932+4121162978067 T=c[m[603816+-603814]]I=T(k,g)M=j[I]p=t[M]g=S(875162-935042)T=c[m[-521026-(-521029)]]I=c[m[-33679+33683]]j=T-I I=c[m[248615+-248610]]k=c[m[-898885+898888]]T=I/k M=j*T t=p(M)t=c[m[878065+-878061]]M=c[m[943924-943921]]p=t/M M=p p=M c[m[-159109-(-159115)]]=p t=c[m[-1031699-(-1031706)]]P=S(697308-756882)T=c[m[289912+-289911]]I=c[m[-49975-(-49977)]]X=239065+10546265156949 k=I(g,X)X=191058+29364395690775 j=T[k]g=S(119408+-179601)I=-558584-(-558598)T=M*I t[j]=T t=c[m[459691+-459683]]T=c[m[-853278+853279]]I=c[m[269847+-269845]]k=I(g,X)G=552854+31027764398298 j=T[k]I=1.8 T=M*I X=18105530865387-(-854532)g=S(160875-220480)t[j]=T t=c[m[-777403-(-777412)]]T=c[m[-22679-(-22680)]]I=c[m[-620514+620516]]k=I(g,X)I=.15 X=-60778+25564564184042 j=T[k]T=M*I t[j]=T g=S(-374657-(-315086))t=c[m[-593008+593018]]T=c[m[282791+-282790]]I=c[m[483343-483341]]k=I(g,X)j=T[k]I=.04 T=M*I t[j]=T g=S(-129731+69590)t=c[m[906157+-906147]]T=c[m[724814+-724813]]I=c[m[766139-766137]]X=-969559+24600427411478 k=I(g,X)I=.1 X=29229417363109-852346 j=T[k]T=M*I O=427418+24332802778792 t[j]=T t=c[m[-232058-(-232068)]]g=S(82011+-141949)T=c[m[771509-771508]]I=c[m[-193685+193687]]k=I(g,X)j=T[k]I=.3 T=M*I X=521509+29988678648167 t[j]=T t=c[m[-634407-(-634417)]]g=S(-312393+252843)T=c[m[-400055+400056]]I=c[m[710862+-710860]]k=I(g,X)j=T[k]k=S(914373-974104)I=o[k]g=c[m[916281+-916280]]X=c[m[76545-76543]]N=X(P,O)k=g[N]T=I[k]N=S(911510-971038)X=o[N]P=c[m[462555+-462554]]O=c[m[632220-632218]]Z=O(w,L)L=S(-1011933-(-952498))k=918421+-918166 N=P[Z]g=X[N]P=-877550+877805 Z=-326620+326640 O=M*Z N=P-O P=S(-845200+785672)X=g(N)N=o[P]O=c[m[446385-446384]]Z=c[m[554907+-554905]]w=Z(L,G)P=O[w]w=-49466+49506 O=688620-688365 g=N[P]Z=M*w P=O-Z N={g(P)}I=T(k,X,f(N))t[j]=I j=c[m[712280+-712276]]T=-642051+642051 t=j==T p=t and-394407+9457468 or-314133+16570969 else x=Z==w B=x p=12926794-(-941381)end end end end end else if p<15606874-165699 then if p<-337690+15127593 then if p<538011+14056279 then if p<238470+14252571 then if p<16717+14440785 then if p<-31904+14366435 then p=c[m[-9432-(-9442)]]X=S(-834204+774498)I=c[m[899868+-899864]]k=c[m[-65319+65324]]N=-453898+15251519555784 g=k(X,N)O=S(387031-447079)T=I[g]g=S(-626629+566922)k=o[g]X=c[m[-756955+756959]]N=c[m[731036+-731031]]Z=21922153336305-(-596463)P=N(O,Z)O=S(264237-324068)g=X[P]I=k[g]Z=23043161592724-584106 X=c[m[1038682-1038678]]N=c[m[586126+-586121]]P=N(O,Z)g=X[P]k=I(g,j)p[T]=k p=293359+13821850 else p=c[m[-140534+140535]]t=S(-941307-(-881784))t=p[t]t=t(p)p=839343+983174 end else k=11450159645719-520004 p=c[m[642546-642545]]M=c[m[-185488+185490]]I=S(-876269+816092)j=c[m[-218804-(-218807)]]T=j(I,k)t=M[T]M=-630527-(-630527)p[t]=M I=S(-160306+100755)p=c[m[-100188+100192]]k=14805298084079-(-680447)M=c[m[-185659-(-185661)]]j=c[m[-443252+443255]]T=j(I,k)t=M[T]M=-16803+16803 k=30827499011601-(-260610)p[t]=M I=S(43266+-103335)p=c[m[511616-511611]]M=c[m[259452+-259450]]j=c[m[-465593-(-465596)]]T=j(I,k)k=-916046+12206222463105 t=M[T]M=580518+-580518 p[t]=M I=S(-988773-(-929195))p=c[m[-331263+331269]]M=c[m[-825773+825775]]j=c[m[-944479-(-944482)]]T=j(I,k)t=M[T]I=S(122381+-182585)M=492068+-492068 k=6744867206824-(-546204)p[t]=M p=c[m[681704-681698]]M=c[m[-253917+253919]]X=S(2781+-62500)j=c[m[683110-683107]]T=j(I,k)t=M[T]M=719972-719972 p[t]=M p=c[m[891557-891551]]k=23190279506653-188591 M=c[m[-707125+707127]]I=S(343483+-402860)j=c[m[-779330+779333]]T=j(I,k)N=15983879225461-336738 t=M[T]k=816167+23102117311966 M=1037896-1037896 p[t]=M I=S(182501+-242542)p=c[m[-744695-(-744701)]]M=c[m[218656+-218654]]j=c[m[55765+-55762]]T=j(I,k)t=M[T]T=S(-313259-(-253528))j=o[T]I=c[m[-936666-(-936668)]]k=c[m[348286-348283]]g=k(X,N)T=I[g]I=611203+-610948 M=j[T]T=179336-179081 k=-847886+848141 j=M(T,I,k)p[t]=j p=c[m[822958+-822951]]M=c[m[463817-463815]]I=S(-403038+343233)j=c[m[-627918-(-627921)]]k=682973+23197476093525 T=j(I,k)t=M[T]M=722906+-722836 p[t]=M p=c[m[-10200+10208]]p=p and-127417+15215811 or 104904-(-212523)end else if p<650644+13896986 then oR=S(-132391+72503)p=Z p=o[S(-785229-(-725040))]u=S(-502525+442498)Z=z()c[Z]=P b=-948706+2136525995460 w=S(623392-683050)W=-716196+28456874484071 P=c[Z]G=c[j]Y=c[I]F=Y(u,W)L=G[F]Q=435438+18967977770386 w=P[w]w=w(P,L)P=z()G=S(-768232+708095)c[P]=w E=-572610+34280013200156 L=o[G]W=S(661207-721136)d=S(205720-265685)Y=c[j]F=c[I]u=F(W,E)G=Y[u]Y=S(-1012813-(-953371))i=-695131+6468515161887 w=L[G]L=z()E=S(-612865+552633)c[L]=w G=o[Y]F=c[j]u=c[I]W=u(E,Q)Y=F[W]W=z()w=G[Y]Y=D(800113+7906888,{j,I,X})u=z()p4=20787550779560-37593 G=w(Y)Y=z()w=281077-281076 G=z()c[G]=w F=z()w=.08 c[Y]=w w=.004 c[F]=w w=.18 Q=S(807915+-868165)c[u]=w w=-746809-(-746839)c[W]=w E=o[Q]v=c[j]q=c[I]n=q(d,i)Q=v[n]w=E[Q]v=c[j]q=c[I]d=S(-908283-(-848864))i=35135207564890-(-383375)n=q(d,i)d=-584357+21538647986642 Q=v[n]E=w(Q)Q=c[j]n=S(522220-581636)fR=S(-528807-(-468944))v=c[I]q=v(n,d)w=Q[q]v=c[j]d=S(26218+-85812)q=c[I]i=7813537664605-(-1032153)n=q(d,i)Q=v[n]E[w]=Q Q=c[j]n=S(-385199-(-325034))d=101120+22072942664998 v=c[I]q=v(n,d)w=Q[q]Q=true n=S(496183+-556137)R=S(840303+-899865)d=30933620610950-(-712894)E[w]=Q Q=c[j]v=c[I]q=v(n,d)w=Q[q]d=11480237453895-925030 n=S(-105277+45684)Q=true E[w]=Q Q=c[j]yR=-907057+9910880594232 v=c[I]q=v(n,d)w=Q[q]q=S(14740+-74627)v=o[q]n=c[j]d=c[I]JR=S(964242+-1024492)i=d(R,b)R=S(52465+-111863)q=n[i]n=483841-483841 Q=v[q]d=967988-967988 q=-683161+683161 v=Q(q,n,d)E[w]=v Q=c[j]v=c[I]n=S(-404790+344786)d=-513483+1597267089586 q=v(n,d)w=Q[q]b=41044+29743249544646 v=c[O]n=c[j]d=c[I]i=d(R,b)q=n[i]Q=v[q]R=-595258+16105453171333 E[w]=Q b=-795208+5071125883777 i=S(652213-712189)v=S(303683+-363933)Q=o[v]T4=484335953229-402540 q=c[j]pR=-925517+1282236178850 n=c[I]d=n(i,R)v=q[d]R=31749363305067-397483 w=Q[v]q=c[j]n=c[I]i=S(-967630+907550)d=n(i,R)v=q[d]i=S(-554053-(-493817))Q=w(v)w=z()R=31961191929286-(-238685)c[w]=Q Q=c[w]q=c[j]n=c[I]d=n(i,R)v=q[d]n=c[j]R=S(102427+-162086)d=c[I]i=d(R,b)q=n[i]Q[v]=q R=-963184+1776243160491 Q=c[w]SR=29595558793121-956876 q=c[j]n=c[I]i=S(843847-903588)d=n(i,R)v=q[d]d=S(-131112+71365)n=o[d]i=c[j]R=c[I]b=R(oR,SR)R=.15 d=i[b]q=n[d]i=c[G]SR=14443348752274-1039693 d=.15 oR=S(380828+-440858)n=q(d,i,R)Q[v]=n R=33660886946065-(-60457)Q=c[w]q=c[j]n=c[I]i=S(-982836+923433)d=n(i,R)v=q[d]d=S(129869-189600)n=o[d]i=c[j]R=c[I]b=R(oR,SR)d=i[b]q=n[d]d=343855-343615 i=-128508-(-128742)R=-443640-(-443854)n=q(d,i,R)SR=S(-552522-(-492692))i=S(-707156-(-647584))Q[v]=n VR=z()R=211715+34923517068419 Q=c[w]q=c[j]n=c[I]d=n(i,R)mR=33927932431057-560411 i=S(221558-281335)v=q[d]d=o[i]R=c[j]b=c[I]oR=b(SR,pR)i=R[oR]SR=820844+10139232881669 n=d[i]i=c[j]oR=S(-752722+693296)R=c[I]pR=7750748580629-515324 b=R(oR,SR)d=i[b]q=n[d]i=S(652231-712319)R=250954+28196018691839 Q[v]=q Q=c[w]q=c[j]n=c[I]d=n(i,R)v=q[d]q=false Q[v]=q Q=c[w]q=c[j]R=377875112905-(-662758)n=c[I]i=S(108034-167658)b=29107211394363-(-513975)d=n(i,R)v=q[d]R=S(133316-192908)q=E Q[v]=q q=S(-441860+381610)v=o[q]n=c[j]d=c[I]i=d(R,b)q=n[i]R=S(874861+-934331)Q=v[q]b=934162+31049326229352 n=c[j]d=c[I]i=d(R,b)q=n[i]v=Q(q)R=243501+25046719821410 q=c[j]n=c[I]i=S(-89581+29670)d=n(i,R)Q=q[d]q=c[w]R=S(-1079558-(-1019494))gR=S(-314099-(-254710))v[Q]=q q=S(851567+-911817)v=o[q]n=c[j]d=c[I]uR=z()b=607608+17108979259814 i=d(R,b)R=S(-782076-(-722112))b=-598542+30702900140519 q=n[i]Q=v[q]n=c[j]d=c[I]i=d(R,b)q=n[i]R=243361+3100112015106 v=Q(q)q=c[j]i=S(-199324-(-139737))n=c[I]d=n(i,R)R=S(-375679+315788)oR=S(482031-542000)b=20911340767942-(-777027)SR=290284+9568626434939 Q=q[d]n=c[j]d=c[I]i=d(R,b)q=n[i]v[Q]=q i=S(-923198-(-863428))q=c[j]n=c[I]R=-77603+21924918105860 d=n(i,R)Q=q[d]d=S(-663069-(-603322))n=o[d]i=c[j]R=c[I]b=R(oR,SR)d=i[b]i=.2 R=.16 q=n[d]d=.16 n=q(d,i,R)i=S(-551663-(-491471))SR=8279193723638-398311 oR=S(-1036714-(-976683))R=-169163+20862177573565 v[Q]=n q=c[j]n=c[I]d=n(i,R)Q=q[d]d=S(-660469-(-600738))n=o[d]i=c[j]R=c[I]b=R(oR,SR)aR=5306194668857-779155 SR=S(145168-204809)d=i[b]R=409821+-409778 i=328595-328505 q=n[d]d=950764-950625 n=q(d,i,R)i=S(968971-1028959)R=742370+17382164679612 v[Q]=n q=c[j]n=c[I]d=n(i,R)i=S(701364-761141)Q=q[d]d=o[i]R=c[j]b=c[I]oR=b(SR,pR)i=R[oR]n=d[i]SR=180451+4028442363504 i=c[j]R=c[I]oR=S(-1072588-(-1012639))b=R(oR,SR)d=i[b]q=n[d]v[Q]=q q=c[j]oR=98891+5625709021168 n=c[I]i=S(759141-818895)R=-233859+28862402201091 d=n(i,R)b=S(80352+-140618)Q=q[d]i=S(6116-65515)q=false v[Q]=q R=-466649+9887273578709 q=c[j]pR=-511213+29540366205608 n=c[I]d=n(i,R)Q=q[d]q=c[w]n=S(229416+-289666)v[Q]=q q=o[n]d=c[j]i=c[I]R=i(b,oR)n=d[R]oR=23421279900442-452736 Q=q[n]b=S(406102-465734)d=c[j]i=c[I]R=i(b,oR)n=d[R]q=Q(n)oR=-348405+2190700270833 R=S(260277+-320356)n=c[j]tR=33367924435832-(-708922)d=c[I]b=881139+25992724823380 i=d(R,b)Q=n[i]n=v q[Q]=n n=S(834254-894504)q=o[n]d=c[j]i=c[I]b=S(-909241-(-849333))R=i(b,oR)n=d[R]I4[-90623-(-90625)]=4702098606736-803331 b=S(-717828-(-658401))Q=q[n]d=c[j]i=c[I]oR=-465890+20198099976351 R=i(b,oR)n=d[R]q=Q(n)b=31063851743884-950795 n=c[j]d=c[I]R=S(-609732-(-549911))i=d(R,b)Q=n[i]b=3966941319811-(-799924)n=c[w]NR=614807+18735894675581 q[Q]=n n=c[j]R=S(-481569-(-421722))d=c[I]i=d(R,b)b=14609284815660-(-425830)Q=n[i]n=v q[Q]=n R=S(-448241-(-388275))n=c[j]d=c[I]i=d(R,b)Q=n[i]i=S(-682012+622125)d=o[i]R=c[j]b=c[I]SR=S(-265373-(-205959))cR=-264773+9585257962420 oR=b(SR,pR)iR=-629041+21122332950428 i=R[oR]rR=723539+22472362614413 n=d[i]i=-738211-(-738211)R=-0.4 b=-635430-(-635430)d=n(i,R,b)b=397033+18410289435283 R=S(937749-997769)q[Q]=d n=c[j]d=c[I]i=d(R,b)Q=n[i]I4[-1039433-(-1039434)]=-734991+30083609636295 n=v d=S(760414-820664)q[Q]=n oR=S(-102487-(-42273))n=o[d]i=c[j]R=c[I]SR=-22593+14348430455386 b=R(oR,SR)d=i[b]SR=30822601527068-562956 Q=n[d]i=c[j]R=c[I]oR=S(870377+-930594)b=R(oR,SR)d=i[b]n=Q(d)Q=z()pR=7360077031073-(-239298)c[Q]=n n=c[Q]SR=514924+28549523019906 oR=S(222638-282086)i=c[j]R=c[I]b=R(oR,SR)d=i[b]R=c[j]SR=S(917673+-977289)b=c[I]oR=b(SR,pR)i=R[oR]n[d]=i n=c[Q]i=c[j]R=c[I]SR=31200477183973-444197 oR=S(-1057403-(-997353))b=R(oR,SR)d=i[b]b=S(-26672-33075)R=o[b]oR=c[j]SR=c[I]pR=SR(fR,rR)b=oR[pR]SR=.17 oR=.08 fR=S(-624061-(-563998))i=R[b]b=.17 rR=-406649+21062825106121 R=i(b,oR,SR)n[d]=R n=c[Q]i=c[j]oR=S(963867+-1023602)R=c[I]SR=-529873+3225032858542 b=R(oR,SR)d=i[b]b=S(-863045-(-803314))R=o[b]oR=c[j]SR=c[I]pR=SR(fR,rR)b=oR[pR]i=R[b]SR=-469472-(-469512)b=65647-65567 oR=-498264-(-498324)R=i(b,oR,SR)n[d]=R rR=S(840611-900086)SR=4396970739470-(-360689)oR=S(283517-343458)n=c[Q]i=c[j]R=c[I]b=R(oR,SR)oR=S(-45638+-14139)d=i[b]b=o[oR]SR=c[j]pR=c[I]IR=z()fR=pR(rR,mR)oR=SR[fR]R=b[oR]oR=c[j]SR=c[I]fR=S(946116+-1006222)rR=239031+24162936718908 pR=SR(fR,rR)b=oR[pR]pR=810755+33731562888792 SR=-235403+25308312896916 i=R[b]n[d]=i rR=S(102868+-162405)n=c[Q]i=c[j]R=c[I]oR=S(-315483-(-255416))b=R(oR,SR)d=i[b]i=false oR=S(112497-172287)SR=20668477481849-(-328223)mR=3417451505821-795238 n[d]=i n=c[Q]i=c[j]R=c[I]b=R(oR,SR)d=i[b]i=c[w]SR=S(526593-586137)n[d]=i i=S(493694+-553944)d=o[i]R=c[j]b=c[I]oR=b(SR,pR)SR=S(-161667+102270)i=R[oR]n=d[i]pR=-518799+10986118479498 R=c[j]b=c[I]oR=b(SR,pR)i=R[oR]d=n(i)i=c[j]SR=530608+28947670604791 oR=S(445730+-505585)R=c[I]b=R(oR,SR)SR=S(713804+-773236)n=i[b]i=c[Q]d[n]=i i=S(589073+-649323)d=o[i]pR=15929355999168-(-1017145)M4=S(-14303+-45682)R=c[j]b=c[I]oR=b(SR,pR)SR=S(667255-726720)i=R[oR]n=d[i]R=c[j]pR=18736865609979-(-416026)b=c[I]oR=b(SR,pR)i=R[oR]d=n(i)pR=238757+32976113456982 SR=S(113302+-172763)n=z()c[n]=d d=c[n]R=c[j]b=c[I]MR=S(-484485-(-424729))oR=b(SR,pR)pR=857700+9607386020629 i=R[oR]R=c[w]d[i]=R d=c[n]SR=S(-160820+101142)R=c[j]b=c[I]oR=b(SR,pR)i=R[oR]R=c[Q]d[i]=R SR=S(549671-609898)pR=28624139418069-280004 d=c[n]R=c[j]b=c[I]oR=b(SR,pR)i=R[oR]oR=S(-81195+21308)XR=13399217786102-(-150377)t={}b=o[oR]SR=c[j]pR=c[I]fR=pR(rR,mR)oR=SR[fR]SR=958033.5-958033 pR=-281659-(-281659)R=b[oR]oR=670718-670718 b=R(oR,SR,pR)SR=S(-127000-(-66865))d[i]=b fR=19432493317851-580483 pR=33028665920425-(-405611)d=c[n]R=c[j]b=c[I]oR=b(SR,pR)i=R[oR]I4[293829+-293826]=18850980255147-(-953503)R=c[Q]pR=S(46316-106502)d[i]=R R=S(-415469+355219)i=o[R]b=c[j]oR=c[I]SR=oR(pR,fR)R=b[SR]fR=-856638+5608151506033 d=i[R]pR=S(908470+-967914)b=c[j]oR=c[I]SR=oR(pR,fR)R=b[SR]SR=S(524814+-584754)pR=18042394085761-338096 i=d(R)R=c[j]fR=451351+15311970973891 b=c[I]oR=b(SR,pR)pR=S(545533-605196)d=R[oR]rR=S(141952-201506)b=c[j]oR=c[I]SR=oR(pR,fR)R=b[SR]i[d]=R pR=9575093586045-816915 mR=32651679606001-616845 R=c[j]SR=S(895676-955816)b=c[I]oR=b(SR,pR)d=R[oR]oR=S(389021-448768)b=o[oR]SR=c[j]pR=c[I]fR=pR(rR,mR)oR=SR[fR]SR=.12 pR=.14 R=b[oR]oR=.14 b=R(oR,SR,pR)SR=S(369226+-429090)i[d]=b R=c[j]pR=9667964716174-(-314631)b=c[I]mR=906654+27985381711177 oR=b(SR,pR)d=R[oR]oR=S(357621+-417352)b=o[oR]z4=19612525139100-(-315152)SR=c[j]pR=c[I]rR=S(815790-875883)fR=pR(rR,mR)oR=SR[fR]R=b[oR]SR=599027-598977 oR=799882-799832 pR=-31241+31291 b=R(oR,SR,pR)pR=11815736303099-(-1013635)mR=S(887619-947850)i[d]=b SR=S(-316368+256230)R=c[j]b=c[I]oR=b(SR,pR)d=R[oR]SR=S(-539547+479770)oR=o[SR]pR=c[j]fR=c[I]rR=fR(mR,aR)SR=pR[rR]b=oR[SR]SR=c[j]pR=c[I]mR=-196464+21350534243910 rR=S(946924+-1006927)fR=pR(rR,mR)oR=SR[fR]R=b[oR]pR=19175814503357-(-100132)i[d]=R SR=S(-796389+736463)rR=8638525905876-609310 R=c[j]b=c[I]oR=b(SR,pR)d=R[oR]R=false SR=S(-470429+410507)i[d]=R R=c[j]b=c[I]pR=1322299347731-823468 oR=b(SR,pR)fR=S(128209-188468)d=R[oR]R=c[w]b=S(1018504+-1078754)QR=S(978024-1038274)i[d]=R R=o[b]jR=4389944867282-(-85546)oR=c[j]SR=c[I]pR=SR(fR,rR)b=oR[pR]d=R[b]oR=c[j]fR=S(-185889+126443)rR=-998097+22400847930256 SR=c[I]pR=SR(fR,rR)b=oR[pR]R=d(b)aR=S(-310683+250949)b=c[j]pR=S(556680+-616703)fR=22385122241690-(-998429)oR=c[I]rR=-190476+13035496587202 SR=oR(pR,fR)d=b[SR]fR=S(-753931+693721)b=i R[d]=b b=S(-263347+203097)R=o[b]oR=c[j]SR=c[I]pR=SR(fR,rR)fR=S(-462940+402796)b=oR[pR]d=R[b]oR=c[j]rR=21144405964280-(-749694)SR=c[I]pR=SR(fR,rR)b=oR[pR]R=d(b)d=z()c[d]=R R=c[d]oR=c[j]fR=S(487651+-547136)SR=c[I]rR=11363687949488-(-143355)pR=SR(fR,rR)b=oR[pR]fR=S(-110972-(-50804))oR=c[w]R[b]=oR rR=3159437206405-253382 R=c[d]oR=c[j]SR=c[I]pR=SR(fR,rR)kR=z()b=oR[pR]dR=22938576503498-(-763631)oR=i R[b]=oR R=c[d]fR=S(193535+-253527)oR=c[j]SR=c[I]rR=757026+6628511661804 pR=SR(fR,rR)b=oR[pR]pR=S(880792+-940679)SR=o[pR]fR=c[j]rR=c[I]mR=rR(aR,yR)pR=fR[mR]fR=.44 oR=SR[pR]pR=171050-171050 yR=S(-1076678-(-1017205))rR=453076+-453076 SR=oR(pR,fR,rR)fR=S(164670-224570)R[b]=SR R=c[d]oR=c[j]mR=391811372314-(-76700)SR=c[I]rR=-631714+14145555545437 pR=SR(fR,rR)b=oR[pR]oR=i R[b]=oR rR=S(153830-213539)oR=S(-296286-(-236036))b=o[oR]SR=c[j]pR=c[I]fR=pR(rR,mR)oR=SR[fR]R=b[oR]SR=c[j]rR=S(621447+-681115)pR=c[I]mR=-963842+25840237683714 fR=pR(rR,mR)oR=SR[fR]b=R(oR)R=z()c[R]=b rR=S(901533-961469)b=c[R]mR=-433972+32882421373700 SR=c[j]pR=c[I]fR=pR(rR,mR)oR=SR[fR]fR=S(-199228-(-139497))pR=o[fR]rR=c[j]mR=c[I]aR=mR(yR,tR)fR=rR[aR]SR=pR[fR]mR=-185399+185619 rR=-600883+601103 fR=747965-747745 pR=SR(fR,rR,mR)b[oR]=pR mR=263251786150-293164 rR=S(-135471+75946)b=c[R]SR=c[j]pR=c[I]fR=pR(rR,mR)oR=SR[fR]SR=.4 rR=S(360521-419966)b[oR]=SR b=c[R]SR=c[j]pR=c[I]mR=26322187031815-(-957146)fR=pR(rR,mR)oR=SR[fR]SR=622293+-622291.5 mR=652674+1601003113831 b[oR]=SR rR=S(588494+-648230)b=c[R]SR=c[j]pR=c[I]fR=pR(rR,mR)oR=SR[fR]aR=913926+7209153501975 SR=.8 mR=33291917676042-(-159364)b[oR]=SR b=c[R]rR=S(-105646+45552)SR=c[j]pR=c[I]fR=pR(rR,mR)mR=453572+10570308167542 oR=SR[fR]SR=false rR=S(696606-755996)CR=S(-157664-(-97701))r4=-884170+14827729524930 b[oR]=SR b=c[R]SR=c[j]tR=S(147398+-207500)TR=31825274105451-980104 pR=c[I]fR=pR(rR,mR)oR=SR[fR]SR=c[Q]b[oR]=SR SR=S(-87903-(-27653))oR=o[SR]pR=c[j]mR=S(-231760-(-171769))fR=c[I]rR=fR(mR,aR)SR=pR[rR]mR=S(-483428+423163)b=oR[SR]zR=-839114+25432984534029 pR=c[j]aR=16149939865097-387241 fR=c[I]rR=fR(mR,aR)SR=pR[rR]oR=b(SR)b=z()mR=S(25614+-85275)c[b]=oR oR=c[b]pR=c[j]fR=c[I]aR=25882280040000-(-22740)rR=fR(mR,aR)SR=pR[rR]pR=false oR[SR]=pR aR=-1013389+16784248198420 mR=S(207471+-266854)oR=c[b]pR=c[j]fR=c[I]rR=fR(mR,aR)SR=pR[rR]yR=-186607+13617246548404 fR=c[j]aR=S(-332663-(-273226))rR=c[I]mR=rR(aR,yR)pR=fR[mR]oR[SR]=pR mR=S(-510543+451036)oR=c[b]pR=c[j]aR=365873852996-864666 fR=c[I]rR=fR(mR,aR)SR=pR[rR]rR=S(436449+-496567)fR=o[rR]mR=c[j]aR=c[I]yR=aR(tR,cR)rR=mR[yR]aR=S(-829734+770003)pR=fR[rR]mR=o[aR]yR=c[j]tR=c[I]cR=tR(MR,zR)aR=yR[cR]rR=mR[aR]yR=1042061-1041961 tR=57378-57378 aR=890857-890602 cR=-1011037+30935792772514 mR={rR(aR,yR,tR)}fR=pR(f(mR))oR[SR]=fR oR=c[b]mR=S(-869912+810175)pR=c[j]aR=5672066704495-(-173538)fR=c[I]rR=fR(mR,aR)SR=pR[rR]rR=S(-20408-39715)fR=o[rR]mR=c[j]aR=c[I]zR=S(107594+-167549)tR=S(304942-365047)yR=aR(tR,cR)rR=mR[yR]aR=9424427007162-813974 mR=S(-159500-(-99684))pR=fR[rR]cR=6994364698976-(-703321)rR=.1 fR=pR(rR)oR[SR]=fR oR=c[b]pR=c[j]fR=c[I]rR=fR(mR,aR)SR=pR[rR]rR=S(485797+-545920)fR=o[rR]mR=c[j]aR=c[I]tR=S(803137+-863117)yR=aR(tR,cR)rR=mR[yR]yR=S(853798-913451)pR=fR[rR]aR=o[yR]tR=c[j]cR=c[I]MR=cR(zR,jR)yR=tR[MR]tR=112500-112500 jR=S(208191-268250)mR=aR[yR]yR=-571152-(-571152)aR=mR(yR,tR)tR=S(-902566-(-842913))yR=o[tR]cR=c[j]MR=c[I]zR=MR(jR,TR)tR=cR[zR]cR=188670+-188669 i=nil mR=yR[tR]tR=-731775+731776 yR={mR(tR,cR)}tR=S(-240024-(-180269))bR=S(-129805+70323)rR={aR,f(yR)}cR=-312946+17425441662500 fR=pR(rR)oR[SR]=fR mR=S(-1019274+959811)oR=c[b]pR=c[j]fR=c[I]aR=29379488968886-326470 rR=fR(mR,aR)SR=pR[rR]rR=S(-1094828-(-1034753))fR=o[rR]mR=c[j]aR=c[I]yR=aR(tR,cR)rR=mR[yR]pR=fR[rR]rR=.3 mR=.6 MR=6388801233675-776044 aR=1019495+17785306714610 fR=pR(rR,mR)oR[SR]=fR oR=c[b]mR=S(-800286-(-740402))pR=c[j]fR=c[I]rR=fR(mR,aR)SR=pR[rR]pR=73711+-73706 aR=5558805630326-983898 oR[SR]=pR oR=c[b]pR=c[j]mR=S(879278+-938845)cR=20584878503366-184405 fR=c[I]rR=fR(mR,aR)zR=z()SR=pR[rR]tR=S(373236+-432876)rR=S(627282+-687357)fR=o[rR]mR=c[j]aR=c[I]yR=aR(tR,cR)rR=mR[yR]mR=-713195-(-713196)aR=24413820239249-86313 pR=fR[rR]rR=37569.5-37569 fR=pR(rR,mR)tR=S(627788-687537)oR[SR]=fR cR=-127753+15469684461356 oR=c[b]pR=c[j]fR=c[I]mR=S(-675238+615439)rR=fR(mR,aR)SR=pR[rR]rR=S(646413-706080)fR=o[rR]mR=c[j]aR=c[I]yR=aR(tR,cR)rR=mR[yR]pR=fR[rR]rR=300627-300612 mR=-851140-(-851155)aR=-611376+34730433844060 jR=z()fR=pR(rR,mR)oR[SR]=fR oR=c[b]mR=S(-505940-(-446111))yR=959009+24805630659326 pR=c[j]fR=c[I]rR=fR(mR,aR)SR=pR[rR]pR=c[Q]oR[SR]=pR pR=S(265120-325370)aR=S(-660012+600525)SR=o[pR]fR=c[j]rR=c[I]mR=rR(aR,yR)aR=S(-856328-(-796064))pR=fR[mR]oR=SR[pR]fR=c[j]rR=c[I]yR=6125548809514-(-138746)mR=rR(aR,yR)pR=fR[mR]aR=S(723603-783209)wR=z()SR=oR(pR)yR=-627690+32428482711270 oR=z()c[oR]=SR SR=c[oR]fR=c[j]rR=c[I]mR=rR(aR,yR)pR=fR[mR]yR=22989184490147-(-167726)fR=-177485+177488 SR[pR]=fR aR=S(-1092010-(-1032039))cR=S(561222-620837)SR=c[oR]fR=c[j]rR=c[I]mR=rR(aR,yR)TR=z()pR=fR[mR]mR=S(901391+-961122)rR=o[mR]aR=c[j]yR=c[I]tR=yR(cR,MR)mR=aR[tR]fR=rR[mR]aR=208901+-208781 mR=-845665+845920 yR=512131-512081 rR=fR(mR,aR,yR)SR[pR]=rR SR=c[oR]f4=32995952953508-199840 fR=c[j]yR=408750+23566297558575 aR=S(25201-85441)rR=c[I]mR=rR(aR,yR)aR=S(253269+-313452)pR=fR[mR]fR=-741186-(-741192)HR=34136607215138-626698 SR[pR]=fR SR=c[oR]yR=24590188891094-466716 fR=c[j]rR=c[I]mR=rR(aR,yR)pR=fR[mR]fR=false SR[pR]=fR SR=c[oR]yR=4496346030137-(-157684)MR=z()fR=c[j]aR=S(114880-174736)rR=c[I]mR=rR(aR,yR)pR=fR[mR]fR=c[Q]SR[pR]=fR tR=z()cR=z()SR=false aR=z()pR=z()rR=z()yR=z()c[pR]=SR SR=false fR=z()c[fR]=SR SR=false c[rR]=SR mR=z()SR=nil c[mR]=SR SR=nil c[aR]=SR SR=nil c[yR]=SR SR=false c[tR]=SR SR=-450368-(-450368)c[cR]=SR SR=nil c[MR]=SR SR=-409790+409790 c[zR]=SR SR=nil KR=S(-1092233-(-1032588))c[jR]=SR SR=nil c[TR]=SR SR=-246732-(-246732)c[IR]=SR SR=c[G]c[VR]=SR SR=false c[kR]=SR UR=o[JR]DR=c[j]hR=c[I]AR=hR(CR,HR)CR=S(-333531-(-273988))JR=DR[AR]SR=UR[JR]DR=c[j]HR=-412362+31799343252641 hR=c[I]AR=hR(CR,HR)JR=DR[AR]UR=SR(JR)HR=-5484+20646285671162 SR=z()c[SR]=UR UR=c[SR]DR=c[j]hR=c[I]CR=S(-320687+260595)AR=hR(CR,HR)HR=24834513744056-(-801908)JR=DR[AR]DR=-629534-(-629534)CR=S(-800382+740431)UR[JR]=DR UR=c[SR]DR=c[j]hR=c[I]AR=hR(CR,HR)JR=DR[AR]DR=N UR[JR]=DR DR=S(122744-182994)JR=o[DR]hR=c[j]AR=c[I]HR=S(646531-705987)CR=AR(HR,XR)DR=hR[CR]XR=-498841+34263532526316 UR=JR[DR]hR=c[j]AR=c[I]HR=S(-1012526+952631)CR=AR(HR,XR)DR=hR[CR]HR=S(-994990+934762)JR=UR(DR)c4=23129755700438-565956 UR=z()XR=25200387867875-333581 c[UR]=JR JR=c[UR]hR=c[j]AR=c[I]CR=AR(HR,XR)DR=hR[CR]XR=22984474719687-(-914439)hR=613827-613827 JR[DR]=hR JR=c[UR]hR=c[j]AR=c[I]HR=S(365843+-425676)CR=AR(HR,XR)DR=hR[CR]HR=S(374236-433933)XR=24512143560574-(-56600)hR=-862232-(-862232)JR[DR]=hR JR=c[UR]hR=c[j]AR=c[I]CR=AR(HR,XR)DR=hR[CR]hR=-978759+978759 JR[DR]=hR XR=30872454563954-151626 HR=S(707872-767362)JR=c[UR]eR=H(8691612-800173,{uR,j;I,Z,L,cR;O,T})hR=c[j]AR=c[I]CR=AR(HR,XR)DR=hR[CR]CR=S(618336+-678067)AR=o[CR]HR=c[j]XR=c[I]OR=XR(gR,NR)CR=HR[OR]HR=366241+-365986 XR=-785916+786171 hR=AR[CR]CR=722055-721800 AR=hR(CR,HR,XR)JR[DR]=AR XR=-819632+33936570629994 HR=S(-279736+219593)JR=c[UR]FR=J(-858494+5478573,{mR,Z,j;I})lR=-521484+3841885043721 hR=c[j]OR=2682446862790-(-863003)AR=c[I]CR=AR(HR,XR)DR=hR[CR]hR=N JR[DR]=hR hR=S(-841093-(-780843))XR=S(-928013-(-867891))DR=o[hR]AR=c[j]CR=c[I]HR=CR(XR,OR)hR=AR[HR]JR=DR[hR]XR=S(538016+-598236)AR=c[j]y4=2317372801759-(-459096)CR=c[I]OR=-1023848+23125841267064 HR=CR(XR,OR)OR=-691681+30577471538559 hR=AR[HR]XR=S(-1107375-(-1047226))DR=JR(hR)JR=z()c[JR]=DR DR=c[JR]AR=c[j]CR=c[I]HR=CR(XR,OR)hR=AR[HR]OR=32061937285232-917022 AR=-269392-(-269392)DR[hR]=AR DR=c[JR]AR=c[j]XR=S(-440315+380641)gR=929166+2436367980256 BR=U(8380168-404173,{j;I,P,aR})CR=c[I]HR=CR(XR,OR)hR=AR[HR]AR=745332+-745308 DR[hR]=AR XR=S(-576740+517180)DR=c[JR]AR=c[j]S4=12053222832430-631618 CR=c[I]OR=-982732+5366910486671 HR=CR(XR,OR)hR=AR[HR]AR=.95 PR=z()OR=867715+13178405608053 NR=z()DR[hR]=AR DR=c[JR]AR=c[j]CR=c[I]XR=S(792955-852992)HR=CR(XR,OR)hR=AR[HR]AR=N DR[hR]=AR AR=S(-153571+93321)hR=o[AR]OR=S(-5127-54763)CR=c[j]HR=c[I]XR=HR(OR,gR)AR=CR[XR]gR=25951788322360-499460 DR=hR[AR]CR=c[j]OR=S(285762+-345721)HR=c[I]XR=HR(OR,gR)AR=CR[XR]gR=-210718+2407854750591 hR=DR(AR)DR=z()OR=S(1047676+-1107725)c[DR]=hR hR=c[DR]CR=c[j]HR=c[I]XR=HR(OR,gR)AR=CR[XR]OR=S(560509-620242)CR=-162477-(-162477)gR=562405+17906052697005 hR[AR]=CR hR=c[DR]CR=c[j]HR=c[I]XR=HR(OR,gR)AR=CR[XR]OR=S(604756+-664814)CR=.2 hR[AR]=CR hR=c[DR]CR=c[j]gR=376774+25497848573595 HR=c[I]XR=HR(OR,gR)AR=CR[XR]ZR=z()CR=N hR[AR]=CR HR=h(7650165-96647,{T;SR,j;I;JR,DR;UR})hR=z()AR=J(116148+5934752,{MR;zR;g;j,I,cR,L})c[hR]=AR AR=z()OR=z()CR=C(542179+1591560,{MR;T,L,j,I})o4=-67947+26593366505930 c[AR]=CR XR=C(1221194-610853,{j;I,cR;SR;JR,DR;UR,tR,AR})CR=z()c[CR]=HR HR=z()gR=z()c[HR]=XR XR=nil c[OR]=XR XR=nil c[gR]=XR XR=nil c[NR]=XR XR=nil c[wR]=XR XR=nil sR=H(-15140-(-158525),{pR,kR,jR;TR,R,j,I;b;oR,Q,wR,ZR,PR,VR,Y,G,OR;X})c[ZR]=XR XR=nil c[PR]=XR XR=z()GR=C(-406218+3216693,{kR,pR,jR;TR;R;j;I;b,oR,Q,Y;VR,XR,NR;wR,ZR;X})k=nil LR=H(11384594-(-551085),{VR;Y,G;j,I,w,n;d;gR,OR;kR;pR})c[XR]=LR LR=z()YR=U(5278282-(-632479),{jR;TR,IR;g;j,I;pR;kR;Y,VR;F;XR;LR,W;Q;oR,R,b})c[LR]=GR GR=z()c[GR]=YR YR=z()c[YR]=sR xR=H(10307889-355149,{kR;pR,G;VR,fR,w,j;I;n;d,Q;R;b;oR,wR,ZR;NR,gR,OR,jR;TR,X})sR=z()c[sR]=xR xR=z()c[xR]=BR BR=z()c[BR]=FR FR=false c[uR]=FR FR=z()c[FR]=eR WR=C(16123439-(-361004),{cR;j,I,FR})eR=z()c[eR]=WR WR=z()ER=U(13083999-(-367201),{fR,pR,kR,aR,yR,T;j,I;oR,Q;b,R,BR;IR,Y,VR;u,XR,LR,cR,CR;tR,hR;eR,O,HR;mR})c[WR]=ER vR=o[QR]qR=c[j]nR=c[I]RR=nR(KR,dR)dR=-320249+31882080328951 KR=S(286149-346054)QR=qR[RR]ER=vR[QR]qR=c[j]nR=c[I]RR=nR(KR,dR)QR=qR[RR]vR=ER(QR)KR=2256224283521-(-383129)dR=34978127692211-967188 QR=c[j]qR=c[I]RR=S(-526617-(-466873))nR=qR(RR,KR)KR=S(23466+-82961)ER=QR[nR]qR=c[j]nR=c[I]RR=nR(KR,dR)QR=qR[RR]vR[ER]=QR RR=S(588303-648504)QR=c[j]KR=27850496364726-(-942578)qR=c[I]nR=qR(RR,KR)KR=494131+6542674133427 ER=QR[nR]QR=false RR=S(-166803-(-107173))vR[ER]=QR QR=c[j]qR=c[I]nR=qR(RR,KR)T=V(T)ER=QR[nR]qR=c[O]RR=c[j]KR=c[I]dR=KR(bR,iR)nR=RR[dR]QR=qR[nR]vR[ER]=QR qR=S(65960+-126210)dR=S(348048-408008)QR=o[qR]nR=c[j]RR=c[I]bR=20421874509544-(-1031741)KR=RR(dR,bR)dR=S(931655+-991194)qR=nR[KR]ER=QR[qR]nR=c[j]RR=c[I]bR=-455252+21820841925125 KR=RR(dR,bR)qR=nR[KR]QR=ER(qR,vR)dR=26476687354235-194898 iR=S(-303348+243471)qR=c[j]KR=S(11922-71951)nR=c[I]RR=nR(KR,dR)ER=qR[RR]RR=S(-89602-(-29774))nR=o[RR]KR=c[j]dR=c[I]bR=dR(iR,lR)RR=KR[bR]qR=nR[RR]bR=-166886-(-167024)lR=7466453601138-(-246306)RR=301299+-301299 iR=S(38599-98634)dR=620260-620260 KR=-382502+382860 nR=qR(RR,KR,dR,bR)QR[ER]=nR KR=S(136350+-196108)qR=c[j]dR=29026565034458-(-664306)nR=c[I]RR=nR(KR,dR)ER=qR[RR]RR=S(-980631+920803)nR=o[RR]KR=c[j]dR=c[I]bR=dR(iR,lR)RR=KR[bR]iR=S(-814116+753879)lR=8803193504477-13018 KR=553669+-553848 bR=769336-769488 dR=757171+-757170 qR=nR[RR]RR=669338.5-669338 nR=qR(RR,KR,dR,bR)dR=29926671287381-970214 QR[ER]=nR qR=c[j]KR=S(-973958+913990)nR=c[I]RR=nR(KR,dR)ER=qR[RR]RR=S(772101+-831832)nR=o[RR]KR=c[j]dR=c[I]bR=dR(iR,lR)RR=KR[bR]qR=nR[RR]iR=819874+27775725301732 KR=484980+-484966 dR=743562+-743552 RR=643993-643975 nR=qR(RR,KR,dR)KR=S(875624+-935123)QR[ER]=nR dR=9549694953329-824851 qR=c[j]nR=c[I]RR=nR(KR,dR)ER=qR[RR]qR=.1 QR[ER]=qR a4=S(-1050802-(-991282))qR=c[j]dR=29486849897175-(-213707)nR=c[I]KR=S(-646719+586776)t4=1401323551407-718883 RR=nR(KR,dR)KR=S(-118551-(-58819))dR=606209+21506985862941 ER=qR[RR]qR=299510+-299510 QR[ER]=qR qR=c[j]nR=c[I]RR=nR(KR,dR)ER=qR[RR]bR=S(-864953+804720)qR=true KR=S(-417302+357434)dR=-643180+8672336027698 QR[ER]=qR qR=c[j]nR=c[I]RR=nR(KR,dR)lR=S(810424+-870694)ER=qR[RR]P=V(P)qR=true QR[ER]=qR nR=S(-347954-(-287704))qR=o[nR]eR=V(eR)RR=c[j]KR=c[I]dR=KR(bR,iR)nR=RR[dR]ER=qR[nR]iR=29719484569781-123558 bR=S(-695923-(-635750))RR=c[j]KR=c[I]dR=KR(bR,iR)nR=RR[dR]qR=ER(nR,QR)dR=S(-69931+9861)nR=c[j]bR=-50161+27131041641802 RR=c[I]KR=RR(dR,bR)ER=nR[KR]KR=S(-302936+243545)RR=o[KR]dR=c[j]bR=c[I]iR=bR(lR,o4)KR=dR[iR]dR=-203037-(-203049)nR=RR[KR]KR=-996179-(-996179)RR=nR(KR,dR)qR[ER]=RR RR=S(864678+-924928)nR=o[RR]KR=c[j]iR=S(1019593+-1079101)lR=18326954713115-261829 dR=c[I]bR=dR(iR,lR)lR=25438069130027-857318 RR=KR[bR]n=V(n)ER=nR[RR]KR=c[j]iR=S(-295551-(-235380))dR=c[I]bR=dR(iR,lR)RR=KR[bR]nR=ER(RR,QR)o4=S(837611+-897407)iR=-378210+13523408166395 RR=c[j]KR=c[I]bR=S(-1064148-(-1003943))dR=KR(bR,iR)ER=RR[dR]dR=S(-932333-(-872602))KR=o[dR]bR=c[j]iR=c[I]lR=iR(o4,S4)dR=bR[lR]RR=KR[dR]o4=33033344865568-(-714486)iR=-365536+365566 bR=420740-420660 dR=-523525+523645 KR=RR(dR,bR,iR)bR=S(532404-592168)iR=26648749976686-(-164875)nR[ER]=KR RR=c[j]Y=V(Y)KR=c[I]dR=KR(bR,iR)lR=S(-369485+309828)KR=S(-591650+531400)ER=RR[dR]RR=934889+-934887.5 nR[ER]=RR RR=o[KR]dR=c[j]bR=c[I]iR=bR(lR,o4)S4=S(-914936-(-855329))lR=S(-255688-(-195778))KR=dR[iR]ER=RR[KR]dR=c[j]o4=220282+23663281327761 bR=c[I]iR=bR(lR,o4)KR=dR[iR]RR=ER(KR,QR)lR=245049+34275154395423 KR=c[j]iR=S(-695934-(-636429))dR=c[I]bR=dR(iR,lR)ER=KR[bR]bR=S(-596798+536970)dR=o[bR]iR=c[j]m4=5700430241429-562231 lR=c[I]o4=lR(S4,p4)bR=iR[o4]lR=-263935-(-263935)iR=-933956+933956 o4=-242619+242643 KR=dR[bR]bR=-264313+264314 dR=KR(bR,iR,lR,o4)RR[ER]=dR KR=c[j]lR=275715+20360989175814 iR=S(-795073+735215)S4=S(679769+-739381)p4=-18154+1347007236445 dR=c[I]bR=dR(iR,lR)ER=KR[bR]bR=S(237238-297066)dR=o[bR]iR=c[j]lR=c[I]o4=lR(S4,p4)bR=iR[o4]lR=-858875+858875 iR=594111-594111 KR=dR[bR]o4=-25144+25148 bR=-193081+193081 dR=KR(bR,iR,lR,o4)RR[ER]=dR KR=c[j]iR=S(-521392-(-461988))p4=977047+33448989217856 dR=c[I]lR=934301+20581304443858 bR=dR(iR,lR)lR=384819+13027114268799 ER=KR[bR]KR=-469513-(-469514)iR=S(454543+-514402)RR[ER]=KR o4=-992772+7889682838621 KR=c[j]dR=c[I]bR=dR(iR,lR)ER=KR[bR]dR=c[j]lR=S(-641987+582137)bR=c[I]iR=bR(lR,o4)lR=309023+6519265285308 KR=dR[iR]RR[ER]=KR iR=S(55016+-115127)KR=c[j]S4=S(594928+-654315)dR=c[I]bR=dR(iR,lR)ER=KR[bR]bR=S(143758-203489)dR=o[bR]iR=c[j]lR=c[I]o4=lR(S4,p4)p4=S(-368061-(-308007))lR=-270591+270671 bR=iR[o4]KR=dR[bR]bR=-678462-(-678662)iR=-531441+531601 dR=KR(bR,iR,lR)RR[ER]=dR lR=-543908+29710523859631 KR=c[j]iR=S(896956-956813)dR=c[I]bR=dR(iR,lR)iR=S(-790904+731127)ER=KR[bR]bR=o[iR]lR=c[j]o4=c[I]S4=o4(p4,f4)f4=S(-181396+121318)iR=lR[S4]S4=S(-950135-(-890046))dR=bR[iR]p4=2106502797448-185524 iR=c[j]lR=c[I]o4=lR(S4,p4)bR=iR[o4]KR=dR[bR]lR=23552717047477-121822 o4=S(-378890-(-319110))iR=S(211774+-271228)RR[ER]=KR KR=c[j]dR=c[I]bR=dR(iR,lR)ER=KR[bR]KR=201982-201969 RR[ER]=KR S4=5278034425648-(-86633)dR=S(295494+-355744)KR=o[dR]bR=c[j]iR=c[I]lR=iR(o4,S4)dR=bR[lR]ER=KR[dR]bR=c[j]iR=c[I]o4=S(1028681+-1088073)S4=32033172090355-(-855121)lR=iR(o4,S4)dR=bR[lR]KR=ER(dR,QR)c[OR]=KR S4=32355910669820-252706 ER=c[OR]bR=c[j]iR=c[I]o4=S(199742-259509)lR=iR(o4,S4)dR=bR[lR]lR=S(-834588-(-774760))iR=o[lR]o4=c[j]S4=c[I]p4=S4(f4,r4)f4=S(892354+-952199)lR=o4[p4]p4=90206+-90190 o4=-206269+206259 bR=iR[lR]r4=18678524449307-(-348126)S4=-973571-(-973571)lR=376544-376543 iR=bR(lR,o4,S4,p4)ER[dR]=iR o4=S(-283027-(-223298))ER=c[OR]bR=c[j]iR=c[I]S4=26335650781987-(-169156)lR=iR(o4,S4)dR=bR[lR]lR=S(-1017523-(-957695))iR=o[lR]o4=c[j]S4=c[I]p4=S4(f4,r4)G=V(G)lR=o4[p4]o4=-698652+698657 S4=803600-803600 bR=iR[lR]p4=-622792+622820 lR=-681780-(-681780)iR=bR(lR,o4,S4,p4)ER[dR]=iR ER=c[OR]bR=c[j]iR=c[I]o4=S(-783497-(-723393))S4=-783579+23500064808858 lR=iR(o4,S4)S4=-553514+18927005521047 dR=bR[lR]bR=-703365+703366 ER[dR]=bR f4=S(111099+-171225)ER=c[OR]p4=13213636352714-(-785727)o4=S(434336-494594)bR=c[j]iR=c[I]lR=iR(o4,S4)dR=bR[lR]iR=c[j]r4=10335998424273-(-876028)lR=c[I]S4=S(-73088+13302)o4=lR(S4,p4)bR=iR[o4]S4=635249+15446732876455 ER[dR]=bR ER=c[OR]bR=c[j]o4=S(-472207+412698)iR=c[I]lR=iR(o4,S4)dR=bR[lR]lR=S(489798-549529)iR=o[lR]o4=c[j]S4=c[I]p4=S4(f4,r4)S4=-874003-(-874083)lR=o4[p4]bR=iR[lR]lR=350910+-350750 o4=-701810-(-701940)iR=bR(lR,o4,S4)S4=31540591177056-(-429055)ER[dR]=iR ER=c[OR]o4=S(-185990-(-126119))r4=S(-890687+831312)bR=c[j]iR=c[I]lR=iR(o4,S4)o4=S(-643264-(-583487))dR=bR[lR]lR=o[o4]S4=c[j]p4=c[I]f4=p4(r4,m4)o4=S4[f4]g=V(g)iR=lR[o4]o4=c[j]f4=S(-58181+-1359)S4=c[I]r4=-410323+23859407515193 p4=S4(f4,r4)lR=o4[p4]bR=iR[lR]ER[dR]=bR ER=c[OR]S4=8409441110627-(-591080)o4=S(-316629+256702)bR=c[j]iR=c[I]p4=702794+32349179117965 lR=iR(o4,S4)dR=bR[lR]bR=254096+-254085 S4=S(127554+-186971)m4=-369208+18430911040 ER[dR]=bR bR=S(937473-997723)dR=o[bR]iR=c[j]lR=c[I]o4=lR(S4,p4)bR=iR[o4]p4=-120005+21708380699713 ER=dR[bR]iR=c[j]S4=S(604663-664888)lR=c[I]o4=lR(S4,p4)bR=iR[o4]dR=ER(bR,QR)S4=32072722771995-(-477756)f4=S(801713+-861700)o4=S(-187693+128195)bR=c[j]iR=c[I]lR=iR(o4,S4)ER=bR[lR]lR=S(700617+-760445)r4=31439962912190-539790 iR=o[lR]o4=c[j]S4=c[I]p4=S4(f4,r4)lR=o4[p4]S4=183146-183146 r4=17249340279167-(-316897)o4=386401-386421 p4=701839+-701829 bR=iR[lR]lR=723966+-723965 iR=bR(lR,o4,S4,p4)S4=-171062+7311559387522 dR[ER]=iR f4=S(-13038+-47017)bR=c[j]o4=S(-103236-(-43151))iR=c[I]lR=iR(o4,S4)ER=bR[lR]lR=S(627535+-687363)iR=o[lR]o4=c[j]S4=c[I]p4=S4(f4,r4)lR=o4[p4]bR=iR[lR]o4=-383777+383787 lR=-800025-(-800025)r4=27892864465344-(-129276)S4=565999+-565999 p4=-581667-(-581715)iR=bR(lR,o4,S4,p4)dR[ER]=iR bR=c[j]o4=S(723763-783290)iR=c[I]S4=32786968669131-(-921560)lR=iR(o4,S4)ER=bR[lR]lR=S(352219-411950)iR=o[lR]f4=S(844578+-904251)o4=c[j]S4=c[I]p4=S4(f4,r4)lR=o4[p4]bR=iR[lR]S4=-850738+850758 p4=S(-645403+585132)lR=567184+-567144 o4=554524-554494 iR=bR(lR,o4,S4)dR[ER]=iR bR=c[j]iR=c[I]o4=S(-65621+5575)S4=30276455546701-297019 lR=iR(o4,S4)ER=bR[lR]bR=799281+-799281 dR[ER]=bR iR=S(251868-312118)bR=o[iR]lR=c[j]r4=S(-2963+-57042)f4=5492278476023-(-855302)o4=c[I]S4=o4(p4,f4)p4=S(-598881+538834)iR=lR[S4]ER=bR[iR]lR=c[j]v=nil f4=286991+34412129918345 o4=c[I]S4=o4(p4,f4)iR=lR[S4]S4=S(433545+-492925)bR=ER(iR,dR)iR=c[j]lR=c[I]p4=-38601+28541073377971 o4=lR(S4,p4)ER=iR[o4]o4=S(-368484-(-309093))lR=o[o4]S4=c[j]p4=c[I]f4=p4(r4,m4)o4=S4[f4]iR=lR[o4]S4=-26407-(-26407)o4=275164+-275163 lR=iR(o4,S4)r4=32223709809777-(-1044012)bR[ER]=lR f4=S(-718041-(-658203))lR=S(450604+-510854)iR=o[lR]o4=c[j]S4=c[I]p4=S4(f4,r4)lR=o4[p4]ER=iR[lR]r4=-504577+30647576455872 f4=S(749864-810086)o4=c[j]S4=c[I]p4=S4(f4,r4)lR=o4[p4]iR=ER(lR,dR)c[gR]=iR ER=c[gR]o4=c[j]r4=23571146955222-(-512266)S4=c[I]f4=S(811842+-871452)p4=S4(f4,r4)lR=o4[p4]p4=S(286028-345856)S4=o[p4]f4=c[j]r4=c[I]m4=r4(a4,y4)p4=f4[m4]r4=147127+-147126 y4=-108162+20742685903933 f4=788124-788124 m4=-283624+283624 a4=S(427745-487156)o4=S4[p4]p4=-905803+905804 S4=o4(p4,f4,r4,m4)ER[lR]=S4 ER=c[gR]o4=c[j]S4=c[I]bR=nil r4=27496377473968-682412 f4=S(678324+-738081)p4=S4(f4,r4)lR=o4[p4]p4=S(1019862+-1079690)S4=o[p4]f4=c[j]r4=c[I]m4=r4(a4,y4)p4=f4[m4]r4=-496357+496357 o4=S4[p4]p4=943421-943421 f4=812243-812243 m4=-774899+774899 S4=o4(p4,f4,r4,m4)ER[lR]=S4 ER=c[gR]o4=c[j]S4=c[I]r4=17145102509506-607891 f4=S(475007-534800)p4=S4(f4,r4)lR=o4[p4]y4=459160+18647655194707 p4=S(484740-544471)a4=S(-332905-(-272790))S4=o[p4]f4=c[j]r4=c[I]m4=r4(a4,y4)p4=f4[m4]o4=S4[p4]m4=32218+5460793805844 r4=639130-639110 f4=-16179+16379 p4=804541+-804491 S4=o4(p4,f4,r4)ER[lR]=S4 ER=c[gR]o4=c[j]r4=4236838545900-57912 f4=S(709828+-769630)S4=c[I]y4=20907526939638-(-410129)p4=S4(f4,r4)a4=S(512956+-572338)lR=o4[p4]o4=260071+-260071 r4=S(1026623+-1086679)ER[lR]=o4 o4=S(-930135+869885)lR=o[o4]S4=c[j]p4=c[I]f4=p4(r4,m4)r4=S(476935+-536531)o4=S4[f4]m4=2390287765697-(-750488)CR=V(CR)ER=lR[o4]S4=c[j]uR=V(uR)p4=c[I]f4=p4(r4,m4)o4=S4[f4]S4=c[gR]f4=S(-278718-(-218503))lR=ER(o4,S4)o4=c[j]S4=c[I]r4=17450476091531-465101 p4=S4(f4,r4)ER=o4[p4]p4=S(-624206+564815)S4=o[p4]f4=c[j]r4=c[I]m4=r4(a4,y4)p4=f4[m4]a4=12726287410921-(-421949)o4=S4[p4]f4=-965105+965105 p4=514191-514190 S4=o4(p4,f4)lR[ER]=S4 m4=S(-454081+394498)S4=S(-486114-(-425864))o4=o[S4]p4=c[j]f4=c[I]r4=f4(m4,a4)S4=p4[r4]ER=o4[S4]p4=c[j]m4=S(633221-693317)a4=-831852+13806695959177 f4=c[I]r4=f4(m4,a4)S4=p4[r4]m4=85889+26607956959461 o4=ER(S4,QR)S4=c[j]r4=S(672262-731916)p4=c[I]f4=p4(r4,m4)ER=S4[f4]y4=S(-807658-(-747526))f4=S(-1033343-(-973515))p4=o[f4]r4=c[j]m4=c[I]RR=nil a4=m4(y4,t4)y4=S(213562-273242)m4=-295834-(-295834)f4=r4[a4]r4=-120778+120778 a4=452858+-452846 S4=p4[f4]f4=-408953+408954 p4=S4(f4,r4,m4,a4)m4=858932+22216135970101 o4[ER]=p4 S4=c[j]r4=S(-247363-(-187388))p4=c[I]f4=p4(r4,m4)ER=S4[f4]f4=S(43174+-103002)p4=o[f4]t4=23772763933263-(-827631)r4=c[j]m4=c[I]a4=m4(y4,t4)f4=r4[a4]S4=p4[f4]m4=521291+-521291 f4=-456995-(-456995)a4=-739381-(-739441)r4=-888099-(-888099)p4=S4(f4,r4,m4,a4)o4[ER]=p4 r4=S(927987-987612)S4=c[j]p4=c[I]m4=23109702472275-(-939958)f4=p4(r4,m4)ER=S4[f4]m4=249391+19104487724177 S4=-588168+588169 o4[ER]=S4 S4=c[j]p4=c[I]r4=S(392154-451804)y4=S(-481187-(-421552))f4=p4(r4,m4)ER=S4[f4]p4=c[j]m4=S(-603638+543955)f4=c[I]t4=1048114+1169455416302 F=V(F)a4=20028355489902-461824 r4=f4(m4,a4)m4=962946+30421261665748 S4=p4[r4]r4=S(604594+-664238)o4[ER]=S4 S4=c[j]p4=c[I]f4=p4(r4,m4)ER=S4[f4]f4=S(678222-737953)p4=o[f4]r4=c[j]m4=c[I]a4=m4(y4,t4)m4=523368+-523318 f4=r4[a4]S4=p4[f4]r4=-542685+542765 f4=445996-445896 p4=S4(f4,r4,m4)o4[ER]=p4 r4=S(402776+-462334)gR=V(gR)S4=c[j]p4=c[I]m4=-873352+17630953386906 t4=S(-793902+734490)f4=p4(r4,m4)r4=S(482876-542653)ER=S4[f4]f4=o[r4]m4=c[j]a4=c[I]y4=a4(t4,c4)HR=V(HR)r4=m4[y4]p4=f4[r4]y4=S(491375-550961)r4=c[j]t4=-397307+31445912111406 m4=c[I]a4=m4(y4,t4)qR=nil f4=r4[a4]m4=-457368+23123232302247 S4=p4[f4]o4[ER]=S4 r4=S(-153814+93653)S4=c[j]p4=c[I]f4=p4(r4,m4)ER=S4[f4]S4=255593+-255584 o4[ER]=S4 f4=c[j]a4=S(-332751-(-273178))y4=-414737+12559004658409 ER=A(476382+13464483,{j;I})r4=c[I]m4=r4(a4,y4)y4=S(-10484+-49247)p4=f4[m4]f4=204197-204189 a4=o[y4]r4=423377+-423315 t4=c[j]c4=c[I]j4=c4(M4,z4)c4=-394284+394304 y4=t4[j4]t4=-59851+59911 m4=a4[y4]y4=-176242+176422 a4={m4(y4,t4,c4)}t4=1037769+10055252819073 S4=ER(QR,p4,f4,r4,f(a4))c[wR]=S4 r4=c[j]m4=c[I]y4=S(495628+-555857)a4=m4(y4,t4)f4=r4[a4]r4=502646+-502570 t4=S(-290335-(-230604))y4=o[t4]m4=-405530-(-405592)c4=c[j]j4=c[I]z4=S(591925-651387)M4=j4(z4,T4)T4=S(-831855+772012)VR=V(VR)t4=c4[M4]a4=y4[t4]c4=672299+-672179 t4=125785-125735 j4=-741711-(-741761)y4={a4(t4,c4,j4)}p4=ER(QR,f4,r4,m4,f(y4))c[ZR]=p4 t4=S(629527-688905)m4=c[j]c4=3532640501957-(-820648)a4=c[I]y4=a4(t4,c4)r4=m4[y4]m4=-59309+59453 a4=100343-100271 c4=S(-289137-(-229406))t4=o[c4]j4=c[j]M4=c[I]z4=M4(T4,I4[-221368-(-221369)])M4=-929975-(-929995)c4=j4[z4]y4=t4[c4]j4=-172329+172389 c4=839899+-839799 t4={y4(c4,j4,M4)}j4=30905597966691-(-212692)f4=ER(QR,r4,m4,a4,f(t4))c4=S(-406925+347016)c[PR]=f4 a4=c[j]y4=c[I]t4=y4(c4,j4)AR=V(AR)j4=S(-979936-(-920205))nR=nil y4=-98823+98885 m4=a4[t4]I4[467442-467441]=S(180143-240149)a4=-218923+219145 c4=o[j4]M4=c[j]z4=c[I]T4=z4(I4[129599+-129598],I4[-498388+498390])z4=-608786-(-608946)j4=M4[T4]M4=255937+-255857 I4[-981814-(-981816)]=S(-434651-(-374512))t4=c4[j4]j4=-159725+159765 lR=nil c4={t4(j4,M4,z4)}r4=ER(QR,m4,a4,y4,f(c4))M4=12530188846963-(-462679)m4=S(624551-684738)o[m4]=r4 j4=S(-405641+345540)y4=c[j]t4=c[I]c4=t4(j4,M4)t4=529761+-529491 a4=y4[c4]y4=-812410-(-812418)M4=S(-553883-(-494152))j4=o[M4]z4=c[j]T4=c[I]I4[479509-479508]=T4(I4[398142+-398140],I4[79517-79514])M4=z4[I4[-880649+880650]]z4=741582+-741452 c4=j4[M4]T4=-92548+92608 M4=-727825-(-727885)vR=nil j4={c4(M4,z4,T4)}M4=S(919430-978944)m4=ER(QR,a4,y4,t4,f(j4))c[NR]=m4 a4=c[NR]t4=c[j]z4=963636968094-(-444194)c4=c[I]j4=c4(M4,z4)y4=t4[j4]T4=110864+6024122227173 z4=-377664+469049443354 t4=false a4[y4]=t4 M4=S(314970+-374883)y4=S(-167051-(-107486))a4=o[y4]t4=c[j]c4=c[I]FR=V(FR)j4=c4(M4,z4)z4=S(-411644+352047)y4=t4[j4]t4=false a4[y4]=t4 y4=c[wR]c4=c[j]j4=c[I]M4=j4(z4,T4)T4=15958178185489-(-383990)t4=c4[M4]a4=y4[t4]BR=V(BR)t4=D(9029392-409361,{rR,OR;j,I;Q;oR;wR})y4=S(484255-544327)y4=a4[y4]y4=y4(a4,t4)d=V(d)y4=c[ZR]z4=S(513591+-573772)c4=c[j]j4=c[I]M4=j4(z4,T4)t4=c4[M4]z4=S(-763521+703826)a4=y4[t4]y4=S(-970056+909984)t4=C(-980948+1888186,{rR;OR;j,I,pR,kR;Q,oR,R;b,ZR,XR,GR;X})y4=a4[y4]y4=y4(a4,t4)y4=c[PR]T4=456108+29068781420340 c4=c[j]j4=c[I]M4=j4(z4,T4)PR=V(PR)t4=c4[M4]a4=y4[t4]z4=S(-231845-(-171768))y4=S(-208468-(-148396))t4=D(4422051-(-650012),{pR,OR;j,I,kR,YR})y4=a4[y4]y4=y4(a4,t4)T4=347505+3098527954993 t4=S(-156787-(-96600))y4=o[t4]q=nil c4=c[j]j4=c[I]M4=j4(z4,T4)N=nil t4=c4[M4]ER=nil ZR=V(ZR)a4=y4[t4]t4=D(14132116-(-485846),{j;I,OR,kR,pR})y4=S(-992162-(-932090))y4=a4[y4]T4=947429+6242009896565 y4=y4(a4,t4)X=V(X)y4=c[NR]c4=c[j]z4=S(-319457+259560)j4=c[I]M4=j4(z4,T4)IR=V(IR)t4=c4[M4]M4=S(230716+-290882)a4=y4[t4]t4=h(585265+12512186,{sR})y4=S(-261428+201356)y4=a4[y4]z4=29291120687134-99031 y4=y4(a4,t4)T4=12559645075924-(-912644)t4=c[j]GR=V(GR)c4=c[I]j4=c4(M4,z4)dR=nil y4=t4[j4]a4=E[y4]y4=S(-513524+453452)t4=H(7504135-(-190348),{rR;pR;kR;R;j,I;oR;b;xR;Z;w,yR})z4=-842035+20545941683858 y4=a4[y4]o4=nil y4=y4(a4,t4)t4=c[j]c4=c[I]M4=S(701752-761440)j4=c4(M4,z4)y4=t4[j4]a4=E[y4]y4=S(-630961+570889)t4=J(152745+4046248,{rR,R,j,I,oR;b;aR,mR;yR;fR})z4=-1031327+999106723440 y4=a4[y4]y4=y4(a4,t4)t4=c[j]R=V(R)M4=S(441083+-500505)Q=V(Q)w=V(w)c4=c[I]j4=c4(M4,z4)XR=V(XR)y4=t4[j4]aR=V(aR)t4=C(-624360+4935856,{rR;pR;fR,kR;WR,OR,j,I})W=V(W)a4=E[y4]fR=V(fR)y4=S(-549377-(-489305))QR=nil y4=a4[y4]y4=y4(a4,t4)kR=V(kR)y4=c[O]z4=S(516521-576012)c4=c[j]YR=V(YR)zR=V(zR)j4=c[I]mR=V(mR)M4=j4(z4,T4)pR=V(pR)T4=-1020560+33715009212387 t4=c4[M4]a4=y4[t4]y4=S(-353707+293635)y4=a4[y4]z4=S(-942826+882937)b=V(b)u=V(u)t4=H(13706813-(-758955),{SR,j,I,JR,DR;UR;L;MR,jR,TR;tR;cR})UR=V(UR)tR=V(tR)O=V(O)y4=y4(a4,t4)hR=V(hR)y4=S(-253933-(-193687))MR=V(MR)cR=V(cR)DR=V(DR)SR=V(SR)L=V(L)oR=V(oR)yR=V(yR)sR=V(sR)a4=o[y4]wR=V(wR)xR=V(xR)jR=V(jR)OR=V(OR)c4=c[j]j4=c[I]rR=V(rR)LR=V(LR)M4=j4(z4,T4)WR=V(WR)NR=V(NR)I=V(I)j=V(j)Z=V(Z)TR=V(TR)t4=c4[M4]JR=V(JR)E=nil y4=a4(t4)else p=c[m[-849896+849903]]p=p and 14691092-807981 or 16414435-155975 end end else if p<14461281-(-225002)then if p<15216673-543790 then if p<14185879-(-436521)then t=S(387888+-447812)p=o[t]p=p and 11952150-474750 or 13923447-595818 else X=c[m[-805927+805931]]p=-83060+7398367 P=.2 N=S(487068-547315)N=X[N]N=N(X,P)end else p=j p[t]=M p=136177+11057617 end else if p<13927257-(-803458)then p=true p=p and 129628+9990698 or 2205064-511472 else p=262917-(-837444)M=c[m[-21095-(-21103)]]j=S(207621-267144)j=M[j]j=j(M)M=nil c[m[433629-433621]]=M end end end else if p<-794029+15905316 then if p<465323+14479005 then if p<13992100-(-865579)then if p<13865680-(-941411)then M=c[m[6453-6452]]t=M p=M and-511480+8394252 or 13151215-319375 else t=c[m[69063+-69056]]j=.1 p=12442699-(-1023496)M=S(-573692+513445)M=t[M]M=M(t,j)t=nil c[m[-185243-(-185250)]]=t end else p=o[S(-1069406-(-1009871))]t={}end else if p<14473145-(-495234)then t={}O=-460130+5484151181147 P=S(-722722-(-662631))j=c[m[-738189+738207]]g=c[m[-573996-(-574002)]]X=c[m[-974560-(-974567)]]N=X(P,O)B=20910359568319-489910 k=g[N]Z=S(436962+-496885)L=-415890+24065562821720 N=c[m[-208452-(-208458)]]P=c[m[483081-483074]]w=25795225720965-(-235110)T=nil O=P(Z,w)G=29049342726354-89083 X=N[O]P=c[m[-396575-(-396581)]]w=S(-2849-57362)O=c[m[-342969-(-342976)]]Y=-969490+20057037664141 Z=O(w,L)N=P[Z]O=c[m[486198+-486192]]Z=c[m[455188+-455181]]L=S(-146564+87131)w=Z(L,G)G=S(-901888-(-842280))I=S(-847818+788314)P=O[w]Z=c[m[-394459-(-394465)]]w=c[m[-855589-(-855596)]]L=w(G,Y)O=Z[L]w=c[m[275205-275199]]L=c[m[-168975+168982]]Y=S(21144+-81299)G=L(Y,B)I=j[I]Z=w[G]p=o[S(-205326-(-145727))]w=671088-671085 g={[X]=N,[P]=O;[Z]=w}I=I(j,k,g)else p=c[m[186543+-186535]]t=S(351644+-411345)t=p[t]t=t(p)p=-460187-(-777614)end end else if p<-678988+15848501 then if p<15036008-(-124382)then if p<-406290+15546207 then M=T p=I p=T and 13876077-(-808221)or-972925+5985415 else t={}p=o[S(-753402+693416)]end else p=11572059-(-506493)j=c[m[71720-71717]]T=157649-157448 M=j*T j=-435373-(-435630)t=M%j c[m[-213550-(-213553)]]=t end else if p<14377307-(-987779)then t=S(-207244-(-147721))p=c[m[21897-21895]]t=p[t]t=t(p)p=757752+5516483 else I=p g=c[m[355658-355655]]k=not g T=k p=k and 399959+10945857 or 5945273-(-586956)end end end end else if p<617197+15640983 then if p<15390147-(-573646)then if p<14809385-(-766216)then if p<70874+15471361 then if p<14651238-(-867212)then p=c[m[-829084+829094]]j=c[m[108530+-108519]]M[p]=j p=c[m[723441-723429]]j={p(M)}p=o[S(-984600-(-925079))]t={f(j)}else g=c[k]p=651568+15714379 t=g end else L=-94258+5332793752037 X=z()w=S(732154+-792273)N=S(-116292-(-56850))c[X]=T t=o[N]P=c[m[-784105-(-784106)]]O=c[m[-669228-(-669230)]]Z=O(w,L)N=P[Z]p=t[N]N=J(371500+13905051,{m[-620469+620470];m[425356+-425354],M,X;j,m[244266+-244263],m[-69272+69276];m[684244-684239];m[-804176+804182],m[455365+-455358];m[808324-808316],m[-184955+184964]})X=V(X)t=p(N)p=7242259-(-995554)end else if p<-820411+16700460 then k=26018-26016 I=-604089-(-604090)j=c[m[-203645+203646]]T=j(I,k)j=696938-696937 M=T==j p=M and 2702995-33137 or-999849+8840369 t=M else p=c[m[-577281+577282]]p=p and-678890+2839607 or 15602152-(-508735)end end else if p<663343+15496412 then if p<632371+15473889 then if p<-229814+16299182 then j=r[1044776+-1044774]M=r[-439500-(-439501)]p=c[m[-988042+988043]]T=p p=T[j]p=p and 10653464-509986 or 7916017-(-603915)else p=c[m[661680-661674]]t=p()p=o[S(-948062+888499)]t={}end else p=o[S(915065-974993)]t={}end else if p<17035637-822059 then I=S(-80775-(-20999))p=c[m[644342-644340]]k=23387603816129-(-875465)M=c[m[-359676+359679]]j=c[m[1032382-1032378]]T=j(I,k)g=-17876+21486871637225 t=M[T]k=S(-725164-(-665181))j=c[m[167614+-167611]]T=c[m[-992265-(-992269)]]I=T(k,g)M=j[I]p[t]=M t={}p=o[S(-198408+138348)]else M=nil p=o[S(513184+-573342)]t={}end end end else if p<431649+16156238 then if p<15840877-(-567056)then if p<16333301-(-32831)then if p<15588086-(-688000)then T=c[m[136722+-136713]]I=T T=-29802+29803 j=-342773+342774 k=T T=-1041205+1041205 p={}M=p g=k<T T=j-k p=514455+7550332 else g=t N=S(-718915-(-659036))X=S(943515+-1003043)t=o[X]X=S(212920-272921)p=t[X]X=z()c[X]=p t=o[N]N=S(-1054997-(-994735))w=S(916134+-976013)p=t[N]Z=o[w]O=p N=p p=Z and 11765779-(-620509)or 371205+1368243 P=Z end else p=o[S(-397984-(-338490))]t={}end else if p<15425098-(-1034408)then L=c[O]E=30880258767031-671884 W=S(-914268+854394)Y=c[j]F=c[I]p=14793324-299237 u=F(W,E)G=Y[u]w=L[G]L=S(-968019+908609)L=w[L]L=L(w)P=L else T=-847420.5-(-847421)t=.35 j=c[m[660336+-660335]]M=j*T p=t+M t=c[m[101904-101903]]M=p j=.85 p=t>=j p=p and 5865917-(-142088)or 5238769-509213 end end else if p<-630009+17287709 then if p<17263194-627031 then p=t and 10620062-(-1037196)or-196374+10544113 else k=c[m[-219803+219825]]w=12801417754853-385436 G=-114424+15188440685208 N=c[m[94902+-94895]]Z=S(44655-104503)P=c[m[569922-569914]]O=P(Z,w)L=S(-810149-(-750445))X=N[O]O=c[m[-114162+114169]]Y=34211151882249-(-316977)Z=c[m[-618631-(-618639)]]w=Z(L,G)P=O[w]Z=c[m[-959688+959695]]G=S(490154-549767)x=-589718+914428150079 w=c[m[948903+-948895]]L=w(G,Y)B=161517+32858453902551 g=S(-819027+759523)O=Z[L]w=c[m[72815-72808]]s=127923+4315731334182 L=c[m[183083+-183075]]Y=S(744918-805017)G=L(Y,B)Z=w[G]B=S(-108796-(-48900))p=o[S(608876+-668878)]L=c[m[-393340-(-393347)]]G=c[m[-499237+499245]]g=k[g]Y=G(B,x)w=L[Y]G=c[m[-31654+31661]]x=S(241616-301319)Y=c[m[427030-427022]]B=Y(x,s)L=G[B]G=1025285-1025282 t={}N={[P]=O;[Z]=w;[L]=G}g=g(k,X,N)end else if p<16420633-(-265552)then M=S(-407319-(-347484))t=o[M]M=t()t=c[m[550362+-550359]]p=M-t t=c[m[-1017548-(-1017552)]]M=p p=M>=t p=p and 4970931-759042 or 3603918-649459 else p=c[m[-986032-(-986041)]]j=p()p=877486+6938020 end end end end end end end end end p=#a return f(t)end,{},function(o)local S,p=541156+-541155,o[-486443-(-486444)]while p do M[p],S=M[p]-(-221151+221152),S+(417260+-417259)if M[p]==476497-476497 then M[p],c[p]=nil,nil end p=o[S]end end,function(o,S)local f=T(S)local r=function(r,m,a,y,t,c,M,z)return p(o,{r,m;a,y;t;c,M;z},S,f)end return r end,function(o,S)local f=T(S)local r=function(r,m,a,y,t)return p(o,{r;m;a,y,t},S,f)end return r end,function(o,S)local f=T(S)local r=function(r,m,a)return p(o,{r,m;a},S,f)end return r end,function(o)for S=-309880+309881,#o,-457715+457716 do M[o[S]]=M[o[S]]+(-314011-(-314012))end if r then local p=r(true)local f=a(p)f[S(-754241-(-694381))],f[S(18212+-78288)],f[S(-100294-(-40076))]=o,I,function()return 3571246-(-319746)end return p else return m({},{[S(-484057-(-423981))]=I,[S(250807+-310667)]=o,[S(947138-1007356)]=function()return 3888025-(-2967)end})end end,function(o,S)local f=T(S)local r=function(r,m)return p(o,{r,m},S,f)end return r end,function()j=j+(522659-522658)M[j]=-58173-(-58174)return j end,function(o)M[o]=M[o]-(893745-893744)if-250571-(-250571)==M[o]then M[o],c[o]=nil,nil end end,{},function(o,S)local f=T(S)local r=function(r,m,a,y)return p(o,{r,m;a;y},S,f)end return r end,function(o,S)local f=T(S)local r=function(...)return p(o,{...},S,f)end return r end,-301092-(-301092)return(k(151472+7115128,{}))(f(t))end)(getfenv and getfenv()or _ENV,unpack or table[S(599830-659670)],newproxy,setmetatable,getmetatable,select,{...})end)(...)
      
]=],
	-- from Tools/sandwich.lua
	["sandwich"] = [=[
--[[
	Sandwich
	Builds a layered sandwich Tool in your Backpack. Equip it, click to take a bite.
	Each bite removes the top layer; finish it and the tool disappears.

	Client-side only: the sandwich exists on your screen, nobody else sees it.
--]]

local Players = game:GetService("Players")
local Debris = game:GetService("Debris")
local StarterGui = game:GetService("StarterGui")
local SoundService = game:GetService("SoundService")

local player = Players.LocalPlayer

local function notify(text)
	pcall(function()
		StarterGui:SetCore("SendNotification", { Title = "Sandwich", Text = text, Duration = 4 })
	end)
end

-- Handing the tool over fails silently in two ways, which is why "nothing happened" was the
-- symptom rather than an error: FindFirstChildOfClass("Backpack") returns nil if we ran while
-- dead or mid-respawn, and `Parent = nil` is perfectly legal -- the tool just goes nowhere. And
-- plenty of games switch the Backpack CoreGui off, so the tool lands correctly but no hotbar
-- ever renders to show it. Handle both, then equip so it's in your hand either way.
local function giveTool(t)
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, true)
	end)

	local backpack = player:FindFirstChildOfClass("Backpack") or player:WaitForChild("Backpack", 5)
	if backpack then
		t.Parent = backpack
	else
		-- no Backpack at all: parenting to the character equips it outright
		local char = player.Character
		if not char then
			notify("no Backpack and no character - respawn and retry")
			return false
		end
		t.Parent = char
	end

	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		pcall(function()
			hum:EquipTool(t)
		end)
	end
	return true
end

-- Swap this if it doesn't resolve in your game -- asset availability varies per experience,
-- and a dead id here should never stop you eating, hence the pcall down in chomp().
local BITE_SOUND = "rbxassetid://91209592691035"

-- UGC item to put on when you click. Named so we can spot it already being worn and not
-- stack a second copy on every bite.
local UGC_ID = 5461538290
local UGC_NAME = "SandwichUGC"

-- bottom of the stack first; each layer sits on top of the one before it
local LAYERS = {
	{ name = "Bread",   size = Vector3.new(2.0, 0.40, 2.0), colour = Color3.fromRGB(214, 168, 106) },
	{ name = "Lettuce", size = Vector3.new(1.9, 0.14, 1.9), colour = Color3.fromRGB(102, 190, 84) },
	{ name = "Tomato",  size = Vector3.new(1.7, 0.18, 1.7), colour = Color3.fromRGB(206, 62, 54) },
	{ name = "Cheese",  size = Vector3.new(1.9, 0.12, 1.9), colour = Color3.fromRGB(245, 197, 66) },
	{ name = "Ham",     size = Vector3.new(1.8, 0.20, 1.8), colour = Color3.fromRGB(232, 145, 158) },
	{ name = "Top",     size = Vector3.new(2.0, 0.50, 2.0), colour = Color3.fromRGB(214, 168, 106) },
}

local tool, layers

local function build()
	tool = Instance.new("Tool")
	tool.Name = "Sandwich"
	tool.ToolTip = "click to eat"
	tool.CanBeDropped = true
	-- held flat in the palm rather than swinging like a sword
	tool.GripPos = Vector3.new(0, -0.3, 0)

	-- The Handle IS the bottom slice, so the whole stack welds to something the Tool already
	-- anchors to your hand -- no separate invisible handle to keep in sync.
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = LAYERS[1].size
	handle.Color = LAYERS[1].colour
	handle.Material = Enum.Material.Sand -- closest thing Roblox has to a crust
	handle.TopSurface = Enum.SurfaceType.Smooth
	handle.BottomSurface = Enum.SurfaceType.Smooth
	handle.Parent = tool

	layers = {}
	local height = LAYERS[1].size.Y / 2 -- running offset from the handle's centre

	for i = 2, #LAYERS do
		local def = LAYERS[i]
		local part = Instance.new("Part")
		part.Name = def.name
		part.Size = def.size
		part.Color = def.colour
		part.Material = Enum.Material.SmoothPlastic
		part.CanCollide = false
		part.Massless = true -- otherwise a six-part stack drags your arm down
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.CFrame = handle.CFrame * CFrame.new(0, height + def.size.Y / 2, 0)
		part.Parent = tool

		local weld = Instance.new("WeldConstraint")
		weld.Part0 = handle
		weld.Part1 = part
		weld.Parent = part

		height = height + def.size.Y
		layers[#layers + 1] = part
	end

	giveTool(tool)
	return tool
end

-- Parented to SoundService, NOT to the layer being eaten. The old version put the Sound inside
-- the part and then destroyed that part on the very next line, which took the Sound down with it
-- before it made a noise. 2D is the right call here anyway -- it's your own mouth, it shouldn't
-- attenuate with distance.
local function chomp()
	pcall(function()
		local s = Instance.new("Sound")
		s.SoundId = BITE_SOUND
		s.Volume = 1
		s.Parent = SoundService
		s:Play()
		Debris:AddItem(s, 3)
	end)
end

-- Pull the accessory out of whatever shape the asset arrives in. GetObjects is the executor
-- path and hands back a list; InsertService:LoadAsset is the sanctioned one but is normally
-- server-only, so it's the fallback rather than the first try. Either can hand us the Accessory
-- directly or wrapped in a Model, hence the recursive search.
local function fetchAccessory()
	local objects
	local ok = pcall(function()
		objects = game:GetObjects("rbxassetid://" .. UGC_ID)
	end)
	if not ok or not objects or not objects[1] then
		objects = nil
		pcall(function()
			local model = game:GetService("InsertService"):LoadAsset(UGC_ID)
			objects = model and model:GetChildren()
		end)
	end
	if not objects then
		return nil
	end
	for _, inst in ipairs(objects) do
		if inst:IsA("Accessory") then
			return inst
		end
		local nested = inst:FindFirstChildWhichIsA("Accessory", true)
		if nested then
			return nested
		end
	end
	return nil
end

local warned = false

local function wearUGC()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not hum then
		return
	end
	if char:FindFirstChild(UGC_NAME) then
		return -- already wearing it; clicking again shouldn't pile them up
	end

	local acc = fetchAccessory()
	if not acc then
		if not warned then
			warned = true -- once, not once per bite
			notify("couldn't load UGC " .. UGC_ID)
		end
		return
	end

	acc.Name = UGC_NAME
	-- AddAccessory does the attachment matching and welding for us; if the asset has no
	-- matching attachment point it throws, so fall back to just parenting it
	if not pcall(function()
		hum:AddAccessory(acc)
	end) then
		acc.Parent = char
	end
end

local eaten = 0

local function bite()
	wearUGC()

	local top = table.remove(layers) -- topmost remaining layer
	if not top then
		return
	end

	chomp()
	top:Destroy()
	eaten = eaten + 1

	if #layers > 0 then
		return
	end

	-- nothing left but the slice in your hand
	chomp()
	task.wait(0.25)
	if tool then
		tool:Destroy()
		tool = nil
	end
	notify(("gone. %d bites."):format(eaten))
end

local function spawnSandwich()
	if tool then
		tool:Destroy()
	end
	eaten = 0
	warned = false -- a new life gets to hear about a failed load again
	build().Activated:Connect(bite)
end

spawnSandwich()
-- a fresh Backpack comes with every respawn, so hand yourself another one
player.CharacterAdded:Connect(function()
	task.wait(1)
	spawnSandwich()
end)
]=],
	-- from Tools/edibledildo.lua
	["edibledildo"] = [=[
--[[
	Edible Dildo
	Builds a segmented prop in your Backpack. Equip it and click for a sound and a
	puff of particles from the tip. Nothing gets consumed -- click as much as you like.

	Client-side only: it exists on your screen, nobody else sees it.
--]]

local Players = game:GetService("Players")
local Debris = game:GetService("Debris")
local StarterGui = game:GetService("StarterGui")
local SoundService = game:GetService("SoundService")

local player = Players.LocalPlayer

local function notify(text)
	pcall(function()
		StarterGui:SetCore("SendNotification", { Title = "Edible Dildo", Text = text, Duration = 4 })
	end)
end

-- Handing the tool over fails silently in two ways, which is why "nothing happened" was the
-- symptom rather than an error: FindFirstChildOfClass("Backpack") returns nil if we ran while
-- dead or mid-respawn, and `Parent = nil` is perfectly legal -- the tool just goes nowhere. And
-- plenty of games switch the Backpack CoreGui off, so the tool lands correctly but no hotbar
-- ever renders to show it. Handle both, then equip so it's in your hand either way.
local function giveTool(t)
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, true)
	end)

	local backpack = player:FindFirstChildOfClass("Backpack") or player:WaitForChild("Backpack", 5)
	if backpack then
		t.Parent = backpack
	else
		-- no Backpack at all: parenting to the character equips it outright
		local char = player.Character
		if not char then
			notify("no Backpack and no character - respawn and retry")
			return false
		end
		t.Parent = char
	end

	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		pcall(function()
			hum:EquipTool(t)
		end)
	end
	return true
end

-- Swap this if it doesn't resolve in your game -- asset availability varies per experience,
-- and a dead id here should never stop you eating, hence the pcall down in chomp().
local BITE_SOUND = "rbxassetid://73512886589340"

local COLOUR = Color3.fromRGB(236, 148, 176)

local SEG_HEIGHT = 0.62
local SEG_WIDTH = 0.85
local SEGMENTS = 5 -- shaft segments, counting the Handle as the first

local BALL_SIZE = 0.80
local BALL_SPREAD = 0.42 -- how far out from centre each one sits on X

-- rbxasset:// ships inside the client rather than being fetched from the catalog, so unlike the
-- bite sound this can't fail to resolve in a given game.
local PARTICLE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local PARTICLE_RATE = 5 -- steady trickle; set to 0 for bursts only
local PARTICLE_BURST = 24 -- extra puff on each click

local tool, emitter

-- Roblox's built-in Cylinder PartType lies along X, which is never what you want for a stack.
-- A CylinderMesh on a Block part gives a Y-axis cylinder instead, so everything stacks on Y.
local function cylinder(name, width, height)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = Vector3.new(width, height, width)
	p.Color = COLOUR
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	Instance.new("CylinderMesh").Parent = p
	return p
end

local function build()
	tool = Instance.new("Tool")
	tool.Name = "Edible Dildo"
	tool.ToolTip = "click to eat"
	tool.CanBeDropped = true
	tool.GripPos = Vector3.new(0, -0.2, 0)

	-- The Handle IS the bottom shaft segment, so the stack welds to something the Tool already
	-- anchors to your hand -- no separate invisible handle to keep in sync.
	local handle = cylinder("Handle", SEG_WIDTH, SEG_HEIGHT)
	handle.Parent = tool

	local height = SEG_HEIGHT / 2 -- running offset from the handle's centre

	local function weldTo(part)
		part.CanCollide = false
		part.Massless = true -- an eight-part stack otherwise drags your arm down
		part.Parent = tool

		local weld = Instance.new("WeldConstraint")
		weld.Part0 = handle
		weld.Part1 = part
		weld.Parent = part
	end

	-- goes on top of the running stack
	local function stack(part)
		part.CFrame = handle.CFrame * CFrame.new(0, height + part.Size.Y / 2, 0)
		weldTo(part)
		height = height + part.Size.Y
	end

	local function sphere(name, size)
		local s = Instance.new("Part")
		s.Name = name
		s.Shape = Enum.PartType.Ball
		s.Size = Vector3.new(size, size, size)
		s.Color = COLOUR
		s.Material = Enum.Material.SmoothPlastic
		return s
	end

	for i, side in ipairs({ -1, 1 }) do
		local b = sphere("Ball" .. i, BALL_SIZE)
		b.CFrame = handle.CFrame * CFrame.new(side * BALL_SPREAD, -SEG_HEIGHT / 2 + 0.05, 0)
		weldTo(b)
	end

	for i = 2, SEGMENTS do -- 1 is the Handle, already placed
		stack(cylinder("Seg" .. i, SEG_WIDTH, SEG_HEIGHT))
	end
	stack(sphere("Tip", SEG_WIDTH))

	-- The emitter rides its own invisible part parked just above the tip, rather than sitting on
	-- the tip itself -- keeps the emission point independent of the geometry.
	local nozzle = Instance.new("Part")
	nozzle.Name = "Nozzle"
	nozzle.Size = Vector3.new(0.2, 0.2, 0.2)
	nozzle.Transparency = 1
	nozzle.CanCollide = false
	nozzle.Massless = true
	nozzle.Parent = tool

	local nozzleWeld = Instance.new("Weld")
	nozzleWeld.Part0 = handle
	nozzleWeld.Part1 = nozzle
	nozzleWeld.C0 = CFrame.new(0, height + 0.15, 0) -- just above the tip
	nozzleWeld.Parent = handle

	emitter = Instance.new("ParticleEmitter")
	emitter.Texture = PARTICLE_TEXTURE
	emitter.Color = ColorSequence.new(Color3.new(1, 1, 1))
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.30),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(0.5, 1.0)
	emitter.Speed = NumberRange.new(5, 9)
	emitter.SpreadAngle = Vector2.new(14, 14)
	emitter.Acceleration = Vector3.new(0, -20, 0) -- arc over instead of going straight up forever
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Rate = PARTICLE_RATE
	emitter.Parent = nozzle

	giveTool(tool)
	return tool
end

-- Parented to SoundService, NOT to the segment being eaten. The old version put the Sound inside
-- the part and then destroyed that part on the very next line, which took the Sound down with it
-- before it made a noise. 2D is the right call here anyway -- it's your own mouth, it shouldn't
-- attenuate with distance.
local function chomp()
	pcall(function()
		local s = Instance.new("Sound")
		s.SoundId = BITE_SOUND
		s.Volume = 1
		s.Parent = SoundService
		s:Play()
		Debris:AddItem(s, 3)
	end)
end

-- Nothing is consumed: the tool stays whole and a click is just sound plus a puff, as many
-- times as you like.
local function onClick()
	if emitter then
		emitter:Emit(PARTICLE_BURST)
	end
	chomp()
end

local function spawnEdible()
	if tool then
		tool:Destroy()
	end
	build().Activated:Connect(onClick)
end

spawnEdible()
-- a fresh Backpack comes with every respawn, so hand yourself another one
player.CharacterAdded:Connect(function()
	task.wait(1)
	spawnEdible()
end)
]=],
	-- from Tools/whip.lua
	["whip"] = [=[
--[[
	Whip
	Builds a whip in your Backpack. The thong hangs off the FAR end of the grip and is
	simulated procedurally -- anchored parts driven by a rope solver, never touching the
	physics engine, so it can't push or drag your character. Click to crack it forward.

	Client-side only: it exists on your screen, nobody else sees it.
--]]

local Players = game:GetService("Players")
local Debris = game:GetService("Debris")
local StarterGui = game:GetService("StarterGui")
local SoundService = game:GetService("SoundService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local mouse = player:GetMouse()

local function notify(text)
	pcall(function()
		StarterGui:SetCore("SendNotification", { Title = "Whip", Text = text, Duration = 4 })
	end)
end

-- Handing the tool over fails silently in two ways: FindFirstChildOfClass("Backpack") returns nil
-- if we ran while dead or mid-respawn, and `Parent = nil` is perfectly legal -- the tool just goes
-- nowhere with no error. And plenty of games switch the Backpack CoreGui off, so the tool lands
-- correctly but no hotbar ever renders to show it. Handle both, then equip either way.
local function giveTool(t)
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, true)
	end)

	local backpack = player:FindFirstChildOfClass("Backpack") or player:WaitForChild("Backpack", 5)
	if backpack then
		t.Parent = backpack
	else
		local char = player.Character
		if not char then
			notify("no Backpack and no character - respawn and retry")
			return false
		end
		t.Parent = char
	end

	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		pcall(function()
			hum:EquipTool(t)
		end)
	end
	return true
end

-- Swap this if it doesn't resolve in your game -- asset availability varies per experience.
local CRACK_SOUND = "rbxassetid://5801257793"

local GRIP_LEN = 1.10
local GRIP_WIDTH = 0.26
local GRIP_COLOUR = Color3.fromRGB(64, 42, 30)

local LINKS = 16
local LINK_LEN = 0.34
local LINK_HEAD_W = 0.17 -- width at the grip end
local LINK_TAIL_W = 0.055 -- width at the tip; tapers between the two
local LINK_COLOUR = Color3.fromRGB(38, 26, 20)

-- Rope solver. GRAVITY is in studs/s^2 and deliberately heavier than the world's, or the thong
-- floats. DAMPING bleeds off velocity each frame; ITERATIONS is how hard we enforce the segment
-- length -- more passes means a stiffer, less stretchy rope.
local GRAVITY = Vector3.new(0, -85, 0)
local DAMPING = 0.90
local ITERATIONS = 8
local MAX_DT = 1 / 30 -- clamp, so an alt-tab stall doesn't fling the rope to infinity
local CRACK_STRENGTH = 26

local tool, links, points, prev, stepConn

local function crackSound()
	pcall(function()
		local s = Instance.new("Sound")
		s.SoundId = CRACK_SOUND
		s.Volume = 1
		-- SoundService, not a whip part: the parts move fast and a 3D sound on one would doppler
		-- and pan oddly. This is a sound you're making, so play it flat.
		s.Parent = SoundService
		s:Play()
		Debris:AddItem(s, 4)
	end)
end

-- Where the thong leaves the grip: the far end, pointing away from your hand. GripPos puts the
-- hand below the handle's centre, so +Y is the end away from you -- this is the "rope is on the
-- bottom" fix.
local function tipOfGrip(handle)
	return handle.CFrame * CFrame.new(0, GRIP_LEN / 2, 0)
end

local function build()
	tool = Instance.new("Tool")
	tool.Name = "Whip"
	tool.ToolTip = "click to crack"
	tool.CanBeDropped = true
	tool.GripPos = Vector3.new(0, -0.35, 0)

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(GRIP_WIDTH, GRIP_LEN, GRIP_WIDTH)
	handle.Color = GRIP_COLOUR
	handle.Material = Enum.Material.Wood
	handle.TopSurface = Enum.SurfaceType.Smooth
	handle.BottomSurface = Enum.SurfaceType.Smooth
	Instance.new("CylinderMesh").Parent = handle
	handle.Parent = tool

	-- One more point than link: each link spans points[i] -> points[i+1].
	links, points, prev = {}, {}, {}
	local start = tipOfGrip(handle).Position
	for i = 1, LINKS + 1 do
		points[i] = start + Vector3.new(0, -(i - 1) * LINK_LEN, 0)
		prev[i] = points[i]
	end

	for i = 1, LINKS do
		local t = (i - 1) / math.max(LINKS - 1, 1)
		local width = LINK_HEAD_W + (LINK_TAIL_W - LINK_HEAD_W) * t -- linear taper to the tip

		local seg = Instance.new("Part")
		seg.Name = "Link" .. i
		seg.Size = Vector3.new(width, LINK_LEN, width)
		seg.Color = LINK_COLOUR
		seg.Material = Enum.Material.SmoothPlastic
		-- Anchored and non-colliding: this is the whole reason it can't drag you. The parts are
		-- scenery we position by hand each frame, not bodies the solver can push your character with.
		seg.Anchored = true
		seg.CanCollide = false
		seg.CanQuery = false
		seg.CanTouch = false
		seg.TopSurface = Enum.SurfaceType.Smooth
		seg.BottomSurface = Enum.SurfaceType.Smooth
		Instance.new("CylinderMesh").Parent = seg
		seg.Parent = tool
		links[i] = seg
	end

	-- a streak off the last link so a crack reads as motion rather than a twitching stick
	local tip = links[#links]
	if tip then
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(0, LINK_LEN / 2, 0)
		a0.Parent = tip
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(0, -LINK_LEN / 2, 0)
		a1.Parent = tip

		local trail = Instance.new("Trail")
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.Lifetime = 0.28
		trail.MinLength = 0.1
		trail.LightEmission = 0.2
		trail.Color = ColorSequence.new(Color3.fromRGB(210, 200, 190))
		trail.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(1, 1),
		})
		trail.Parent = tip
	end

	giveTool(tool)
	return tool, handle
end

-- Verlet rope: integrate each point, then relax the segment lengths a few times. Point 1 is
-- pinned to the grip, so the whole chain trails from there.
local function simulate(handle, dt)
	local anchor = tipOfGrip(handle).Position

	for i = 2, #points do
		local p = points[i]
		local velocity = (p - prev[i]) * DAMPING
		prev[i] = p
		points[i] = p + velocity + GRAVITY * dt * dt
	end

	for _ = 1, ITERATIONS do
		points[1] = anchor
		for i = 2, #points do
			local delta = points[i] - points[i - 1]
			local dist = delta.Magnitude
			if dist > 1e-4 then
				points[i] = points[i - 1] + delta * (LINK_LEN / dist)
			end
		end
	end

	for i = 1, #links do
		local a, b = points[i], points[i + 1]
		local span = b - a
		if span.Magnitude > 1e-4 then
			-- lookAt aims -Z at the target; rotating -90 on X swings the part's +Y onto that
			-- axis, which is the direction a CylinderMesh actually runs along
			links[i].CFrame = CFrame.lookAt(a + span * 0.5, b) * CFrame.Angles(-math.pi / 2, 0, 0)
		end
	end
end

-- Aim from the grip toward whatever the cursor is over. Mouse.Hit already resolves the click into
-- a world point -- and it lands 1000 studs down the ray when you click empty sky, so there's
-- always a direction. Measuring from the grip rather than using the camera's LookVector is what
-- makes it lash where you point instead of always flicking up along the view axis.
local function aimFrom(origin)
	local hit = mouse.Hit
	if hit then
		local delta = hit.Position - origin
		if delta.Magnitude > 1e-4 then
			return delta.Unit
		end
	end
	local cam = workspace.CurrentCamera
	return cam and cam.CFrame.LookVector or Vector3.new(0, 0, -1)
end

local function crack()
	crackSound()
	if not points then
		return
	end
	local dir = aimFrom(points[1])

	-- Verlet has no velocity variable -- speed IS (current - previous). Dragging `prev` backwards
	-- is how you inject a shove. Weighted toward the tip so it uncoils instead of swinging rigid.
	for i = 2, #points do
		prev[i] = prev[i] - dir * CRACK_STRENGTH * (i / #points)
	end
end

local function stop()
	if stepConn then
		stepConn:Disconnect()
		stepConn = nil
	end
end

local function spawnWhip()
	stop()
	if tool then
		tool:Destroy()
	end

	local t, handle = build()

	t.Equipped:Connect(function()
		stop()
		-- reset the rope onto the grip, or it snaps in from wherever it was left
		local start = tipOfGrip(handle).Position
		for i = 1, #points do
			points[i] = start + Vector3.new(0, -(i - 1) * LINK_LEN, 0)
			prev[i] = points[i]
		end
		stepConn = RunService.RenderStepped:Connect(function(dt)
			if handle.Parent then
				simulate(handle, math.min(dt, MAX_DT))
			end
		end)
	end)

	t.Unequipped:Connect(stop) -- no reason to solve a rope nobody can see
	t.Activated:Connect(crack)
end

spawnWhip()
-- a fresh Backpack comes with every respawn, so hand yourself another one
player.CharacterAdded:Connect(function()
	task.wait(1)
	spawnWhip()
end)
]=],
	-- from Tools/dildo.lua
	["dildo"] = [=[
--[[
	Dildo
	Same geometry as the Edible, but mounted under the character pointing up instead of
	held in your hand. Equip to attach it, unequip to take it off, click for sound + particles.

	Client-side only: it exists on your screen, nobody else sees it.
--]]

local Players = game:GetService("Players")
local Debris = game:GetService("Debris")
local StarterGui = game:GetService("StarterGui")
local SoundService = game:GetService("SoundService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer

local function notify(text)
	pcall(function()
		StarterGui:SetCore("SendNotification", { Title = "Dildo", Text = text, Duration = 4 })
	end)
end

-- Handing the tool over fails silently in two ways: FindFirstChildOfClass("Backpack") returns nil
-- if we ran while dead or mid-respawn, and `Parent = nil` is perfectly legal -- the tool just goes
-- nowhere with no error. And plenty of games switch the Backpack CoreGui off, so the tool lands
-- correctly but no hotbar ever renders to show it. Handle both, then equip either way.
local function giveTool(t)
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, true)
	end)

	local backpack = player:FindFirstChildOfClass("Backpack") or player:WaitForChild("Backpack", 5)
	if backpack then
		t.Parent = backpack
	else
		local char = player.Character
		if not char then
			notify("no Backpack and no character - respawn and retry")
			return false
		end
		t.Parent = char
	end

	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		pcall(function()
			hum:EquipTool(t)
		end)
	end
	return true
end

-- Swap this if it doesn't resolve in your game -- asset availability varies per experience.
local CLICK_SOUND = "rbxassetid://73512886589340"

local COLOUR = Color3.fromRGB(236, 148, 176)

-- One dial for overall size; every dimension below is derived from it.
local SCALE = 0.55

local SEG_HEIGHT = 0.62 * SCALE
local SEG_WIDTH = 0.85 * SCALE
local SEGMENTS = 5 -- shaft segments, counting the base as the first

local BALL_SIZE = 0.80 * SCALE
local BALL_SPREAD = 0.42 * SCALE -- how far out from centre each one sits on X

-- How far below the root it rides. The stack builds along +Y, so it already points up.
local MOUNT_DROP = 2.2

-- rbxasset:// ships inside the client rather than being fetched from the catalog, so unlike the
-- click sound this can't fail to resolve in a given game.
local PARTICLE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local PARTICLE_RATE = 5 -- steady trickle; set to 0 for bursts only
local PARTICLE_BURST = 24 -- extra puff on each click

local tool, rig, emitter, follow

-- Roblox's built-in Cylinder PartType lies along X, which is never what you want for a stack.
-- A CylinderMesh on a Block part gives a Y-axis cylinder instead, so everything stacks on Y.
local function cylinder(name, width, height)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = Vector3.new(width, height, width)
	p.Color = COLOUR
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	Instance.new("CylinderMesh").Parent = p
	return p
end

local function sphere(name, size)
	local s = Instance.new("Part")
	s.Name = name
	s.Shape = Enum.PartType.Ball
	s.Size = Vector3.new(size, size, size)
	s.Color = COLOUR
	s.Material = Enum.Material.SmoothPlastic
	return s
end

local function detach()
	if follow then
		follow:Disconnect()
		follow = nil
	end
	if rig then
		rig:Destroy()
		rig = nil
	end
	emitter = nil
end

local function attach()
	detach() -- never stack two of them

	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then
		notify("no HumanoidRootPart to mount to")
		return
	end

	rig = Instance.new("Model")
	rig.Name = "MountedRig"
	rig.Parent = char

	-- The base is an ordinary part driven by us, not a Tool Handle, which is the whole difference
	-- from the Edible: nothing here ever touches your hand. Anchored rather than welded to the
	-- root, because a weld would copy the root's motion exactly -- including vertical -- and we
	-- want to control the height ourselves. Everything else WeldConstraints to the base, so
	-- moving the base moves the whole assembly.
	local base = cylinder("Base", SEG_WIDTH, SEG_HEIGHT)
	base.CanCollide = false
	base.Anchored = true
	base.CFrame = CFrame.new(root.Position.X, root.Position.Y - MOUNT_DROP, root.Position.Z)
	base.Parent = rig

	local height = SEG_HEIGHT / 2 -- running offset from the base's centre

	local function weldTo(part)
		part.CanCollide = false
		part.Massless = true
		part.Parent = rig

		local weld = Instance.new("WeldConstraint")
		weld.Part0 = base
		weld.Part1 = part
		weld.Parent = part
	end

	local function stack(part)
		part.CFrame = base.CFrame * CFrame.new(0, height + part.Size.Y / 2, 0)
		weldTo(part)
		height = height + part.Size.Y
	end

	for i, side in ipairs({ -1, 1 }) do
		local b = sphere("Ball" .. i, BALL_SIZE)
		b.CFrame = base.CFrame * CFrame.new(side * BALL_SPREAD, -SEG_HEIGHT / 2 + 0.05, 0)
		weldTo(b)
	end

	for i = 2, SEGMENTS do -- 1 is the base, already placed
		stack(cylinder("Seg" .. i, SEG_WIDTH, SEG_HEIGHT))
	end
	stack(sphere("Tip", SEG_WIDTH))

	-- The emitter rides its own invisible part parked just above the tip, rather than sitting on
	-- the tip itself -- keeps the emission point independent of the geometry.
	local nozzle = Instance.new("Part")
	nozzle.Name = "Nozzle"
	nozzle.Size = Vector3.new(0.2, 0.2, 0.2)
	nozzle.Transparency = 1
	nozzle.CanCollide = false
	nozzle.Massless = true
	nozzle.CFrame = base.CFrame * CFrame.new(0, height + 0.15, 0)
	nozzle.Parent = rig

	local nozzleWeld = Instance.new("WeldConstraint")
	nozzleWeld.Part0 = base
	nozzleWeld.Part1 = nozzle
	nozzleWeld.Parent = nozzle

	emitter = Instance.new("ParticleEmitter")
	emitter.Texture = PARTICLE_TEXTURE
	emitter.Color = ColorSequence.new(Color3.new(1, 1, 1))
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.30),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(0.5, 1.0)
	emitter.Speed = NumberRange.new(5, 9)
	emitter.SpreadAngle = Vector2.new(14, 14)
	emitter.Acceleration = Vector3.new(0, -20, 0) -- arc over instead of going straight up forever
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Rate = PARTICLE_RATE
	emitter.Parent = nozzle

	-- X/Z track you every frame and it turns with you, but the height is only re-baselined while
	-- you're actually standing on something. So walking (including up stairs and slopes) carries
	-- it along, and jumping leaves it at the height it was -- it doesn't ride up with you.
	local lockedY = base.Position.Y

	follow = RunService.RenderStepped:Connect(function()
		local ch = player.Character
		local r = ch and ch:FindFirstChild("HumanoidRootPart")
		if not r or not base.Parent then
			return
		end
		local hum = ch:FindFirstChildOfClass("Humanoid")
		if hum and hum.FloorMaterial ~= Enum.Material.Air then
			lockedY = r.Position.Y - MOUNT_DROP
		end
		local _, yaw = r.CFrame:ToEulerAnglesYXZ() -- yaw only; no pitch/roll from the root
		base.CFrame = CFrame.new(r.Position.X, lockedY, r.Position.Z) * CFrame.Angles(0, yaw, 0)
	end)
end

local function clickSound()
	pcall(function()
		local s = Instance.new("Sound")
		s.SoundId = CLICK_SOUND
		s.Volume = 1
		s.Parent = SoundService
		s:Play()
		Debris:AddItem(s, 3)
	end)
end

local function onClick()
	if emitter then
		emitter:Emit(PARTICLE_BURST)
	end
	clickSound()
end

local function build()
	tool = Instance.new("Tool")
	tool.Name = "Dildo"
	tool.ToolTip = "equip to strap on, click it"
	tool.CanBeDropped = true
	-- No Handle at all: the rig lives on the character, so there is nothing to put in your hand.
	-- Activated still fires on click with this off, which is the only bit of Tool we actually want.
	tool.RequiresHandle = false

	tool.Equipped:Connect(attach)
	tool.Unequipped:Connect(detach)
	tool.Activated:Connect(onClick)

	giveTool(tool)
	return tool
end

local function spawnDildo()
	detach()
	if tool then
		tool:Destroy()
	end
	build()
end

spawnDildo()
-- a fresh Backpack comes with every respawn, so hand yourself another one
player.CharacterAdded:Connect(function()
	task.wait(1)
	spawnDildo()
end)
]=],
	-- from Tools/feverdreamstick.lua
	["feverdreamstick"] = [=[
--[[
	Edible Dildo
	Builds a segmented prop in your Backpack. Equip it and click for a sound and a
	puff of particles from the tip. Nothing gets consumed -- click as much as you like.

	Client-side only: it exists on your screen, nobody else sees it.
--]]

local Players = game:GetService("Players")
local Debris = game:GetService("Debris")
local StarterGui = game:GetService("StarterGui")
local SoundService = game:GetService("SoundService")

local player = Players.LocalPlayer

local function notify(text)
	pcall(function()
		StarterGui:SetCore("SendNotification", { Title = "feverdreamstick.exe", Text = text, Duration = 4 })
	end)
end

-- Handing the tool over fails silently in two ways, which is why "nothing happened" was the
-- symptom rather than an error: FindFirstChildOfClass("Backpack") returns nil if we ran while
-- dead or mid-respawn, and `Parent = nil` is perfectly legal -- the tool just goes nowhere. And
-- plenty of games switch the Backpack CoreGui off, so the tool lands correctly but no hotbar
-- ever renders to show it. Handle both, then equip so it's in your hand either way.
local function giveTool(t)
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, true)
	end)

	local backpack = player:FindFirstChildOfClass("Backpack") or player:WaitForChild("Backpack", 5)
	if backpack then
		t.Parent = backpack
	else
		-- no Backpack at all: parenting to the character equips it outright
		local char = player.Character
		if not char then
			notify("no Backpack and no character - respawn and retry")
			return false
		end
		t.Parent = char
	end

	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		pcall(function()
			hum:EquipTool(t)
		end)
	end
	return true
end

-- Swap this if it doesn't resolve in your game -- asset availability varies per experience,
-- and a dead id here should never stop you eating, hence the pcall down in chomp().
local BITE_SOUND = "rbxassetid://73512886589340"

local COLOUR = Color3.fromRGB(236, 148, 176)

local SEG_HEIGHT = 10000000000000
local SEG_WIDTH = 0.01
local SEGMENTS = 5 -- shaft segments, counting the Handle as the first

local BALL_SIZE = 0.80
local BALL_SPREAD = 0.42 -- how far out from centre each one sits on X

-- rbxasset:// ships inside the client rather than being fetched from the catalog, so unlike the
-- bite sound this can't fail to resolve in a given game.
local PARTICLE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local PARTICLE_RATE = 5 -- steady trickle; set to 0 for bursts only
local PARTICLE_BURST = 24 -- extra puff on each click

local tool, emitter

-- Roblox's built-in Cylinder PartType lies along X, which is never what you want for a stack.
-- A CylinderMesh on a Block part gives a Y-axis cylinder instead, so everything stacks on Y.
local function cylinder(name, width, height)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = Vector3.new(width, height, width)
	p.Color = COLOUR
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	Instance.new("CylinderMesh").Parent = p
	return p
end

local function build()
	tool = Instance.new("Tool")
	tool.Name = "Edible Dildo"
	tool.ToolTip = "click to eat"
	tool.CanBeDropped = true
	tool.GripPos = Vector3.new(0, -0.2, 0)

	-- The Handle IS the bottom shaft segment, so the stack welds to something the Tool already
	-- anchors to your hand -- no separate invisible handle to keep in sync.
	local handle = cylinder("Handle", SEG_WIDTH, SEG_HEIGHT)
	handle.Parent = tool

	local height = SEG_HEIGHT / 2 -- running offset from the handle's centre

	local function weldTo(part)
		part.CanCollide = false
		part.Massless = true -- an eight-part stack otherwise drags your arm down
		part.Parent = tool

		local weld = Instance.new("WeldConstraint")
		weld.Part0 = handle
		weld.Part1 = part
		weld.Parent = part
	end

	-- goes on top of the running stack
	local function stack(part)
		part.CFrame = handle.CFrame * CFrame.new(0, height + part.Size.Y / 2, 0)
		weldTo(part)
		height = height + part.Size.Y
	end

	local function sphere(name, size)
		local s = Instance.new("Part")
		s.Name = name
		s.Shape = Enum.PartType.Ball
		s.Size = Vector3.new(size, size, size)
		s.Color = COLOUR
		s.Material = Enum.Material.SmoothPlastic
		return s
	end

	for i, side in ipairs({ -1, 1 }) do
		local b = sphere("Ball" .. i, BALL_SIZE)
		b.CFrame = handle.CFrame * CFrame.new(side * BALL_SPREAD, -SEG_HEIGHT / 2 + 0.05, 0)
		weldTo(b)
	end

	for i = 2, SEGMENTS do -- 1 is the Handle, already placed
		stack(cylinder("Seg" .. i, SEG_WIDTH, SEG_HEIGHT))
	end
	stack(sphere("Tip", SEG_WIDTH))

	-- The emitter rides its own invisible part parked just above the tip, rather than sitting on
	-- the tip itself -- keeps the emission point independent of the geometry.
	local nozzle = Instance.new("Part")
	nozzle.Name = "Nozzle"
	nozzle.Size = Vector3.new(0.2, 0.2, 0.2)
	nozzle.Transparency = 1
	nozzle.CanCollide = false
	nozzle.Massless = true
	nozzle.Parent = tool

	local nozzleWeld = Instance.new("Weld")
	nozzleWeld.Part0 = handle
	nozzleWeld.Part1 = nozzle
	nozzleWeld.C0 = CFrame.new(0, height + 0.15, 0) -- just above the tip
	nozzleWeld.Parent = handle

	emitter = Instance.new("ParticleEmitter")
	emitter.Texture = PARTICLE_TEXTURE
	emitter.Color = ColorSequence.new(Color3.new(1, 1, 1))
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.30),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(0.5, 1.0)
	emitter.Speed = NumberRange.new(5, 9)
	emitter.SpreadAngle = Vector2.new(14, 14)
	emitter.Acceleration = Vector3.new(0, -20, 0) -- arc over instead of going straight up forever
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Rate = PARTICLE_RATE
	emitter.Parent = nozzle

	giveTool(tool)
	return tool
end

-- Parented to SoundService, NOT to the segment being eaten. The old version put the Sound inside
-- the part and then destroyed that part on the very next line, which took the Sound down with it
-- before it made a noise. 2D is the right call here anyway -- it's your own mouth, it shouldn't
-- attenuate with distance.
local function chomp()
	pcall(function()
		local s = Instance.new("Sound")
		s.SoundId = BITE_SOUND
		s.Volume = 1
		s.Parent = SoundService
		s:Play()
		Debris:AddItem(s, 3)
	end)
end

-- Nothing is consumed: the tool stays whole and a click is just sound plus a puff, as many
-- times as you like.
local function onClick()
	if emitter then
		emitter:Emit(PARTICLE_BURST)
	end
	chomp()
end

local function spawnEdible()
	if tool then
		tool:Destroy()
	end
	build().Activated:Connect(onClick)
end

spawnEdible()
-- a fresh Backpack comes with every respawn, so hand yourself another one
player.CharacterAdded:Connect(function()
	task.wait(1)
	spawnEdible()
end)
]=],
	-- from Games/dogs.lua (Dogs game tab / `dogs` command)
	["dogs"] = [=[
--[[
	Dogs
	Inf Stamina: finds the game's stamina wherever it lives (attributes / Value objects on
	the player, character or humanoid, plus local-script state tables via getgc) and holds
	it at its own max. Only the stamina AMOUNT is touched -- never sprint speed, drain/regen
	rates, costs or multipliers -- and it is never pushed past the game's own cap.

	Scan: prints leaderstats, attributes and remotes to the console (F9). Read-only.

	WARNING: games with anti-cheat can flag ANY client-side value changes, this included.
	Money editing was removed after it got an account banned.
--]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")

local player = Players.LocalPlayer

local STAMINA_PAT = { "stamina", "energy", "endurance" }
-- names that contain a stamina word but are a speed/rate/cost/etc, not the amount itself
local EXCLUDE_PAT = {
	"max", "speed", "mult", "rate", "drain", "regen", "recover", "cost", "boost", "gain",
	"delay", "cool", "time", "use", "consum", "walk", "run", "jump", "per", "decay", "loss",
}

local function notify(text)
	pcall(function()
		StarterGui:SetCore("SendNotification", { Title = "Dogs", Text = text, Duration = 4 })
	end)
end

local function hasAny(name, pats)
	for _, p in ipairs(pats) do
		if string.find(name, p, 1, true) then
			return true
		end
	end
	return false
end

local function isStamina(name)
	name = string.lower(name)
	return hasAny(name, STAMINA_PAT) and not hasAny(name, EXCLUDE_PAT)
end

-- Cap = the game's own Max value if it has one, otherwise the highest value we've seen it
-- hold (i.e. its full bar). No made-up default, so nothing ever goes above normal.
local seenMax = setmetatable({}, { __mode = "k" })

local function capFor(owner, name, current, getter)
	for _, k in ipairs({ "Max" .. name, "max" .. name, name .. "Max", "Max" }) do
		local v = getter(k)
		if type(v) == "number" and v > 0 then
			return v
		end
	end
	local byOwner = seenMax[owner]
	if not byOwner then
		byOwner = {}
		seenMax[owner] = byOwner
	end
	if not byOwner[name] or current > byOwner[name] then
		byOwner[name] = current
	end
	return byOwner[name]
end

-- ---------------------------------------------------------------- stamina
local staminaOn = false
local gcTables = {} -- local-script tables holding a stamina number

local function pinInstance(inst)
	if not inst then
		return
	end
	for name, v in pairs(inst:GetAttributes()) do
		if type(v) == "number" and isStamina(name) then
			local cap = capFor(inst, name, v, function(k)
				return inst:GetAttribute(k)
			end)
			if v < cap then
				inst:SetAttribute(name, cap)
			end
		end
	end
	for _, d in ipairs(inst:GetDescendants()) do
		if (d:IsA("NumberValue") or d:IsA("IntValue")) and isStamina(d.Name) then
			-- look for Max<Name> / <Name>Max beside it, or a "Max" child under it
			local cap = capFor(d, d.Name, d.Value, function(k)
				local m = (k == "Max" and d:FindFirstChild("Max")) or (d.Parent and d.Parent:FindFirstChild(k))
				return m and m:IsA("ValueBase") and m.Value or nil
			end)
			if d.Value < cap then
				d.Value = cap
			end
		end
	end
end

local function rescanGc()
	table.clear(gcTables)
	if type(getgc) ~= "function" then
		return
	end
	for _, t in ipairs(getgc(true)) do
		if type(t) == "table" then
			for k, v in pairs(t) do
				if type(k) == "string" and type(v) == "number" and isStamina(k) then
					table.insert(gcTables, { t = t, k = k })
				end
			end
		end
	end
end

local function pinGc()
	for _, e in ipairs(gcTables) do
		local t, k = e.t, e.k
		local v = rawget(t, k)
		if type(v) == "number" then
			local cap = capFor(t, k, v, function(key)
				return rawget(t, key)
			end)
			if v < cap then
				t[k] = cap
			end
		end
	end
end

local lastGc = 0
RunService.Heartbeat:Connect(function()
	if not staminaOn then
		return
	end
	pcall(pinInstance, player)
	pcall(pinInstance, player.Character)
	pcall(pinGc)
	if os.clock() - lastGc > 5 then -- stamina scripts re-create state on respawn
		lastGc = os.clock()
		pcall(rescanGc)
	end
end)

-- ---------------------------------------------------------------- scan (read-only)
local function scan()
	print("========== [Dogs] scan ==========")
	print("PlaceId", game.PlaceId)
	local ls = player:FindFirstChild("leaderstats")
	if ls then
		for _, d in ipairs(ls:GetChildren()) do
			print("[leaderstats]", d.ClassName, d.Name, d:IsA("ValueBase") and d.Value or "")
		end
	end
	for _, root in ipairs({ player, player.Character }) do
		if root then
			for name, v in pairs(root:GetAttributes()) do
				print("[attr]", root.Name, name, v)
			end
		end
	end
	for _, d in ipairs(game:GetDescendants()) do
		local ok, isRemote = pcall(function()
			return d:IsA("RemoteEvent") or d:IsA("RemoteFunction") or d:IsA("UnreliableRemoteEvent")
		end)
		if ok and isRemote then
			print("[remote]", d.ClassName, d:GetFullName())
		end
	end
	print("[gc stamina keys]", #gcTables)
	for _, e in ipairs(gcTables) do
		print("  ", e.k, rawget(e.t, e.k))
	end
	print("=================================")
	notify("Scan printed to console (F9)")
end

-- ---------------------------------------------------------------- ui
local gui = Instance.new("ScreenGui")
gui.Name = "DogsHub"
gui.ResetOnSpawn = false
pcall(function()
	gui.Parent = (gethui and gethui()) or game:GetService("CoreGui")
end)
if not gui.Parent then
	gui.Parent = player:WaitForChild("PlayerGui")
end

local frame = Instance.new("Frame")
frame.Size = UDim2.fromOffset(180, 92)
frame.Position = UDim2.new(0, 20, 0.5, -46)
frame.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
frame.Active = true
frame.Draggable = true
frame.Parent = gui
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)

local layout = Instance.new("UIListLayout", frame)
layout.Padding = UDim.new(0, 6)
layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
local pad = Instance.new("UIPadding", frame)
pad.PaddingTop = UDim.new(0, 8)

local function button(text, onClick)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(1, -16, 0, 32)
	b.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Font = Enum.Font.GothamBold
	b.TextSize = 14
	b.Text = text
	b.Parent = frame
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
	b.MouseButton1Click:Connect(function()
		onClick(b)
	end)
	return b
end

button("Inf Stamina: OFF", function(b)
	staminaOn = not staminaOn
	if staminaOn then
		pcall(rescanGc)
	end
	b.Text = "Inf Stamina: " .. (staminaOn and "ON" or "OFF")
end)

button("Scan (F9)", scan)

notify("Loaded")
]=],
	-- from Games/car-obby.lua (Car obby! game tab / `car-obby` command)
	["car-obby"] = [=[
-- Car Obby Utility Script
-- Authorized testing tool for bug/exploit finding

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local LocalPlayer = Players.LocalPlayer

-- ============================================================
-- GUI SETUP
-- ============================================================
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "CarObbyUtil"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local MainFrame = Instance.new("Frame")
MainFrame.Name = "Main"
MainFrame.Size = UDim2.new(0, 280, 0, 520)
MainFrame.Position = UDim2.new(0.5, -140, 0.5, -180)
MainFrame.BackgroundColor3 = Color3.fromRGB(25, 25, 35)
MainFrame.BorderSizePixel = 0
MainFrame.Active = true
MainFrame.Draggable = true
MainFrame.Parent = ScreenGui

local UICorner = Instance.new("UICorner")
UICorner.CornerRadius = UDim.new(0, 8)
UICorner.Parent = MainFrame

local TitleBar = Instance.new("Frame")
TitleBar.Size = UDim2.new(1, 0, 0, 36)
TitleBar.BackgroundColor3 = Color3.fromRGB(35, 35, 50)
TitleBar.BorderSizePixel = 0
TitleBar.Parent = MainFrame

local TitleCorner = Instance.new("UICorner")
TitleCorner.CornerRadius = UDim.new(0, 8)
TitleCorner.Parent = TitleBar

local TitleLabel = Instance.new("TextLabel")
TitleLabel.Size = UDim2.new(1, -40, 1, 0)
TitleLabel.Position = UDim2.new(0, 10, 0, 0)
TitleLabel.BackgroundTransparency = 1
TitleLabel.Text = "Car Obby Utility"
TitleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
TitleLabel.TextSize = 16
TitleLabel.Font = Enum.Font.GothamBold
TitleLabel.TextXAlignment = Enum.TextXAlignment.Left
TitleLabel.Parent = TitleBar

local ToggleHint = Instance.new("TextLabel")
ToggleHint.Size = UDim2.new(1, 0, 0, 18)
ToggleHint.Position = UDim2.new(0, 0, 1, -20)
ToggleHint.BackgroundTransparency = 1
ToggleHint.Text = "Press Right Alt to toggle GUI"
ToggleHint.TextColor3 = Color3.fromRGB(120, 120, 140)
ToggleHint.TextSize = 11
ToggleHint.Font = Enum.Font.Gotham
ToggleHint.Parent = MainFrame

local StatusLabel = Instance.new("TextLabel")
StatusLabel.Size = UDim2.new(1, -20, 0, 16)
StatusLabel.Position = UDim2.new(0, 10, 1, -38)
StatusLabel.BackgroundTransparency = 1
StatusLabel.Text = ""
StatusLabel.TextColor3 = Color3.fromRGB(150, 150, 170)
StatusLabel.TextSize = 11
StatusLabel.Font = Enum.Font.Gotham
StatusLabel.TextXAlignment = Enum.TextXAlignment.Left
StatusLabel.Parent = MainFrame

local buttonY = 44
local function makeButton(name, parent)
    local btn = Instance.new("TextButton")
    btn.Name = name
    btn.Size = UDim2.new(1, -20, 0, 32)
    btn.Position = UDim2.new(0, 10, 0, buttonY)
    btn.BackgroundColor3 = Color3.fromRGB(45, 45, 65)
    btn.BorderSizePixel = 0
    btn.Text = name
    btn.TextColor3 = Color3.fromRGB(200, 200, 210)
    btn.TextSize = 14
    btn.Font = Enum.Font.GothamSemibold
    btn.Parent = parent

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 6)
    corner.Parent = btn

    buttonY = buttonY + 38
    return btn
end

local SpeedBtn = makeButton("Speed: OFF [16]", MainFrame)
local SpeedUpBtn = makeButton("Speed + / -  (Q / E)", MainFrame)
local ESPBtn = makeButton("Player ESP: OFF", MainFrame)
local TPLobbyBtn = makeButton("TP to Lobby", MainFrame)
local NoclipBtn = makeButton("Noclip: OFF", MainFrame)
local ExpandCPBtn = makeButton("Expand Checkpoints", MainFrame)
local AutoDriveBtn = makeButton("Auto Drive: OFF", MainFrame)
local NoclipDriveBtn = makeButton("Noclip Drive: OFF", MainFrame)
local AutoPumpkinBtn = makeButton("Auto Pumpkins: OFF", MainFrame)
local AutoLobbyBtn = makeButton("Auto Lobby: OFF", MainFrame)
local UnloadBtn = makeButton("Unload Script", MainFrame)

-- ============================================================
-- SPEED HACK
-- ============================================================
local speedEnabled = false
local speedValue = 32
local speedStep = 8

local function updateSpeedBtn()
    SpeedBtn.Text = (speedEnabled and "Speed: ON [" or "Speed: OFF [") .. speedValue .. "]"
    SpeedBtn.BackgroundColor3 = speedEnabled and Color3.fromRGB(40, 120, 60) or Color3.fromRGB(45, 45, 65)
end

local function applySpeed()
    local char = LocalPlayer.Character
    if not char then return end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if hum then
        hum.WalkSpeed = speedEnabled and speedValue or 16
    end

    local targetSpeed = speedEnabled and speedValue * (110 / 16) or 110

    pcall(function()
        local physBody = nil
        local ignore = Workspace:FindFirstChild("Ignore")
        if ignore then
            physBody = ignore:FindFirstChild(LocalPlayer.Name)
        end
        if not physBody then return end

        local bindName = physBody.Name .. "Scooter"
        if getgc then
            for _, obj in ipairs(getgc(true)) do
                if type(obj) == "function" then
                    local ok, info = pcall(function()
                        if debug.getinfo and debug.getinfo(obj).name == bindName then
                            return true
                        end
                        return false
                    end)
                end
            end
        end
    end)

    pcall(function()
        local rs = game:GetService("ReplicatedStorage")
        local cv = rs:FindFirstChild("ClientVariables")
        if cv then
            local speedCoil = cv:FindFirstChild("speedCoilOn")
            if speedCoil then
                speedCoil.Value = speedEnabled
            end
        end
    end)

    local ignore = Workspace:FindFirstChild("Ignore")
    if ignore then
        local scooter = ignore:FindFirstChild(LocalPlayer.Name .. "Scooter")
        if scooter then
            local speedMult = scooter:FindFirstChild("SpeedMultiplier")
            if speedMult and speedMult:IsA("ValueBase") then
                speedMult.Value = speedEnabled and (speedValue / 16) or 1
            end
        end
    end
end

SpeedBtn.MouseButton1Click:Connect(function()
    speedEnabled = not speedEnabled
    updateSpeedBtn()
    applySpeed()
end)

UserInputService.InputBegan:Connect(function(input, processed)
    if processed then return end
    if input.KeyCode == Enum.KeyCode.Q then
        speedValue = math.max(16, speedValue - speedStep)
        updateSpeedBtn()
        if speedEnabled then applySpeed() end
    elseif input.KeyCode == Enum.KeyCode.E then
        speedValue = math.min(500, speedValue + speedStep)
        updateSpeedBtn()
        if speedEnabled then applySpeed() end
    end
end)

LocalPlayer.CharacterAdded:Connect(function(char)
    char:WaitForChild("Humanoid")
    task.wait(0.5)
    if speedEnabled then applySpeed() end
end)

-- ============================================================
-- NOCLIP
-- ============================================================
local noclipEnabled = false
local noclipSavedY = nil
local noclipBodyForce = nil

local function updateNoclipBtn()
    NoclipBtn.Text = noclipEnabled and "Noclip: ON" or "Noclip: OFF"
    NoclipBtn.BackgroundColor3 = noclipEnabled and Color3.fromRGB(40, 120, 60) or Color3.fromRGB(45, 45, 65)
end

NoclipBtn.MouseButton1Click:Connect(function()
    noclipEnabled = not noclipEnabled
    local ignore = Workspace:FindFirstChild("Ignore")
    if noclipEnabled then
        if ignore then
            local physBody = ignore:FindFirstChild(LocalPlayer.Name)
            if physBody and physBody:IsA("BasePart") then
                noclipSavedY = physBody.Position.Y
                local existing = physBody:FindFirstChild("NoclipAntiGrav")
                if existing then existing:Destroy() end
                local bf = Instance.new("BodyForce")
                bf.Name = "NoclipAntiGrav"
                bf.Force = Vector3.new(0, physBody:GetMass() * Workspace.Gravity, 0)
                bf.Parent = physBody
                noclipBodyForce = bf
            end
        end
    else
        if noclipBodyForce then
            noclipBodyForce:Destroy()
            noclipBodyForce = nil
        end
        if ignore then
            local physBody = ignore:FindFirstChild(LocalPlayer.Name)
            if physBody and physBody:IsA("BasePart") then
                physBody.CanCollide = true
                local existing = physBody:FindFirstChild("NoclipAntiGrav")
                if existing then existing:Destroy() end
            end
            local scooter = ignore:FindFirstChild(LocalPlayer.Name .. "Scooter")
            if scooter then
                for _, part in ipairs(scooter:GetDescendants()) do
                    if part:IsA("BasePart") then part.CanCollide = true end
                end
            end
        end
        local char = LocalPlayer.Character
        if char then
            for _, part in ipairs(char:GetDescendants()) do
                if part:IsA("BasePart") then part.CanCollide = true end
            end
        end
        noclipSavedY = nil
    end
    updateNoclipBtn()
end)

RunService.Stepped:Connect(function()
    if noclipEnabled then
        local char = LocalPlayer.Character
        if char then
            for _, part in ipairs(char:GetDescendants()) do
                if part:IsA("BasePart") then part.CanCollide = false end
            end
        end
        local ignore = Workspace:FindFirstChild("Ignore")
        if ignore then
            local physBody = ignore:FindFirstChild(LocalPlayer.Name)
            if physBody and physBody:IsA("BasePart") then
                physBody.CanCollide = false
                if noclipSavedY then
                    if autoDriving then
                        noclipSavedY = physBody.Position.Y
                    else
                        local vel = physBody.Velocity
                        if vel.Y < -5 then
                            physBody.Velocity = Vector3.new(vel.X, 0, vel.Z)
                        end
                        local pos = physBody.Position
                        if pos.Y < noclipSavedY - 3 then
                            physBody.CFrame = CFrame.new(pos.X, noclipSavedY, pos.Z) * (physBody.CFrame - physBody.CFrame.Position)
                        end
                    end
                end
            end
            local scooter = ignore:FindFirstChild(LocalPlayer.Name .. "Scooter")
            if scooter then
                for _, part in ipairs(scooter:GetDescendants()) do
                    if part:IsA("BasePart") then part.CanCollide = false end
                end
            end
        end
    end
end)

-- ============================================================
-- PLAYER ESP
-- ============================================================
local espEnabled = false
local espObjects = {}

local function clearESP()
    for _, obj in pairs(espObjects) do
        if obj then obj:Destroy() end
    end
    espObjects = {}
end

local function createESP(player)
    if player == LocalPlayer then return end
    local char = player.Character
    if not char then return end
    local head = char:FindFirstChild("Head")
    if not head then return end

    local billboard = Instance.new("BillboardGui")
    billboard.Name = "ESP_" .. player.Name
    billboard.Adornee = head
    billboard.Size = UDim2.new(0, 150, 0, 40)
    billboard.StudsOffset = Vector3.new(0, 3, 0)
    billboard.AlwaysOnTop = true
    billboard.Parent = head

    local nameLabel = Instance.new("TextLabel")
    nameLabel.Size = UDim2.new(1, 0, 0.5, 0)
    nameLabel.BackgroundTransparency = 1
    nameLabel.Text = player.DisplayName .. " (@" .. player.Name .. ")"
    nameLabel.TextColor3 = Color3.fromRGB(255, 80, 80)
    nameLabel.TextSize = 13
    nameLabel.Font = Enum.Font.GothamBold
    nameLabel.TextStrokeTransparency = 0.5
    nameLabel.Parent = billboard

    local distLabel = Instance.new("TextLabel")
    distLabel.Name = "Dist"
    distLabel.Size = UDim2.new(1, 0, 0.5, 0)
    distLabel.Position = UDim2.new(0, 0, 0.5, 0)
    distLabel.BackgroundTransparency = 1
    distLabel.Text = "0m"
    distLabel.TextColor3 = Color3.fromRGB(255, 200, 100)
    distLabel.TextSize = 12
    distLabel.Font = Enum.Font.Gotham
    distLabel.TextStrokeTransparency = 0.5
    distLabel.Parent = billboard

    local highlight = Instance.new("Highlight")
    highlight.FillColor = Color3.fromRGB(255, 50, 50)
    highlight.FillTransparency = 0.7
    highlight.OutlineColor = Color3.fromRGB(255, 100, 100)
    highlight.OutlineTransparency = 0
    highlight.Parent = char

    table.insert(espObjects, billboard)
    table.insert(espObjects, highlight)
end

local function refreshESP()
    clearESP()
    if not espEnabled then return end
    for _, player in ipairs(Players:GetPlayers()) do
        createESP(player)
    end
end

ESPBtn.MouseButton1Click:Connect(function()
    espEnabled = not espEnabled
    ESPBtn.Text = espEnabled and "Player ESP: ON" or "Player ESP: OFF"
    ESPBtn.BackgroundColor3 = espEnabled and Color3.fromRGB(40, 120, 60) or Color3.fromRGB(45, 45, 65)
    refreshESP()
end)

Players.PlayerAdded:Connect(function(player)
    player.CharacterAdded:Connect(function()
        task.wait(1)
        if espEnabled then refreshESP() end
    end)
end)

RunService.Heartbeat:Connect(function()
    if not espEnabled then return end
    local myChar = LocalPlayer.Character
    if not myChar then return end
    local myRoot = myChar:FindFirstChild("HumanoidRootPart")
    if not myRoot then return end

    for _, obj in pairs(espObjects) do
        if obj and obj:IsA("BillboardGui") and obj.Adornee then
            local dist = (myRoot.Position - obj.Adornee.Position).Magnitude
            local distLabel = obj:FindFirstChild("Dist")
            if distLabel then
                distLabel.Text = math.floor(dist) .. "m"
            end
        end
    end
end)

-- ============================================================
-- CHECKPOINT SYSTEM
-- ============================================================
local function getCheckpoints()
    local checkpoints = {}
    local currentMap = Workspace:FindFirstChild("CurrentMap")
    if not currentMap then return checkpoints end

    local order = 1
    local finishPart = nil

    for _, child in ipairs(currentMap:GetChildren()) do
        if child.Name:match("^Chunk%d+$") and (child:IsA("Folder") or child:IsA("Model")) then
            local build = child:FindFirstChild("Build")
            if build then
                local checkpoint = build:FindFirstChild("Checkpoint")
                if checkpoint then
                    local collider = checkpoint:FindFirstChild("Collider")
                    if collider and collider:IsA("BasePart") then
                        table.insert(checkpoints, {part = collider, index = order, name = child.Name})
                        order = order + 1
                    else
                        local marker = checkpoint:FindFirstChild("CheckpointMarker")
                        if marker and marker:IsA("BasePart") then
                            table.insert(checkpoints, {part = marker, index = order, name = child.Name})
                            order = order + 1
                        end
                    end
                end
                for _, epName in ipairs({"EndPoint", "LastEndPoint", "FirstEndPoint", "FinishLine"}) do
                    local ep = build:FindFirstChild(epName)
                    if ep and ep:IsA("BasePart") then
                        finishPart = ep
                    end
                end
            end
        end
    end

    if finishPart then
        table.insert(checkpoints, {part = finishPart, index = order, name = "Finish"})
        order = order + 1
    end

    local endTile = Workspace:FindFirstChild("EndTile") or (currentMap and currentMap:FindFirstChild("EndTile"))
    if endTile then
        for _, desc in ipairs(endTile:GetDescendants()) do
            if (desc:IsA("BasePart") or desc:IsA("UnionOperation")) and desc:FindFirstChild("TouchInterest") then
                table.insert(checkpoints, {part = desc, index = order, name = "Finish"})
                break
            end
        end
    end

    return checkpoints
end

local function getPhysicsBody()
    local ignore = Workspace:FindFirstChild("Ignore")
    if not ignore then return nil end
    return ignore:FindFirstChild(LocalPlayer.Name)
end

local function teleportTo(position, targetPart)
    local physBody = getPhysicsBody()
    local char = LocalPlayer.Character
    if not char then return end
    local targetPos = position + Vector3.new(0, 5, 0)

    if physBody and physBody:IsA("BasePart") then
        physBody.CFrame = CFrame.new(targetPos)
        physBody.Velocity = Vector3.new(0, 0, 0)

        if targetPart and targetPart:IsA("BasePart") then
            pcall(function()
                firetouchinterest(physBody, targetPart, 0)
                task.wait()
                firetouchinterest(physBody, targetPart, 1)
            end)
        end
    else
        local root = char:FindFirstChild("HumanoidRootPart")
        if root then
            root.CFrame = CFrame.new(targetPos)
        end
    end
end

task.spawn(function()
    task.wait(2)
    local cps = getCheckpoints()
    StatusLabel.Text = "Found " .. #cps .. " chunks (Chunk" .. (cps[1] and cps[1].index or "?") .. " - Chunk" .. (cps[#cps] and cps[#cps].index or "?") .. ")"
end)

-- ============================================================
-- TP TO LOBBY
-- ============================================================
TPLobbyBtn.MouseButton1Click:Connect(function()
    local lobby = Workspace:FindFirstChild("Lobby")
    if not lobby then
        TPLobbyBtn.Text = "Lobby not found!"
        task.wait(1.5)
        TPLobbyBtn.Text = "TP to Lobby"
        return
    end

    local target = nil
    for _, obj in ipairs(lobby:GetDescendants()) do
        if obj:IsA("SpawnLocation") then
            target = obj
            break
        end
    end
    if not target then
        for _, obj in ipairs(lobby:GetDescendants()) do
            if obj:IsA("BasePart") then
                target = obj
                break
            end
        end
    end

    if target then
        teleportTo(target.Position)
        TPLobbyBtn.Text = "TP'd to Lobby!"
        task.wait(1.5)
        TPLobbyBtn.Text = "TP to Lobby"
    end
end)

-- ============================================================
-- TOGGLE GUI (Right Alt)
-- ============================================================
UserInputService.InputBegan:Connect(function(input, processed)
    if input.KeyCode == Enum.KeyCode.RightAlt then
        MainFrame.Visible = not MainFrame.Visible
    end
end)

-- ============================================================
-- EXPAND CHECKPOINTS
-- ============================================================
local expandedSize = Vector3.new(500, 500, 500)
local originalSizes = {}
local checkpointsExpanded = false

local function expandCheckpoint(part)
    if part and part:IsA("BasePart") and not originalSizes[part] then
        originalSizes[part] = part.Size
        part.Size = expandedSize
        part.Transparency = 0.9
        part.CanTouch = true
    end
end

local function expandAllCurrent()
    local cps = getCheckpoints()
    local count = 0
    for _, cp in ipairs(cps) do
        expandCheckpoint(cp.part)
        count = count + 1
    end
    local currentMap = Workspace:FindFirstChild("CurrentMap")
    local endTile = Workspace:FindFirstChild("EndTile") or (currentMap and currentMap:FindFirstChild("EndTile"))
    if endTile then
        for _, desc in ipairs(endTile:GetDescendants()) do
            if (desc:IsA("BasePart") or desc:IsA("UnionOperation")) and desc:FindFirstChild("TouchInterest") then
                expandCheckpoint(desc)
            end
        end
    end
    return count
end

local expandChunkConn = nil

ExpandCPBtn.MouseButton1Click:Connect(function()
    local currentMap = Workspace:FindFirstChild("CurrentMap")
    if not currentMap then
        ExpandCPBtn.Text = "No CurrentMap!"
        task.wait(1.5)
        ExpandCPBtn.Text = "Expand Checkpoints"
        return
    end

    checkpointsExpanded = not checkpointsExpanded

    if checkpointsExpanded then
        local count = expandAllCurrent()

        expandChunkConn = currentMap.ChildAdded:Connect(function(child)
            if not checkpointsExpanded then return end
            task.wait(0.5)
            if child.Name:match("^Chunk%d+$") then
                local build = child:FindFirstChild("Build")
                if build then
                    local checkpoint = build:FindFirstChild("Checkpoint")
                    if checkpoint then
                        local collider = checkpoint:FindFirstChild("Collider")
                        if collider then
                            expandCheckpoint(collider)
                        else
                            local marker = checkpoint:FindFirstChild("CheckpointMarker")
                            if marker then expandCheckpoint(marker) end
                        end
                    end
                end
            end
        end)

        ExpandCPBtn.Text = "Checkpoints Expanded (" .. count .. ")"
        ExpandCPBtn.BackgroundColor3 = Color3.fromRGB(40, 120, 60)
    else
        if expandChunkConn then
            expandChunkConn:Disconnect()
            expandChunkConn = nil
        end
        for part, size in pairs(originalSizes) do
            if part and part.Parent then
                part.Size = size
                part.Transparency = 1
            end
        end
        originalSizes = {}

        ExpandCPBtn.Text = "Expand Checkpoints"
        ExpandCPBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 65)
    end
end)

-- ============================================================
-- AUTO DRIVE (noclip + expanded checkpoints + auto hold W)
-- ============================================================
local autoDriving = false

AutoDriveBtn.MouseButton1Click:Connect(function()
    if autoDriving then
        autoDriving = false
        AutoDriveBtn.Text = "Auto Drive: OFF"
        AutoDriveBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 65)
        if noclipEnabled then
            noclipEnabled = false
            if noclipBodyForce then
                noclipBodyForce:Destroy()
                noclipBodyForce = nil
            end
            updateNoclipBtn()
        end
        return
    end

    autoDriving = true
    AutoDriveBtn.Text = "Auto Drive: ON"
    AutoDriveBtn.BackgroundColor3 = Color3.fromRGB(40, 120, 60)

    if not noclipEnabled then
        noclipEnabled = true
        local ignore = Workspace:FindFirstChild("Ignore")
        if ignore then
            local physBody = ignore:FindFirstChild(LocalPlayer.Name)
            if physBody and physBody:IsA("BasePart") then
                noclipSavedY = physBody.Position.Y
                local existing = physBody:FindFirstChild("NoclipAntiGrav")
                if existing then existing:Destroy() end
                local bf = Instance.new("BodyForce")
                bf.Name = "NoclipAntiGrav"
                bf.Force = Vector3.new(0, physBody:GetMass() * Workspace.Gravity, 0)
                bf.Parent = physBody
                noclipBodyForce = bf
            end
        end
        updateNoclipBtn()
    end

    if not checkpointsExpanded then
        checkpointsExpanded = true
        local count = expandAllCurrent()
        ExpandCPBtn.Text = "Checkpoints Expanded (" .. count .. ")"
        ExpandCPBtn.BackgroundColor3 = Color3.fromRGB(40, 120, 60)
    end

    speedEnabled = true
    speedValue = 200
    updateSpeedBtn()
    applySpeed()

    AutoDriveBtn.Text = "Auto Drive: ON"
end)

task.spawn(function()
    local CAS = game:GetService("ContextActionService")
    local VIM = game:GetService("VirtualInputManager")

    while true do
        if autoDriving then
            pcall(function()
                VIM:SendKeyEvent(true, Enum.KeyCode.W, false, game)
            end)

            pcall(function()
                local char = LocalPlayer.Character
                if char then
                    local hum = char:FindFirstChildOfClass("Humanoid")
                    if hum then
                        local cam = Workspace.CurrentCamera
                        local look = cam.CFrame.LookVector
                        hum:Move(Vector3.new(look.X, 0, look.Z).Unit)
                    end
                end
            end)
        end
        task.wait(0.1)
    end
end)

-- ============================================================
-- NOCLIP DRIVE (noclip + expanded checkpoints + you drive manually)
-- ============================================================
local noclipDriving = false

NoclipDriveBtn.MouseButton1Click:Connect(function()
    noclipDriving = not noclipDriving

    if noclipDriving then
        NoclipDriveBtn.Text = "Noclip Drive: ON"
        NoclipDriveBtn.BackgroundColor3 = Color3.fromRGB(40, 120, 60)

        if not noclipEnabled then
            noclipEnabled = true
            local ignore = Workspace:FindFirstChild("Ignore")
            if ignore then
                local physBody = ignore:FindFirstChild(LocalPlayer.Name)
                if physBody and physBody:IsA("BasePart") then
                    noclipSavedY = physBody.Position.Y
                    local existing = physBody:FindFirstChild("NoclipAntiGrav")
                    if existing then existing:Destroy() end
                    local bf = Instance.new("BodyForce")
                    bf.Name = "NoclipAntiGrav"
                    bf.Force = Vector3.new(0, physBody:GetMass() * Workspace.Gravity, 0)
                    bf.Parent = physBody
                    noclipBodyForce = bf
                end
            end
            updateNoclipBtn()
        end

        if not checkpointsExpanded then
            checkpointsExpanded = true
            local count = expandAllCurrent()
            ExpandCPBtn.Text = "Checkpoints Expanded (" .. count .. ")"
            ExpandCPBtn.BackgroundColor3 = Color3.fromRGB(40, 120, 60)
        end

        speedEnabled = true
        speedValue = 200
        updateSpeedBtn()
        applySpeed()

        NoclipDriveBtn.Text = "Noclip Drive: Hold W!"
    else
        NoclipDriveBtn.Text = "Noclip Drive: OFF"
        NoclipDriveBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 65)
    end
end)

-- ============================================================
-- AUTO PUMPKINS (collect all PumpkinCoins by TPing to each)
-- ============================================================
local autoPickingPumpkins = false

AutoPumpkinBtn.MouseButton1Click:Connect(function()
    if autoPickingPumpkins then
        autoPickingPumpkins = false
        AutoPumpkinBtn.Text = "Auto Pumpkins: OFF"
        AutoPumpkinBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 65)
        return
    end

    autoPickingPumpkins = true
    AutoPumpkinBtn.Text = "Auto Pumpkins: ON"
    AutoPumpkinBtn.BackgroundColor3 = Color3.fromRGB(40, 120, 60)

    task.spawn(function()
        while autoPickingPumpkins do
            local pumpkins = {}
            local currentMap = Workspace:FindFirstChild("CurrentMap")
            if currentMap then
                for _, desc in ipairs(currentMap:GetDescendants()) do
                    if desc.Name == "PumpkinCoin" and desc:IsA("BasePart") then
                        table.insert(pumpkins, desc)
                    end
                end
            end
            local lobby = Workspace:FindFirstChild("Lobby")
            if lobby then
                for _, desc in ipairs(lobby:GetDescendants()) do
                    if desc.Name == "PumpkinCoin" and desc:IsA("BasePart") then
                        table.insert(pumpkins, desc)
                    end
                end
            end

            if #pumpkins == 0 then
                AutoPumpkinBtn.Text = "No pumpkins found"
                task.wait(3)
                if autoPickingPumpkins then
                    AutoPumpkinBtn.Text = "Auto Pumpkins: ON"
                end
            else
                local collected = 0
                for _, pumpkin in ipairs(pumpkins) do
                    if not autoPickingPumpkins then break end
                    if pumpkin and pumpkin.Parent then
                        collected = collected + 1
                        AutoPumpkinBtn.Text = "Pumpkin " .. collected .. "/" .. #pumpkins
                        teleportTo(pumpkin.Position)
                        task.wait(0.3)
                    end
                end

                if autoPickingPumpkins then
                    AutoPumpkinBtn.Text = "Got " .. collected .. "! Scanning..."
                    task.wait(3)
                end
            end
        end

        AutoPumpkinBtn.Text = "Auto Pumpkins: OFF"
        AutoPumpkinBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 65)
    end)
end)

-- ============================================================
-- AUTO LOBBY (TP to lobby when round ends, hold until new round)
-- ============================================================
local autoLobbyEnabled = false

local function getLobbyPosition()
    local lobby = Workspace:FindFirstChild("Lobby")
    if not lobby then return nil end
    for _, obj in ipairs(lobby:GetDescendants()) do
        if obj:IsA("SpawnLocation") then
            return obj.Position + Vector3.new(0, 5, 0)
        end
    end
    for _, obj in ipairs(lobby:GetDescendants()) do
        if obj:IsA("BasePart") then
            return obj.Position + Vector3.new(0, 5, 0)
        end
    end
    return nil
end

AutoLobbyBtn.MouseButton1Click:Connect(function()
    autoLobbyEnabled = not autoLobbyEnabled
    if autoLobbyEnabled then
        AutoLobbyBtn.Text = "Auto Lobby: ON"
        AutoLobbyBtn.BackgroundColor3 = Color3.fromRGB(40, 120, 60)

        task.spawn(function()
            local wasInRound = false
            local currentMap = Workspace:FindFirstChild("CurrentMap")

            if currentMap and #currentMap:GetChildren() > 0 then
                wasInRound = true
            end

            while autoLobbyEnabled do
                currentMap = Workspace:FindFirstChild("CurrentMap")
                local hasChunks = currentMap and #currentMap:GetChildren() > 0

                if wasInRound and not hasChunks then
                    wasInRound = false
                    AutoLobbyBtn.Text = "Auto Lobby: WAITING"

                    if autoDriving then
                        autoDriving = false
                        AutoDriveBtn.Text = "Auto Drive: OFF"
                        AutoDriveBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 65)
                    end

                    if noclipEnabled then
                        noclipEnabled = false
                        if noclipBodyForce then
                            noclipBodyForce:Destroy()
                            noclipBodyForce = nil
                        end
                        updateNoclipBtn()
                    end

                    checkpointsExpanded = false
                    originalSizes = {}
                    if expandChunkConn then
                        expandChunkConn:Disconnect()
                        expandChunkConn = nil
                    end
                    ExpandCPBtn.Text = "Expand Checkpoints"
                    ExpandCPBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 65)

                    local lobbyPos = getLobbyPosition()
                    if lobbyPos then
                        teleportTo(lobbyPos)
                    end

                    while autoLobbyEnabled and not wasInRound do
                        currentMap = Workspace:FindFirstChild("CurrentMap")
                        hasChunks = currentMap and #currentMap:GetChildren() > 0

                        if hasChunks then
                            wasInRound = true
                            AutoLobbyBtn.Text = "Auto Lobby: ON"
                        else
                            local pos = getLobbyPosition()
                            if pos then
                                local char = LocalPlayer.Character
                                if char then
                                    local hrp = char:FindFirstChild("HumanoidRootPart")
                                    if hrp and (hrp.Position - pos).Magnitude > 50 then
                                        teleportTo(pos)
                                    end
                                end
                            end
                            task.wait(1)
                        end
                    end
                elseif not wasInRound and hasChunks then
                    wasInRound = true
                    AutoLobbyBtn.Text = "Auto Lobby: ON"
                end

                task.wait(0.5)
            end
        end)
    else
        AutoLobbyBtn.Text = "Auto Lobby: OFF"
        AutoLobbyBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 65)
    end
end)

-- ============================================================
-- UNLOAD
-- ============================================================
UnloadBtn.BackgroundColor3 = Color3.fromRGB(140, 30, 30)

UnloadBtn.MouseButton1Click:Connect(function()
    autoDriving = false
    noclipDriving = false
    autoPickingPumpkins = false
    autoLobbyEnabled = false
    speedEnabled = false
    espEnabled = false
    clearESP()

    noclipEnabled = false
    if noclipBodyForce then
        noclipBodyForce:Destroy()
        noclipBodyForce = nil
    end
    local ignore = Workspace:FindFirstChild("Ignore")
    if ignore then
        local physBody = ignore:FindFirstChild(LocalPlayer.Name)
        if physBody and physBody:IsA("BasePart") then
            physBody.CanCollide = true
            local ag = physBody:FindFirstChild("NoclipAntiGrav")
            if ag then ag:Destroy() end
        end
        local scooter = ignore:FindFirstChild(LocalPlayer.Name .. "Scooter")
        if scooter then
            for _, part in ipairs(scooter:GetDescendants()) do
                if part:IsA("BasePart") then part.CanCollide = true end
            end
        end
    end
    local char = LocalPlayer.Character
    if char then
        for _, part in ipairs(char:GetDescendants()) do
            if part:IsA("BasePart") then part.CanCollide = true end
        end
        local hum = char:FindFirstChildOfClass("Humanoid")
        if hum then hum.WalkSpeed = 16 end
    end

    for part, size in pairs(originalSizes) do
        if part and part.Parent then
            part.Size = size
            part.Transparency = 1
        end
    end
    originalSizes = {}
    checkpointsExpanded = false
    if expandChunkConn then
        expandChunkConn:Disconnect()
        expandChunkConn = nil
    end

    pcall(function()
        local rs = game:GetService("ReplicatedStorage")
        local cv = rs:FindFirstChild("ClientVariables")
        if cv then
            local sc = cv:FindFirstChild("speedCoilOn")
            if sc then sc.Value = false end
        end
    end)

    if ignore then
        local scooter = ignore:FindFirstChild(LocalPlayer.Name .. "Scooter")
        if scooter then
            local sm = scooter:FindFirstChild("SpeedMultiplier")
            if sm and sm:IsA("ValueBase") then sm.Value = 1 end
        end
    end

    ScreenGui:Destroy()
end)

-- ============================================================
-- INIT
-- ============================================================
ScreenGui.Parent = (syn and syn.protect_gui and syn.protect_gui(ScreenGui)) or
                   (gethui and gethui()) or
                   game:GetService("CoreGui")

updateSpeedBtn()
updateNoclipBtn()
]=],
}

-- ========== TOOLS TAB ==========
-- scrolling list of placeholder buttons (10 don't fit in the panel, so it scrolls)
-- Wrapped in do..end: nothing outside this block reads these locals, and Lua's 200-local
-- cap counts *active* locals, so closing the block hands the registers back.
-- (Body left at its original indent to keep the diff readable.)
do
-- pulled out of H once, so the body below uses fast locals
local connect, COL, make, round, click, toolsPage = H.connect, H.COL, H.make, H.round, H.click, H.toolsPage
local player = H.player
local toolsScroll = make("ScrollingFrame", {
	Size = UDim2.new(1, 0, 1, 0),
	Position = UDim2.new(0, 0, 0, 0),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 4,
	ScrollBarImageColor3 = COL.sub,
	CanvasSize = UDim2.new(0, 0, 0, 0),
}, toolsPage)
local toolsLayout = make("UIListLayout", {
	Padding = UDim.new(0, 6),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, toolsScroll)
make("UIPadding", {
	PaddingTop = UDim.new(0, 4),
	PaddingLeft = UDim.new(0, 4),
	PaddingRight = UDim.new(0, 4),
}, toolsScroll)

-- add a tool by giving it a name + run function; unset slots stay placeholders
local slots = 16

-- every tool whose name ends in "Fab" copies this link + shows the Fab credits card when it loads
local FAB_CREDIT_LINK = "https://www.roblox.com/users/9306062616/profile"

-- run a tool from H.toolSources (see BUNDLED TOOL SOURCES) the same way HttpGet+loadstring did
local function runBundled(key)
	local fn, err = loadstring(H.toolSources[key], "=" .. key)
	if not fn then
		error(key .. ": " .. tostring(err))
	end
	return fn()
end

local toolDefs = {

	[1] = {
		name = "Jerk off",
		run = function()
			runBundled("jerkoff")
		end,
	},

	[2] = {
		name = "Teleport tool",
		run = function()
			runBundled("tptool")
		end,
	},

	[3] = {
		name = "Noclip tool",
		run = function()
			runBundled("noclip")
		end,
	},

	[4] = {
		name = "Twin-Towers Fab",
		run = function()
			runBundled("twin-towers")
		end,
	},

	[5] = {
		name = "Stage Fab",
		run = function()
			runBundled("stage")
		end,
	},

	[6] = {
		name = "Dance floor Fab",
		run = function()
			runBundled("dance-floor")
		end,
	},

	[7] = {
		name = "Stripclub Fab",
		run = function()
			runBundled("stripclub")
		end,
	},

	[8] = {
		name = "City islands Fab",
		run = function()
			runBundled("city-islands")
		end,
	},

	[9] = {
		name = "Racetrack Fab",
		run = function()
			runBundled("racetrack")
		end,
	},

	[10] = {
		name = "Treehouse Fab",
		run = function()
			loadstring(
				game:HttpGet("https://raw.githubusercontent.com/unicornnmann/Treehouse/refs/heads/main/Treehouse")
			)()
		end,
	},

	[11] = {
		name = "Smoke your lungs out",
		run = function()
			runBundled("smoke-your-lungs-out")
		end,
	},

	[12] = {
		name = "Sandwich",
		run = function()
			runBundled("sandwich")
		end,
	},

	[13] = {
		name = "Edible Dildo",
		run = function()
			runBundled("edibledildo")
		end,
	},

	[14] = {
		name = "Whip",
		run = function()
			runBundled("whip")
		end,
	},

	[15] = {
		name = "Dildo",
		run = function()
			runBundled("dildo")
		end,
	},

	[16] = {
		name = "Fever-dream.exe",
		run = function()
			runBundled("feverdreamstick")
		end,
	},
}

-- Fab tools drop a build into the workspace; we don't know its name ahead of time, so
-- while a Fab runs we watch workspace for new top-level children and remember them. That
-- gives "Delete All Fabs" an exact list to tear down without guessing at map objects.
local spawnedFabs = {}

local function runTool(def)
	if not (def.name and string.find(def.name, "Fab")) then
		return pcall(def.run) -- ordinary tool: just run it
	end
	-- record anything parented straight under workspace for a few seconds after the click
	local conn = connect(workspace.ChildAdded, function(child)
		spawnedFabs[#spawnedFabs + 1] = child
	end)
	local ok, err = pcall(def.run)
	task.delay(5, function()
		pcall(function()
			conn:Disconnect()
		end)
	end)
	return ok, err
end

for i = 1, slots do
	local def = toolDefs[i]
	local b = make("TextButton", {
		Size = UDim2.new(1, -6, 0, 28),
		BackgroundColor3 = COL.element,
		Font = Enum.Font.GothamMedium,
		TextSize = 13,
		TextColor3 = COL.text,
		Text = def and def.name or ("Tool " .. i),
		AutoButtonColor = true,
		BorderSizePixel = 0,
		LayoutOrder = i,
	}, toolsScroll)
	round(b, 6)
	connect(b.MouseButton1Click, function()
		click()
		if def and def.run then
			local ok, err = runTool(def)
			if not ok then
				warn("[Tools] " .. tostring(def.name) .. " failed: " .. tostring(err))
			elseif def.name and string.find(def.name, "Fab$") then
				if setclipboard then
					pcall(setclipboard, FAB_CREDIT_LINK)
				end
				H.fabCredits(def.name, 6)
			end
		end
	end)
end

-- ---------------- inventory / fab management ----------------
-- your Tools live in the Backpack (unequipped) and the Character (the equipped one), so
-- both get swept. Fabs are handled separately via the spawnedFabs list built above.
local function eachTool(fn)
	local n = 0
	local function sweep(container)
		if not container then
			return
		end
		for _, t in ipairs(container:GetChildren()) do
			if t:IsA("Tool") and fn(t) then
				pcall(function()
					t:Destroy()
				end)
				n += 1
			end
		end
	end
	sweep(player:FindFirstChildOfClass("Backpack"))
	sweep(player.Character)
	return n
end

local function plural(n)
	return n == 1 and "" or "s"
end

-- header to visually separate the actions from the tool list
make("TextLabel", {
	Size = UDim2.new(1, -6, 0, 18),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	TextSize = 11,
	TextColor3 = COL.sub,
	Text = "MANAGE",
	TextXAlignment = Enum.TextXAlignment.Left,
	LayoutOrder = slots + 1,
}, toolsScroll)

local removeAllBtn = make("TextButton", {
	Size = UDim2.new(1, -6, 0, 28),
	BackgroundColor3 = COL.element,
	Font = Enum.Font.GothamMedium,
	TextSize = 13,
	TextColor3 = COL.text,
	Text = "Remove All Tools",
	AutoButtonColor = true,
	BorderSizePixel = 0,
	LayoutOrder = slots + 2,
}, toolsScroll)
round(removeAllBtn, 6)
connect(removeAllBtn.MouseButton1Click, function()
	click()
	local n = eachTool(function()
		return true
	end)
	H.notify({
		title = "Tools",
		text = "Removed " .. n .. " tool" .. plural(n) .. " from your inventory.",
		kind = n > 0 and "success" or "warn",
	})
end)

local deleteFabsBtn = make("TextButton", {
	Size = UDim2.new(1, -6, 0, 28),
	BackgroundColor3 = COL.element,
	Font = Enum.Font.GothamMedium,
	TextSize = 13,
	TextColor3 = COL.text,
	Text = "Delete All Fabs",
	AutoButtonColor = true,
	BorderSizePixel = 0,
	LayoutOrder = slots + 3,
}, toolsScroll)
round(deleteFabsBtn, 6)
connect(deleteFabsBtn.MouseButton1Click, function()
	click()
	local n = 0
	for _, inst in ipairs(spawnedFabs) do
		if inst and inst.Parent then
			pcall(function()
				inst:Destroy()
			end)
			n += 1
		end
	end
	table.clear(spawnedFabs)
	H.notify({
		title = "Tools",
		text = n > 0 and ("Deleted " .. n .. " fab" .. plural(n) .. ".") or "No spawned fabs to delete.",
		kind = n > 0 and "success" or "warn",
	})
end)

-- type a tool name and press Enter to remove just that one (case-insensitive)
local removeBox = make("TextBox", {
	Size = UDim2.new(1, -6, 0, 28),
	BackgroundColor3 = COL.element,
	Font = Enum.Font.Gotham,
	TextSize = 13,
	TextColor3 = COL.text,
	PlaceholderText = "tool name to remove...",
	PlaceholderColor3 = COL.sub,
	Text = "",
	ClearTextOnFocus = false,
	BorderSizePixel = 0,
	LayoutOrder = slots + 4,
}, toolsScroll)
round(removeBox, 6)
connect(removeBox.FocusLost, function(enter)
	if not enter then
		return
	end
	local name = removeBox.Text:gsub("^%s+", ""):gsub("%s+$", "")
	removeBox.Text = ""
	if name == "" then
		return
	end
	local target = name:lower()
	local n = eachTool(function(t)
		return t.Name:lower() == target
	end)
	H.notify({
		title = "Tools",
		text = n > 0 and ("Removed '" .. name .. "' x" .. n) or ("No tool named '" .. name .. "' in your inventory."),
		kind = n > 0 and "success" or "error",
	})
end)

-- keep the scroll canvas sized to the button list
local function sizeToolsCanvas()
	toolsScroll.CanvasSize = UDim2.new(0, 0, 0, toolsLayout.AbsoluteContentSize.Y / H.scaleOf(toolsScroll) + 6)
end
connect(toolsLayout:GetPropertyChangedSignal("AbsoluteContentSize"), sizeToolsCanvas)
sizeToolsCanvas()
end -- Tools scope

-- ========== LARP TAB ==========
-- Stress Tester: nudges the map to load your client. Every model in the workspace (nested models ride along with
-- their parent's PivotTo) and every loose part gets nudged one inch, alternating +X / -X so
-- the map jiggles in place instead of drifting off.
-- Local-only: player characters are skipped (yours replicates to everyone; pushing theirs
-- fights replication and freezes them on your screen), and so is anything holding an
-- unanchored part this client physically owns, since those moves replicate to the server
-- and every other player. Anchored parts never replicate from a client, so they're safe.
-- Target rate is one pass per 0.2 ms. Roblox can't wait less than a frame, so each Heartbeat
-- runs as many passes as 0.2 ms intervals fit in the frame, capped at MAX_FRAME_MS of work so
-- the client never locks up hard enough that you can't flip the switch back off.
do
local connect, COL, make, RunService, Players = H.connect, H.COL, H.make, H.RunService, H.Players

-- the tab page is a fixed ~122px frame, so Larp's three tools live in a scroller (same as the
-- Player / ESP tabs). Swapped onto H.larpPage so the Ping + FPS blocks below build into it too.
H.larpPage = make("ScrollingFrame", {
	Size = UDim2.new(1, 0, 1, 0),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 3,
	ScrollBarImageColor3 = COL.sub,
	CanvasSize = UDim2.new(0, 0, 0, 250),
}, H.larpPage)
local page = H.larpPage

local INCH = 2.54 / 28 -- studs: Roblox's 1 stud = 28 cm
local INTERVAL = 0.0002 -- seconds between passes (0.2 ms)
local MAX_FRAME_MS = 50 -- per-frame work cap; raise it for more lag, at the cost of control
local IDLE_TEXT = "off - moves every map model 1 inch every 0.2 ms (local only)"

local Larp = { conn = nil, dir = 1, pending = 0 }

-- would moving this part replicate to other players? Only an unanchored part we own does.
-- Without the executor's isnetworkowner we can't tell, so every unanchored part counts.
local function replicates(part)
	if part.Anchored then
		return false
	end
	if isnetworkowner then
		local ok, owned = pcall(isnetworkowner, part)
		return not ok or owned
	end
	return true
end

local function modelReplicates(model)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and replicates(d) then
			return true
		end
	end
	return false
end

-- top-most models (moved whole via PivotTo) + parts that aren't inside any model.
-- Folders etc. are walked through; Terrain, the camera, characters, and anything that would
-- replicate (see above) are skipped.
function Larp.collect()
	local models, parts = {}, {}
	local chars = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character then
			chars[plr.Character] = true
		end
	end
	local function walk(inst)
		for _, ch in ipairs(inst:GetChildren()) do
			if ch:IsA("Model") then
				if not chars[ch] and not modelReplicates(ch) then
					models[#models + 1] = ch
				end
			elseif ch:IsA("BasePart") then
				if ch ~= workspace.Terrain and not replicates(ch) then
					parts[#parts + 1] = ch
				end
				walk(ch) -- parts can parent other parts
			elseif not ch:IsA("Camera") then
				walk(ch)
			end
		end
	end
	walk(workspace)
	return models, parts
end

function Larp.shift(models, parts, dx)
	local offset = Vector3.new(dx, 0, 0)
	for _, m in ipairs(models) do
		if m.Parent then
			m:PivotTo(m:GetPivot() + offset)
		end
	end
	for _, p in ipairs(parts) do
		if p.Parent then
			p.CFrame += offset
		end
	end
end

local function stop()
	if Larp.conn then
		Larp.conn:Disconnect()
		Larp.conn = nil
	end
	if Larp.pending ~= 0 then
		local models, parts = Larp.collect()
		pcall(Larp.shift, models, parts, -Larp.pending) -- put the map back where it started
	end
	Larp.pending, Larp.dir = 0, 1
end

H.row(page, 0, "Stress Tester")
local status = make("TextLabel", {
	Size = UDim2.new(1, 0, 0, 18),
	Position = UDim2.new(0, 0, 0, 30),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	TextSize = 12,
	TextColor3 = COL.sub,
	Text = IDLE_TEXT,
	TextXAlignment = Enum.TextXAlignment.Left,
}, page)

H.makeSwitch(page, 0, false, function(state)
	stop()
	if not state then
		status.Text = IDLE_TEXT
		return
	end
	local backlog = 0
	Larp.conn = connect(RunService.Heartbeat, function(dt)
		-- whole passes owed for this frame; leftover carries over, the unpaid backlog doesn't
		backlog += dt / INTERVAL
		local want = math.floor(backlog)
		backlog -= want
		local t0 = os.clock()
		local models, parts = Larp.collect()
		local done = 0
		while done < want and (os.clock() - t0) * 1000 < MAX_FRAME_MS do
			local dx = INCH * Larp.dir
			local ok, err = pcall(Larp.shift, models, parts, dx)
			if not ok then
				status.Text = "error: " .. tostring(err)
				return
			end
			Larp.pending += dx
			Larp.dir = -Larp.dir
			done += 1
		end
		status.Text = ("%d models + %d parts, %d/%d passes, %.0f ms"):format(
			#models, #parts, done, want, (os.clock() - t0) * 1000)
	end)
end)
end -- Larp scope

-- ========== PING TAB (Larp) ==========
-- Self-only latency tool. Type a ping in ms; blank or 0 restores normal.
-- Two effects, both on THIS client only:
--   1) GetNetworkPing is hooked to report the typed value, so the hub's own ping readout
--      (and any in-game UI that reads it) shows your number.
--   1b) the game's own ping text and the ping in stat tables it sends the server are swapped
--      too -- that lives in the FPS Spoofer block below, which handles both numbers.
--   2) your OWN outgoing FireServer / InvokeServer calls are delayed by that many ms, so the
--      latency is real round-trip, not just a cosmetic number. checkcaller() keeps the hub's
--      own sends untouched. There is no "server-side" knob: the server derives your ping from
--      real packet timing, so delaying your own sends (above) is the only honest way to raise
--      what it sees -- nothing here can make the server believe an arbitrary number.
-- The hook stays installed for the session (metamethod hooks don't un-hook cleanly); it is
-- transparent whenever the value is 0/unset, so turning it off is instant.
do
local connect, COL, make = H.connect, H.COL, H.make
local page = H.larpPage

_G.TwinkFakePingMs = _G.TwinkFakePingMs or 0 -- 0 = off; read live by the hook below

local haveHook = hookmetamethod and getnamecallmethod and checkcaller
if haveHook and not _G.TwinkPingHook then
	_G.TwinkPingHook = true
	pcall(function()
		local old
		old = hookmetamethod(game, "__namecall", function(self, ...)
			local ms = _G.TwinkFakePingMs
			if ms and ms > 0 and typeof(self) == "Instance" then
				local method = getnamecallmethod()
				if method == "GetNetworkPing" then
					return ms / 1000 -- engine reports ping in SECONDS
				elseif (method == "FireServer" or method == "InvokeServer") and not checkcaller() then
					task.wait(ms / 1000) -- real added round-trip on our own outgoing traffic
				end
			end
			return old(self, ...)
		end)
	end)
end

H.row(page, 70, "Ping Spoofer")
local pingStatus = make("TextLabel", {
	Size = UDim2.new(1, 0, 0, 18),
	Position = UDim2.new(0, 0, 0, 130),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	TextSize = 12,
	TextColor3 = COL.sub,
	Text = haveHook and "off" or "unsupported: executor lacks hookmetamethod",
	TextXAlignment = Enum.TextXAlignment.Left,
}, page)

local pingBox = make("TextBox", {
	Size = UDim2.new(1, 0, 0, 28),
	Position = UDim2.new(0, 0, 0, 98),
	BackgroundColor3 = COL.element,
	Font = Enum.Font.Gotham,
	TextSize = 13,
	TextColor3 = COL.text,
	PlaceholderText = "ping in ms (blank = off)",
	PlaceholderColor3 = COL.sub,
	Text = "",
	ClearTextOnFocus = false,
	BorderSizePixel = 0,
}, page)
H.round(pingBox, 6)

-- digits only: strip anything non-numeric as it's typed/pasted. A guard flag stops our own
-- corrective write from re-triggering the signal.
local filtering = false
connect(pingBox:GetPropertyChangedSignal("Text"), function()
	if filtering then
		return
	end
	local digits = pingBox.Text:gsub("%D", "")
	if digits ~= pingBox.Text then
		filtering = true
		pingBox.Text = digits
		filtering = false
	end
end)

connect(pingBox.FocusLost, function(enter)
	if not enter then
		return
	end
	local txt = pingBox.Text:gsub("%s+", "")
	if txt == "" or txt == "0" then
		_G.TwinkFakePingMs = 0
		pingBox.Text = ""
		pingStatus.Text = "off"
		return
	end
	local n = tonumber(txt)
	if not n or n < 0 then
		pingStatus.Text = "enter a number of ms (e.g. 250)"
		return
	end
	n = math.floor(n + 0.5)
	if not haveHook then
		pingStatus.Text = "unsupported: executor lacks hookmetamethod"
		return
	end
	_G.TwinkFakePingMs = n
	pingBox.Text = tostring(n)
	if H.fpsRepaint then
		H.fpsRepaint() -- the game's own "Ping: x ms" text (shared with the FPS Spoofer below)
	end
	pingStatus.Text = ("showing %d ms everywhere + delaying your sends %d ms"):format(n, n)
end)
end -- Ping scope

-- ========== FPS SPOOFER (Larp) ==========
-- Self-only, like the Ping Spoofer. Type an FPS; blank or 0 restores normal. While set:
--   1) workspace:GetRealPhysicsFPS() is hooked to report your number (with a +-1 wobble so it
--      reads like a live counter), so game UI / scripts that ask the engine see it.
--   2) the hub's own FPS overlay shows it too (it reads _G.TwinkFakeFps).
--   3) on-screen FPS text the GAME draws ("FPS: 238.9", "Top FPS: 240.5", "FPS: 0") is
--      rewritten every time the game updates it: any text on your own character (e.g. the
--      head stats sign in place 18695865484) plus fps-named labels in your PlayerGui.
--      That's what you see; whether others see it depends on how the game sends the number.
--   4) what the SERVER hears: games that report your stats send a table like
--      { FPS = 36.9, Ping = ..., RAM = ... } (place 18695865484: RequestData:FireServer every
--      second, which feeds the head sign everyone sees). Any outgoing table with an fps-named
--      number has it swapped for yours ("top"/"max" fps keys get the peak). The game's own
--      table is copied, never edited in place.
-- The Ping Spoofer rides the same two paths (3 + 4): "Ping: 136.8 ms" text and ping-named
-- keys in outgoing stat tables get _G.TwinkFakePingMs, so other players see your number too.
-- What it can't touch: a game that counts frames itself (RenderStepped ticks or 1/dt) still
-- sees your real rate -- faking dt would also break every movement/physics script using it.
-- For a REAL change to your frame rate use the `fpscap` command.
-- Same hook rules as Ping: installed once, transparent whenever the value is 0.
do
local connect, COL, make = H.connect, H.COL, H.make
local page = H.larpPage

_G.TwinkFakeFps = _G.TwinkFakeFps or 0 -- 0 = off; read live by the hook + the overlay

-- the number for one fps-named key: peaks sit just above the live wobble, one decimal like
-- the games that report it
local function fakeFor(key, fake)
	local k = key:lower()
	local v = (k:find("top") or k:find("max") or k:find("peak")) and (fake + 1) or (fake + (math.random() * 2 - 1))
	return math.floor(v * 10 + 0.5) / 10
end

-- exact names only: "ping" is the tail of too many unrelated words (mapping, jumping...)
local PING_KEYS = {
	ping = true, networkping = true, currentping = true, avgping = true,
	averageping = true, serverping = true, latency = true,
}

-- the fake ping in the same unit the game used: games send ms (139.16) or seconds (0.139)
local function fakePing(orig, ms)
	local v = ms + (math.random() * 4 - 2)
	if orig > 0 and orig < 5 then
		return v / 1000
	end
	return math.floor(v * 10 + 0.5) / 10
end

-- a copy of `t` with its fps/ping numbers swapped, or nil if it has none
local function spoofTable(t, fps, ping)
	local copy
	for k, v in pairs(t) do
		if type(k) == "string" and type(v) == "number" then
			local lk = k:lower()
			local new
			if fps > 0 and lk:find("fps") then
				new = fakeFor(k, fps)
			elseif ping > 0 and PING_KEYS[lk] then
				new = fakePing(v, ping)
			end
			if new then
				copy = copy or table.clone(t)
				copy[k] = new
			end
		end
	end
	return copy
end

local haveHook = hookmetamethod and getnamecallmethod
-- versioned guard: a re-executed hub with a newer hook installs it over an older one
-- (the older one is still chained underneath, but it only ever answered GetRealPhysicsFPS)
if haveHook and _G.TwinkFpsHook ~= 3 then
	_G.TwinkFpsHook = 3
	pcall(function()
		local old
		old = hookmetamethod(game, "__namecall", function(self, ...)
			local fps = _G.TwinkFakeFps or 0
			local ping = _G.TwinkFakePingMs or 0
			if fps > 0 or ping > 0 then
				local method = getnamecallmethod()
				if method == "GetRealPhysicsFPS" then
					if fps > 0 then
						return fps + (math.random() * 2 - 1)
					end
				elseif (method == "FireServer" or method == "InvokeServer")
					and not (checkcaller and checkcaller())
				then
					local args = table.pack(...)
					local changed = false
					for i = 1, args.n do
						if type(args[i]) == "table" then
							local copy = spoofTable(args[i], fps, ping)
							if copy then
								args[i], changed = copy, true
							end
						end
					end
					if changed then
						return old(self, table.unpack(args, 1, args.n))
					end
				end
			end
			return old(self, ...)
		end)
	end)
end

H.row(page, 164, "FPS Spoofer")
local fpsStatus = make("TextLabel", {
	Size = UDim2.new(1, 0, 0, 18),
	Position = UDim2.new(0, 0, 0, 224),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	TextSize = 12,
	TextColor3 = COL.sub,
	Text = "off",
	TextXAlignment = Enum.TextXAlignment.Left,
}, page)

local fpsBox = make("TextBox", {
	Size = UDim2.new(1, 0, 0, 28),
	Position = UDim2.new(0, 0, 0, 192),
	BackgroundColor3 = COL.element,
	Font = Enum.Font.Gotham,
	TextSize = 13,
	TextColor3 = COL.text,
	PlaceholderText = "fps (blank = off)",
	PlaceholderColor3 = COL.sub,
	Text = "",
	ClearTextOnFocus = false,
	BorderSizePixel = 0,
}, page)
H.round(fpsBox, 6)

-- digits only, same guard-flag trick as the ping box
local filtering = false
connect(fpsBox:GetPropertyChangedSignal("Text"), function()
	if filtering then
		return
	end
	local digits = fpsBox.Text:gsub("%D", "")
	if digits ~= fpsBox.Text then
		filtering = true
		fpsBox.Text = digits
		filtering = false
	end
end)

connect(fpsBox.FocusLost, function(enter)
	if not enter then
		return
	end
	local txt = fpsBox.Text:gsub("%s+", "")
	if txt == "" or txt == "0" then
		_G.TwinkFakeFps = 0
		fpsBox.Text = ""
		fpsStatus.Text = "off"
		return
	end
	local n = tonumber(txt)
	if not n then
		fpsStatus.Text = "enter a number (e.g. 240)"
		return
	end
	n = math.clamp(math.floor(n + 0.5), 1, 9999)
	_G.TwinkFakeFps = n
	fpsBox.Text = tostring(n)
	if H.fpsRepaint then
		H.fpsRepaint()
	end
	fpsStatus.Text = haveHook and ("showing %d fps (overlay, game fps text + what the game reports)"):format(n)
		or ("showing %d fps (overlay + game fps text; no hookmetamethod)"):format(n)
end)

-- ---- rewrite the game's own FPS / ping text ----
-- matches "FPS: 238.9", "Top FPS: 240.5", "FPS 60", "Ping: 136.8 ms" -- but not "FPS Limiter"
-- or "Ping Spoofer" (a number has to follow)
local Players, player = H.Players, H.player
local written = setmetatable({}, { __mode = "k" }) -- label -> the text WE last wrote

local function fmt(num, v)
	return num:find(".", 1, true) and ("%.1f"):format(v) or tostring(math.floor(v + 0.5))
end

local function spoofText(t, fps, ping)
	if fps > 0 then
		local pre, num, post = t:match("^(.-[Ff][Pp][Ss]:?%s*)(%d[%d%.]*)(.*)$")
		if pre then
			-- "Top FPS" sits just above the live wobble so it reads like a real peak
			local v = pre:lower():find("top") and (fps + 1) or (fps + (math.random() * 2 - 1))
			return pre .. fmt(num, v) .. post
		end
	end
	if ping > 0 then
		local pre, num, post = t:match("^(.-[Pp][Ii][Nn][Gg]:?%s*)(%d[%d%.]*)(.*)$")
		if pre then
			return pre .. fmt(num, ping + (math.random() * 4 - 2)) .. post
		end
	end
	return nil
end

local function apply(label)
	local fps, ping = _G.TwinkFakeFps or 0, _G.TwinkFakePingMs or 0
	if (fps <= 0 and ping <= 0) or label.Text == written[label] then
		return -- off, or this change is our own write coming back around
	end
	local new = spoofText(label.Text, fps, ping)
	if new then
		written[label] = new
		label.Text = new
	end
end

local hooked = setmetatable({}, { __mode = "k" })
local function watch(o)
	if hooked[o] or not (o:IsA("TextLabel") or o:IsA("TextButton") or o:IsA("TextBox")) then
		return
	end
	hooked[o] = true
	-- plain :Connect: the label's own lifetime owns it, so it goes away when the label does
	o:GetPropertyChangedSignal("Text"):Connect(function()
		apply(o)
	end)
	apply(o)
end

-- your character (head signs etc.): every text object, since the game owns their wording
local function watchChar(char)
	for _, o in ipairs(char:GetDescendants()) do
		watch(o)
	end
	connect(char.DescendantAdded, watch)
end
if player.Character then
	watchChar(player.Character)
end
connect(player.CharacterAdded, watchChar)

-- PlayerGui: only fps/ping-ish labels (by name or text), so we don't hook every label in the game
local function statish(s)
	s = s:lower()
	return s:find("fps") or s:find("ping")
end
local function watchGuiItem(o)
	if (o:IsA("TextLabel") or o:IsA("TextButton")) and (statish(o.Name) or statish(tostring(o.Text))) then
		watch(o)
	end
end
task.spawn(function()
	local pg = player:WaitForChild("PlayerGui", 30)
	if not pg then
		return
	end
	for _, o in ipairs(pg:GetDescendants()) do
		watchGuiItem(o)
	end
	connect(pg.DescendantAdded, watchGuiItem)
end)

-- turning it on (or changing the number) repaints right away instead of waiting for the game
H.fpsRepaint = function()
	for o in pairs(hooked) do
		if o.Parent then
			written[o] = nil
			apply(o)
		end
	end
end
end -- FPS scope

-- ========== AUTO TAB ==========
-- Auto Hold: while on, holds the left mouse button down. Input into Roblox is executor-
-- dependent, so we try several methods and use the first the executor actually exposes:
--   1. mouse1press / mouse1release  (true hold: press down once, release once -- no loop)
--   2. mouse1click                  (no hold API: rapid-click every frame as a stand-in)
--   3. VirtualUser:Button1Down/Up   (momentary -> re-asserted every frame while held)
--   4. VirtualInputManager          (momentary -> re-asserted every frame while held)
-- Executor input helpers live in the bare env on some executors and only in getgenv() on
-- others, so we look in both. The status line names the live method so a game/executor that
-- ignores virtual input is obvious instead of silently doing nothing.
-- Toggleable from the switch, the `autohold` / `ah` command, or a rebindable key (chip below).
-- Released on toggle-off and on hub unload so the button is never left stuck down.
do
local COL, make, round, click, connect = H.COL, H.make, H.round, H.click, H.connect
local RunService, UIS, player = H.RunService, H.UIS, H.player
local page = H.autoPage

-- executor globals, from the bare env or getgenv() (whichever has them)
local genv = (getgenv and getgenv()) or {}
local m1press = mouse1press or genv.mouse1press
local m1release = mouse1release or genv.mouse1release
local m1click = mouse1click or genv.mouse1click

local VirtualUser
pcall(function() VirtualUser = game:GetService("VirtualUser") end)

local function pickMethod()
	if m1press and m1release then return "press" end
	if m1click then return "click" end
	if VirtualUser then return "vu" end
	local ok = pcall(game.GetService, game, "VirtualInputManager")
	if ok then return "vim" end
	return nil
end

local METHOD_LABEL = {
	press = "mouse1press (hold)",
	click = "mouse1click (rapid)",
	vu = "VirtualUser",
	vim = "VirtualInputManager",
}

-- press/release the button once with the chosen method; returns true on success
local function send(method, down)
	if method == "press" then
		return pcall(down and m1press or m1release)
	elseif method == "click" then
		return down and pcall(m1click) or true -- clicks are momentary; nothing to release
	elseif method == "vu" then
		local cam = workspace.CurrentCamera
		local cf = cam and cam.CFrame or CFrame.new()
		return pcall(function()
			if down then
				VirtualUser:Button1Down(Vector2.new(0, 0), cf)
			else
				VirtualUser:Button1Up(Vector2.new(0, 0), cf)
			end
		end)
	elseif method == "vim" then
		local ok, vim = pcall(game.GetService, game, "VirtualInputManager")
		if not ok or not vim then return false end
		local m = player:GetMouse()
		return pcall(function()
			vim:SendMouseButtonEvent(m.X, m.Y, 0, down, game, 0)
		end)
	end
	return false
end

local available = pickMethod()
local UNSUPPORTED = "unsupported: no virtual-input API found in this executor"

H.row(page, 0, "Auto Hold")
local status = make("TextLabel", {
	Size = UDim2.new(1, 0, 0, 18),
	Position = UDim2.new(0, 0, 0, 28),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	TextSize = 12,
	TextColor3 = COL.sub,
	Text = available and "off" or UNSUPPORTED,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextWrapped = true,
}, page)

-- RGB state light (replaces the toggle switch): red = off, green = on. Toggled by the key
-- below or the autohold command -- clicking a GUI switch moved the real mouse onto the hub,
-- so the held click landed on the menu instead of the game.
local LIGHT_OFF = Color3.fromRGB(221, 71, 71)
local LIGHT_ON = Color3.fromRGB(80, 200, 110)
local light = make("Frame", {
	Size = UDim2.new(0, 16, 0, 16),
	Position = UDim2.new(1, -24, 0, 3),
	BackgroundColor3 = LIGHT_OFF,
	BorderSizePixel = 0,
}, page)
round(light, 8)
make("UIStroke", { Color = COL.stroke, Thickness = 1 }, light)
local function setLight(on)
	light.BackgroundColor3 = on and LIGHT_ON or LIGHT_OFF
end

local held, conn, holdGen = false, nil, 0 -- holdGen invalidates a stale loop after a quick off/on

H.autoHoldRelease = function() -- cleanup hook calls this so we never leave the button stuck down
	holdGen += 1 -- any loop/spawn from a previous enable sees the mismatch and stops
	if conn then
		conn:Disconnect()
		conn = nil
	end
	if held then
		held = false
		if available then
			send(available, false)
		end
	end
end

-- single enable/disable path; the key and the autohold command both call this
local function setHold(state)
	if not state then
		H.autoHoldRelease()
		status.Text = available and "off" or UNSUPPORTED
		setLight(false)
		return
	end
	if not available then
		status.Text = UNSUPPORTED
		setLight(false)
		return
	end
	held = true
	holdGen += 1
	local gen = holdGen
	setLight(true)
	local ok = send(available, true)

	if available ~= "press" then
		-- momentary methods (mouse1click / VirtualUser / VirtualInputManager) send one event, so
		-- re-assert every frame to stay held
		conn = connect(RunService.Heartbeat, function()
			if held and holdGen == gen then
				send(available, true)
			end
		end)
		status.Text = ok and ("holding left click via " .. METHOD_LABEL[available])
			or ("tried " .. METHOD_LABEL[available] .. " but it errored")
		return
	end

	-- mouse1press is a true button-down and stays held on its own -- but a real left click, or an
	-- engine/respawn hiccup, can quietly release it (button goes up while our light stays green).
	-- Re-pressing EVERY frame reads as rapid clicking, so instead we watch the button state and
	-- re-press ONLY when it's actually found UP. If the executor doesn't expose that state, fall
	-- back to a gentle 1s re-assert so a drop recovers within a second without rapid clicking.
	status.Text = ok and "holding left click via mouse1press (hold)"
		or "tried mouse1press but it errored"
	task.spawn(function()
		task.wait() -- let the first press register before probing the button state
		if not held or holdGen ~= gen then
			return
		end
		local reflects = false
		pcall(function()
			reflects = UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
		end)
		if reflects then
			conn = connect(RunService.Heartbeat, function()
				if not held or holdGen ~= gen then
					return
				end
				local down = false
				pcall(function()
					down = UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
				end)
				if not down then
					send("press", true) -- re-hold after a real click or a random release
				end
			end)
			status.Text = "holding left click via mouse1press (auto re-holds if released)"
		else
			status.Text = "holding left click via mouse1press (re-held every 1s)"
			while held and holdGen == gen do
				task.wait(1)
				if held and holdGen == gen then
					send("press", true)
				end
			end
		end
	end)
end

-- rebindable toggle key (same bind system as Fly: the key maps to the `autohold` command)
local awaitingAutoKey = false
H.row(page, 56, "Toggle key")
local autoKeyBtn = make("TextButton", {
	Size = UDim2.new(0, 90, 0, 26),
	Position = UDim2.new(1, -90, 0, 54),
	BackgroundColor3 = COL.element,
	Font = Enum.Font.GothamMedium,
	TextSize = 12,
	TextColor3 = COL.text,
	Text = "-", -- H.refreshKeys() paints the real bind at startup
	AutoButtonColor = false,
	BorderSizePixel = 0,
}, page)
round(autoKeyBtn, 6)
H.keyRefreshers[#H.keyRefreshers + 1] = function()
	if not awaitingAutoKey then
		autoKeyBtn.Text = H.keyFor("autohold")
	end
end
connect(autoKeyBtn.MouseButton1Click, function()
	click()
	awaitingAutoKey = true
	autoKeyBtn.Text = "press key"
end)
connect(UIS.InputBegan, function(i)
	if not awaitingAutoKey or i.UserInputType ~= Enum.UserInputType.Keyboard then
		return
	end
	local kc = i.KeyCode
	local ignore = {
		Enum.KeyCode.LeftShift, Enum.KeyCode.RightShift,
		Enum.KeyCode.LeftControl, Enum.KeyCode.RightControl,
		Enum.KeyCode.LeftAlt, Enum.KeyCode.RightAlt, Enum.KeyCode.Unknown,
	}
	for _, m in ipairs(ignore) do
		if kc == m then
			return
		end
	end
	awaitingAutoKey = false
	H.setBind("autohold", kc.Name)
end)

-- exported so the `autohold` command and a bound key drive the same toggle + state; both
-- entry points go through setHold, which also repaints the RGB light, so they stay in sync.
H.AutoHold = {
	toggle = function()
		setHold(not held)
	end,
	isOn = function()
		return held
	end,
	available = function()
		return available
	end,
}
end -- Auto scope

-- ========== UNIVERSAL TAB ==========
-- Client-side aimlock: points YOUR OWN camera at the nearest valid player to your crosshair,
-- aiming at their Head. It only moves your camera, so it works on any game -- no server script.
-- Two independent, rebindable keys drive it: a TOGGLE key (press to keep it on/off) and a HOLD
-- key (locks only while held). Team Check skips players on your own team. The aim runs on a
-- render step bound just after the default camera so it reliably overrides it.
do
local COL, make, round, click, connect = H.COL, H.make, H.round, H.click, H.connect
local RunService, UIS, player, Players = H.RunService, H.UIS, H.player, H.Players
local gui, guiHost = H.gui, H.guiHost
-- the tab page is only ~122px tall; wrap the controls in a scroll frame so the lower rows
-- (hold key, team check) never clip. Everything below parents into `page`.
local page = make("ScrollingFrame", {
	Size = UDim2.new(1, 0, 1, 0),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 3,
	ScrollBarImageColor3 = COL.sub,
	CanvasSize = UDim2.new(0, 0, 0, 280),
}, H.universalPage)

local Aim = {
	toggledOn = false, -- flipped by the switch / toggle key / aimlock command
	holding = false,   -- true while the hold key is down
	teamCheck = true,
	wallCheck = true,  -- raycast: don't lock onto a target behind a wall
	fov = 200,         -- lock radius: max pixels from the crosshair to be eligible
	smoothness = 0.5,  -- 0 = instant snap, higher = slower/smoother (capped ~0.95)
	showCircle = true, -- draw the FOV ring on screen
	-- key/mouse bindings, each a descriptor table or nil:
	--   { kind = "key",   code = Enum.KeyCode }        or
	--   { kind = "mouse", type = Enum.UserInputType }   (MouseButton1/2/3)
	toggleInput = nil, -- press to flip on/off
	holdInput = nil,   -- locks while held
}

-- a short readable label for a binding descriptor ("E", "M1", "-" ...)
local function inputName(desc)
	if not desc then return "-" end
	if desc.kind == "mouse" then
		if desc.type == Enum.UserInputType.MouseButton1 then return "M1" end
		if desc.type == Enum.UserInputType.MouseButton2 then return "M2" end
		if desc.type == Enum.UserInputType.MouseButton3 then return "M3" end
		return "Mouse"
	end
	return desc.code and desc.code.Name or "-"
end

local camera = workspace.CurrentCamera
connect(workspace:GetPropertyChangedSignal("CurrentCamera"), function()
	camera = workspace.CurrentCamera
end)

-- on-screen FOV ring: shows the lock radius, centred on the crosshair. Its own ScreenGui with
-- IgnoreGuiInset so (0.5,0.5) lands on the true viewport centre (where WorldToViewportPoint
-- measures from). Diameter = 2 * lock radius.
local fovGui = make("ScreenGui", {
	Name = "AimFovGui",
	IgnoreGuiInset = true,
	ResetOnSpawn = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, guiHost)
local fovCircle = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0.5, 0),
	Size = UDim2.new(0, Aim.fov * 2, 0, Aim.fov * 2),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
}, fovGui)
make("UICorner", { CornerRadius = UDim.new(1, 0) }, fovCircle)
local fovStroke = make("UIStroke", { Color = COL.accent, Thickness = 1.5, Transparency = 0.15 }, fovCircle)
H.themeRefreshers[#H.themeRefreshers + 1] = function()
	fovStroke.Color = COL.accent
end
local function updateCircle()
	fovCircle.Size = UDim2.new(0, Aim.fov * 2, 0, Aim.fov * 2)
	fovGui.Enabled = Aim.showCircle
end
updateCircle()

-- target must be alive, have a Head, not be us, and (optionally) not share our team
local function headOf(plr)
	local char = plr.Character
	if not char then return nil end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then return nil end
	return char:FindFirstChild("Head")
end

local function friendly(plr)
	if not Aim.teamCheck then return false end
	if player.Neutral or plr.Neutral then return false end
	return player.Team ~= nil and plr.Team == player.Team
end

-- clear line of sight from the camera to the target's head? Ray excludes our own character and
-- the target's, so any hit in between is a wall/obstacle -> blocked.
local function visible(head)
	local cam = camera
	if not cam then return true end
	local origin = cam.CFrame.Position
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character, head.Parent }
	local result = workspace:Raycast(origin, head.Position - origin, params)
	return result == nil
end

-- nearest valid player to the crosshair: on screen, within the lock radius, and (optionally)
-- not a teammate and not behind a wall
local function pickTarget()
	local cam = camera
	if not cam then return nil end
	local centre = cam.ViewportSize / 2
	local best, bestDist = nil, math.huge
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= player and not friendly(plr) then
			local head = headOf(plr)
			if head then
				local sp, onScreen = cam:WorldToViewportPoint(head.Position)
				if onScreen and sp.Z > 0 then
					local d = (Vector2.new(sp.X, sp.Y) - centre).Magnitude
					if d <= Aim.fov and d < bestDist and (not Aim.wallCheck or visible(head)) then
						best, bestDist = head, d
					end
				end
			end
		end
	end
	return best
end

-- bind/unbind the aim render step based on whether anything is engaging it
local BIND = "TTCHAimlock"
local bound = false
local function aimStep(dt)
	if not gui.Parent then -- hub was unloaded; stop driving the camera
		pcall(function() RunService:UnbindFromRenderStep(BIND) end)
		bound = false
		return
	end
	local cam = camera
	local target = pickTarget()
	if cam and target then
		local goal = CFrame.new(cam.CFrame.Position, target.Position)
		local s = Aim.smoothness
		if s <= 0 then
			cam.CFrame = goal -- instant snap
		else
			-- frame-rate-independent ease: keep fraction `s` of the gap per 1/60s frame
			local alpha = 1 - s ^ ((dt or 1 / 60) * 60)
			cam.CFrame = cam.CFrame:Lerp(goal, alpha)
		end
	end
end
local function ensureBind()
	local want = Aim.toggledOn or Aim.holding
	if want and not bound then
		-- +1 over the default camera's priority so our CFrame wins for the frame
		RunService:BindToRenderStep(BIND, Enum.RenderPriority.Camera.Value + 1, aimStep)
		bound = true
	elseif not want and bound then
		pcall(function() RunService:UnbindFromRenderStep(BIND) end)
		bound = false
	end
end

H.row(page, 0, "Aimlock")
local status = make("TextLabel", {
	Size = UDim2.new(1, 0, 0, 18),
	Position = UDim2.new(0, 0, 0, 28),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	TextSize = 12,
	TextColor3 = COL.sub,
	Text = "off",
	TextXAlignment = Enum.TextXAlignment.Left,
	TextWrapped = true,
}, page)

local function describe()
	if Aim.holding then return "locking (hold key)" end
	if Aim.toggledOn then return "locking (toggled on)" end
	return "off"
end
local function refreshStatus()
	status.Text = describe()
end

-- makeSwitch returns (setter, toggle); we only need the toggle (fired by the key/command)
local _, fireToggle = H.makeSwitch(page, 0, false, function(state)
	Aim.toggledOn = state
	ensureBind()
	refreshStatus()
end)

-- TOGGLE key: handled locally (not the hub bind system) so a mouse button can bind to it too.
-- Press it to flip on/off. The `aimlock`/`aim` chat command still toggles the same state.
local awaitingToggleKey = false
H.row(page, 52, "Toggle key")
local toggleKeyBtn = make("TextButton", {
	Size = UDim2.new(0, 90, 0, 26),
	Position = UDim2.new(1, -90, 0, 50),
	BackgroundColor3 = COL.element,
	Font = Enum.Font.GothamMedium,
	TextSize = 12,
	TextColor3 = COL.text,
	Text = "-",
	AutoButtonColor = false,
	BorderSizePixel = 0,
}, page)
round(toggleKeyBtn, 6)
local function refreshToggleKey()
	if not awaitingToggleKey then
		toggleKeyBtn.Text = inputName(Aim.toggleInput)
	end
end
connect(toggleKeyBtn.MouseButton1Click, function()
	click()
	awaitingToggleKey = true
	toggleKeyBtn.Text = "press key / mouse"
end)

-- HOLD key: locks only while held (needs the release event too). Accepts a key or mouse button.
local awaitingHoldKey = false
H.row(page, 84, "Hold key")
local holdKeyBtn = make("TextButton", {
	Size = UDim2.new(0, 90, 0, 26),
	Position = UDim2.new(1, -90, 0, 82),
	BackgroundColor3 = COL.element,
	Font = Enum.Font.GothamMedium,
	TextSize = 12,
	TextColor3 = COL.text,
	Text = "-",
	AutoButtonColor = false,
	BorderSizePixel = 0,
}, page)
round(holdKeyBtn, 6)
local function refreshHoldKey()
	if not awaitingHoldKey then
		holdKeyBtn.Text = inputName(Aim.holdInput)
	end
end
connect(holdKeyBtn.MouseButton1Click, function()
	click()
	awaitingHoldKey = true
	holdKeyBtn.Text = "press key / mouse"
end)

-- Team check switch
H.row(page, 116, "Team check (skip teammates)")
H.makeSwitch(page, 116, true, function(state)
	Aim.teamCheck = state
end)

-- Wall check switch
H.row(page, 148, "Wall check (skip behind walls)")
H.makeSwitch(page, 148, true, function(state)
	Aim.wallCheck = state
end)

-- Lock radius: how close to the crosshair (in pixels) a player must be to get locked
H.row(page, 180, "Lock radius (px)")
local fovBox = make("TextBox", {
	Size = UDim2.new(0, 90, 0, 26),
	Position = UDim2.new(1, -90, 0, 178),
	BackgroundColor3 = COL.element,
	Font = Enum.Font.Gotham,
	TextSize = 13,
	TextColor3 = COL.text,
	Text = tostring(Aim.fov),
	ClearTextOnFocus = false,
	BorderSizePixel = 0,
}, page)
round(fovBox, 6)
connect(fovBox.FocusLost, function()
	local n = tonumber(fovBox.Text)
	if n then
		Aim.fov = math.clamp(math.floor(n + 0.5), 10, 2000)
	end
	fovBox.Text = tostring(Aim.fov)
	updateCircle() -- resize the ring to match
end)

-- Show FOV circle switch
H.row(page, 212, "Show FOV circle")
H.makeSwitch(page, 212, true, function(state)
	Aim.showCircle = state
	updateCircle()
end)

-- Smoothness: 0 = instant snap, up to 0.95 = very smooth glide
H.row(page, 244, "Smoothness (0-0.95)")
local smBox = make("TextBox", {
	Size = UDim2.new(0, 90, 0, 26),
	Position = UDim2.new(1, -90, 0, 242),
	BackgroundColor3 = COL.element,
	Font = Enum.Font.Gotham,
	TextSize = 13,
	TextColor3 = COL.text,
	Text = tostring(Aim.smoothness),
	ClearTextOnFocus = false,
	BorderSizePixel = 0,
}, page)
round(smBox, 6)
connect(smBox.FocusLost, function()
	local n = tonumber(smBox.Text)
	if n then
		Aim.smoothness = math.clamp(n, 0, 0.95)
	end
	smBox.Text = tostring(Aim.smoothness)
end)

local MOD_IGNORE = {
	Enum.KeyCode.LeftShift, Enum.KeyCode.RightShift,
	Enum.KeyCode.LeftControl, Enum.KeyCode.RightControl,
	Enum.KeyCode.LeftAlt, Enum.KeyCode.RightAlt, Enum.KeyCode.Unknown,
}
local function isMod(kc)
	for _, m in ipairs(MOD_IGNORE) do
		if kc == m then return true end
	end
	return false
end

-- does input event `i` match a stored binding descriptor?
local function inputMatches(i, desc)
	if not desc then return false end
	if desc.kind == "mouse" then
		return i.UserInputType == desc.type
	end
	return i.UserInputType == Enum.UserInputType.Keyboard and i.KeyCode == desc.code
end

-- turn an InputBegan into a binding descriptor, or nil if it can't be bound (modifier/other)
local function descFromInput(i)
	local t = i.UserInputType
	if t == Enum.UserInputType.Keyboard then
		if isMod(i.KeyCode) then return nil end
		return { kind = "key", code = i.KeyCode }
	elseif t == Enum.UserInputType.MouseButton1
		or t == Enum.UserInputType.MouseButton2
		or t == Enum.UserInputType.MouseButton3 then
		return { kind = "mouse", type = t }
	end
	return nil
end

connect(UIS.InputBegan, function(i, gameProcessed)
	-- capturing a rebind: grab the key/mouse button and don't let it trigger anything else
	if awaitingToggleKey then
		local d = descFromInput(i)
		if not d then return end
		awaitingToggleKey = false
		Aim.toggleInput = d
		refreshToggleKey()
		return
	end
	if awaitingHoldKey then
		local d = descFromInput(i)
		if not d then return end
		awaitingHoldKey = false
		Aim.holdInput = d
		refreshHoldKey()
		return
	end
	if UIS:GetFocusedTextBox() then
		return -- don't fire while typing in a box
	end
	if inputMatches(i, Aim.toggleInput) then
		fireToggle()
	end
	if inputMatches(i, Aim.holdInput) then
		Aim.holding = true
		ensureBind()
		refreshStatus()
	end
end)

connect(UIS.InputEnded, function(i)
	if inputMatches(i, Aim.holdInput) then
		Aim.holding = false
		ensureBind()
		refreshStatus()
	end
end)

-- exported so the `aimlock` command (and a bound toggle key) drive the same state
H.Aimlock = {
	toggle = fireToggle,
	isOn = function()
		return Aim.toggledOn
	end,
	stop = function() -- cleanup hook: drop the camera lock and remove the FOV ring
		Aim.toggledOn, Aim.holding = false, false
		ensureBind()
		if fovGui then
			fovGui:Destroy()
		end
	end,
}
end -- Universal scope

-- ========== LOGGING TAB ==========
-- Two log windows: Chat Logs and J/L Logs (joins/leaves). Opened from the Logging tab's
-- buttons, the `cl` command, or the `jll` command. Both loggers record from hub load whether
-- or not their window is open, so opening one later still shows everything since you executed.
-- Each log keeps the newest MAX_ENTRIES lines. Click a line to copy it.
--
-- About the "#"s: Roblox filters other players' messages on the SERVER, so this client only
-- ever receives their already-hashed text -- there is no unfiltered copy to read. Your OWN
-- message is local, though: it's captured here as you send it (before the filter), and once
-- the server's copy comes back, a hashed one shows "(others saw: ###)" next to your original.
-- Lines that arrive hashed are tagged [filtered].
do
local connect, COL, make, round, click, gui = H.connect, H.COL, H.make, H.round, H.click, H.gui
local Players, player = H.Players, H.player
local page = H.logPage

local MAX_ENTRIES = 500
local FILTER_HEX = "#E1A03C" -- amber: [filtered] tags
local JOIN_HEX = "#50C86E"
local LEAVE_HEX = "#DD4747"

local function hex(c)
	return "#" .. c:ToHex()
end

-- RichText escape for anything a player typed
local function esc(s)
	return (tostring(s):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;"))
end

-- TextChatService hands message text over pre-escaped for its RichText chat window
local function unesc(s)
	return (tostring(s):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&quot;", '"'):gsub("&apos;", "'"):gsub("&amp;", "&"))
end

local function stamp()
	return os.date("%I:%M:%S %p")
end

local function nameTag(plr, fallback)
	if plr then
		if plr.DisplayName ~= plr.Name then
			return plr.DisplayName .. " (@" .. plr.Name .. ")"
		end
		return plr.Name
	end
	return fallback or "?"
end

-- One log = an entry list + a lazily built window. Entries are { time, rich, plain }; the
-- row is (re)painted from them, so a chat entry can be updated after the server's copy lands.
local function newLog(key, title)
	local L = { entries = {}, order = 0, shown = false }

	local function render(e)
		if not L.scroll then
			return
		end
		local text = '<font color="' .. hex(COL.sub) .. '">[' .. e.time .. "]</font> " .. e.rich
		if e.row then
			e.row.Text = text
			return
		end
		L.order += 1
		e.row = make("TextButton", {
			Name = "Log_" .. L.order,
			Size = UDim2.new(1, -5, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Font = Enum.Font.Gotham,
			TextSize = 12,
			TextColor3 = COL.text,
			RichText = true,
			Text = text,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			AutoButtonColor = false,
			LayoutOrder = L.order,
		}, L.scroll)
		-- plain :Connect, not the hub's connect: the row dies on Clear / overflow and takes it along
		e.row.MouseButton1Click:Connect(function()
			if setclipboard then
				pcall(setclipboard, "[" .. e.time .. "] " .. e.plain)
				H.notify({ title = title, text = "Line copied", kind = "success", duration = 1.5 })
			end
		end)
	end

	-- keep following the newest line, unless you've scrolled up to read
	local function atBottom()
		local s = L.scroll
		return s and s.CanvasPosition.Y >= s.AbsoluteCanvasSize.Y - s.AbsoluteWindowSize.Y - 30
	end
	local function toBottom()
		task.delay(0.05, function() -- AutomaticCanvasSize resizes a frame later
			local s = L.scroll
			if s then
				s.CanvasPosition = Vector2.new(0, math.max(0, s.AbsoluteCanvasSize.Y - s.AbsoluteWindowSize.Y))
			end
		end)
	end

	function L.add(e)
		e.time = e.time or stamp()
		local follow = atBottom()
		local list = L.entries
		list[#list + 1] = e
		if #list > MAX_ENTRIES then
			local old = table.remove(list, 1)
			if old.row then
				old.row:Destroy()
			end
		end
		render(e)
		if follow then
			toBottom()
		end
		if L.onChange then
			L.onChange()
		end
		return e
	end

	L.update = render

	function L.clear()
		for _, e in ipairs(L.entries) do
			if e.row then
				e.row:Destroy()
			end
		end
		L.entries = {}
		if L.onChange then
			L.onChange()
		end
	end

	local function headerBtn(text, x, parent)
		local b = make("TextButton", {
			Size = UDim2.new(0, 50, 0, 20),
			Position = UDim2.new(1, x, 0, 8),
			BackgroundColor3 = COL.element,
			Font = Enum.Font.GothamMedium,
			TextSize = 11,
			TextColor3 = COL.text,
			Text = text,
			AutoButtonColor = false,
			BorderSizePixel = 0,
		}, parent)
		round(b, 6)
		return b
	end

	local function build()
		local win = make("Frame", {
			Name = key,
			Size = UDim2.new(0, 420, 0, 320),
			Position = UDim2.new(0.5, -210, 0.5, -160),
			BackgroundColor3 = COL.bg,
			BorderSizePixel = 0,
			Active = true,
			Visible = false,
		}, gui)
		round(win, 10)
		make("UIStroke", { Color = COL.stroke, Thickness = 1 }, win)
		-- corner grip like the other windows; its UIScale is also what popIn/popOut animate,
		-- and the size is saved per window in the config
		H.makeResizable(win, 420, 320)

		local bar = make("TextLabel", {
			Size = UDim2.new(1, -180, 0, 34),
			Position = UDim2.new(0, 14, 0, 2),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamBold,
			TextSize = 15,
			TextColor3 = COL.text,
			Text = title,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, win)
		bar.Active = true

		-- close only hides: the logger keeps recording and the window reopens where it was
		H.chrome(win, {
			header = 40,
			title = bar,
			onClose = function()
				L.shown = false
				win.Visible = false
				if L.onChange then
					L.onChange()
				end
			end,
		})

		local copyBtn = headerBtn("Copy", -170, win)
		local clearBtn = headerBtn("Clear", -114, win)
		connect(copyBtn.MouseButton1Click, function()
			click()
			if not setclipboard then
				H.notify({ title = title, text = "No setclipboard in this executor", kind = "error" })
				return
			end
			local lines = {}
			for _, e in ipairs(L.entries) do
				lines[#lines + 1] = "[" .. e.time .. "] " .. e.plain
			end
			pcall(setclipboard, table.concat(lines, "\n"))
			H.notify({ title = title, text = #lines .. " lines copied", kind = "success" })
		end)
		connect(clearBtn.MouseButton1Click, function()
			click()
			L.clear()
		end)

		local scroll = make("ScrollingFrame", {
			Size = UDim2.new(1, -20, 1, -50),
			Position = UDim2.new(0, 10, 0, 40),
			BackgroundColor3 = COL.element,
			BorderSizePixel = 0,
			ScrollBarThickness = 4,
			ScrollBarImageColor3 = COL.sub,
			CanvasSize = UDim2.new(0, 0, 0, 0),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
		}, win)
		round(scroll, 6)
		make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, scroll)
		make("UIPadding", {
			PaddingTop = UDim.new(0, 8),
			PaddingBottom = UDim.new(0, 20),
			PaddingLeft = UDim.new(0, 8),
			PaddingRight = UDim.new(0, 8),
		}, scroll)

		L.win, L.scroll = win, scroll
		for _, e in ipairs(L.entries) do -- everything logged before the first open
			render(e)
		end
		H.makeDraggable(win, bar)
		H.animateAll(win)
	end

	function L.toggle()
		if not L.win then
			build()
		end
		L.shown = not L.shown
		if L.shown then
			L.win.Visible = true
			H.popIn(L.win)
			toBottom()
		else
			H.popOut(L.win, function()
				L.win.Visible = false
			end)
		end
		return title .. (L.shown and " opened" or " closed")
	end

	return L
end

local Chat = newLog("ChatLogsUI", "Chat Logs")
local JL = newLog("JLLogsUI", "J/L Logs")

-- ---------------- chat capture ----------------
local function looksFiltered(text)
	return text:find("##", 1, true) ~= nil
end

-- (re)build a chat entry's text from its fields
local function paintChat(e)
	local tag, plainTag = "", ""
	if e.channel then
		tag = '<font color="' .. hex(COL.sub) .. '">[' .. e.channel .. "]</font> "
		plainTag = "[" .. e.channel .. "] "
	end
	if e.filtered and not e.seenAs then
		tag = tag .. '<font color="' .. FILTER_HEX .. '">[filtered]</font> '
		plainTag = plainTag .. "[filtered] "
	end
	local body, plainBody = esc(e.text), e.text
	if e.seenAs then
		body = body .. ' <font color="' .. FILTER_HEX .. '">(others saw: ' .. esc(e.seenAs) .. ")</font>"
		plainBody = plainBody .. " (others saw: " .. e.seenAs .. ")"
	end
	if e.note then
		body = body .. ' <font color="' .. LEAVE_HEX .. '">(' .. esc(e.note) .. ")</font>"
		plainBody = plainBody .. " (" .. e.note .. ")"
	end
	local nameCol = e.mine and hex(COL.accent) or hex(COL.text)
	e.rich = tag .. '<b><font color="' .. nameCol .. '">' .. esc(e.who) .. ":</font></b> " .. body
	e.plain = plainTag .. e.who .. ": " .. plainBody
end

local function logChat(e)
	if e.filtered == nil then
		e.filtered = looksFiltered(e.text)
	end
	paintChat(e)
	return Chat.add(e)
end

-- your own messages, captured unfiltered as they're sent and waiting for the server's copy
local pendingQueue, pendingById = {}, {}

local function ownSent(text, id)
	if text == "" or text:sub(1, 1) == _G.prefix then
		return -- hub commands aren't chat
	end
	if id == "" then
		id = nil
	end
	if id and pendingById[id] then
		return -- already captured through the other signal
	end
	local last = pendingQueue[#pendingQueue]
	if not id and last and last.text == text and os.clock() - last.sentAt < 1 then
		return -- same line from the other signal, no id to match on
	end
	-- your original is never hashed; the server's copy decides that below
	local e = logChat({ who = nameTag(player), text = text, mine = true, filtered = false, sentAt = os.clock() })
	pendingQueue[#pendingQueue + 1] = e
	if id then
		e.id = id
		pendingById[id] = e
	end
end

-- the server's copy of your message came back: note what everyone else actually saw
local function ownDelivered(text, id, failNote)
	if text and text:sub(1, 1) == _G.prefix then
		return -- a hub command that went out visibly; not one of your pending lines
	end
	if id == "" then
		id = nil
	end
	local e = id and pendingById[id]
	if not e then
		-- oldest pending one still young enough to be this message
		while pendingQueue[1] and os.clock() - pendingQueue[1].sentAt > 15 do
			table.remove(pendingQueue, 1)
		end
		e = pendingQueue[1]
	end
	if not e then
		if text and text ~= "" and text:sub(1, 1) ~= _G.prefix then
			logChat({ who = nameTag(player), text = text, mine = true })
		end
		return
	end
	for i, p in ipairs(pendingQueue) do
		if p == e then
			table.remove(pendingQueue, i)
			break
		end
	end
	if e.id then
		pendingById[e.id] = nil
	end
	if failNote then
		e.note = failNote
	elseif text and text ~= e.text then
		e.seenAs = text
	end
	paintChat(e)
	Chat.update(e)
end

local function channelTag(ch)
	local n = ch and ch.Name or ""
	if n == "" or n == "RBXGeneral" then
		return nil
	elseif n:find("^RBXTeam") then
		return "team"
	elseif n:find("^RBXWhisper") then
		return "whisper"
	elseif n == "RBXSystem" then
		return "system"
	end
	return n
end

local TCS
pcall(function()
	TCS = game:GetService("TextChatService")
end)
local usesTCS = false
pcall(function()
	usesTCS = TCS and TCS.ChatVersion == Enum.ChatVersion.TextChatService
end)

if usesTCS then
	-- fires on THIS client with your text before it goes to the server's filter
	connect(TCS.SendingMessage, function(msg)
		pcall(function()
			ownSent(unesc(msg.Text), msg.MessageId)
		end)
	end)
	connect(TCS.MessageReceived, function(msg)
		pcall(function()
			local src = msg.TextSource
			if not src then
				return -- system lines (join/leave live in J/L Logs)
			end
			local text = unesc(msg.Text)
			local status = msg.Status
			if src.UserId == player.UserId then
				if status == Enum.TextChatMessageStatus.Sending then
					ownSent(text, msg.MessageId) -- the local echo: still unfiltered
				elseif status == nil or status == Enum.TextChatMessageStatus.Success then
					ownDelivered(text, msg.MessageId)
				else
					ownDelivered(nil, msg.MessageId, "not delivered: " .. status.Name)
				end
				return
			end
			local plr = Players:GetPlayerByUserId(src.UserId)
			logChat({ who = nameTag(plr, src.Name), text = text, channel = channelTag(msg.TextChannel) })
		end)
	end)
else
	-- legacy chat: your own line is raw on Chatted, everyone's filtered copy comes through
	-- OnMessageDoneFiltering (yours included, which is how a hashed one gets noted)
	connect(player.Chatted, function(msg)
		ownSent(msg)
	end)
	local events = game:GetService("ReplicatedStorage"):FindFirstChild("DefaultChatSystemChatEvents")
	local done = events and events:FindFirstChild("OnMessageDoneFiltering")
	if done then
		connect(done.OnClientEvent, function(data, channel)
			pcall(function()
				if type(data) ~= "table" or type(data.Message) ~= "string" then
					return
				end
				local plr = data.SpeakerUserId and Players:GetPlayerByUserId(data.SpeakerUserId)
					or (data.FromSpeaker and Players:FindFirstChild(data.FromSpeaker))
				if plr == player then
					ownDelivered(data.Message)
					return
				end
				local ch = data.OriginalChannel or channel
				logChat({
					who = nameTag(plr, data.FromSpeaker),
					text = data.Message,
					channel = (ch and ch ~= "All") and tostring(ch) or nil,
				})
			end)
		end)
	else
		-- no default chat remotes: fall back to each player's Chatted
		local function watch(plr)
			if plr ~= player then
				connect(plr.Chatted, function(msg)
					logChat({ who = nameTag(plr), text = msg })
				end)
			end
		end
		for _, p in ipairs(Players:GetPlayers()) do
			watch(p)
		end
		connect(Players.PlayerAdded, watch)
	end
end

-- ---------------- joins / leaves ----------------
local joins, leaves = 0, 0
local joinedAt = {} -- only for people we saw join, so "stayed" is never a guess

local function duration(sec)
	sec = math.floor(sec)
	if sec >= 3600 then
		return ("%dh %dm"):format(sec // 3600, (sec % 3600) // 60)
	elseif sec >= 60 then
		return ("%dm %ds"):format(sec // 60, sec % 60)
	end
	return sec .. "s"
end

JL.add({
	rich = '<font color="' .. hex(COL.sub) .. '">logging started - ' .. #Players:GetPlayers() .. " in server</font>",
	plain = "logging started - " .. #Players:GetPlayers() .. " in server",
})

connect(Players.PlayerAdded, function(plr)
	joins += 1
	joinedAt[plr] = os.clock()
	local age = ""
	pcall(function()
		age = " - account " .. plr.AccountAge .. " days old"
	end)
	local who = nameTag(plr)
	JL.add({
		rich = '<font color="' .. JOIN_HEX .. '"><b>+ joined</b></font> ' .. esc(who)
			.. '<font color="' .. hex(COL.sub) .. '">' .. esc(age) .. "</font>",
		plain = "+ joined " .. who .. age,
	})
end)

connect(Players.PlayerRemoving, function(plr)
	if plr == player then
		return
	end
	leaves += 1
	local stayed = ""
	if joinedAt[plr] then
		stayed = " - stayed " .. duration(os.clock() - joinedAt[plr])
		joinedAt[plr] = nil
	end
	local who = nameTag(plr)
	JL.add({
		rich = '<font color="' .. LEAVE_HEX .. '"><b>- left</b></font> ' .. esc(who)
			.. '<font color="' .. hex(COL.sub) .. '">' .. esc(stayed) .. "</font>",
		plain = "- left " .. who .. stayed,
	})
end)

-- ---------------- the Logging tab page ----------------
local function openRow(y, label, run)
	H.row(page, y, label)
	local status = make("TextLabel", {
		Size = UDim2.new(1, -100, 0, 18),
		Position = UDim2.new(0, 0, 0, y + 26),
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		TextSize = 12,
		TextColor3 = COL.sub,
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Left,
	}, page)
	local btn = make("TextButton", {
		Size = UDim2.new(0, 90, 0, 26),
		Position = UDim2.new(1, -90, 0, y + 6),
		BackgroundColor3 = COL.element,
		Font = Enum.Font.GothamMedium,
		TextSize = 12,
		TextColor3 = COL.text,
		Text = "Open",
		AutoButtonColor = false,
		BorderSizePixel = 0,
	}, page)
	round(btn, 6)
	connect(btn.MouseButton1Click, function()
		click()
		run()
	end)
	return status, btn
end

local refreshCounts -- forward: the buttons below call it before it's defined

-- the button label follows the window however it was opened/closed (button, command, red pill)
local function toggler(L)
	return function()
		local msg = L.toggle()
		refreshCounts()
		return msg
	end
end

local chatStatus, chatBtn = openRow(0, "Chat Logs", toggler(Chat))
local jlStatus, jlBtn = openRow(60, "J/L Logs", toggler(JL))

refreshCounts = function()
	chatStatus.Text = #Chat.entries .. " messages logged  (" .. _G.prefix .. "cl)"
	jlStatus.Text = joins .. " joins, " .. leaves .. " leaves  (" .. _G.prefix .. "jll)"
	chatBtn.Text = Chat.shown and "Close" or "Open"
	jlBtn.Text = JL.shown and "Close" or "Open"
end
Chat.onChange, JL.onChange = refreshCounts, refreshCounts
refreshCounts()

H.Logging = { toggleChat = toggler(Chat), toggleJL = toggler(JL), refresh = refreshCounts }
end -- Logging scope

-- ========== SETTINGS ==========
-- Cog (bottom-left) opens a panel for theming + config save/load.
-- Whole section is scoped in do..end to give ~30 locals back to the chunk; `hubLoadConfig`
-- is the only thing the outside world needs. Reading outer locals still works fine in here.
-- (Body left at its original indent to keep the diff readable.)
do
-- pulled out of H once, so the body below uses fast locals
local UIS, HttpService, connect, COL, ESPCOL, ClickTp = H.UIS, H.HttpService, H.connect, H.COL, H.ESPCOL, H.ClickTp
local Binds, themedRefs, themeRefreshers, make, round, gui = H.Binds, H.themedRefs, H.themeRefreshers, H.make, H.round, H.gui
local click, main, keyChip, selectTab, world = H.click, H.main, H.keyChip, H.selectTab, H.world
local Speed, Grav, Esp, Hitbox, Move, Fly = H.Speed, H.Grav, H.Esp, H.Hitbox, H.Move, H.Fly
-- Everything the hub writes lives under ONE folder in the executor's workspace:
--   twinkhub/config.json
--   twinkhub/themes/<name>.json
-- Paths are relative because that's all writefile gives us; the executor decides where
-- its workspace folder actually is on disk.
local HUB_DIR = "twinkhub"
local THEME_DIR = HUB_DIR .. "/themes"
local CONFIG_FILE = HUB_DIR .. "/config.json"

-- writefile/readfile/isfile are executor features; degrade to in-memory-only without them
local canSaveFiles = (writefile ~= nil and readfile ~= nil and isfile ~= nil)

-- writefile won't create parent folders, so make them before any write
local function ensureDirs()
	if not makefolder then
		return false
	end
	if isfolder and not isfolder(HUB_DIR) then
		pcall(makefolder, HUB_DIR)
	end
	if isfolder and not isfolder(THEME_DIR) then
		pcall(makefolder, THEME_DIR)
	end
	return true
end

-- One-time move from the old flat layout (twinkhub_config.json + twinkhub_themes/ sat
-- loose in the workspace root). Copy rather than trust a rename, then drop the original.
local function migrateOldFiles()
	if not canSaveFiles then
		return
	end
	ensureDirs()
	if isfile("twinkhub_config.json") and not isfile(CONFIG_FILE) then
		local ok, raw = pcall(readfile, "twinkhub_config.json")
		if ok and pcall(writefile, CONFIG_FILE, raw) and delfile then
			pcall(delfile, "twinkhub_config.json")
		end
	end
	if listfiles and isfolder and isfolder("twinkhub_themes") then
		local ok, files = pcall(listfiles, "twinkhub_themes")
		if ok then
			for _, f in ipairs(files) do
				local name = tostring(f):match("([^\\/]+%.json)$")
				if name and not isfile(THEME_DIR .. "/" .. name) then
					local ok2, raw = pcall(readfile, f)
					if ok2 then
						pcall(writefile, THEME_DIR .. "/" .. name, raw)
					end
				end
			end
		end
	end
end
pcall(migrateOldFiles)

local DEFAULT_COL, DEFAULT_ESPCOL = {}, {}
for k, v in pairs(COL) do
	DEFAULT_COL[k] = v
end
for k, v in pairs(ESPCOL) do
	DEFAULT_ESPCOL[k] = v
end

-- each role carries its own table: COL rows repaint existing UI via applyTheme,
-- ESPCOL rows need no repaint (the ESP loop re-reads them every frame)
local COLOR_ROLES = {
	{ key = "bg", label = "Background", tbl = COL },
	{ key = "element", label = "Elements", tbl = COL },
	{ key = "stroke", label = "Outline", tbl = COL },
	{ key = "accent", label = "Accent", tbl = COL },
	{ key = "on", label = "Toggle on", tbl = COL },
	{ key = "off", label = "Toggle off", tbl = COL },
	{ key = "text", label = "Text", tbl = COL },
	{ key = "sub", label = "Sub text", tbl = COL },
	{ key = "box", label = "ESP box", tbl = ESPCOL },
	{ key = "name", label = "ESP name", tbl = ESPCOL },
	{ key = "skeleton", label = "ESP skeleton", tbl = ESPCOL },
	{ key = "tracer", label = "ESP tracer", tbl = ESPCOL },
	{ key = "chams", label = "ESP chams", tbl = ESPCOL },
}

local function toHex(c)
	return string.format(
		"%02X%02X%02X",
		math.floor(c.R * 255 + 0.5),
		math.floor(c.G * 255 + 0.5),
		math.floor(c.B * 255 + 0.5)
	)
end

local function fromHex(s)
	s = tostring(s):gsub("#", ""):gsub("%s", "")
	if #s ~= 6 or s:match("%X") then
		return nil
	end
	local r, g, b = tonumber(s:sub(1, 2), 16), tonumber(s:sub(3, 4), 16), tonumber(s:sub(5, 6), 16)
	if not (r and g and b) then
		return nil
	end
	return Color3.fromRGB(r, g, b)
end

-- Enum.KeyCode[name] throws on a bad name, so resolve by scanning instead.
-- Case-insensitive so `bind fly x` and `bind fly LeftControl` both work.
local function keyFromName(name)
	if type(name) ~= "string" or name == "" then
		return nil
	end
	name = name:lower()
	for _, kc in ipairs(Enum.KeyCode:GetEnumItems()) do
		if kc.Name:lower() == name then
			return kc
		end
	end
	return nil
end

local function applyTheme()
	for _, ref in ipairs(themedRefs) do
		local c = COL[ref.role]
		if c and ref.obj then
			pcall(function()
				ref.obj[ref.prop] = c
			end)
		end
	end
	for _, fn in ipairs(themeRefreshers) do
		pcall(fn)
	end
end

local function gatherConfig()
	local colors, espColors = {}, {}
	for k, v in pairs(COL) do
		colors[k] = toHex(v)
	end
	for k, v in pairs(ESPCOL) do
		espColors[k] = toHex(v)
	end
	return {
		colors = colors,
		espColors = espColors,
		cframeSpeed = _G.CFrameSpeed,
		gravity = Grav.getCustom(),
		hitboxSize = Hitbox.getSize(),
		flySpeed = Fly.getSpeed(),
		walkSpeed = Move.getWalkSpeed(),
		jumpPower = Move.getJumpPower(),
		fov = world.fov,
		esp = Esp.get(),
		notifs = H.getNotifs and H.getNotifs() or false,
		friendToasts = H.getFriendToasts and H.getFriendToasts() or false,
		clickTp = {
			enabled = ClickTp.enabled,
			modifier = ClickTp.modifier.Name,
			key = ClickTp.key.Name,
		},
		binds = Binds,
		scales = H.scales,
	}
end

local refreshSettingsUI -- defined once the swatch rows exist

local function applyConfig(cfg)
	if type(cfg) ~= "table" then
		return
	end
	if type(cfg.colors) == "table" then
		for k, hex in pairs(cfg.colors) do
			if COL[k] ~= nil then
				local c = fromHex(hex)
				if c then
					COL[k] = c
				end
			end
		end
	end
	if type(cfg.espColors) == "table" then
		for k, hex in pairs(cfg.espColors) do
			if ESPCOL[k] ~= nil then
				local c = fromHex(hex)
				if c then
					ESPCOL[k] = c
				end
			end
		end
	end
	if tonumber(cfg.cframeSpeed) then
		_G.CFrameSpeed = math.clamp(tonumber(cfg.cframeSpeed), 0, 1000000)
		Speed.updateUI()
	end
	if tonumber(cfg.gravity) then
		Grav.setCustom(tonumber(cfg.gravity))
	end
	if tonumber(cfg.hitboxSize) then
		Hitbox.setSize(tonumber(cfg.hitboxSize))
	end
	if tonumber(cfg.flySpeed) then
		Fly.setSpeed(tonumber(cfg.flySpeed))
	end
	if tonumber(cfg.walkSpeed) then
		Move.setWalkSpeed(tonumber(cfg.walkSpeed))
	end
	if tonumber(cfg.jumpPower) then
		Move.setJumpPower(tonumber(cfg.jumpPower))
	end
	if type(cfg.scales) == "table" then
		for winName, v in pairs(cfg.scales) do
			if tonumber(v) then
				H.setScale(winName, v)
			end
		end
	end
	if tonumber(cfg.fov) then
		world.fov = math.clamp(tonumber(cfg.fov), 1, 120)
		world.fovBox.Text = tostring(world.fov)
		world.applyFov()
	end
	if type(cfg.esp) == "table" then
		Esp.set(cfg.esp)
	end
	-- notifs lives in the Extras scope (defined after this one) but applyConfig only ever
	-- runs at startup/Load, by which point H.setNotifs is published
	if type(cfg.notifs) == "boolean" and H.setNotifs then
		H.setNotifs(cfg.notifs)
	end
	if type(cfg.friendToasts) == "boolean" and H.setFriendToasts then
		H.setFriendToasts(cfg.friendToasts)
	end
	-- Only a NON-EMPTY binds table replaces the seeded defaults. An empty/missing one
	-- leaves K/C/G/X alone -- otherwise a config written before the defaults existed
	-- (or a stray `bind clear` + save) would wipe your keys on every load and there'd
	-- be no key left to open the menu with.
	local hasBinds = false
	if type(cfg.binds) == "table" then
		for _ in pairs(cfg.binds) do
			hasBinds = true
			break
		end
	end
	if hasBinds then
		for k in pairs(Binds) do
			Binds[k] = nil
		end
		for keyName, command in pairs(cfg.binds) do
			-- re-resolve the key so a garbage name in the file can't wedge the listener
			if type(command) == "string" and keyFromName(keyName) then
				Binds[keyName] = command
			end
		end
	end
	if type(cfg.clickTp) == "table" then
		if type(cfg.clickTp.enabled) == "boolean" then
			ClickTp.enabled = cfg.clickTp.enabled
		end
		local mk = keyFromName(cfg.clickTp.modifier)
		if mk then
			ClickTp.modifier = mk
		end
		local ck = keyFromName(cfg.clickTp.key)
		if ck then
			ClickTp.key = ck
		end
	end
	-- legacy configs stored these separately; fold them into Binds
	if cfg.toggleKey and keyFromName(cfg.toggleKey) then
		H.setBind("menu", cfg.toggleKey)
	end
	if cfg.flyKey and keyFromName(cfg.flyKey) then
		H.setBind("fly", cfg.flyKey)
	end
	applyTheme()
	H.refreshKeys() -- binds/keys may have changed
	if refreshSettingsUI then
		refreshSettingsUI()
	end
end

local function saveConfig()
	if not canSaveFiles then
		return false, "no file API"
	end
	ensureDirs() -- writefile fails if twinkhub/ doesn't exist yet
	local ok, err = pcall(function()
		writefile(CONFIG_FILE, HttpService:JSONEncode(gatherConfig()))
	end)
	return ok, err
end

local function loadConfig()
	if not canSaveFiles or not isfile(CONFIG_FILE) then
		return false, "no saved config"
	end
	local ok, cfg = pcall(function()
		return HttpService:JSONDecode(readfile(CONFIG_FILE))
	end)
	if not ok or type(cfg) ~= "table" then
		return false, "config unreadable"
	end
	applyConfig(cfg)
	return true
end

-- cog button, bottom-left of the panel
local cogBtn = make("TextButton", {
	Size = UDim2.new(0, 26, 0, 26),
	Position = UDim2.new(0, 8, 1, -32),
	BackgroundColor3 = COL.element,
	Font = Enum.Font.GothamBold,
	TextSize = 14,
	TextColor3 = COL.text,
	Text = "⚙",
	AutoButtonColor = false,
	BorderSizePixel = 0,
}, main)
round(cogBtn, 6)

local setFrame = make("Frame", {
	Name = "SettingsPanel",
	Size = UDim2.new(0, 320, 0, 340),
	Position = UDim2.new(0.5, -160, 0.5, -170),
	BackgroundColor3 = COL.bg,
	BorderSizePixel = 0,
	Visible = false,
	Active = true,
}, gui)
round(setFrame, 10)
make("UIStroke", { Color = COL.stroke, Thickness = 1 }, setFrame)
H.makeResizable(setFrame, 320, 340)

local setTitle = make("TextLabel", {
	Size = UDim2.new(1, -44, 0, 32),
	Position = UDim2.new(0, 12, 0, 2),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	TextSize = 15,
	TextColor3 = COL.text,
	Text = "Settings",
	TextXAlignment = Enum.TextXAlignment.Left,
}, setFrame)
setTitle.Active = true

local _, setCloseBtn = H.chrome(setFrame, {
	header = 38,
	title = setTitle,
	onClose = function()
		setFrame.Visible = false
	end,
})

connect(cogBtn.MouseButton1Click, function()
	click()
	if setFrame.Visible then
		H.popOut(setFrame, function()
			setFrame.Visible = false
		end)
	else
		setFrame.Visible = true
		H.popIn(setFrame)
	end
end)

local setScroll = make("ScrollingFrame", {
	Size = UDim2.new(1, -20, 1, -110),
	Position = UDim2.new(0, 10, 0, 38),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 4,
	ScrollBarImageColor3 = COL.sub,
	CanvasSize = UDim2.new(0, 0, 0, 0),
}, setFrame)
local setLayout = make("UIListLayout", {
	Padding = UDim.new(0, 6),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, setScroll)
make("UIPadding", {
	PaddingTop = UDim.new(0, 4),
	PaddingLeft = UDim.new(0, 4),
	PaddingRight = UDim.new(0, 4),
}, setScroll)

local setStatus = make("TextLabel", {
	Size = UDim2.new(1, -20, 0, 16),
	Position = UDim2.new(0, 10, 1, -22),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	TextSize = 11,
	TextColor3 = COL.sub,
	Text = canSaveFiles and ("Config: " .. CONFIG_FILE) or "No file API: settings won't persist",
	TextXAlignment = Enum.TextXAlignment.Left,
}, setFrame)

local swatches = {}

local function autoSave()
	if not canSaveFiles then
		return
	end
	local ok = saveConfig()
	setStatus.Text = ok and "Saved" or "Save failed"
end

-- ---------- colour picker popup ----------
-- Clicking a swatch opens this. Saturation/value square + hue strip, live-applied.
-- Everything lives in one table so we don't burn top-level locals (the chunk is near
-- Lua's 200-local cap).
local GuiService = game:GetService("GuiService")
local picker = { tbl = nil, key = nil, h = 0, s = 0, v = 0, dragSV = false, dragHue = false }

picker.frame = make("Frame", {
	Name = "ColorPicker",
	Size = UDim2.new(0, 230, 0, 216),
	Position = UDim2.new(0.5, 180, 0.5, -108),
	BackgroundColor3 = COL.bg,
	BorderSizePixel = 0,
	Visible = false,
	Active = true,
	ZIndex = 5,
}, gui)
round(picker.frame, 8)
make("UIStroke", { Color = COL.stroke, Thickness = 1 }, picker.frame)
H.makeResizable(picker.frame, 230, 216)

picker.title = make("TextLabel", {
	Size = UDim2.new(1, -24, 0, 24),
	Position = UDim2.new(0, 12, 0, 2),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	TextSize = 13,
	TextColor3 = COL.text,
	Text = "Colour",
	TextXAlignment = Enum.TextXAlignment.Left,
	ZIndex = 5,
}, picker.frame)
picker.title.Active = true

H.chrome(picker.frame, {
	header = 28,
	title = picker.title,
	onClose = function()
		picker.frame.Visible = false
	end,
})

-- SV square: hue-coloured base, white gradient across X (saturation),
-- black gradient down Y (value). Overlays are parented inline to save locals.
picker.sv = make("TextButton", {
	Size = UDim2.new(0, 200, 0, 116),
	Position = UDim2.new(0, 15, 0, 28),
	BackgroundColor3 = Color3.fromHSV(0, 1, 1),
	AutoButtonColor = false,
	Text = "",
	BorderSizePixel = 0,
	ClipsDescendants = true,
	ZIndex = 5,
}, picker.frame)
round(picker.sv, 5)

make("UIGradient", {
	Color = ColorSequence.new(Color3.new(1, 1, 1)),
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(1, 1),
	}),
}, make("Frame", {
	Size = UDim2.new(1, 0, 1, 0),
	BackgroundColor3 = Color3.new(1, 1, 1),
	BorderSizePixel = 0,
	ZIndex = 5,
}, picker.sv))

make("UIGradient", {
	Color = ColorSequence.new(Color3.new(0, 0, 0)),
	Rotation = 90,
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 0),
	}),
}, make("Frame", {
	Size = UDim2.new(1, 0, 1, 0),
	BackgroundColor3 = Color3.new(0, 0, 0),
	BorderSizePixel = 0,
	ZIndex = 6,
}, picker.sv))

picker.svDot = make("Frame", {
	Size = UDim2.new(0, 8, 0, 8),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0, 0, 0, 0),
	BackgroundColor3 = Color3.new(1, 1, 1),
	BorderSizePixel = 0,
	ZIndex = 7,
}, picker.sv)
round(picker.svDot, 4)
make("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 1 }, picker.svDot)

picker.hue = make("TextButton", {
	Size = UDim2.new(0, 200, 0, 14),
	Position = UDim2.new(0, 15, 0, 152),
	BackgroundColor3 = Color3.new(1, 1, 1),
	AutoButtonColor = false,
	Text = "",
	BorderSizePixel = 0,
	ZIndex = 5,
}, picker.frame)
round(picker.hue, 4)
make("UIGradient", {
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0.00, Color3.fromRGB(255, 0, 0)),
		ColorSequenceKeypoint.new(0.17, Color3.fromRGB(255, 255, 0)),
		ColorSequenceKeypoint.new(0.33, Color3.fromRGB(0, 255, 0)),
		ColorSequenceKeypoint.new(0.50, Color3.fromRGB(0, 255, 255)),
		ColorSequenceKeypoint.new(0.67, Color3.fromRGB(0, 0, 255)),
		ColorSequenceKeypoint.new(0.83, Color3.fromRGB(255, 0, 255)),
		ColorSequenceKeypoint.new(1.00, Color3.fromRGB(255, 0, 0)),
	}),
}, picker.hue)

picker.hueDot = make("Frame", {
	Size = UDim2.new(0, 3, 1, 4),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0, 0, 0.5, 0),
	BackgroundColor3 = Color3.new(1, 1, 1),
	BorderSizePixel = 0,
	ZIndex = 7,
}, picker.hue)
make("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 1 }, picker.hueDot)

picker.preview = make("Frame", {
	Size = UDim2.new(0, 34, 0, 24),
	Position = UDim2.new(0, 15, 0, 176),
	BackgroundColor3 = Color3.new(0, 0, 0),
	BorderSizePixel = 0,
	ZIndex = 5,
}, picker.frame)
round(picker.preview, 5)
-- same fixed grey as the swatches, so the preview stays visible at any colour
make("UIStroke", { Color = Color3.fromRGB(175, 180, 190), Thickness = 1 }, picker.preview)

picker.hex = make("TextBox", {
	Size = UDim2.new(0, 100, 0, 24),
	Position = UDim2.new(0, 55, 0, 176),
	BackgroundColor3 = COL.element,
	Font = Enum.Font.Gotham,
	TextSize = 12,
	TextColor3 = COL.text,
	Text = "#000000",
	PlaceholderText = "RRGGBB",
	PlaceholderColor3 = COL.sub,
	ClearTextOnFocus = false,
	BorderSizePixel = 0,
	ZIndex = 5,
}, picker.frame)
round(picker.hex, 5)

picker.done = make("TextButton", {
	Size = UDim2.new(0, 55, 0, 24),
	Position = UDim2.new(0, 160, 0, 176),
	BackgroundColor3 = COL.accent,
	Font = Enum.Font.GothamMedium,
	TextSize = 12,
	TextColor3 = Color3.new(1, 1, 1),
	Text = "Done",
	AutoButtonColor = false,
	BorderSizePixel = 0,
	ZIndex = 5,
}, picker.frame)
round(picker.done, 5)

local function pickerRender()
	local c = Color3.fromHSV(picker.h, picker.s, picker.v)
	picker.sv.BackgroundColor3 = Color3.fromHSV(picker.h, 1, 1)
	picker.svDot.Position = UDim2.new(picker.s, 0, 1 - picker.v, 0)
	picker.hueDot.Position = UDim2.new(picker.h, 0, 0.5, 0)
	picker.preview.BackgroundColor3 = c
	if not picker.hex:IsFocused() then
		picker.hex.Text = "#" .. toHex(c)
	end
end

local function pickerCommit()
	if not picker.tbl then
		return
	end
	picker.tbl[picker.key] = Color3.fromHSV(picker.h, picker.s, picker.v)
	-- only COL drives already-built instances; ESPCOL is re-read by the render loop
	if picker.tbl == COL then
		applyTheme()
	end
	if refreshSettingsUI then
		refreshSettingsUI()
	end
end

-- GetMouseLocation() is raw screen space; AbsolutePosition sits below the topbar,
-- so subtract the GUI inset to compare them.
local function pickerFromMouse()
	local m = UIS:GetMouseLocation() - GuiService:GetGuiInset()
	if picker.dragSV then
		local a, sz = picker.sv.AbsolutePosition, picker.sv.AbsoluteSize
		picker.s = math.clamp((m.X - a.X) / math.max(sz.X, 1), 0, 1)
		picker.v = 1 - math.clamp((m.Y - a.Y) / math.max(sz.Y, 1), 0, 1)
	elseif picker.dragHue then
		local a, sz = picker.hue.AbsolutePosition, picker.hue.AbsoluteSize
		picker.h = math.clamp((m.X - a.X) / math.max(sz.X, 1), 0, 1)
	else
		return
	end
	pickerRender()
	pickerCommit()
end

local function openPicker(role)
	picker.tbl, picker.key = role.tbl, role.key
	picker.h, picker.s, picker.v = role.tbl[role.key]:ToHSV()
	picker.title.Text = role.label
	-- park it just right of the settings panel; drag by the title if it lands badly
	picker.frame.Position = UDim2.new(
		0,
		setFrame.AbsolutePosition.X + setFrame.AbsoluteSize.X + 8,
		0,
		setFrame.AbsolutePosition.Y
	)
	picker.frame.Visible = true
	H.popIn(picker.frame)
	pickerRender()
end

connect(picker.sv.InputBegan, function(i)
	if i.UserInputType == Enum.UserInputType.MouseButton1 then
		picker.dragSV = true
		pickerFromMouse()
	end
end)

connect(picker.hue.InputBegan, function(i)
	if i.UserInputType == Enum.UserInputType.MouseButton1 then
		picker.dragHue = true
		pickerFromMouse()
	end
end)

connect(UIS.InputChanged, function(i)
	if i.UserInputType == Enum.UserInputType.MouseMovement and (picker.dragSV or picker.dragHue) then
		pickerFromMouse()
	end
end)

connect(UIS.InputEnded, function(i)
	if i.UserInputType == Enum.UserInputType.MouseButton1 and (picker.dragSV or picker.dragHue) then
		picker.dragSV, picker.dragHue = false, false
		autoSave() -- save once on release, not on every mouse move
	end
end)

connect(picker.hex.FocusLost, function()
	local c = fromHex(picker.hex.Text)
	if c then
		picker.h, picker.s, picker.v = c:ToHSV()
		pickerRender()
		pickerCommit()
		autoSave()
	else
		pickerRender() -- bad hex: snap the text back
	end
end)

connect(picker.done.MouseButton1Click, function()
	click()
	picker.frame.Visible = false
end)

H.makeDraggable(picker.frame, picker.title)

-- hiding the settings panel takes the picker with it (extra handlers: the originals were
-- created before `picker` existed, so they can't see it)
connect(setCloseBtn.MouseButton1Click, function()
	picker.frame.Visible = false
end)
connect(cogBtn.MouseButton1Click, function()
	if not setFrame.Visible then
		picker.frame.Visible = false
	end
end)

for i, role in ipairs(COLOR_ROLES) do
	local line = make("Frame", {
		Size = UDim2.new(1, -6, 0, 28),
		BackgroundTransparency = 1,
		LayoutOrder = i,
	}, setScroll)

	make("TextLabel", {
		Size = UDim2.new(0.4, 0, 1, 0),
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		TextSize = 13,
		TextColor3 = COL.text,
		Text = role.label,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, line)

	-- a button, not a label: clicking it opens the picker on this role
	local swatch = make("TextButton", {
		Size = UDim2.new(0, 24, 0, 20),
		Position = UDim2.new(1, -116, 0.5, -10),
		AutoButtonColor = false,
		Text = "",
		BorderSizePixel = 0,
	}, line)
	-- set AFTER make() on purpose: make() registers any Color3 matching a COL role for
	-- re-theming, and a swatch must always show its OWN role. ESPCOL.box happens to equal
	-- COL.on, so passing it in would bind this swatch to "Toggle on".
	swatch.BackgroundColor3 = role.tbl[role.key]
	round(swatch, 4)
	-- fixed light grey, deliberately NOT COL.stroke: a themed outline would vanish along
	-- with the swatch when a role is set near the panel background
	make("UIStroke", { Color = Color3.fromRGB(175, 180, 190), Thickness = 1 }, swatch)

	connect(swatch.MouseButton1Click, function()
		click()
		openPicker(role)
	end)

	local hexBox = make("TextBox", {
		Size = UDim2.new(0, 86, 0, 24),
		Position = UDim2.new(1, -86, 0.5, -12),
		BackgroundColor3 = COL.element,
		Font = Enum.Font.Gotham,
		TextSize = 12,
		TextColor3 = COL.text,
		Text = "#" .. toHex(role.tbl[role.key]),
		PlaceholderText = "RRGGBB",
		PlaceholderColor3 = COL.sub,
		ClearTextOnFocus = false,
		BorderSizePixel = 0,
	}, line)
	round(hexBox, 5)

	swatches[role.key] = { swatch = swatch, box = hexBox }

	connect(hexBox.FocusLost, function()
		local c = fromHex(hexBox.Text)
		if c then
			role.tbl[role.key] = c
			if role.tbl == COL then
				applyTheme() -- ESPCOL needs no repaint; the render loop re-reads it
			end
			autoSave()
		else
			setStatus.Text = "Bad hex (use RRGGBB)"
		end
		refreshSettingsUI()
	end)
end

-- ---------------- themes ----------------
-- A theme is just the colour tables as JSON. Paste one in, or save the current one to
-- twinkhub/themes/<name>.json and pick it back out of the dropdown.
-- (THEME_DIR / ensureDirs live up with CONFIG_FILE, so both writers share one layout)

-- Built-in themes. Written as hex on purpose: this table IS theme JSON, so it doubles as
-- the format's documentation and you can paste any of it straight into the box.
-- `on` is the toggle-ON colour and the knob drawn over it is always white, so every one
-- of these keeps `on` mid-dark enough for the knob to read.
local PRESETS = {
	{
		name = "Default",
		colors = { bg = "#13141A", element = "#262934", stroke = "#373C4A", accent = "#6C80FF",
			on = "#EB4C4C", text = "#EEF1F8", sub = "#8B92A5", off = "#464B5A" },
		espColors = { box = "#E64444", name = "#FFFFFF", skeleton = "#E64444" },
	},
	{
		name = "Syn's freaky touchy time :3",
		colors = {
			bg = "#100A1C",
			element = "#241632",
			stroke = "#3A2555",
			accent = "#9B5CFF",
			on = "#C45AFF",
			text = "#F3E9FF",
			sub = "#B8A1D9",
			off = "#4B3B66"
		},
		espColors = {
			box = "#9B5CFF",
			name = "#FFFFFF",
			skeleton = "#B45CFF",
			tracer = "#B45CFF",
			chams = "#9B5CFF"
		},
	},
	{
		name = "Midnight",
		colors = { bg = "#0D111F", element = "#1A2238", stroke = "#283450", accent = "#528CFF",
			on = "#E8546E", text = "#E7EEFC", sub = "#8091B4", off = "#374460" },
		espColors = { box = "#528CFF", name = "#FFFFFF", skeleton = "#528CFF" },
	},
	{
		name = "Dracula",
		colors = { bg = "#1E1F2C", element = "#2D2F42", stroke = "#444760", accent = "#BD93F9",
			on = "#FF5555", text = "#F8F8F2", sub = "#9498B5", off = "#4F526E" },
		espColors = { box = "#BD93F9", name = "#F8F8F2", skeleton = "#FF79C6" },
	},
	{
		name = "Catppuccin",
		colors = { bg = "#1E1E2E", element = "#313244", stroke = "#45475A", accent = "#89B4FA",
			on = "#F38BA8", text = "#CDD6F4", sub = "#9399B2", off = "#585B70" },
		espColors = { box = "#89B4FA", name = "#CDD6F4", skeleton = "#F5C2E7" },
	},
	{
		name = "Nord",
		colors = { bg = "#2E3440", element = "#3B4252", stroke = "#4C566A", accent = "#88C0D0",
			on = "#BF616A", text = "#ECEFF4", sub = "#949EAE", off = "#545E72" },
		espColors = { box = "#88C0D0", name = "#ECEFF4", skeleton = "#8FBCBB" },
	},
	{
		name = "Crimson",
		colors = { bg = "#160F11", element = "#2C1A1E", stroke = "#48282E", accent = "#E83E50",
			on = "#E83E50", text = "#F5EBED", sub = "#A88A90", off = "#54363C" },
		espColors = { box = "#E83E50", name = "#FFFFFF", skeleton = "#E83E50" },
	},
	{
		name = "Emerald",
		colors = { bg = "#0F1A16", element = "#1B2E26", stroke = "#2A463A", accent = "#34D399",
			on = "#F46060", text = "#E8F5EF", sub = "#82A496", off = "#385448" },
		espColors = { box = "#34D399", name = "#E8F5EF", skeleton = "#34D399" },
	},
	{
		name = "Ocean",
		colors = { bg = "#0C1A20", element = "#162D36", stroke = "#224452", accent = "#22C5D6",
			on = "#F05A6E", text = "#E2F4F8", sub = "#7C9EAA", off = "#2E505C" },
		espColors = { box = "#22C5D6", name = "#E2F4F8", skeleton = "#22C5D6" },
	},
	{
		name = "Amber",
		-- accent is deliberately darker than the ESP amber: white text sits on the accent
		-- (active tab, buttons) and #FBB034 only gave it 1.85 contrast
		colors = { bg = "#1A150D", element = "#2F2618", stroke = "#4A3C26", accent = "#C2800E",
			on = "#EB573C", text = "#F8F1E5", sub = "#AC9B80", off = "#584830" },
		espColors = { box = "#FBB034", name = "#FFFFFF", skeleton = "#FBB034" },
	},
	{
		name = "Rose",
		colors = { bg = "#1C121A", element = "#32202E", stroke = "#4E3248", accent = "#F472B6",
			on = "#F05078", text = "#FAEEF6", sub = "#B28EA8", off = "#5C3E54" },
		espColors = { box = "#F472B6", name = "#FAEEF6", skeleton = "#F472B6" },
	},
	{
		name = "Ultraviolet",
		colors = { bg = "#120C1F", element = "#231838", stroke = "#392A58", accent = "#A855F7",
			on = "#EC4899", text = "#EDE4FA", sub = "#9C8CB8", off = "#443064" },
		espColors = { box = "#A855F7", name = "#EDE4FA", skeleton = "#EC4899" },
	},
	{
		name = "Matrix",
		-- UI greens are the muted ones (white text/knob ride on accent and `on`); the
		-- vivid #3BE86B is kept for the ESP drawings, where nothing sits on top of it
		colors = { bg = "#0A0F0A", element = "#152015", stroke = "#263A26", accent = "#239E49",
			on = "#239E49", text = "#D6F5DC", sub = "#7BA383", off = "#2C452F" },
		espColors = { box = "#3BE86B", name = "#D6F5DC", skeleton = "#3BE86B" },
	},
	{
		name = "Mono",
		colors = { bg = "#121212", element = "#262626", stroke = "#3E3E3E", accent = "#7A7A7A",
			on = "#9E9E9E", text = "#F0F0F0", sub = "#919191", off = "#3C3C3C" },
		espColors = { box = "#EBEBEB", name = "#FFFFFF", skeleton = "#C8C8C8" },
	},
	{
		-- the only light one: `text` goes dark, and the white switch knob still reads
		-- because `on`/`off` stay mid-tone
		name = "Daylight",
		colors = { bg = "#F2F3F7", element = "#E2E5EE", stroke = "#C8CDDC", accent = "#4C6EF5",
			on = "#E03C3C", text = "#1C1E26", sub = "#6C748A", off = "#B0B6C6" },
		espColors = { box = "#E03C3C", name = "#FFFFFF", skeleton = "#E03C3C" },
	},
}

local function findPreset(name)
	for _, t in ipairs(PRESETS) do
		if t.name == name then
			return t
		end
	end
end
local themeBox, themeNameBox, themeDropBtn, themeDropList
local selectedTheme

local function themeToJson()
	local t = { colors = {}, espColors = {} }
	for k, v in pairs(COL) do
		t.colors[k] = "#" .. toHex(v)
	end
	for k, v in pairs(ESPCOL) do
		t.espColors[k] = "#" .. toHex(v)
	end
	return HttpService:JSONEncode(t)
end

-- returns how many colours it actually applied
local function applyThemeTable(t)
	if type(t) ~= "table" then
		return 0
	end
	local n = 0
	local function put(tbl, k, hex)
		if tbl[k] == nil or type(hex) ~= "string" then
			return
		end
		local c = fromHex(hex)
		if c then
			tbl[k] = c
			n += 1
		end
	end
	if type(t.colors) == "table" then
		for k, hex in pairs(t.colors) do
			put(COL, k, hex)
		end
	end
	if type(t.espColors) == "table" then
		for k, hex in pairs(t.espColors) do
			put(ESPCOL, k, hex)
		end
	end
	-- also accept a flat { bg = "#111", box = "#f00" } shape, so a hand-written theme
	-- doesn't have to know about the colors/espColors split
	for k, hex in pairs(t) do
		if type(hex) == "string" then
			put(COL, k, hex)
			put(ESPCOL, k, hex)
		end
	end
	if n > 0 then
		applyTheme()
		refreshSettingsUI()
	end
	return n
end

local function themeFiles()
	local out = {}
	if not listfiles then
		return out
	end
	local ok, files = pcall(listfiles, THEME_DIR)
	if not ok then
		return out
	end
	for _, f in ipairs(files) do
		local name = tostring(f):match("([^\\/]+)%.json$")
		if name then
			out[#out + 1] = name
		end
	end
	table.sort(out)
	return out
end

local function saveTheme(name)
	name = tostring(name or ""):gsub("[^%w_%- ]", ""):gsub("^%s+", ""):gsub("%s+$", "")
	if name == "" then
		return false, "name it first"
	end
	if not writefile then
		return false, "executor has no writefile"
	end
	ensureDirs()
	local ok = pcall(writefile, THEME_DIR .. "/" .. name .. ".json", themeToJson())
	return ok, ok and name or "writefile failed"
end

local function readTheme(name)
	local path = THEME_DIR .. "/" .. name .. ".json"
	if not (readfile and isfile and isfile(path)) then
		return false, "not found"
	end
	local ok, raw = pcall(readfile, path)
	if not ok then
		return false, "read failed"
	end
	local ok2, t = pcall(function()
		return HttpService:JSONDecode(raw)
	end)
	if not ok2 then
		return false, "file isn't valid JSON"
	end
	local n = applyThemeTable(t)
	return n > 0, n > 0 and n or "no known colours in it"
end

-- NOT the same `row` as the tab sections use (that one makes a labelled switch row).
-- Named apart on purpose: Settings doesn't alias H.row, and two meanings for one name
-- is how you get a confusing bug later.
local function themeRow(order, height)
	return make("Frame", {
		Size = UDim2.new(1, -6, 0, height),
		BackgroundTransparency = 1,
		LayoutOrder = order,
	}, setScroll)
end

local function smallBtn(parent, text, xScale, xOff, w, colour)
	local b = make("TextButton", {
		Size = UDim2.new(xScale, w, 0, 22),
		Position = UDim2.new(xScale == 0 and 0 or xScale, xOff, 0.5, -11),
		BackgroundColor3 = colour,
		Font = Enum.Font.GothamMedium,
		TextSize = 11,
		TextColor3 = Color3.new(1, 1, 1),
		Text = text,
		AutoButtonColor = false,
		BorderSizePixel = 0,
	}, parent)
	round(b, 5)
	return b
end

do
	make("TextLabel", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextSize = 11,
		TextColor3 = COL.sub,
		Text = "THEMES  -  paste JSON, or save the current colours",
		TextXAlignment = Enum.TextXAlignment.Left,
	}, themeRow(20, 18))

	themeBox = make("TextBox", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = COL.element,
		Font = Enum.Font.Code,
		TextSize = 10,
		TextColor3 = COL.text,
		Text = "",
		PlaceholderText = '{"colors":{"bg":"#131A1A"...}}',
		PlaceholderColor3 = COL.sub,
		ClearTextOnFocus = false,
		BorderSizePixel = 0,
		MultiLine = true,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		ClipsDescendants = true,
	}, themeRow(21, 56))
	round(themeBox, 5)

	local r22 = themeRow(22, 26)
	local copyBtn = smallBtn(r22, "Copy current", 0, 0, 0.48, COL.element)
	copyBtn.Size = UDim2.new(0.48, 0, 0, 22)
	local applyBtn = smallBtn(r22, "Apply pasted", 0.52, 0, 0.48, COL.accent)
	applyBtn.Size = UDim2.new(0.48, 0, 0, 22)

	connect(copyBtn.MouseButton1Click, function()
		click()
		themeBox.Text = themeToJson()
		setStatus.Text = "current theme in the box - copy it out"
	end)

	connect(applyBtn.MouseButton1Click, function()
		click()
		local ok, t = pcall(function()
			return HttpService:JSONDecode(themeBox.Text)
		end)
		if not ok then
			setStatus.Text = "that isn't valid JSON"
			return
		end
		local n = applyThemeTable(t)
		if n > 0 then
			autoSave()
			setStatus.Text = "applied " .. n .. " colours"
		else
			setStatus.Text = "no known colours in that JSON"
		end
	end)

	-- name + save
	local r23 = themeRow(23, 26)
	themeNameBox = make("TextBox", {
		Size = UDim2.new(0.62, 0, 0, 22),
		Position = UDim2.new(0, 0, 0.5, -11),
		BackgroundColor3 = COL.element,
		Font = Enum.Font.Gotham,
		TextSize = 11,
		TextColor3 = COL.text,
		Text = "",
		PlaceholderText = "theme name",
		PlaceholderColor3 = COL.sub,
		ClearTextOnFocus = false,
		BorderSizePixel = 0,
	}, r23)
	round(themeNameBox, 5)
	local saveThemeBtn = smallBtn(r23, "Save theme", 0.65, 0, 0.35, COL.accent)
	saveThemeBtn.Size = UDim2.new(0.35, 0, 0, 22)

	-- dropdown + load/delete
	local r24 = themeRow(24, 26)
	themeDropBtn = make("TextButton", {
		Size = UDim2.new(0.62, 0, 0, 22),
		Position = UDim2.new(0, 0, 0.5, -11),
		BackgroundColor3 = COL.element,
		Font = Enum.Font.Gotham,
		TextSize = 11,
		TextColor3 = COL.text,
		Text = "saved themes",
		AutoButtonColor = false,
		BorderSizePixel = 0,
	}, r24)
	round(themeDropBtn, 5)
	local loadThemeBtn = smallBtn(r24, "Load", 0.65, 0, 0.16, COL.accent)
	loadThemeBtn.Size = UDim2.new(0.16, 0, 0, 22)
	local delThemeBtn = smallBtn(r24, "Delete", 0.83, 0, 0.17, COL.on)
	delThemeBtn.Size = UDim2.new(0.17, 0, 0, 22)

	-- The popup hangs off setFrame, not the scrolling row: inside the ScrollingFrame it
	-- would be clipped and would scroll away from its button.
	themeDropList = make("ScrollingFrame", {
		Size = UDim2.new(0, 180, 0, 110),
		BackgroundColor3 = COL.element,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = COL.sub,
		CanvasSize = UDim2.new(0, 0, 0, 0),
		Visible = false,
		ZIndex = 20,
	}, setFrame)
	round(themeDropList, 5)
	make("UIStroke", { Color = COL.stroke, Thickness = 1 }, themeDropList)
	local dropLayout = make("UIListLayout", {
		Padding = UDim.new(0, 2),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, themeDropList)
	make("UIPadding", {
		PaddingTop = UDim.new(0, 3),
		PaddingLeft = UDim.new(0, 3),
		PaddingRight = UDim.new(0, 3),
	}, themeDropList)

	local function pick(name)
		selectedTheme = name
		themeDropBtn.Text = name or "saved themes"
		themeDropList.Visible = false
	end

	local function rebuildDrop()
		for _, c in ipairs(themeDropList:GetChildren()) do
			if c:IsA("TextButton") then
				c:Destroy()
			end
		end
		-- built-ins first, then whatever's on disk
		local entries, order = {}, 0
		for _, t in ipairs(PRESETS) do
			entries[#entries + 1] = { name = t.name, preset = true }
		end
		for _, name in ipairs(themeFiles()) do
			entries[#entries + 1] = { name = name, preset = false }
		end
		for _, e in ipairs(entries) do
			order += 1
			local b = make("TextButton", {
				Size = UDim2.new(1, -6, 0, 20),
				BackgroundColor3 = COL.bg,
				Font = Enum.Font.Gotham,
				TextSize = 11,
				TextColor3 = e.preset and COL.sub or COL.text,
				Text = (e.preset and "  " or "  * ") .. e.name,
				TextXAlignment = Enum.TextXAlignment.Left,
				AutoButtonColor = false,
				BorderSizePixel = 0,
				LayoutOrder = order,
				ZIndex = 21,
			}, themeDropList)
			round(b, 4)
			connect(b.MouseButton1Click, function()
				click()
				pick(e.name)
			end)
		end
		themeDropList.CanvasSize = UDim2.new(0, 0, 0, dropLayout.AbsoluteContentSize.Y / H.scaleOf(themeDropList) + 4)
	end

	connect(themeDropBtn.MouseButton1Click, function()
		click()
		if themeDropList.Visible then
			themeDropList.Visible = false
			return
		end
		rebuildDrop()
		-- park it under the button, in setFrame's coordinate space
		local a, b = themeDropBtn.AbsolutePosition, setFrame.AbsolutePosition
		themeDropList.Position = UDim2.new(0, a.X - b.X, 0, a.Y - b.Y + 24)
		themeDropList.Visible = true
	end)

	connect(saveThemeBtn.MouseButton1Click, function()
		click()
		local ok, res = saveTheme(themeNameBox.Text)
		setStatus.Text = ok and ("saved theme '" .. res .. "'") or ("save failed: " .. res)
		if ok then
			themeNameBox.Text = ""
			rebuildDrop()
			pick(res)
		end
	end)

	connect(loadThemeBtn.MouseButton1Click, function()
		click()
		if not selectedTheme then
			setStatus.Text = "pick a theme first"
			return
		end
		local preset = findPreset(selectedTheme)
		if preset then
			local n = applyThemeTable(preset)
			themeBox.Text = themeToJson() -- so you can see/copy what it just applied
			autoSave()
			setStatus.Text = "loaded '" .. selectedTheme .. "' (" .. n .. " colours)"
			return
		end
		local ok, res = readTheme(selectedTheme)
		if ok then
			themeBox.Text = themeToJson()
			autoSave()
			setStatus.Text = "loaded '" .. selectedTheme .. "' (" .. res .. " colours)"
		else
			setStatus.Text = "load failed: " .. tostring(res)
		end
	end)

	connect(delThemeBtn.MouseButton1Click, function()
		click()
		if not selectedTheme then
			setStatus.Text = "pick a theme first"
			return
		end
		if findPreset(selectedTheme) then
			setStatus.Text = "can't delete a built-in theme"
			return
		end
		if delfile then
			pcall(delfile, THEME_DIR .. "/" .. selectedTheme .. ".json")
			setStatus.Text = "deleted '" .. selectedTheme .. "'"
			selectedTheme = nil
			rebuildDrop()
			pick(nil)
		else
			setStatus.Text = "executor has no delfile"
		end
	end)

	rebuildDrop()
end



-- ---------------- general toggles ----------------
-- Sits below the theme tools (LayoutOrder 30+, clear of the colour rows at 1..N and the
-- theme block at 20..24). The real state lives in the Extras scope, which loads after this
-- one, so the switch calls through H.setNotifs on click and defers registering itself as a
-- syncer until Extra exists -- that first sync also drops it onto the config-loaded value.
do
	make("TextLabel", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextSize = 11,
		TextColor3 = COL.sub,
		Text = "NOTIFICATIONS",
		TextXAlignment = Enum.TextXAlignment.Left,
	}, themeRow(30, 18))

	local jlRow = themeRow(31, 26)
	make("TextLabel", {
		Size = UDim2.new(1, -50, 1, 0),
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		TextSize = 13,
		TextColor3 = COL.text,
		Text = "Player join / leave toasts",
		TextXAlignment = Enum.TextXAlignment.Left,
	}, jlRow)
	local setJl = H.makeSwitch(jlRow, 2, false, function(on)
		if H.setNotifs then
			H.setNotifs(on)
		end
	end)
	task.defer(function()
		if H.addNotifSyncer then
			H.addNotifSyncer(function(on)
				setJl(on)
			end)
		end
	end)

	local frRow = themeRow(32, 26)
	make("TextLabel", {
		Size = UDim2.new(1, -50, 1, 0),
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		TextSize = 13,
		TextColor3 = COL.text,
		Text = "Friend join / leave toasts",
		TextXAlignment = Enum.TextXAlignment.Left,
	}, frRow)
	local setFr = H.makeSwitch(frRow, 2, false, function(on)
		if H.setFriendToasts then
			H.setFriendToasts(on)
		end
	end)
	task.defer(function()
		if H.addFriendSyncer then
			H.addFriendSyncer(function(on)
				setFr(on)
			end)
		end
	end)
end

function refreshSettingsUI()
	for _, role in ipairs(COLOR_ROLES) do
		local s = swatches[role.key]
		if s then
			s.swatch.BackgroundColor3 = role.tbl[role.key]
			if not s.box:IsFocused() then
				s.box.Text = "#" .. toHex(role.tbl[role.key])
			end
		end
	end
end
themeRefreshers[#themeRefreshers + 1] = refreshSettingsUI
-- re-assert the accent on the selected tab (reselectTab no-ops if none is selected)
themeRefreshers[#themeRefreshers + 1] = H.reselectTab

local function sizeSetCanvas()
	setScroll.CanvasSize = UDim2.new(0, 0, 0, setLayout.AbsoluteContentSize.Y / H.scaleOf(setScroll) + 6)
end
connect(setLayout:GetPropertyChangedSignal("AbsoluteContentSize"), sizeSetCanvas)
sizeSetCanvas()

-- Save / Load / Reset
local setBtns = {
	{ text = "Save", x = 0 },
	{ text = "Load", x = 1 },
	{ text = "Reset", x = 2 },
}
for _, def in ipairs(setBtns) do
	local b = make("TextButton", {
		Size = UDim2.new(0.333, -6, 0, 26),
		Position = UDim2.new(0.333 * def.x, def.x == 0 and 10 or 4, 1, -50),
		BackgroundColor3 = def.text == "Reset" and COL.on or COL.accent,
		Font = Enum.Font.GothamMedium,
		TextSize = 12,
		TextColor3 = Color3.new(1, 1, 1),
		Text = def.text,
		AutoButtonColor = false,
		BorderSizePixel = 0,
	}, setFrame)
	round(b, 6)
	connect(b.MouseButton1Click, function()
		click()
		if def.text == "Save" then
			local ok, err = saveConfig()
			setStatus.Text = ok and ("Saved to " .. CONFIG_FILE) or ("Save failed: " .. tostring(err))
		elseif def.text == "Load" then
			local ok, err = loadConfig()
			setStatus.Text = ok and "Config loaded" or ("Load failed: " .. tostring(err))
		else
			for k, v in pairs(DEFAULT_COL) do
				COL[k] = v
			end
			for k, v in pairs(DEFAULT_ESPCOL) do
				ESPCOL[k] = v
			end
			applyTheme()
			refreshSettingsUI()
			autoSave()
			setStatus.Text = "Reset to defaults"
		end
	end)
end

H.makeDraggable(setFrame, setTitle)

-- exports: startup calls load once every tab exists; save is used by the Click TP window
-- and the bind commands; keyFromName resolves `bind fly x`
H.loadConfig = loadConfig
H.saveConfig = saveConfig
H.keyFromName = keyFromName
end -- Settings scope

-- ========== EXTRAS ==========
-- airwalk, platform hover, hip height, anti-void, anti-fling, lock-FOV, invisibility,
-- freecam, and the players / server-info windows. Scoped like every feature block; the
-- command bar drives all of it through H.Extra. New windows go through window() so they
-- inherit the theme and are draggable + resizable for free.
do
local RunService, UIS, player, connect, Players = H.RunService, H.UIS, H.player, H.connect, H.Players
local COL, make, round, gui, makeSwitch = H.COL, H.make, H.round, H.gui, H.makeSwitch
local click, world = H.click, H.world

local Extra = {}

-- character shortcuts
local function getHRP()
	local c = player.Character
	return c and c:FindFirstChild("HumanoidRootPart")
end
local function getHum()
	local c = player.Character
	return c and c:FindFirstChildOfClass("Humanoid")
end

-- Shared themed window: titled frame + close X + a content area. Calling it a second time
-- with a live window closes it (toggle), returning nil so callers bail. Otherwise returns
-- (frame, body) where body is where you drop children.
local function window(name, title, w, h)
	local existing = gui:FindFirstChild(name)
	if existing then
		H.popOut(existing, function()
			existing:Destroy()
		end)
		return nil
	end
	local f = make("Frame", {
		Name = name,
		Size = UDim2.new(0, w, 0, h),
		Position = UDim2.new(0.5, -w / 2, 0.5, -h / 2),
		BackgroundColor3 = COL.bg,
		BorderSizePixel = 0,
		Active = true,
	}, gui)
	round(f, 10)
	make("UIStroke", { Color = COL.stroke, Thickness = 1 }, f)
	H.makeResizable(f, w, h)

	local bar = make("TextLabel", {
		Size = UDim2.new(1, -44, 0, 32),
		Position = UDim2.new(0, 14, 0, 4),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextColor3 = COL.text,
		Text = title,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, f)
	bar.Active = true

	H.chrome(f, { header = 38, title = bar })

	local body = make("Frame", {
		Size = UDim2.new(1, -20, 1, -46),
		Position = UDim2.new(0, 10, 0, 40),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, f)

	H.makeDraggable(f, bar)
	-- deferred: the caller fills `body` with buttons AFTER window() returns, so sweep next tick
	task.defer(function()
		if f and f.Parent then
			H.animateAll(f)
		end
	end)
	H.popIn(f)
	return f, body
end
Extra.window = window

-- ---------------- airwalk ----------------
-- An invisible collidable pad kept under your feet, so you can stroll out over gaps.
-- airOffset = how many studs below the HRP the pad sits; the GUI + up/down nudge it.
local airOn = false
local airOffset = 3
local airPart
local function airEnsure()
	if airPart and airPart.Parent then
		return
	end
	airPart = Instance.new("Part")
	airPart.Name = "TwinkAirwalk"
	airPart.Anchored = true
	airPart.CanCollide = true
	airPart.Size = Vector3.new(7, 1, 7)
	airPart.Transparency = 1
	airPart.Parent = workspace
end
local function airClear()
	if airPart then
		airPart:Destroy()
		airPart = nil
	end
end
Extra.airSet = function(on)
	airOn = on
	if not on then
		airClear()
	end
	if Extra._syncAir then
		Extra._syncAir(airOn)
	end
	return airOn
end
Extra.airToggle = function()
	return Extra.airSet(not airOn)
end
Extra.airIsOn = function()
	return airOn
end
Extra.airNudge = function(d)
	airOffset = H.clampV(airOffset + d, -50, 50)
	return airOffset
end
Extra.airSetOffset = function(v)
	airOffset = H.clampV(tonumber(v) or airOffset, -50, 50)
	return airOffset
end
connect(RunService.Heartbeat, function()
	if not airOn then
		return
	end
	local hrp = getHRP()
	if not hrp then
		return
	end
	airEnsure()
	airPart.CFrame = CFrame.new(hrp.Position.X, hrp.Position.Y - airOffset - 0.5, hrp.Position.Z)
end)

-- ---------------- platform hover ----------------
-- Cancels vertical velocity so you hang at your current height but can still walk around.
local platOn = false
local platBV
local function platApply()
	if platBV then
		platBV:Destroy()
		platBV = nil
	end
	if not platOn then
		return
	end
	local hrp = getHRP()
	if not hrp then
		return
	end
	platBV = Instance.new("BodyVelocity")
	platBV.Name = "TwinkHover"
	platBV.MaxForce = Vector3.new(0, 4e5, 0) -- Y only: gravity is cancelled, walking still moves you
	platBV.Velocity = Vector3.zero
	platBV.Parent = hrp
end
Extra.platSet = function(on)
	platOn = on
	platApply()
	return platOn
end
Extra.platToggle = function()
	return Extra.platSet(not platOn)
end
Extra.platIsOn = function()
	return platOn
end

-- ---------------- hip height ----------------
local hipValue
local function hipApply()
	if not hipValue then
		return
	end
	local hum = getHum()
	if hum then
		hum.HipHeight = hipValue
	end
end
Extra.setHip = function(v)
	hipValue = H.clampV(tonumber(v) or 0, 0, 100)
	hipApply()
	return hipValue
end

-- ---------------- anti-void ----------------
local voidOn = false
local lastSafe
Extra.voidSet = function(on)
	voidOn = on
	return voidOn
end
Extra.voidToggle = function()
	return Extra.voidSet(not voidOn)
end
Extra.voidIsOn = function()
	return voidOn
end
connect(RunService.Heartbeat, function()
	if not voidOn then
		return
	end
	local hrp = getHRP()
	local hum = getHum()
	if not (hrp and hum) then
		return
	end
	if hum.FloorMaterial ~= Enum.Material.Air then
		lastSafe = hrp.CFrame -- remember the last spot we were actually standing on
	end
	if hrp.Position.Y < workspace.FallenPartsDestroyHeight + 50 and lastSafe then
		hrp.CFrame = lastSafe + Vector3.new(0, 5, 0)
		hrp.AssemblyLinearVelocity = Vector3.zero
	end
end)

-- ---------------- anti-fling ----------------
-- Three layers, cheapest first:
--   1. park every other player's root every frame  -- stops the hit ever landing
--   2. drop their collisions                       -- no contact, no momentum transfer
--   3. snap back to a trailing anchor              -- catches whatever still gets through
-- Clamping our own root (the old approach) was layer 3 only, and lost to anyone who grabbed
-- a limb instead of the root.
local flingOn = false
local FLING_ANCHOR_NAME = "TTCH_AntiFlingAnchor"
-- a reload runs cleanup, but an executor-killed session may not have; drop any stale anchor
local staleAnchor = workspace:FindFirstChild(FLING_ANCHOR_NAME)
if staleAnchor then
	staleAnchor:Destroy()
end
local flingAnchor = Instance.new("Part")
flingAnchor.Name = FLING_ANCHOR_NAME
flingAnchor.Anchored = true
flingAnchor.CanCollide = false
flingAnchor.CanQuery = false
flingAnchor.CanTouch = false
flingAnchor.Transparency = 1
flingAnchor.Parent = workspace
local flingAnchorFollows = true

-- park the anchor on our current spot. MUST run before the first fling can be detected: a fresh
-- Part sits at (0,0,0), so an un-seeded anchor would "rescue" us straight into the void.
local function flingSeedAnchor()
	local hrp = getHRP()
	if not hrp then
		return
	end
	local pos = hrp.Position + Vector3.new(0, 2, 0)
	flingAnchor.CFrame = CFrame.lookAt(pos, pos + hrp.CFrame.LookVector)
end

-- restore our parts to material defaults; nil means "inherit", which is what they had before us
local function flingResetParts()
	local c = player.Character
	if not c then
		return
	end
	for _, v in ipairs(c:GetDescendants()) do
		if v:IsA("BasePart") then
			v.CustomPhysicalProperties = nil
		end
	end
end

-- Player collisions. A fling needs *contact* to hand you momentum, so the hardest counter is to
-- stop other characters existing for our local physics sim at all. We don't own their parts, but
-- CanCollide is read locally when our own assembly resolves contact -- so clearing it here never
-- replicates: they still see us solid, nothing they throw at us can move us. Weak keys so parts
-- from despawned characters fall out of the table on their own.
-- Set, not a map: we only ever record parts that were solid, so restoring is always "back to true".
local flingCollide = setmetatable({}, { __mode = "k" })

local function flingDropCollisions()
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= player then
			local oc = p.Character
			if oc then
				for _, v in ipairs(oc:GetDescendants()) do
					-- only parts that are actually solid; anything already false stays untouched
					-- so we never "restore" a collision the game never had
					if v:IsA("BasePart") and v.CanCollide then
						flingCollide[v] = true
						v.CanCollide = false
					end
				end
			end
		end
	end
end

-- Roblox's floor for density is 0.01; a literal 0 throws. Built once -- this gets assigned to
-- every tracked root every frame, and allocating a fresh one each time is pure garbage.
local FLING_LIMP = PhysicalProperties.new(0.01, 0, 0, 0, 0)
local flingLimped = setmetatable({}, { __mode = "k" }) -- roots we overwrote; restore to nil

-- The actual fling mechanism is someone spinning their OWN root up and touching you, so the
-- counter is to park their root rather than to wait until we're already airborne and correct for
-- it. Roots only (not every descendant): it's what does the flinging, and this runs per frame.
local function flingDefangOthers()
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= player then
			local oc = p.Character
			local ohrp = oc and oc:FindFirstChild("HumanoidRootPart")
			if ohrp then
				flingLimped[ohrp] = true
				ohrp.AssemblyLinearVelocity = Vector3.zero
				ohrp.AssemblyAngularVelocity = Vector3.zero
				ohrp.CustomPhysicalProperties = FLING_LIMP
			end
		end
	end
end

local function flingRestoreOthers()
	for part in pairs(flingCollide) do
		pcall(function()
			if part.Parent then
				part.CanCollide = true
			end
		end)
		flingCollide[part] = nil
	end
	for part in pairs(flingLimped) do
		pcall(function()
			if part.Parent then
				part.CustomPhysicalProperties = nil
			end
		end)
		flingLimped[part] = nil
	end
end

Extra.antiflingSet = function(on)
	flingOn = on
	if on then
		-- both immediate: waiting for the next 0.3s tick would leave a window where a fling
		-- lands against a stale anchor and still-solid players
		flingSeedAnchor()
		flingDropCollisions()
	else
		flingAnchorFollows = true
		flingResetParts()
		flingRestoreOthers()
	end
	return flingOn
end
Extra.antiflingToggle = function()
	return Extra.antiflingSet(not flingOn)
end
Extra.antiflingIsOn = function()
	return flingOn
end

connect(RunService.RenderStepped, function()
	if not flingOn then
		return
	end
	local c = player.Character
	local hrp, hum = getHRP(), getHum()
	if not c or not hrp or not hum then
		return
	end

	-- ragdoll/falling states are how most flings keep you helpless once launched
	hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
	hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)

	-- preventive, every frame, spike or not: stop the hit landing rather than correct for it after
	flingDefangOthers()

	if hrp.AssemblyLinearVelocity.Magnitude > 100 or hrp.AssemblyAngularVelocity.Magnitude > 50 then
		-- something got through anyway -- go limp so nothing can keep feeding momentum in,
		-- then snap back to the anchor
		flingAnchorFollows = false
		for _, v in ipairs(c:GetDescendants()) do
			if v:IsA("BasePart") then
				v.AssemblyAngularVelocity = Vector3.zero
				v.AssemblyLinearVelocity = Vector3.zero
				v.CustomPhysicalProperties = FLING_LIMP
			end
		end
		hrp.CFrame = flingAnchor.CFrame
	else
		flingAnchorFollows = true
	end
end)

-- anchor tracking is deliberately coarse (0.3s): sampling it every frame would let a fling that
-- builds over a few frames drag the "safe" spot along with it
task.spawn(function()
	while task.wait(0.3) do
		-- cleanup destroys the GUI; that's our signal to stop and leave the server as we found it
		if not gui.Parent then
			flingRestoreOthers()
			flingAnchor:Destroy()
			break
		end
		if flingOn then
			-- re-run every tick: joins and respawns bring in fresh parts that default to solid
			flingDropCollisions()
			if flingAnchorFollows then
				flingSeedAnchor()
			end
		end
	end
end)

-- ---------------- lock FOV ----------------
local lockFovOn = false
Extra.lockFovSet = function(on)
	lockFovOn = on
	return lockFovOn
end
Extra.lockFovToggle = function()
	return Extra.lockFovSet(not lockFovOn)
end
Extra.lockFovIsOn = function()
	return lockFovOn
end
connect(RunService.RenderStepped, function()
	if lockFovOn and workspace.CurrentCamera then
		workspace.CurrentCamera.FieldOfView = world.fov
	end
end)

-- ---------------- invisibility (client-side) ----------------
-- Hides your own character on your screen via LocalTransparencyModifier. This never
-- replicates, so it can't wedge your character; re-asserted each frame because tools
-- and animations reset the modifier.
local invisOn = false
local function invisApply()
	local c = player.Character
	if not c then
		return
	end
	for _, p in ipairs(c:GetDescendants()) do
		if p:IsA("BasePart") or p:IsA("Decal") or p:IsA("Texture") then
			p.LocalTransparencyModifier = invisOn and 1 or 0
		end
	end
end
Extra.invisSet = function(on)
	invisOn = on
	invisApply()
	if Extra._syncInvis then
		Extra._syncInvis(invisOn)
	end
	return invisOn
end
Extra.invisToggle = function()
	return Extra.invisSet(not invisOn)
end
Extra.invisIsOn = function()
	return invisOn
end
connect(RunService.RenderStepped, function()
	if invisOn then
		invisApply()
	end
end)

-- ---------------- freecam ----------------
local fcOn = false
local fcPos = Vector3.zero
local fcYaw, fcPitch = 0, 0
local fcKeys = { W = false, A = false, S = false, D = false, E = false, Q = false, Shift = false }
Extra.freecamSet = function(on)
	fcOn = on
	local cam = workspace.CurrentCamera
	if on then
		fcPos = cam.CFrame.Position
		local look = cam.CFrame.LookVector
		fcYaw = math.deg(math.atan2(-look.X, -look.Z))
		fcPitch = math.deg(math.asin(math.clamp(look.Y, -1, 1)))
		cam.CameraType = Enum.CameraType.Scriptable
	else
		cam.CameraType = Enum.CameraType.Custom
		local hum = getHum()
		if hum then
			cam.CameraSubject = hum
		end
		UIS.MouseBehavior = Enum.MouseBehavior.Default
		for k in pairs(fcKeys) do
			fcKeys[k] = false
		end
	end
	return fcOn
end
Extra.freecamToggle = function()
	return Extra.freecamSet(not fcOn)
end
Extra.freecamIsOn = function()
	return fcOn
end
connect(UIS.InputBegan, function(i, gp)
	if gp or not fcOn then
		return
	end
	if fcKeys[i.KeyCode.Name] ~= nil then
		fcKeys[i.KeyCode.Name] = true
	end
	if i.KeyCode == Enum.KeyCode.LeftShift then
		fcKeys.Shift = true
	end
end)
connect(UIS.InputEnded, function(i)
	if fcKeys[i.KeyCode.Name] ~= nil then
		fcKeys[i.KeyCode.Name] = false
	end
	if i.KeyCode == Enum.KeyCode.LeftShift then
		fcKeys.Shift = false
	end
end)
connect(RunService.RenderStepped, function(dt)
	if not fcOn then
		return
	end
	local cam = workspace.CurrentCamera
	UIS.MouseBehavior = Enum.MouseBehavior.LockCenter
	local d = UIS:GetMouseDelta()
	fcYaw = fcYaw - d.X * 0.3
	fcPitch = math.clamp(fcPitch - d.Y * 0.3, -89, 89)
	local rot = CFrame.fromEulerAnglesYXZ(math.rad(fcPitch), math.rad(fcYaw), 0)
	local speed = (fcKeys.Shift and 4 or 1) * 60 * dt
	local move = Vector3.zero
	if fcKeys.W then move = move + rot.LookVector end
	if fcKeys.S then move = move - rot.LookVector end
	if fcKeys.D then move = move + rot.RightVector end
	if fcKeys.A then move = move - rot.RightVector end
	if fcKeys.E then move = move + Vector3.new(0, 1, 0) end
	if fcKeys.Q then move = move - Vector3.new(0, 1, 0) end
	if move.Magnitude > 0 then
		fcPos = fcPos + move.Unit * speed
	end
	cam.CFrame = CFrame.new(fcPos) * rot
end)

-- ---------------- join / leave notifications ----------------
-- Toasts whenever someone enters or leaves the server, through the hub's own H.notify lib.
-- Two independent toggles, both off by default and both saved in config: `notifs` (everyone)
-- and `friendToasts` (friends only, with a ding). Either being on connects the handlers; a
-- friend event prefers the friend toast, everyone else uses the plain toast when notifs is on.
-- State is shared through H.get*/H.set* so the command bar and the Settings-panel switches
-- drive the same flags. Registered syncers (the UI switches) are re-asserted on every set, so a
-- panel built before the config loads still ends up on the right position.
local notifOn = false    -- general player join/leave toasts
local friendOn = false   -- friend-only toasts + ding (independent of the general toggle)
local notifConns = {}
local notifSyncers = {}
local friendSyncers = {}
local function notifStop()
	for _, c in ipairs(notifConns) do
		c:Disconnect()
	end
	table.clear(notifConns)
end

-- friend perks for the join/leave toasts: a success ding + a "Friend ..." title when the
-- player is on your friends list. The friend check yields (web call), so the handlers run it
-- in a task.spawn and capture the player's details first (the leaving player may be gone after
-- the yield).
local SoundService = game:GetService("SoundService")
-- success chime for a friend joining/leaving
local FRIEND_DING_ID = "rbxassetid://123582256549202"
local function playFriendDing()
	local s = Instance.new("Sound")
	s.SoundId = FRIEND_DING_ID
	s.Volume = 1
	pcall(function()
		SoundService:PlayLocalSound(s)
	end)
	task.delay(6, function()
		s:Destroy()
	end)
end
H.friendDing = playFriendDing

-- Friendship: a cached list built once (GetFriendsAsync) is the primary check -- reliable and
-- fast per join -- with IsFriendsWith as a fallback for friends added since load. Both are
-- pcall'd, so a web hiccup just leaves the join as a normal (non-friend) toast.
local friendSet = {}
local function loadFriends()
	local ok, pages = pcall(function()
		return Players:GetFriendsAsync(player.UserId)
	end)
	if not ok or not pages then
		return
	end
	local new, guard = {}, 0
	while guard < 60 do
		guard += 1
		local okPage, page = pcall(function()
			return pages:GetCurrentPage()
		end)
		if okPage and page then
			for _, f in ipairs(page) do
				new[f.Id] = true
			end
		end
		if pages.IsFinished then
			break
		end
		if not pcall(function()
			pages:AdvanceToNextPageAsync()
		end) then
			break
		end
	end
	friendSet = new
end
task.spawn(loadFriends)

local function isFriend(userId)
	if friendSet[userId] then
		return true
	end
	local ok, res = pcall(function()
		return player:IsFriendsWith(userId)
	end)
	return ok and res == true
end

-- One handler covers both toggles: friends get the "Friend ..." toast + ding when friendOn,
-- and everyone else gets the plain toast when notifOn. A friend with friendOn off falls back to
-- the plain toast (if notifOn). The friend check only runs when friendOn is on.
local function handleEvent(p, isJoin)
	if p == player or not H.notify then
		return
	end
	local uid, dn, nm = p.UserId, p.DisplayName, p.Name
	task.spawn(function()
		local friend = friendOn and isFriend(uid)
		local text = dn .. "  (@" .. nm .. ")"
		if friend then
			playFriendDing()
			H.notify({
				title = isJoin and "Friend joined" or "Friend left",
				text = text,
				kind = isJoin and "success" or "warn",
			})
		elseif notifOn then
			H.notify({
				title = isJoin and "Player joined" or "Player left",
				text = text,
				kind = isJoin and "success" or "warn",
			})
		end
	end)
end
-- Connect only while at least one toggle is on; routed through the hub `connect` so an unload
-- tears them down even while active.
local function refreshConns()
	notifStop()
	if notifOn or friendOn then
		notifConns[#notifConns + 1] = connect(Players.PlayerAdded, function(p)
			handleEvent(p, true)
		end)
		notifConns[#notifConns + 1] = connect(Players.PlayerRemoving, function(p)
			handleEvent(p, false)
		end)
	end
end
local function notifSync()
	for _, s in ipairs(notifSyncers) do
		pcall(s, notifOn)
	end
end
local function friendSync()
	for _, s in ipairs(friendSyncers) do
		pcall(s, friendOn)
	end
end
Extra.notifSet = function(on)
	on = not not on
	if on ~= notifOn then
		notifOn = on
		refreshConns()
	end
	notifSync()
	return notifOn
end
Extra.notifToggle = function()
	return Extra.notifSet(not notifOn)
end
Extra.notifIsOn = function()
	return notifOn
end
Extra.friendSet = function(on)
	on = not not on
	if on ~= friendOn then
		friendOn = on
		refreshConns()
	end
	friendSync()
	return friendOn
end
Extra.friendToggle = function()
	return Extra.friendSet(not friendOn)
end
Extra.friendIsOn = function()
	return friendOn
end
-- a UI switch registers here to stay in step with the command bar / config load; it's
-- synced immediately so a late registration still picks up the current state
Extra.notifAddSyncer = function(fn)
	notifSyncers[#notifSyncers + 1] = fn
	pcall(fn, notifOn)
end
Extra.friendAddSyncer = function(fn)
	friendSyncers[#friendSyncers + 1] = fn
	pcall(fn, friendOn)
end
-- bridge for the Settings scope's gatherConfig/applyConfig, which run at runtime (after this)
H.getNotifs, H.setNotifs, H.addNotifSyncer = Extra.notifIsOn, Extra.notifSet, Extra.notifAddSyncer
H.getFriendToasts, H.setFriendToasts, H.addFriendSyncer = Extra.friendIsOn, Extra.friendSet, Extra.friendAddSyncer

-- ---------------- airwalk window ----------------
Extra.openAirwalk = function()
	local f, body = window("AirwalkUI", "Airwalk", 250, 180)
	if not f then
		return
	end
	make("TextLabel", {
		Size = UDim2.new(1, -50, 0, 22),
		Position = UDim2.new(0, 0, 0, 0),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		TextSize = 13,
		TextColor3 = COL.text,
		Text = "Enabled",
		TextXAlignment = Enum.TextXAlignment.Left,
	}, body)
	local airSetter = makeSwitch(body, 0, airOn, function(on)
		Extra.airSet(on)
	end)
	Extra._syncAir = airSetter
	connect(f.Destroying, function()
		if Extra._syncAir == airSetter then
			Extra._syncAir = nil
		end
	end)

	make("TextLabel", {
		Size = UDim2.new(0.6, 0, 0, 22),
		Position = UDim2.new(0, 0, 0, 34),
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		TextSize = 13,
		TextColor3 = COL.text,
		Text = "Offset (studs)",
		TextXAlignment = Enum.TextXAlignment.Left,
	}, body)
	local offBox = make("TextBox", {
		Size = UDim2.new(0, 60, 0, 24),
		Position = UDim2.new(1, -60, 0, 33),
		BackgroundColor3 = COL.element,
		Font = Enum.Font.Gotham,
		TextSize = 13,
		TextColor3 = COL.text,
		Text = tostring(airOffset),
		ClearTextOnFocus = false,
		BorderSizePixel = 0,
	}, body)
	round(offBox, 6)
	connect(offBox.FocusLost, function()
		offBox.Text = tostring(Extra.airSetOffset(offBox.Text))
	end)

	local downBtn = make("TextButton", {
		Size = UDim2.new(0.5, -4, 0, 26),
		Position = UDim2.new(0, 0, 0, 66),
		BackgroundColor3 = COL.element,
		Font = Enum.Font.GothamMedium,
		TextSize = 13,
		TextColor3 = COL.text,
		Text = "Down",
		AutoButtonColor = false,
		BorderSizePixel = 0,
	}, body)
	round(downBtn, 6)
	local upBtn = make("TextButton", {
		Size = UDim2.new(0.5, -4, 0, 26),
		Position = UDim2.new(0.5, 4, 0, 66),
		BackgroundColor3 = COL.element,
		Font = Enum.Font.GothamMedium,
		TextSize = 13,
		TextColor3 = COL.text,
		Text = "Up",
		AutoButtonColor = false,
		BorderSizePixel = 0,
	}, body)
	round(upBtn, 6)
	connect(downBtn.MouseButton1Click, function()
		click()
		offBox.Text = tostring(Extra.airNudge(1)) -- lower the pad, you descend
	end)
	connect(upBtn.MouseButton1Click, function()
		click()
		offBox.Text = tostring(Extra.airNudge(-1))
	end)

	local keyBtn = make("TextButton", {
		Size = UDim2.new(1, 0, 0, 26),
		Position = UDim2.new(0, 0, 0, 100),
		BackgroundColor3 = COL.accent,
		Font = Enum.Font.GothamMedium,
		TextSize = 12,
		TextColor3 = Color3.new(1, 1, 1),
		Text = "Toggle key: " .. H.keyFor("airwalk"),
		AutoButtonColor = false,
		BorderSizePixel = 0,
	}, body)
	round(keyBtn, 6)
	local waiting, cap = false, nil
	connect(keyBtn.MouseButton1Click, function()
		click()
		if waiting then
			return
		end
		waiting = true
		keyBtn.Text = "press a key..."
		cap = UIS.InputBegan:Connect(function(inp, gp)
			if gp then
				return
			end
			if inp.UserInputType == Enum.UserInputType.Keyboard then
				H.setBind("airwalk", inp.KeyCode.Name) -- routes through the hub's bind system
				waiting = false
				keyBtn.Text = "Toggle key: " .. H.keyFor("airwalk")
				cap:Disconnect()
			end
		end)
	end)
	connect(f.Destroying, function()
		if cap then
			cap:Disconnect()
		end
	end)
end

-- ---------------- script executor window ----------------
-- A small in-game Lua IDE styled like the rest of the hub. Uses window() so it gets
-- the themed frame + the standard red/yellow close/minimize pills (literal colours,
-- NOT COL roles, so the theme never recolours them). Everything else uses COL, so it
-- follows the active theme. Features: multiple script tabs, a file explorer sidebar
-- rooted at workspace/twinkhub/scripts with a right-click menu (new file/folder,
-- rename, delete), and an open-key rebind on the Options tab.
local SCRIPTS_ROOT = "twinkhub/scripts"

-- ---- Lua syntax highlighter: turns source into RichText for the editor overlay ----
local HL_KW = {}
for _, k in ipairs({
	"and", "break", "do", "else", "elseif", "end", "false", "for", "function", "goto",
	"if", "in", "local", "nil", "not", "or", "repeat", "return", "then", "true",
	"until", "while", "continue",
}) do HL_KW[k] = true end
local HL_GLOBAL = {}
for _, g in ipairs({
	"game", "workspace", "script", "shared", "_G", "math", "table", "string", "task", "os",
	"coroutine", "utf8", "bit32", "wait", "spawn", "delay", "print", "warn", "error", "assert",
	"pairs", "ipairs", "next", "select", "tonumber", "tostring", "type", "typeof", "pcall",
	"xpcall", "unpack", "setmetatable", "getmetatable", "rawget", "rawset", "rawequal", "rawlen",
	"tick", "require", "loadstring", "Instance", "Vector3", "Vector2", "CFrame", "Color3", "UDim",
	"UDim2", "Enum", "Ray", "Rect", "Region3", "TweenInfo", "NumberRange", "NumberSequence",
	"ColorSequence", "BrickColor", "Font", "getgenv", "gethui", "getrawmetatable", "setreadonly",
	"hookfunction", "newcclosure", "getconnections", "firesignal", "cloneref", "readfile",
	"writefile", "listfiles", "isfile", "isfolder", "makefolder", "delfile", "delfolder",
}) do HL_GLOBAL[g] = true end

local HL = {
	kw = "#C678DD",   -- keywords: local, function, if, end ...
	str = "#98C379",  -- strings
	com = "#7F848E",  -- comments
	num = "#D19A66",  -- numbers
	glob = "#E5C07B", -- known globals / APIs
	func = "#61AFEF", -- an identifier being called:  foo(
	op = "#56B6C2",   -- operators + punctuation
	const = "#E06C75",-- true / false / nil / self
	prop = "#E5C07B", -- .field / :method after a dot
}
local HL_CONST = { ["true"] = true, ["false"] = true, ["nil"] = true, ["self"] = true }

local HL_ESC = { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;", ["'"] = "&apos;" }
local function hlEsc(s)
	return (s:gsub("[&<>\"']", HL_ESC))
end
local function hlSpan(color, s)
	if s == "" then return "" end
	return '<font color="' .. color .. '">' .. hlEsc(s) .. "</font>"
end
-- end index (inclusive) of a long bracket [[ ]] / [=[ ]=] beginning at i, or nil
local function hlLong(src, i, n)
	local eqs = src:match("^%[(=*)%[", i)
	if not eqs then return nil end
	local _, e = src:find("]" .. eqs .. "]", i + #eqs + 2, true)
	return e or n
end

local function syntaxHighlight(src)
	local out, i, n = {}, 1, #src
	local prevOp = nil -- last operator run, so we can spot  .field / :method  (but not ..)
	while i <= n do
		local c = src:sub(i, i)
		if c == "-" and src:sub(i + 1, i + 1) == "-" then
			local lb = hlLong(src, i + 2, n)
			local stop
			if lb then
				stop = lb
			else
				local nl = src:find("\n", i)
				stop = nl and (nl - 1) or n
			end
			out[#out + 1] = hlSpan(HL.com, src:sub(i, stop)); i = stop + 1
			prevOp = nil
		elseif c == "[" and src:match("^%[=*%[", i) then
			local lb = hlLong(src, i, n)
			out[#out + 1] = hlSpan(HL.str, src:sub(i, lb)); i = lb + 1
			prevOp = nil
		elseif c == '"' or c == "'" then
			local j = i + 1
			while j <= n do
				local cj = src:sub(j, j)
				if cj == "\\" then j = j + 2
				elseif cj == "\n" then break
				elseif cj == c then j = j + 1; break
				else j = j + 1 end
			end
			out[#out + 1] = hlSpan(HL.str, src:sub(i, j - 1)); i = j
			prevOp = nil
		elseif c:match("%d") then
			local num = src:match("^0[xX]%x+", i) or src:match("^%d*%.?%d+[eE][%+%-]?%d+", i)
				or src:match("^%d*%.?%d+", i) or c
			out[#out + 1] = hlSpan(HL.num, num); i = i + #num
			prevOp = nil
		elseif c:match("[%a_]") then
			local word = src:match("^[%w_]+", i) or c
			local color
			if HL_KW[word] then
				color = HL.kw
			elseif HL_CONST[word] then
				color = HL.const
			elseif src:sub(i + #word):match("^%s*%(") then
				color = HL.func                          -- being called:  name(
			elseif prevOp == "." or prevOp == ":" then
				color = HL.prop                          -- .field / :method
			elseif HL_GLOBAL[word] then
				color = HL.glob
			end
			out[#out + 1] = color and hlSpan(color, word) or hlEsc(word)
			i = i + #word
			prevOp = nil
		else
			local ops = src:match("^[%+%-%*/%%%^#=~<>%(%)%{%}%[%]%.;:,]+", i)
			if ops then
				out[#out + 1] = hlSpan(HL.op, ops); i = i + #ops
				prevOp = ops
			else
				out[#out + 1] = hlEsc(c); i = i + 1 -- whitespace / anything else (prevOp kept)
			end
		end
	end
	return table.concat(out)
end

Extra.openExecutor = function()
	local f, body = window("ExecutorUI", "Executor", 660, 460)
	if not f then
		return
	end

	-- make sure the scripts folder exists (best-effort; some executors lack a file API)
	pcall(function()
		if makefolder then
			if isfolder and not isfolder("twinkhub") then makefolder("twinkhub") end
			if isfolder and not isfolder(SCRIPTS_ROOT) then makefolder(SCRIPTS_ROOT) end
		end
	end)
	local hasFiles = (listfiles and readfile and writefile) and true or false

	-- ---- helpers ----
	local function baseName(p)
		return (tostring(p):match("[^/\\]+$")) or tostring(p)
	end
	local function parentOf(p)
		p = tostring(p)
		if p:find("[/\\]") then
			return (p:gsub("[/\\][^/\\]+$", ""))
		end
		return "" -- a top-level entry's parent is the workspace root ("")
	end
	local function joinPath(dir, name)
		if dir == nil or dir == "" then return name end
		return dir .. "/" .. name
	end
	local function notify(text, kind, dur)
		if H.notify then
			H.notify({ title = "Executor", text = text, kind = kind, duration = dur or 3 })
		end
	end

	-- ================= top Editor / Options tabs =================
	local function topTab(text, x)
		local b = make("TextButton", {
			Size = UDim2.new(0, 84, 0, 26), Position = UDim2.new(0, x, 0, 0),
			BackgroundColor3 = COL.element, BackgroundTransparency = 1,
			Font = Enum.Font.GothamMedium, TextSize = 13, TextColor3 = COL.sub,
			Text = text, AutoButtonColor = false, BorderSizePixel = 0,
		}, body)
		round(b, 6)
		return b
	end
	local editorTab = topTab("Editor", 0)
	local optionsTab = topTab("Options", 88)

	local editorPage = make("Frame", {
		Size = UDim2.new(1, 0, 1, -34), Position = UDim2.new(0, 0, 0, 34),
		BackgroundTransparency = 1, BorderSizePixel = 0,
	}, body)
	local optionsPage = make("Frame", {
		Size = UDim2.new(1, 0, 1, -34), Position = UDim2.new(0, 0, 0, 34),
		BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false,
	}, body)

	-- ================= sidebar (file explorer) =================
	local sidebar = make("Frame", {
		Size = UDim2.new(0, 168, 1, 0), Position = UDim2.new(0, 0, 0, 0),
		BackgroundColor3 = COL.element, BackgroundTransparency = 0.35, BorderSizePixel = 0,
	}, editorPage)
	round(sidebar, 6)
	make("UIStroke", { Color = COL.stroke, Thickness = 1 }, sidebar)

	-- two editable roots shown as a nested tree: the dedicated scripts folder and
	-- the whole executor workspace ("" = the executor's file-system root)
	local ROOTS = { { name = "scripts", base = SCRIPTS_ROOT }, { name = "Workspace", base = "" } }

	make("TextLabel", {
		Size = UDim2.new(1, -40, 0, 20), Position = UDim2.new(0, 8, 0, 5),
		BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 12,
		TextColor3 = COL.text, Text = "Explorer", TextXAlignment = Enum.TextXAlignment.Left,
	}, sidebar)
	local newBtn = make("TextButton", {
		Size = UDim2.new(0, 24, 0, 20), Position = UDim2.new(1, -30, 0, 5),
		BackgroundColor3 = COL.element, Font = Enum.Font.GothamBold, TextSize = 15,
		TextColor3 = COL.text, Text = "+", AutoButtonColor = false, BorderSizePixel = 0,
	}, sidebar)
	round(newBtn, 5)
	local fileList = make("ScrollingFrame", {
		Size = UDim2.new(1, -8, 1, -34), Position = UDim2.new(0, 4, 0, 30),
		BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3,
		ScrollBarImageColor3 = COL.accent, CanvasSize = UDim2.new(0, 0, 0, 0),
	}, sidebar)

	-- ================= main area (tabs + editor) =================
	local mainArea = make("Frame", {
		Size = UDim2.new(1, -176, 1, 0), Position = UDim2.new(0, 176, 0, 0),
		BackgroundTransparency = 1, BorderSizePixel = 0,
	}, editorPage)

	local scriptTabBar = make("ScrollingFrame", {
		Size = UDim2.new(1, 0, 0, 26), Position = UDim2.new(0, 0, 0, 0),
		BackgroundTransparency = 1, BorderSizePixel = 0,
		ScrollBarThickness = 0, ScrollingDirection = Enum.ScrollingDirection.X,
		CanvasSize = UDim2.new(0, 0, 0, 0),
	}, mainArea)

	-- the editor is a TextBox that auto-grows inside a ScrollingFrame, so long
	-- scripts scroll vertically. Line wrap is always on, so there's no sideways scroll.
	local editorScroll = make("ScrollingFrame", {
		Size = UDim2.new(1, 0, 1, -66), Position = UDim2.new(0, 0, 0, 30),
		BackgroundColor3 = COL.element, BorderSizePixel = 0,
		ScrollBarThickness = 5, ScrollBarImageColor3 = COL.accent,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ClipsDescendants = true,
	}, mainArea)
	round(editorScroll, 6)
	make("UIStroke", { Color = COL.stroke, Thickness = 1 }, editorScroll)
	-- Explicit margins (not UIPadding) so wrapped text never runs under the scrollbar:
	-- x=12 left, width = frame - 28 leaves ~16px on the right for the 5px scrollbar.
	local EDIT_POS = UDim2.new(0, 12, 0, 10)
	local EDIT_SIZE = UDim2.new(1, -28, 0, 0)
	-- Syntax highlighting: the editable TextBox sits BEHIND with visible text so its
	-- native blinking caret shows; the RichText label sits ON TOP (Active=false, so it
	-- doesn't block clicks) and its coloured glyphs cover the box's plain glyphs exactly.
	-- Result: you see colour + a real caret. Same font/size/wrap so they line up.
	local editorBox = make("TextBox", {
		Size = EDIT_SIZE, Position = EDIT_POS,
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1, Font = Enum.Font.Code, TextSize = 14,
		TextColor3 = COL.text, Text = "",
		MultiLine = true, ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true, BorderSizePixel = 0, ZIndex = 2,
	}, editorScroll)
	local highlightLabel = make("TextLabel", {
		Size = EDIT_SIZE, Position = EDIT_POS, Active = false,
		AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
		Font = Enum.Font.Code, TextSize = 14, RichText = true,
		TextColor3 = Color3.fromRGB(171, 178, 191), Text = "",
		TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true, BorderSizePixel = 0, ZIndex = 3,
	}, editorScroll)

	-- keep the colour overlay in step with the text (debounced so big pastes don't hitch)
	local hlToken = 0
	local function refreshHighlight()
		if editorBox.Text == "" then
			highlightLabel.Text = '<font color="' .. HL.com .. '">-- write your lua here</font>'
		else
			highlightLabel.Text = syntaxHighlight(editorBox.Text)
		end
	end
	connect(editorBox:GetPropertyChangedSignal("Text"), function()
		hlToken = hlToken + 1
		local mine = hlToken
		task.delay(0.03, function()
			if mine == hlToken and highlightLabel.Parent then refreshHighlight() end
		end)
	end)
	refreshHighlight()

	local runBtn = make("TextButton", {
		Size = UDim2.new(0, 120, 0, 30), Position = UDim2.new(0, 0, 1, -32),
		BackgroundColor3 = COL.accent, Font = Enum.Font.GothamBold, TextSize = 13,
		TextColor3 = Color3.new(1, 1, 1), Text = "Run script", AutoButtonColor = false,
		BorderSizePixel = 0,
	}, mainArea)
	round(runBtn, 6)
	local clearBtn = make("TextButton", {
		Size = UDim2.new(0, 84, 0, 30), Position = UDim2.new(0, 128, 1, -32),
		BackgroundColor3 = COL.element, Font = Enum.Font.GothamMedium, TextSize = 13,
		TextColor3 = COL.text, Text = "Clear", AutoButtonColor = false, BorderSizePixel = 0,
	}, mainArea)
	round(clearBtn, 6)
	local saveBtn = make("TextButton", {
		Size = UDim2.new(0, 84, 0, 30), Position = UDim2.new(0, 220, 1, -32),
		BackgroundColor3 = COL.element, Font = Enum.Font.GothamMedium, TextSize = 13,
		TextColor3 = COL.text, Text = "Save", AutoButtonColor = false, BorderSizePixel = 0,
	}, mainArea)
	round(saveBtn, 6)

	-- ================= state + forward decls =================
	local tabsData = {}   -- { { title = , path = , buf = } }
	local curIdx = 0
	local expanded = {}   -- [folderPath] = true when that node is expanded in the tree
	local menuFrame, menuCatcher

	local renderTabs, selectTab, newTab, closeTab
	local refreshFiles, openFile, showMenu, closeMenu, promptName
	local createFile, createFolder, deleteEntry, renameEntry

	local function syncBuf()
		if curIdx > 0 and tabsData[curIdx] then
			tabsData[curIdx].buf = editorBox.Text
		end
	end

	-- ================= script tabs =================
	renderTabs = function()
		for _, ch in ipairs(scriptTabBar:GetChildren()) do
			if ch:IsA("TextButton") then ch:Destroy() end
		end
		local x = 0
		for i, t in ipairs(tabsData) do
			local active = (i == curIdx)
			local tb = make("TextButton", {
				Size = UDim2.new(0, 104, 1, -4), Position = UDim2.new(0, x, 0, 2),
				BackgroundColor3 = active and COL.element or COL.bg,
				BackgroundTransparency = active and 0 or 0.4,
				Font = Enum.Font.Gotham, TextSize = 12,
				TextColor3 = active and COL.text or COL.sub,
				Text = "  " .. t.title, TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd, AutoButtonColor = false, BorderSizePixel = 0,
			}, scriptTabBar)
			round(tb, 5)
			connect(tb.MouseButton1Click, function() click(); selectTab(i) end)
			local xb = make("TextButton", {
				Size = UDim2.new(0, 16, 0, 16), Position = UDim2.new(1, -18, 0.5, -8),
				BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 12,
				TextColor3 = COL.sub, Text = "x", ZIndex = 3, AutoButtonColor = false,
			}, tb)
			connect(xb.MouseButton1Click, function() click(); closeTab(i) end)
			x = x + 108
		end
		local addb = make("TextButton", {
			Size = UDim2.new(0, 26, 1, -4), Position = UDim2.new(0, x, 0, 2),
			BackgroundColor3 = COL.element, BackgroundTransparency = 0.3,
			Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = COL.text,
			Text = "+", AutoButtonColor = false, BorderSizePixel = 0,
		}, scriptTabBar)
		round(addb, 5)
		connect(addb.MouseButton1Click, function() click(); newTab("untitled", nil, "") end)
		scriptTabBar.CanvasSize = UDim2.new(0, x + 30, 0, 0)
	end

	selectTab = function(i)
		syncBuf()
		curIdx = i
		editorBox.Text = tabsData[i] and tabsData[i].buf or ""
		renderTabs()
	end
	newTab = function(title, path, content)
		syncBuf()
		tabsData[#tabsData + 1] = { title = title or "untitled", path = path, buf = content or "" }
		curIdx = #tabsData
		editorBox.Text = content or ""
		renderTabs()
	end
	closeTab = function(i)
		table.remove(tabsData, i)
		if #tabsData == 0 then
			tabsData[1] = { title = "untitled", path = nil, buf = "" }
			curIdx = 1
		elseif curIdx >= i then
			curIdx = math.max(1, curIdx - 1)
		end
		editorBox.Text = tabsData[curIdx].buf
		renderTabs()
	end

	openFile = function(path)
		for i, t in ipairs(tabsData) do
			if t.path == path then selectTab(i); return end
		end
		local content = ""
		pcall(function()
			if readfile then content = readfile(path) or "" end
		end)
		newTab(baseName(path), path, content)
	end

	-- persist the active tab to its file (if it's a real file) on focus loss
	connect(editorBox.FocusLost, function()
		syncBuf()
		local t = tabsData[curIdx]
		if t and t.path then
			pcall(function()
				if writefile then writefile(t.path, editorBox.Text) end
			end)
		end
	end)

	-- ================= file explorer (nested tree) =================
	refreshFiles = function()
		for _, ch in ipairs(fileList:GetChildren()) do
			if ch:IsA("TextButton") then ch:Destroy() end
		end
		local y = 0
		-- depth indents the row; onLeft handles click, target/isFolder feed the menu
		local function addRow(label, icon, depth, bold, onLeft, target, isFolder)
			local row = make("TextButton", {
				Size = UDim2.new(1, -4, 0, 22), Position = UDim2.new(0, 2, 0, y),
				BackgroundColor3 = COL.bg, BackgroundTransparency = bold and 0.1 or 0.25,
				Font = bold and Enum.Font.GothamBold or Enum.Font.Gotham, TextSize = 12,
				TextColor3 = bold and COL.text or COL.sub,
				Text = icon .. "  " .. label, TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd, AutoButtonColor = false, BorderSizePixel = 0,
			}, fileList)
			round(row, 4)
			make("UIPadding", { PaddingLeft = UDim.new(0, 6 + depth * 13) }, row)
			H.animate(row)
			connect(row.MouseButton1Click, function() click(); if onLeft then onLeft() end end)
			connect(row.MouseButton2Click, function()
				local m = UIS:GetMouseLocation()
				showMenu(m.X, m.Y, target, isFolder)
			end)
			y = y + 24
		end
		-- render one directory's children (folders first), recursing into open folders
		local renderDir
		renderDir = function(dir, depth)
			if not hasFiles then return end
			local ok, entries = pcall(listfiles, dir)
			if not ok or type(entries) ~= "table" then return end
			local folders, files = {}, {}
			for _, p in ipairs(entries) do
				if isfolder and isfolder(p) then folders[#folders + 1] = p else files[#files + 1] = p end
			end
			table.sort(folders)
			table.sort(files)
			for _, p in ipairs(folders) do
				local isOpen = expanded[p] == true
				addRow(baseName(p), isOpen and "\u{1F4C2}" or "\u{1F4C1}", depth, false,
					function() expanded[p] = not isOpen; refreshFiles() end, p, true)
				if isOpen then renderDir(p, depth + 1) end
			end
			for _, p in ipairs(files) do
				addRow(baseName(p), "\u{1F4C4}", depth, false, function() openFile(p) end, p, false)
			end
		end
		-- each root is a bold header; roots start expanded
		for _, root in ipairs(ROOTS) do
			local isOpen = expanded[root.base] ~= false
			addRow(root.name, isOpen and "\u{1F4C2}" or "\u{1F4C1}", 0, true,
				function() expanded[root.base] = not isOpen; refreshFiles() end, root.base, true)
			if isOpen then renderDir(root.base, 1) end
		end
		if not hasFiles then
			addRow("no file API", "\u{26A0}\u{FE0F}", 0, false, function() end, nil, false)
		end
		fileList.CanvasSize = UDim2.new(0, 0, 0, y + 4)
	end

	-- ================= file operations =================
	createFile = function(dir, name)
		if name == "" then return end
		if not name:match("%.%w+$") then name = name .. ".lua" end
		local path = joinPath(dir, name)
		pcall(function() if writefile then writefile(path, "") end end)
		expanded[dir] = true
		refreshFiles()
		openFile(path)
	end
	createFolder = function(dir, name)
		if name == "" then return end
		pcall(function() if makefolder then makefolder(joinPath(dir, name)) end end)
		expanded[dir] = true
		refreshFiles()
	end
	deleteEntry = function(path, isFolder)
		pcall(function()
			if isFolder then
				if delfolder then delfolder(path) end
			else
				if delfile then delfile(path) end
			end
		end)
		-- close any tab that pointed at the deleted file
		for i = #tabsData, 1, -1 do
			if tabsData[i].path == path then closeTab(i) end
		end
		refreshFiles()
		notify(baseName(path) .. " deleted", "success", 2)
	end
	renameEntry = function(path, newName)
		if newName == "" then return end
		local newPath = (path:gsub("[^/\\]+$", newName))
		pcall(function()
			if readfile and writefile then
				local c = readfile(path) or ""
				writefile(newPath, c)
				if delfile then delfile(path) end
			end
		end)
		for _, t in ipairs(tabsData) do
			if t.path == path then t.path = newPath; t.title = baseName(newPath) end
		end
		refreshFiles()
		renderTabs()
	end

	-- ================= name prompt overlay =================
	promptName = function(titleText, default, cb)
		local overlay = make("Frame", {
			Name = "Prompt", Size = UDim2.new(1, 0, 1, 0), Position = UDim2.new(0, 0, 0, 0),
			BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.5,
			BorderSizePixel = 0, ZIndex = 50,
		}, f)
		local boxf = make("Frame", {
			Size = UDim2.new(0, 300, 0, 128), Position = UDim2.new(0.5, -150, 0.5, -64),
			BackgroundColor3 = COL.bg, BorderSizePixel = 0, ZIndex = 51,
		}, overlay)
		round(boxf, 8)
		make("UIStroke", { Color = COL.stroke, Thickness = 1 }, boxf)
		make("TextLabel", {
			Size = UDim2.new(1, -20, 0, 24), Position = UDim2.new(0, 12, 0, 10),
			BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 13,
			TextColor3 = COL.text, Text = titleText, TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 52,
		}, boxf)
		local input = make("TextBox", {
			Size = UDim2.new(1, -24, 0, 30), Position = UDim2.new(0, 12, 0, 42),
			BackgroundColor3 = COL.element, Font = Enum.Font.Gotham, TextSize = 13,
			TextColor3 = COL.text, Text = default or "", ClearTextOnFocus = false,
			BorderSizePixel = 0, ZIndex = 52,
		}, boxf)
		round(input, 6)
		local okB = make("TextButton", {
			Size = UDim2.new(0, 80, 0, 28), Position = UDim2.new(1, -92, 1, -38),
			BackgroundColor3 = COL.accent, Font = Enum.Font.GothamBold, TextSize = 13,
			TextColor3 = Color3.new(1, 1, 1), Text = "OK", AutoButtonColor = false,
			BorderSizePixel = 0, ZIndex = 52,
		}, boxf)
		round(okB, 6)
		H.animate(okB)
		local caB = make("TextButton", {
			Size = UDim2.new(0, 80, 0, 28), Position = UDim2.new(1, -178, 1, -38),
			BackgroundColor3 = COL.element, Font = Enum.Font.GothamMedium, TextSize = 13,
			TextColor3 = COL.text, Text = "Cancel", AutoButtonColor = false,
			BorderSizePixel = 0, ZIndex = 52,
		}, boxf)
		round(caB, 6)
		H.animate(caB)
		local done = false
		local function finish(val)
			if done then return end
			done = true
			overlay:Destroy()
			if cb then cb(val) end
		end
		connect(okB.MouseButton1Click, function() click(); finish(input.Text) end)
		connect(caB.MouseButton1Click, function() click(); finish(nil) end)
		connect(input.FocusLost, function(enter) if enter then finish(input.Text) end end)
		task.defer(function() pcall(function() input:CaptureFocus() end) end)
	end

	-- ================= right-click context menu =================
	closeMenu = function()
		if menuFrame then menuFrame:Destroy(); menuFrame = nil end
		if menuCatcher then menuCatcher:Destroy(); menuCatcher = nil end
	end
	showMenu = function(mx, my, target, isFolder)
		closeMenu()
		-- where New file/folder land: inside a folder, or next to a clicked file
		local dir = isFolder and target or parentOf(target or "")
		local isRoot = (target == SCRIPTS_ROOT or target == "")
		local items = {}
		items[#items + 1] = { "New file", function()
			promptName("New file name", "script.lua", function(n) if n then createFile(dir, n) end end)
		end }
		items[#items + 1] = { "New folder", function()
			promptName("New folder name", "folder", function(n) if n then createFolder(dir, n) end end)
		end }
		if target and not isFolder then
			items[#items + 1] = { "Rename", function()
				promptName("Rename", baseName(target), function(n) if n then renameEntry(target, n) end end)
			end }
		end
		if target and not isRoot then
			items[#items + 1] = { "Delete", function() deleteEntry(target, isFolder) end }
		end
		items[#items + 1] = { "Refresh", function() refreshFiles() end }

		menuCatcher = make("Frame", {
			Name = "MenuCatcher", Size = UDim2.new(1, 0, 1, 0), Position = UDim2.new(0, 0, 0, 0),
			BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 58, Active = true,
		}, f)
		local catchBtn = make("TextButton", {
			Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Text = "", ZIndex = 58,
		}, menuCatcher)
		connect(catchBtn.MouseButton1Click, closeMenu)

		local h = #items * 24 + 8
		menuFrame = make("Frame", {
			Name = "Menu", Size = UDim2.new(0, 148, 0, h),
			Position = UDim2.new(0, mx - f.AbsolutePosition.X, 0, my - f.AbsolutePosition.Y),
			BackgroundColor3 = COL.bg, BorderSizePixel = 0, ZIndex = 60,
		}, f)
		round(menuFrame, 6)
		make("UIStroke", { Color = COL.stroke, Thickness = 1 }, menuFrame)
		for i, it in ipairs(items) do
			local mb = make("TextButton", {
				Size = UDim2.new(1, -8, 0, 22), Position = UDim2.new(0, 4, 0, 4 + (i - 1) * 24),
				BackgroundColor3 = COL.element, BackgroundTransparency = 1,
				Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = COL.text,
				Text = "  " .. it[1], TextXAlignment = Enum.TextXAlignment.Left,
				AutoButtonColor = false, BorderSizePixel = 0, ZIndex = 61,
			}, menuFrame)
			round(mb, 4)
			connect(mb.MouseEnter, function() mb.BackgroundTransparency = 0 end)
			connect(mb.MouseLeave, function() mb.BackgroundTransparency = 1 end)
			connect(mb.MouseButton1Click, function()
				click()
				closeMenu()
				it[2]()
			end)
		end
	end

	connect(newBtn.MouseButton1Click, function()
		local p = newBtn.AbsolutePosition
		click()
		showMenu(p.X, p.Y + 22, SCRIPTS_ROOT, true) -- new items go into the scripts root
	end)

	-- ================= run / clear =================
	local clearAfterRun = false
	local function doRun()
		click()
		syncBuf()
		local src = editorBox.Text
		if (src:gsub("%s", "")) == "" then
			notify("Nothing to run", "warn", 2)
			return
		end
		local t = tabsData[curIdx]
		if t and t.path then
			pcall(function() if writefile then writefile(t.path, src) end end)
		end
		if not loadstring then
			notify("This executor has no loadstring", "error", 5)
			return
		end
		local fn, cerr = loadstring(src)
		if not fn then
			notify("Compile error: " .. tostring(cerr), "error", 6)
			return
		end
		local ok, rerr = pcall(fn)
		if not ok then
			notify("Runtime error: " .. tostring(rerr), "error", 6)
			return
		end
		notify("Script ran", "success", 2)
		if clearAfterRun then
			editorBox.Text = ""
			syncBuf()
		end
	end
	connect(runBtn.MouseButton1Click, doRun)
	connect(clearBtn.MouseButton1Click, function()
		click()
		editorBox.Text = ""
		syncBuf()
	end)

	-- save the active tab. If it's already a file, overwrite; otherwise ask for a
	-- name and drop it in the current folder, then show it in the sidebar.
	local function doSave()
		click()
		syncBuf()
		local t = tabsData[curIdx]
		if not t then return end
		if t.path then
			pcall(function() if writefile then writefile(t.path, editorBox.Text) end end)
			notify(baseName(t.path) .. " saved", "success", 2)
			return
		end
		promptName("Save as", "script.lua", function(n)
			if not n or n == "" then return end
			if not n:match("%.%w+$") then n = n .. ".lua" end
			local path = joinPath(SCRIPTS_ROOT, n)
			pcall(function() if writefile then writefile(path, editorBox.Text) end end)
			t.path = path
			t.title = baseName(path)
			expanded[SCRIPTS_ROOT] = true
			renderTabs()
			refreshFiles()
			notify(n .. " saved", "success", 2)
		end)
	end
	connect(saveBtn.MouseButton1Click, doSave)

	-- ================= options page =================
	local function optRow(label, y, initial, onChanged)
		make("TextLabel", {
			Size = UDim2.new(1, -56, 0, 22), Position = UDim2.new(0, 0, 0, y),
			BackgroundTransparency = 1, Font = Enum.Font.GothamMedium, TextSize = 13,
			TextColor3 = COL.text, Text = label, TextXAlignment = Enum.TextXAlignment.Left,
		}, optionsPage)
		makeSwitch(optionsPage, y, initial, onChanged)
	end

	-- open-executor keybind (routes through the hub's bind system, like fly/airwalk)
	make("TextLabel", {
		Size = UDim2.new(1, -140, 0, 22), Position = UDim2.new(0, 0, 0, 0),
		BackgroundTransparency = 1, Font = Enum.Font.GothamMedium, TextSize = 13,
		TextColor3 = COL.text, Text = "Open / close key", TextXAlignment = Enum.TextXAlignment.Left,
	}, optionsPage)
	local keyBtn = make("TextButton", {
		Size = UDim2.new(0, 130, 0, 26), Position = UDim2.new(1, -130, 0, 0),
		BackgroundColor3 = COL.element, Font = Enum.Font.GothamMedium, TextSize = 12,
		TextColor3 = COL.accent, Text = "Key: " .. H.keyFor("executor"),
		AutoButtonColor = false, BorderSizePixel = 0,
	}, optionsPage)
	round(keyBtn, 6)
	local waitingKey, keyCap = false, nil
	connect(keyBtn.MouseButton1Click, function()
		click()
		if waitingKey then return end
		waitingKey = true
		keyBtn.Text = "press a key..."
		keyCap = UIS.InputBegan:Connect(function(inp, gp)
			if gp then return end
			if inp.UserInputType == Enum.UserInputType.Keyboard then
				H.setBind("executor", inp.KeyCode.Name)
				H.keyChangeCooldown = true
				task.delay(0.3, function() H.keyChangeCooldown = false end)
				waitingKey = false
				keyBtn.Text = "Key: " .. H.keyFor("executor")
				if keyCap then keyCap:Disconnect(); keyCap = nil end
			end
		end)
	end)

	optRow("Clear editor after running", 34, false, function(on) clearAfterRun = on end)
	make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 40), Position = UDim2.new(0, 0, 1, -40),
		BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = 11,
		TextColor3 = COL.sub,
		Text = "twinkhub executor  -  files live in workspace/twinkhub/scripts",
		TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Bottom,
		TextWrapped = true,
	}, optionsPage)

	-- ================= top-tab switching =================
	local function selectPage(which)
		local onEditor = which == "editor"
		editorPage.Visible = onEditor
		optionsPage.Visible = not onEditor
		editorTab.BackgroundTransparency = onEditor and 0 or 1
		editorTab.TextColor3 = onEditor and COL.text or COL.sub
		optionsTab.BackgroundTransparency = onEditor and 1 or 0
		optionsTab.TextColor3 = onEditor and COL.sub or COL.text
		closeMenu()
	end
	connect(editorTab.MouseButton1Click, function() click(); selectPage("editor") end)
	connect(optionsTab.MouseButton1Click, function() click(); selectPage("options") end)

	connect(f.Destroying, function()
		if keyCap then keyCap:Disconnect() end
		closeMenu()
	end)

	-- ================= boot =================
	selectPage("editor")
	newTab("untitled", nil, "")
	expanded[SCRIPTS_ROOT] = true -- scripts root starts expanded
	refreshFiles()
end

-- ---------------- invisibility window ----------------
Extra.openInvis = function()
	local f, body = window("InvisUI", "Invisible", 250, 120)
	if not f then
		return
	end
	make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 32),
		Position = UDim2.new(0, 0, 0, 0),
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		TextSize = 12,
		TextColor3 = COL.sub,
		Text = "Client-side: hides you on your own screen.",
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	}, body)
	make("TextLabel", {
		Size = UDim2.new(1, -50, 0, 22),
		Position = UDim2.new(0, 0, 0, 40),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		TextSize = 13,
		TextColor3 = COL.text,
		Text = "Invisible",
		TextXAlignment = Enum.TextXAlignment.Left,
	}, body)
	local setSw = makeSwitch(body, 40, invisOn, function(on)
		Extra.invisSet(on)
	end)
	Extra._syncInvis = setSw
	connect(f.Destroying, function()
		if Extra._syncInvis == setSw then
			Extra._syncInvis = nil
		end
	end)
end

-- ---------------- players window ----------------
Extra.openPlayers = function()
	local f, body = window("PlayersUI", "Players", 340, 380)
	if not f then
		return
	end
	local sc = make("ScrollingFrame", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = COL.sub,
		CanvasSize = UDim2.new(0, 0, 0, 0),
	}, body)
	local layout = make("UIListLayout", {
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, sc)
	make("UIPadding", {
		PaddingTop = UDim.new(0, 4),
		PaddingLeft = UDim.new(0, 4),
		PaddingRight = UDim.new(0, 4),
	}, sc)

	local function addRow(p, i)
		local rf = make("Frame", {
			-- 60, not 54: the ID label runs to y36 and the action buttons sit at y36+, so the
			-- extra height keeps the buttons from overlapping the ID text
			Size = UDim2.new(1, -6, 0, 60),
			BackgroundColor3 = COL.element,
			BorderSizePixel = 0,
			LayoutOrder = i,
		}, sc)
		round(rf, 6)
		make("TextLabel", {
			Size = UDim2.new(1, -12, 0, 18),
			Position = UDim2.new(0, 8, 0, 4),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamMedium,
			TextSize = 13,
			TextColor3 = COL.text,
			Text = p.DisplayName .. "  (@" .. p.Name .. ")",
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
		}, rf)
		make("TextLabel", {
			Size = UDim2.new(1, -12, 0, 14),
			Position = UDim2.new(0, 8, 0, 22),
			BackgroundTransparency = 1,
			Font = Enum.Font.Gotham,
			TextSize = 11,
			TextColor3 = COL.sub,
			Text = "ID " .. p.UserId,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, rf)
		local function mini(text, xoff, col, fn)
			local b = make("TextButton", {
				Size = UDim2.new(0, 62, 0, 20),
				Position = UDim2.new(0, xoff, 1, -24),
				BackgroundColor3 = col,
				Font = Enum.Font.GothamMedium,
				TextSize = 11,
				TextColor3 = Color3.new(1, 1, 1),
				Text = text,
				AutoButtonColor = false,
				BorderSizePixel = 0,
			}, rf)
			round(b, 5)
			connect(b.MouseButton1Click, function()
				click()
				fn()
			end)
		end
		mini("TP", 8, COL.accent, function()
			local thrp = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
			local myhrp = getHRP()
			if thrp and myhrp then
				myhrp.CFrame = thrp.CFrame + Vector3.new(0, 0, 3)
			end
		end)
		mini("Spectate", 76, COL.accent, function()
			local thum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
			if thum then
				workspace.CurrentCamera.CameraSubject = thum
			end
		end)
		mini("Copy ID", 150, COL.stroke, function()
			if setclipboard then
				setclipboard(tostring(p.UserId))
			end
		end)
	end

	for i, p in ipairs(Players:GetPlayers()) do
		addRow(p, i)
	end
	local function sz()
		sc.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y / H.scaleOf(sc) + 6)
	end
	connect(layout:GetPropertyChangedSignal("AbsoluteContentSize"), sz)
	sz()
end

-- ---------------- player info window ----------------
-- Live read-out for ONE player: identity up top, stats below, actions at the bottom.
-- Refreshed on a throttled Heartbeat (4x a second) rather than per-frame -- none of these
-- values are worth 60Hz, and the window is usually open while you do something else.
Extra.openPlayerInfo = function(query)
	-- An already-open window RETARGETS instead of toggling shut, so `<prefix>plrinfo bob`
	-- from the bar does the obvious thing. A bare `plrinfo` still toggles, so it stays
	-- sensible on a keybind.
	if query and query ~= "" and Extra._piLookup then
		Extra._piLookup(query)
		return
	end

	local f, body = window("PlayerInfoUI", "Player Info", 320, 430)
	if not f then
		return
	end

	local target = player

	local searchBox = make("TextBox", {
		Size = UDim2.new(1, -70, 0, 26),
		Position = UDim2.new(0, 0, 0, 0),
		BackgroundColor3 = COL.element,
		Font = Enum.Font.Gotham,
		TextSize = 12,
		TextColor3 = COL.text,
		Text = "",
		PlaceholderText = "name / display name  (blank = you)",
		PlaceholderColor3 = COL.sub,
		ClearTextOnFocus = false,
		BorderSizePixel = 0,
	}, body)
	round(searchBox, 6)

	local findBtn = make("TextButton", {
		Size = UDim2.new(0, 66, 0, 26),
		Position = UDim2.new(1, -66, 0, 0),
		BackgroundColor3 = COL.accent,
		Font = Enum.Font.GothamMedium,
		TextSize = 12,
		TextColor3 = Color3.new(1, 1, 1),
		Text = "Look up",
		AutoButtonColor = false,
		BorderSizePixel = 0,
	}, body)
	round(findBtn, 6)

	-- rbxthumb:// resolves without a yielding GetUserThumbnailAsync call
	local shot = make("ImageLabel", {
		Size = UDim2.new(0, 60, 0, 60),
		Position = UDim2.new(0, 0, 0, 34),
		BackgroundColor3 = COL.element,
		BorderSizePixel = 0,
		Image = "",
	}, body)
	round(shot, 8)

	local nameLbl = make("TextLabel", {
		Size = UDim2.new(1, -68, 0, 22),
		Position = UDim2.new(0, 68, 0, 34),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextColor3 = COL.text,
		Text = "-",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, body)

	local userLbl = make("TextLabel", {
		Size = UDim2.new(1, -68, 0, 16),
		Position = UDim2.new(0, 68, 0, 56),
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		TextSize = 12,
		TextColor3 = COL.sub,
		Text = "-",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, body)

	local idLbl = make("TextLabel", {
		Size = UDim2.new(1, -68, 0, 16),
		Position = UDim2.new(0, 68, 0, 74),
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		TextSize = 11,
		TextColor3 = COL.sub,
		Text = "-",
		TextXAlignment = Enum.TextXAlignment.Left,
	}, body)

	local sc = make("ScrollingFrame", {
		Size = UDim2.new(1, 0, 1, -136),
		Position = UDim2.new(0, 0, 0, 102),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = COL.sub,
		CanvasSize = UDim2.new(0, 0, 0, 0),
	}, body)
	local layout = make("UIListLayout", {
		Padding = UDim.new(0, 2),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, sc)
	make("UIPadding", {
		PaddingTop = UDim.new(0, 4),
		PaddingLeft = UDim.new(0, 4),
		PaddingRight = UDim.new(0, 4),
	}, sc)

	local function stat(name, order)
		local rf = make("Frame", {
			Size = UDim2.new(1, -6, 0, 20),
			BackgroundTransparency = 1,
			LayoutOrder = order,
		}, sc)
		make("TextLabel", {
			Size = UDim2.new(0.45, 0, 1, 0),
			BackgroundTransparency = 1,
			Font = Enum.Font.Gotham,
			TextSize = 12,
			TextColor3 = COL.sub,
			Text = name,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, rf)
		return make("TextLabel", {
			Size = UDim2.new(0.55, 0, 1, 0),
			Position = UDim2.new(0.45, 0, 0, 0),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamMedium,
			TextSize = 12,
			TextColor3 = COL.text,
			Text = "-",
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
		}, rf)
	end

	-- Static rows, always present (orders 1..N). Team is kept because blankStats writes the
	-- "why they're gone" reason into it. Dynamic per-game rows (leaderstats) live below at
	-- LayoutOrder 100+ and are rebuilt only when the target -- or its stat set -- changes.
	local ROWS = {
		"Account age", "Created", "Membership", "Team",
		"Health", "Walk speed", "Jump", "Speed", "Hip height",
		"Rig type", "State", "Floor", "Tool",
		"Position", "Distance", "Ping", "Appearance",
	}
	local val = {}
	for i, n in ipairs(ROWS) do
		val[n] = stat(n, i)
	end

	local function sz()
		sc.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y / H.scaleOf(sc) + 6)
	end
	connect(layout:GetPropertyChangedSignal("AbsoluteContentSize"), sz)
	sz()

	-- ----- dynamic leaderstats section -----
	-- Whatever the game hangs off the player's `leaderstats` folder: cash, kills, levels,
	-- anything. We can't know the names ahead of time, so the rows are built on demand and
	-- torn down when the target (or the set of stat names) changes; their live values are
	-- refreshed each paint straight off the Value objects.
	local dynRows = {} -- frames to destroy on rebuild
	local dynVals = {} -- { obj = ValueBase, label = TextLabel }
	local dynSig -- signature of the current target + its stat names; nil forces a rebuild
	local function clearDyn()
		for _, fr in ipairs(dynRows) do
			fr:Destroy()
		end
		dynRows = {}
		dynVals = {}
	end
	local function header(text, order)
		local rf = make("Frame", {
			Size = UDim2.new(1, -6, 0, 20),
			BackgroundTransparency = 1,
			LayoutOrder = order,
		}, sc)
		make("TextLabel", {
			Size = UDim2.new(1, 0, 1, 0),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamBold,
			TextSize = 12,
			TextColor3 = COL.accent,
			Text = text,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, rf)
		dynRows[#dynRows + 1] = rf
	end
	local function dynStat(name, order)
		local vl = stat(name, order)
		dynRows[#dynRows + 1] = vl.Parent
		return vl
	end
	local function ensureDyn()
		local ls = target and target.Parent == Players and target:FindFirstChild("leaderstats")
		local sig = tostring(target and target.UserId)
		if ls then
			for _, v in ipairs(ls:GetChildren()) do
				sig = sig .. "|" .. v.Name
			end
		end
		if sig == dynSig then
			return
		end
		dynSig = sig
		clearDyn()
		if ls then
			header("Leaderstats", 100)
			local order = 101
			for _, v in ipairs(ls:GetChildren()) do
				if v:IsA("ValueBase") then
					dynVals[#dynVals + 1] = { obj = v, label = dynStat(v.Name, order) }
					order += 1
				end
			end
		end
	end

	local function blankStats(why)
		for _, n in ipairs(ROWS) do
			val[n].Text = "-"
		end
		clearDyn()
		dynSig = nil
		if why then
			val.Team.Text = why
		end
	end

	-- only the identity block is keyed off this: it's the part that costs an image load,
	-- so it's rewritten when the target changes rather than four times a second
	local shownId

	local function paint()
		if not target then
			return
		end
		if target.UserId ~= shownId then
			shownId = target.UserId
			shot.Image = "rbxthumb://type=AvatarHeadShot&id=" .. target.UserId .. "&w=150&h=150"
			nameLbl.Text = target.DisplayName
			userLbl.Text = "@" .. target.Name
			idLbl.Text = "ID " .. target.UserId .. (target == player and "   (you)" or "")
		end
		if target.Parent ~= Players then
			blankStats("left the game")
			return
		end
		val["Account age"].Text = target.AccountAge .. " days"
		-- AccountAge is only day-granular, so the derived date is +/- a day; good enough to eyeball
		val.Created.Text = target.AccountAge > 0
			and os.date("!%Y-%m-%d", os.time() - target.AccountAge * 86400)
			or "-"
		val.Membership.Text = (target.MembershipType == Enum.MembershipType.Premium) and "Premium" or "None"
		val.Team.Text = target.Team and target.Team.Name or "none"
		val.Appearance.Text = tostring(target.CharacterAppearanceId)

		local ch = target.Character
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		local hrp = ch and ch:FindFirstChild("HumanoidRootPart")

		if hum then
			val.Health.Text = ("%d / %d"):format(math.floor(hum.Health), math.floor(hum.MaxHealth))
			val["Walk speed"].Text = ("%g"):format(hum.WalkSpeed)
			-- JumpPower is meaningless when the game drives JumpHeight instead, so say which
			val.Jump.Text = hum.UseJumpPower and ("%g"):format(hum.JumpPower)
				or (("%g"):format(hum.JumpHeight) .. " (height)")
			val["Hip height"].Text = ("%g"):format(hum.HipHeight)
			val["Rig type"].Text = hum.RigType.Name
			local okState, st = pcall(function()
				return hum:GetState().Name
			end)
			val.State.Text = okState and st or "-"
			val.Floor.Text = hum.FloorMaterial.Name
			local tool = ch:FindFirstChildOfClass("Tool")
			val.Tool.Text = tool and tool.Name or "none"
		else
			for _, n in ipairs({ "Health", "Walk speed", "Jump", "Hip height", "Rig type", "State", "Floor", "Tool" }) do
				val[n].Text = "-"
			end
		end

		if hrp then
			local p = hrp.Position
			val.Position.Text = ("%d, %d, %d"):format(math.floor(p.X), math.floor(p.Y), math.floor(p.Z))
			local me = getHRP()
			val.Distance.Text = me and (math.floor((me.Position - p).Magnitude) .. " studs") or "-"
			-- horizontal speed only; vertical is mostly gravity noise
			local v = hrp.AssemblyLinearVelocity
			val.Speed.Text = ("%d studs/s"):format(math.floor(Vector3.new(v.X, 0, v.Z).Magnitude + 0.5))
		else
			val.Position.Text, val.Distance.Text, val.Speed.Text = "no character", "-", "-"
		end

		-- GetNetworkPing is only truthful for yourself; a remote player always reads 0
		val.Ping.Text = (target == player)
			and (math.floor(player:GetNetworkPing() * 1000 + 0.5) .. " ms")
			or "-"

		-- game-specific leaderstats: rebuild rows if the set changed, then refresh values
		ensureDyn()
		for _, d in ipairs(dynVals) do
			if d.obj.Parent then
				d.label.Text = tostring(d.obj.Value)
			end
		end
	end

	-- reply in the placeholder then fade back, same idiom the command bar uses
	local IDLE_HINT = "name / display name  (blank = you)"
	local function hint(msg)
		searchBox.PlaceholderText = msg
		task.delay(2.5, function()
			if searchBox.Parent and searchBox.PlaceholderText == msg then
				searchBox.PlaceholderText = IDLE_HINT
			end
		end)
	end

	local function lookup(txt)
		txt = tostring(txt or ""):gsub("^%s+", ""):gsub("%s+$", "")
		searchBox.Text = ""
		local low = txt:lower()
		-- hubFindPlayer deliberately skips you, so match yourself here
		if txt == "" or low == "me" or low == "self"
			or player.Name:lower():sub(1, #low) == low
			or player.DisplayName:lower():sub(1, #low) == low
		then
			target = player
			paint()
			return
		end
		local found = H.findPlayer(txt)
		if not found then
			hint("no such player")
			return
		end
		target = found
		paint()
	end

	connect(findBtn.MouseButton1Click, function()
		click()
		lookup(searchBox.Text)
	end)
	connect(searchBox.FocusLost, function(enter)
		if enter then
			lookup(searchBox.Text)
		end
	end)

	-- action row. Kept 18px short of the right edge so it never sits under the resize grip.
	local btnRow = make("Frame", {
		Size = UDim2.new(1, -18, 0, 26),
		Position = UDim2.new(0, 0, 1, -26),
		BackgroundTransparency = 1,
	}, body)

	local function act(text, i, colour, fn)
		local b = make("TextButton", {
			Size = UDim2.new(0.333, -4, 1, 0),
			Position = UDim2.new(0.333 * i, 4 * i, 0, 0),
			BackgroundColor3 = colour,
			Font = Enum.Font.GothamMedium,
			TextSize = 12,
			TextColor3 = Color3.new(1, 1, 1),
			Text = text,
			AutoButtonColor = false,
			BorderSizePixel = 0,
		}, btnRow)
		round(b, 6)
		connect(b.MouseButton1Click, function()
			click()
			fn()
		end)
	end

	act("Teleport", 0, COL.accent, function()
		local thrp = target and target.Character and target.Character:FindFirstChild("HumanoidRootPart")
		local myhrp = getHRP()
		if thrp and myhrp then
			myhrp.CFrame = thrp.CFrame + Vector3.new(0, 0, 3)
		else
			hint("nothing to teleport to")
		end
	end)
	act("Spectate", 1, COL.accent, function()
		local thum = target and target.Character and target.Character:FindFirstChildOfClass("Humanoid")
		if thum then
			workspace.CurrentCamera.CameraSubject = thum
		else
			hint("nothing to spectate")
		end
	end)
	act("Copy ID", 2, COL.stroke, function()
		if setclipboard and target then
			pcall(setclipboard, tostring(target.UserId))
			hint("copied " .. target.UserId)
		else
			hint("no setclipboard")
		end
	end)

	-- Own connection, not the hub's: it has to die with the window, or a closed panel
	-- would keep painting labels that no longer exist.
	local acc = 0
	local refresh = RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.25 then
			return
		end
		acc = 0
		paint()
	end)

	Extra._piLookup = lookup
	connect(f.Destroying, function()
		refresh:Disconnect()
		if Extra._piLookup == lookup then
			Extra._piLookup = nil
		end
	end)

	if query and query ~= "" then
		lookup(query)
	else
		paint()
	end
end

-- ---------------- server info window ----------------
Extra.openServerInfo = function()
	local f, body = window("ServerInfoUI", "Server Info", 300, 210)
	if not f then
		return
	end
	local info = {
		{ "Place ID", tostring(game.PlaceId) },
		{ "Job ID", tostring(game.JobId) },
		{ "Players", #Players:GetPlayers() .. " / " .. Players.MaxPlayers },
		{ "Your ID", tostring(player.UserId) },
		{ "Ping", math.floor(player:GetNetworkPing() * 1000 + 0.5) .. " ms" },
	}
	for i, kv in ipairs(info) do
		make("TextLabel", {
			Size = UDim2.new(0.4, 0, 0, 22),
			Position = UDim2.new(0, 0, 0, (i - 1) * 26),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamMedium,
			TextSize = 13,
			TextColor3 = COL.sub,
			Text = kv[1],
			TextXAlignment = Enum.TextXAlignment.Left,
		}, body)
		make("TextLabel", {
			Size = UDim2.new(0.6, 0, 0, 22),
			Position = UDim2.new(0.4, 0, 0, (i - 1) * 26),
			BackgroundTransparency = 1,
			Font = Enum.Font.Gotham,
			TextSize = 13,
			TextColor3 = COL.text,
			Text = kv[2],
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
		}, body)
	end
	local copyBtn = make("TextButton", {
		Size = UDim2.new(1, 0, 0, 26),
		Position = UDim2.new(0, 0, 0, 5 * 26 + 6),
		BackgroundColor3 = COL.accent,
		Font = Enum.Font.GothamMedium,
		TextSize = 12,
		TextColor3 = Color3.new(1, 1, 1),
		Text = "Copy Job ID",
		AutoButtonColor = false,
		BorderSizePixel = 0,
	}, body)
	round(copyBtn, 6)
	connect(copyBtn.MouseButton1Click, function()
		click()
		if setclipboard then
			setclipboard(tostring(game.JobId))
		end
	end)
end

-- re-apply the per-character states after a respawn (a fresh Humanoid drops our values)
connect(player.CharacterAdded, function(c)
	c:WaitForChild("Humanoid")
	task.wait(0.2)
	hipApply()
	if platOn then
		platApply()
	end
	if invisOn then
		invisApply()
	end
end)

H.Extra = Extra
end -- Extras scope

-- ========== COMMAND BAR ==========
-- Inline bar in the bottom strip, sat between the cog (ends x=34) and Unload (starts x=248).
-- hubRunCommand is THE command implementation: this bar, the <prefix>cmdbar popup and
-- player.Chatted all route through it, so the three copies that used to drift are gone.
-- Feedback goes to this bar's placeholder via say(); chat callers just ignore it.
do
-- pulled out of H once, so the body below uses fast locals
local Players, UIS, player, connect, COL, ClickTp = H.Players, H.UIS, H.player, H.connect, H.COL, H.ClickTp
local Binds, make, round, gui, click, main = H.Binds, H.make, H.round, H.gui, H.click, H.main
local world = H.world
local Speed, Grav, Esp, Hitbox, Move, Fly, hubFindPlayer, hubSaveConfig, hubKeyFromName = H.Speed, H.Grav, H.Esp, H.Hitbox, H.Move, H.Fly, H.findPlayer, H.saveConfig, H.keyFromName
local Extra = H.Extra
local isAdmin = H.isAdmin -- gates the Debug commands (same IDs as the Debug tab)
local hubRunCommand

local cmdBox = make("TextBox", {
	Size = UDim2.new(0, 190, 0, 26),
	Position = UDim2.new(0, 40, 1, -32), -- same -32 as the cog so the row lines up
	BackgroundColor3 = COL.element,
	Font = Enum.Font.Gotham,
	TextSize = 12,
	TextColor3 = COL.text,
	Text = "",
	PlaceholderText = "command...  (type help)",
	ClipsDescendants = true,
	PlaceholderColor3 = COL.sub,
	ClearTextOnFocus = false,
	BorderSizePixel = 0,
}, main)
round(cmdBox, 6)
-- never wider than the original 190; shrinks if the version tag + Unload need the room (see bottom)
make("UISizeConstraint", { MaxSize = Vector2.new(190, 26) }, cmdBox)
H.cmdBox = cmdBox

local IDLE = "command...  (type help)"

-- reply in the placeholder, then fade back to the prompt
local function say(msg)
	cmdBox.Text = ""
	cmdBox.PlaceholderText = msg
	task.delay(2.5, function()
		if cmdBox and cmdBox.Parent and cmdBox.PlaceholderText == msg then
			cmdBox.PlaceholderText = IDLE
		end
	end)
end

-- ---------------- user aliases ----------------
-- `alias <command> <name>` lets a user coin their own short name for any command. The map
-- lives in twinkhub/alias.json (alongside config.json and prefix.txt) so it survives a
-- reload. Aliases are a dispatch-time FALLBACK only: hubRunCommand checks the real command
-- registry first, so a user alias can never shadow anything built in.
local HttpService = H.HttpService
local ALIAS_FILE = "twinkhub/alias.json"
local UserAliases = {} -- [aliasName] = commandName, both lowercased

local function loadAliases()
	if not (readfile and isfile) or not isfile(ALIAS_FILE) then
		return
	end
	local ok, raw = pcall(readfile, ALIAS_FILE)
	if not ok then
		return
	end
	local ok2, data = pcall(function()
		return HttpService:JSONDecode(raw)
	end)
	if not (ok2 and type(data) == "table") then
		return
	end
	if data[1] ~= nil or next(data) == nil then
		-- current format: a list of { "command": ..., "aliases": [...] } entries
		for _, entry in ipairs(data) do
			if type(entry) == "table" and type(entry.command) == "string" and type(entry.aliases) == "table" then
				for _, n in ipairs(entry.aliases) do
					if type(n) == "string" then
						UserAliases[n:lower()] = entry.command:lower()
					end
				end
			end
		end
	elseif type(data.aliases) == "table" then
		-- older grouped format: { "aliases": [ { "command": ..., "names": [...] } ] }
		for _, entry in ipairs(data.aliases) do
			if type(entry) == "table" and type(entry.command) == "string" and type(entry.names) == "table" then
				for _, n in ipairs(entry.names) do
					if type(n) == "string" then
						UserAliases[n:lower()] = entry.command:lower()
					end
				end
			end
		end
	else
		-- legacy flat format: { "<alias>": "<command>" } - still read it so old files load
		for a, cmd in pairs(data) do
			if type(a) == "string" and type(cmd) == "string" then
				UserAliases[a:lower()] = cmd:lower()
			end
		end
	end
end

-- HttpService:JSONEncode won't indent, so lay the file out by hand. The flat map is
-- regrouped into one { command, aliases } block per command and each field is put on its
-- own line, so a human opening alias.json can actually read it. Leaf strings still go
-- through JSONEncode for correct escaping; JSONDecode reads the result straight back.
local function serializeAliases()
	local byCommand = {} -- command -> { aliasName, ... }
	for aliasName, cmdName in pairs(UserAliases) do
		byCommand[cmdName] = byCommand[cmdName] or {}
		table.insert(byCommand[cmdName], aliasName)
	end
	local commands = {}
	for cmdName in pairs(byCommand) do
		table.insert(commands, cmdName)
	end
	table.sort(commands)

	local lines = { "[" }
	for ci, cmdName in ipairs(commands) do
		local names = byCommand[cmdName]
		table.sort(names)
		lines[#lines + 1] = "    {"
		lines[#lines + 1] = "        \"command\": " .. HttpService:JSONEncode(cmdName) .. ","
		lines[#lines + 1] = "        \"aliases\": ["
		for ni, n in ipairs(names) do
			lines[#lines + 1] = "            " .. HttpService:JSONEncode(n) .. (ni < #names and "," or "")
		end
		lines[#lines + 1] = "        ]"
		lines[#lines + 1] = "    }" .. (ci < #commands and "," or "")
	end
	lines[#lines + 1] = "]"
	return table.concat(lines, "\n")
end

local function saveAliases()
	if not writefile then
		return false
	end
	-- writefile won't create parent folders, so make sure twinkhub/ is there first
	if makefolder and isfolder and not isfolder("twinkhub") then
		pcall(makefolder, "twinkhub")
	end
	return pcall(writefile, ALIAS_FILE, serializeAliases())
end

pcall(loadAliases)

-- ---------------- command registry ----------------
-- Adding a command is ONE add{} block. `help` and `bind help` are generated from this
-- list, so they can never drift out of sync with what actually runs.
--
--   add{
--     name  = "noclip",              -- what you type
--     alias = { "nc" },              -- optional extra names
--     args  = "<n>",                 -- optional, shown in help only
--     group = "Movement",            -- help section heading (see GROUP_ORDER)
--     help  = "Walk through walls",  -- one-line description
--     bindable = true,               -- offer it in `bind help`
--     run = function(c) ... end,     -- c.arg = text after the name, c.n = that as a number
--   }
--
-- run() returns a string to show in the bar, or nil to stay quiet.
local CMDS, ORDER = {}, {}

local function add(spec)
	ORDER[#ORDER + 1] = spec
	CMDS[spec.name] = spec
	for _, a in ipairs(spec.alias or {}) do
		CMDS[a] = spec
	end
end

local function onoff(b)
	return b and "on" or "off"
end

-- "fly / sfly <speed>"
local function signature(s)
	local out = s.name
	for _, a in ipairs(s.alias or {}) do
		out = out .. " / " .. a
	end
	return s.args and (out .. " " .. s.args) or out
end

-- The most descriptive name for a command: its longest name/alias. Turns `ws` into
-- `walkspeed`, `jp` into `jumppower`, while leaving already-verbose names (fullbright) be.
local function commandLabel(spec)
	local best = spec.name
	for _, a in ipairs(spec.alias or {}) do
		if #a > #best then
			best = a
		end
	end
	return best
end

-- Uppercase the first letter, for tidy notification titles/bodies ("walkspeed" -> "Walkspeed")
local function capitalize(s)
	s = tostring(s or "")
	return s == "" and s or (s:sub(1, 1):upper() .. s:sub(2))
end

-- ---------------- shared window helper ----------------
-- every popup here is the same shape: titled frame + close X + scrolling rows
local function listWindow(name, title, rows)
	local existing = gui:FindFirstChild(name)
	if existing then
		H.popOut(existing, function()
			existing:Destroy()
		end)
		return
	end
	local f = make("Frame", {
		Name = name,
		Size = UDim2.new(0, 380, 0, 420),
		Position = UDim2.new(0.5, -190, 0.5, -210),
		BackgroundColor3 = COL.bg,
		BorderSizePixel = 0,
		Active = true,
	}, gui)
	round(f, 10)
	make("UIStroke", { Color = COL.stroke, Thickness = 1 }, f)
	H.makeResizable(f, 380, 420)

	local bar = make("TextLabel", {
		Size = UDim2.new(1, -44, 0, 34),
		Position = UDim2.new(0, 14, 0, 2),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextColor3 = COL.text,
		Text = title,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, f)
	bar.Active = true

	H.chrome(f, { header = 38, title = bar })

	local sc = make("ScrollingFrame", {
		Size = UDim2.new(1, -20, 1, -48),
		Position = UDim2.new(0, 10, 0, 40),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = COL.sub,
		CanvasSize = UDim2.new(0, 0, 0, 0),
	}, f)
	local layout = make("UIListLayout", {
		Padding = UDim.new(0, 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, sc)
	make("UIPadding", {
		PaddingTop = UDim.new(0, 4),
		PaddingLeft = UDim.new(0, 4),
		PaddingRight = UDim.new(0, 4),
	}, sc)

	for i, r in ipairs(rows) do
		local isHeader = r.header
		local lbl = make("TextLabel", {
			Size = UDim2.new(1, -6, 0, isHeader and 20 or 24),
			BackgroundTransparency = isHeader and 1 or 0,
			Font = isHeader and Enum.Font.GothamBold or Enum.Font.Gotham,
			TextSize = isHeader and 11 or 12,
			TextColor3 = isHeader and COL.sub or COL.text,
			Text = isHeader and r.text or ("  " .. r.text),
			TextXAlignment = Enum.TextXAlignment.Left,
			BorderSizePixel = 0,
			LayoutOrder = i,
		}, sc)
		if not isHeader then
			lbl.BackgroundColor3 = COL.element
			round(lbl, 5)
		end
	end

	local function size()
		sc.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y / H.scaleOf(sc) + 6)
	end
	connect(layout:GetPropertyChangedSignal("AbsoluteContentSize"), size)
	size()

	H.makeDraggable(f, bar)
	H.animateAll(f)
	H.popIn(f)
end

-- ---------------- generated windows ----------------
-- Sections render in this order; anything with an unlisted group is appended after.
-- Bucketing by group means add{} order no longer has to be sorted for clean headers.
local GROUP_ORDER = {
	"Movement", "Combat", "Visuals", "World", "Camera",
	"Players", "Self", "Server", "Chat", "Binds", "Scripts", "Hub",
}

local function openHelp()
	local rows = {}
	local seen = {}
	local function emit(group)
		local first = true
		for _, s in ipairs(ORDER) do
			if s.group == group and not s.debug then -- debug commands live in `debughelp` only
				if first then
					rows[#rows + 1] = { text = string.upper(group), header = true }
					first = false
				end
				rows[#rows + 1] = { text = _G.prefix .. signature(s) .. "   -   " .. s.help }
			end
		end
		seen[group] = true
	end
	for _, g in ipairs(GROUP_ORDER) do
		emit(g)
	end
	for _, s in ipairs(ORDER) do
		if not seen[s.group] then
			emit(s.group)
		end
	end
	-- tab features aren't typed commands, so they aren't in ORDER; document them here
	rows[#rows + 1] = { text = "TAB FEATURES (toggles in the window, not chat commands)", header = true }
	rows[#rows + 1] = { text = "Larp > Stress Tester   -   toggle: local stress test, nudges every anchored map part (client-side only)" }
	rows[#rows + 1] = { text = "Larp > Ping Spoofer   -   type ms in the box: fakes your ping readout + adds real delay to your own sends (client-side only)" }
	rows[#rows + 1] = { text = "Larp > FPS Spoofer   -   type an fps in the box: shows it on the hub overlay + to GetRealPhysicsFPS (client-side only)" }
	rows[#rows + 1] = { text = "Auto > Auto Hold   -   toggle: holds your left mouse button down until turned off" }
	rows[#rows + 1] = { text = "Universal > Aimlock   -   locks your camera onto the nearest player (Head). Toggle key or hold key, both rebindable; Team Check skips teammates" }
	listWindow("HelpUI", "Twink Hub Commands", rows)
end

-- ---------------- script search palette ----------------
-- Opened by the title-bar magnifier (H.openSearch). A text box + live-filtered list of
-- everything you can run: all chat commands, plus the tab toggles. Type to filter; matches
-- whose name starts with what you typed sort to the top (IY-style). Click a row to run it.
local SEARCH_FEATURES = {
	{ title = "Stress Tester", sub = "Larp tab - local stress test (toggle)", search = "stress tester larp lag", tab = "Larp" },
	{ title = "Ping Spoofer", sub = "Larp tab - fake ping + send delay", search = "ping spoofer latency larp", tab = "Larp" },
	{ title = "FPS Spoofer", sub = "Larp tab - fake fps readout", search = "fps spoofer frame rate framerate larp", tab = "Larp" },
	{ title = "Auto Hold", sub = "Auto tab - hold left click (toggle)", search = "auto hold click mouse auto", tab = "Auto" },
	{ title = "Aimlock", sub = "Universal tab - lock camera onto nearest player", search = "aimlock aim lock aimbot camera universal", tab = "Universal" },
}

local function openSearch()
	local existing = gui:FindFirstChild("SearchUI")
	if existing then
		H.popOut(existing, function() existing:Destroy() end)
		return
	end

	-- build the full entry list once per open
	local entries = {}
	for _, spec in ipairs(ORDER) do
		if not spec.debug then
			local names = spec.name
			for _, a in ipairs(spec.alias or {}) do names = names .. " " .. a end
			entries[#entries + 1] = {
				title = _G.prefix .. signature(spec),
				sub = spec.help or "",
				search = (names .. " " .. (spec.help or "")):lower(),
				starts = spec.name:lower(),
				fixing = spec.fixing,
				run = function() hubRunCommand(spec.name) end,
			}
		end
	end
	for _, ft in ipairs(SEARCH_FEATURES) do
		entries[#entries + 1] = {
			title = ft.title, sub = ft.sub, search = ft.search:lower(), starts = ft.title:lower(),
			run = function() H.selectTab(ft.tab) end,
		}
	end

	local f = make("Frame", {
		Name = "SearchUI",
		Size = UDim2.new(0, 360, 0, 400),
		Position = UDim2.new(0.5, -180, 0.5, -200),
		BackgroundColor3 = COL.bg,
		BorderSizePixel = 0,
		Active = true,
	}, gui)
	round(f, 10)
	make("UIStroke", { Color = COL.stroke, Thickness = 1 }, f)
	H.makeResizable(f, 360, 400)

	local bar = make("TextLabel", {
		Size = UDim2.new(1, -44, 0, 34),
		Position = UDim2.new(0, 14, 0, 2),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextColor3 = COL.text,
		Text = "Search Scripts",
		TextXAlignment = Enum.TextXAlignment.Left,
	}, f)
	bar.Active = true
	H.chrome(f, { header = 38, title = bar })

	local box = make("TextBox", {
		Size = UDim2.new(1, -20, 0, 30),
		Position = UDim2.new(0, 10, 0, 42),
		BackgroundColor3 = COL.element,
		Font = Enum.Font.Gotham,
		TextSize = 13,
		TextColor3 = COL.text,
		PlaceholderText = "type a script name...",
		PlaceholderColor3 = COL.sub,
		Text = "",
		ClearTextOnFocus = false,
		BorderSizePixel = 0,
	}, f)
	round(box, 6)

	local sc = make("ScrollingFrame", {
		Size = UDim2.new(1, -20, 1, -84),
		Position = UDim2.new(0, 10, 0, 78),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = COL.sub,
		CanvasSize = UDim2.new(0, 0, 0, 0),
	}, f)
	local layout = make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, sc)

	local function render(query)
		for _, ch in ipairs(sc:GetChildren()) do
			if ch:IsA("TextButton") then ch:Destroy() end
		end
		query = (query or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
		local hits = {}
		for _, e in ipairs(entries) do
			if query == "" or e.search:find(query, 1, true) then
				hits[#hits + 1] = e
			end
		end
		table.sort(hits, function(a, b)
			local as = a.starts:sub(1, #query) == query
			local bs = b.starts:sub(1, #query) == query
			if as ~= bs then return as end -- startswith matches first
			return a.starts < b.starts
		end)
		for i, e in ipairs(hits) do
			local btn = make("TextButton", {
				Size = UDim2.new(1, -6, 0, 38),
				BackgroundColor3 = COL.element,
				Text = "",
				AutoButtonColor = true,
				BorderSizePixel = 0,
				LayoutOrder = i,
			}, sc)
			round(btn, 6)
			make("TextLabel", {
				Size = UDim2.new(1, -16, 0, 18),
				Position = UDim2.new(0, 10, 0, 3),
				BackgroundTransparency = 1,
				Font = Enum.Font.GothamMedium,
				TextSize = 13,
				TextColor3 = COL.text,
				Text = e.title,
				TextXAlignment = Enum.TextXAlignment.Left,
			}, btn)
			make("TextLabel", {
				Size = UDim2.new(1, -16, 0, 14),
				Position = UDim2.new(0, 10, 0, 20),
				BackgroundTransparency = 1,
				Font = Enum.Font.Gotham,
				TextSize = 11,
				TextColor3 = COL.sub,
				Text = e.sub,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
			}, btn)
			if e.fixing then -- cover the row; the name stays faintly readable underneath
				round(make("TextLabel", {
					Size = UDim2.new(1, 0, 1, 0),
					BackgroundColor3 = COL.bg,
					BackgroundTransparency = 0.15,
					BorderSizePixel = 0,
					Font = Enum.Font.GothamBold,
					TextSize = 14,
					TextColor3 = COL.on,
					Text = "Fixing",
					ZIndex = 5,
				}, btn), 6)
			end
			connect(btn.MouseButton1Click, function()
				click()
				H.popOut(f, function() f:Destroy() end)
				pcall(e.run)
			end)
		end
		sc.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y / H.scaleOf(sc) + 6)
	end

	connect(box:GetPropertyChangedSignal("Text"), function() render(box.Text) end)
	connect(layout:GetPropertyChangedSignal("AbsoluteContentSize"), function()
		sc.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y / H.scaleOf(sc) + 6)
	end)

	H.makeDraggable(f, bar)
	H.animateAll(f)
	H.popIn(f)
	render("")
	pcall(function() box:CaptureFocus() end)
end

H.openSearch = openSearch

local function openBindHelp()
	local rows = { { text = "bind <action> <key>   e.g.  bind fly x", header = true } }
	for _, s in ipairs(ORDER) do
		if s.bindable then
			local bound
			for k, c in pairs(Binds) do
				if c == s.name then
					bound = k
					break
				end
			end
			rows[#rows + 1] = { text = s.name .. (bound and ("   [" .. bound .. "]") or "") .. "   -   " .. s.help }
		end
	end
	listWindow("BindHelp", "Bindable actions", rows)
end

-- `alias list` window: mirrors alias.json - one command as a header, its own aliases as
-- indented rows underneath, same grouping the file uses.
local function openAliasList()
	local byCommand = {} -- main command name -> { aliasName, ... }
	for aliasName, cmdName in pairs(UserAliases) do
		-- group under the command's descriptive name (`walkspeed`, not `ws`), so a terse
		-- stored value still lands in the same section as the verbose one
		local spec = CMDS[cmdName]
		local mainName = spec and commandLabel(spec) or cmdName
		byCommand[mainName] = byCommand[mainName] or {}
		table.insert(byCommand[mainName], aliasName)
	end
	local commands = {}
	for cmdName in pairs(byCommand) do
		commands[#commands + 1] = cmdName
	end
	table.sort(commands)

	local rows = {}
	if #commands == 0 then
		rows[#rows + 1] = { text = "no aliases yet - try  alias <command> <name>", header = true }
	else
		for _, cmdName in ipairs(commands) do
			rows[#rows + 1] = { text = cmdName, header = true }
			local names = byCommand[cmdName]
			table.sort(names)
			for _, n in ipairs(names) do
				rows[#rows + 1] = { text = n }
			end
		end
	end
	listWindow("AliasList", "Aliases", rows)
end

-- ---------------- lifted windows ----------------
local function openCmdBar()
	local existing = gui:FindFirstChild("CmdBar")
	if existing then
		H.popOut(existing, function()
			existing:Destroy()
		end)
		return
	end

	local cmdGui = make("Frame", {
		Name = "CmdBar",
		Size = UDim2.new(0, 420, 0, 45),
		Position = UDim2.new(0.5, -210, 1, -80),
		BackgroundColor3 = COL.bg,
		BorderSizePixel = 0,
	}, gui)

	round(cmdGui, 10)

	make("UIStroke", {
		Color = COL.stroke,
		Thickness = 1,
	}, cmdGui)
	H.makeResizable(cmdGui, 420, 45)
	-- no handle: drag it by its border (clicks inside still go to the text box)
	H.makeDraggable(cmdGui)
	H.popIn(cmdGui)

	local box = make("TextBox", {
		-- -34 not -20: leaves the bottom-right corner free for the resize grip
		Size = UDim2.new(1, -34, 1, -10),
		Position = UDim2.new(0, 10, 0, 5),

		BackgroundColor3 = COL.element,

		Font = Enum.Font.Gotham,
		TextSize = 14,

		Text = "",
		TextColor3 = COL.text,

		PlaceholderText = "Enter command here",
		PlaceholderColor3 = COL.sub,

		ClearTextOnFocus = false,

		BorderSizePixel = 0,
	}, cmdGui)

	round(box, 7)

	box.FocusLost:Connect(function(enter)
		if not enter then
			return
		end

		local input = box.Text
		box.Text = ""

		if input == "" then
			return
		end

		hubRunCommand(input)
	end)
	box:CaptureFocus()

-- =========================
-- TELEPORT
-- =========================
end

local function openClickTp()
	if _G.ClickTpCleanup then
		pcall(_G.ClickTpCleanup)
		task.wait()
	end

	local Players = game:GetService("Players")
	local UIS = game:GetService("UserInputService")

	local player = Players.LocalPlayer
	local mouse = player:GetMouse()

	if _G.ClickTpCleanup then
		pcall(_G.ClickTpCleanup)
	end

	local clickConns = {}

	local function clickConnect(signal, func)
		local c = signal:Connect(func)
		table.insert(clickConns, c)
		return c
	end

	-- no local state here on purpose: it all lives in ClickTp so it survives a close
	local waitingModifier = false
	local waitingKey = false

	local clickGui = gui:FindFirstChild("ClickTpUI")

	if clickGui then
		clickGui:Destroy()
	end

	clickGui = make("ScreenGui", {
		Name = "ClickTpUI",
		ResetOnSpawn = false,
	}, gui)

	local frame = make("Frame", {
		Name = "ClickTpFrame",
		-- 162, not 150: the Key button ends at y=138 and the grip needs the corner below it
		Size = UDim2.new(0, 220, 0, 162),
		Position = UDim2.new(0, 20, 0, 250),
		BackgroundColor3 = COL.bg,
		BorderSizePixel = 0,
		Active = true,
	}, clickGui)

	round(frame, 10)

	make("UIStroke", {
		Color = COL.stroke,
		Thickness = 1,
	}, frame)
	H.makeResizable(frame, 220, 162)

	local title = make("TextLabel", {
		Size = UDim2.new(1, -40, 0, 30),
		Position = UDim2.new(0, 10, 0, 5),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextColor3 = COL.text,
		Text = "Click TP",
		TextXAlignment = Enum.TextXAlignment.Left,
	}, frame)

	title.Active = true

	H.chrome(frame, {
		header = 38,
		title = title,
		onClose = function()
			-- settings survive in ClickTp; persist them so a rejoin keeps them too
			pcall(hubSaveConfig)
			-- full teardown, not a bare Destroy: the old version left the UIS listeners
			-- connected, so a closed window still teleported you on the keybind
			if _G.ClickTpCleanup then
				_G.ClickTpCleanup()
			else
				clickGui:Destroy()
			end
		end,
	})

	-- opens showing whatever it was left on
	local toggle = make("TextButton", {
		Size = UDim2.new(1, -20, 0, 28),
		Position = UDim2.new(0, 10, 0, 40),
		BackgroundColor3 = COL.off,
		Text = "Enabled: " .. (ClickTp.enabled and "ON" or "OFF"),
		TextColor3 = COL.text,
		BorderSizePixel = 0,
	}, frame)

	round(toggle, 6)
	toggle.BackgroundColor3 = ClickTp.enabled and COL.on or COL.off

	local mod = make("TextButton", {
		Size = UDim2.new(1, -20, 0, 28),
		Position = UDim2.new(0, 10, 0, 75),
		BackgroundColor3 = COL.element,
		Text = "Modifier: " .. ClickTp.modifier.Name,
		TextColor3 = COL.text,
		BorderSizePixel = 0,
	}, frame)

	round(mod, 6)

	local key = make("TextButton", {
		Size = UDim2.new(1, -20, 0, 28),
		Position = UDim2.new(0, 10, 0, 110),
		BackgroundColor3 = COL.element,
		Text = "Key: " .. ClickTp.key.Name,
		TextColor3 = COL.text,
		BorderSizePixel = 0,
	}, frame)

	round(key, 6)

	toggle.MouseButton1Click:Connect(function()
		ClickTp.enabled = not ClickTp.enabled

		toggle.Text = "Enabled: " .. (ClickTp.enabled and "ON" or "OFF")
		toggle.BackgroundColor3 = ClickTp.enabled and COL.on or COL.off
	end)

	mod.MouseButton1Click:Connect(function()
		waitingModifier = true
		mod.Text = "Modifier: press key"
	end)

	key.MouseButton1Click:Connect(function()
		waitingKey = true
		key.Text = "Key: press key"
	end)

	clickConnect(UIS.InputBegan, function(input, gp)
		if input.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end

		if waitingModifier then
			ClickTp.modifier = input.KeyCode
			waitingModifier = false

			mod.Text = "Modifier: " .. ClickTp.modifier.Name

			return
		end

		if waitingKey then
			ClickTp.key = input.KeyCode
			waitingKey = false

			key.Text = "Key: " .. ClickTp.key.Name

			return
		end

		if gp or not ClickTp.enabled then
			return
		end

		if input.KeyCode == ClickTp.key then
			if UIS:IsKeyDown(ClickTp.modifier) then
				local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")

				if root and mouse.Hit then
					root.CFrame = CFrame.new(mouse.Hit.Position + Vector3.new(0, 3, 0))
				end
			end
		end
	end)

	-- clickConnect, not the hub's connect: this window is rebuilt on every <prefix>clicktp,
	-- so its listeners have to be disconnectable by ClickTpCleanup
	H.makeDraggable(frame, title, clickConnect)
	H.animateAll(frame)
	H.popIn(frame)

	_G.ClickTpToggle = function()
		frame.Visible = not frame.Visible
	end

	_G.ClickTpCleanup = function()
		for _, c in ipairs(clickConns) do
			pcall(function()
				c:Disconnect()
			end)
		end

		if clickGui then
			clickGui:Destroy()
		end

		_G.ClickTpToggle = nil
		_G.ClickTpCleanup = nil
	end

-- DO NOT PUT AN EXTRA "end" HERE

-- =========================
-- SPECTATE
-- =========================
end


-- ---------------- toggles ----------------
add{
	name = "fly",
	alias = { "sfly" },
	args = "<speed>",
	group = "Movement",
	help = "Fly. A number sets the speed",
	bindable = true,
	run = function(c)
		Fly.doSfly(c.arg)
	end,
}
add{
	name = "cframe",
	alias = { "speed" },
	args = "<speed>",
	group = "Movement",
	help = "CFrame movement. A number sets the speed",
	bindable = true,
	run = function(c)
		if c.n then
			_G.CFrameSpeed = H.clampV(c.n, 0, 1000000)
			Speed.updateUI()
			return "cframe speed " .. _G.CFrameSpeed
		end
		Speed.toggle()
		return "cframe toggled"
	end,
}
add{
	name = "gravity",
	alias = { "grav" },
	args = "<n>",
	group = "World",
	help = "Custom gravity. A number sets the value",
	bindable = true,
	run = function(c)
		if c.n then
			Grav.setCustom(c.n)
			return "gravity set to " .. Grav.getCustom()
		end
		Grav.toggle()
		return "gravity toggled"
	end,
}
add{
	name = "noclip",
	group = "Movement",
	help = "Walk through walls",
	bindable = true,
	run = function()
		Move.toggleNoclip()
		return "noclip " .. onoff(Move.isNoclip())
	end,
}
add{
	name = "infjump",
	group = "Movement",
	help = "Jump again in mid-air, forever",
	bindable = true,
	run = function()
		Move.toggleInfJump()
		return "infinite jump " .. onoff(Move.isInfJump())
	end,
}
add{
	name = "spin",
	args = "<speed>",
	group = "Movement",
	help = "Spin your character. A number sets the speed",
	bindable = true,
	run = function(c)
		local on, sp = Move.spin(c.n)
		return on and ("spin on @ " .. sp) or "spin off"
	end,
}
add{
	name = "esp",
	args = "<box|skeleton|health|distance|tracer|chams>",
	group = "Visuals",
	help = "Master ESP, or one type with an argument",
	bindable = true,
	run = function(c)
		if not Esp.hasDrawing() then
			return "no Drawing API"
		end
		if c.arg == "" then
			Esp.toggle()
			return "esp " .. onoff(Esp.isOn())
		end
		local state = Esp.toggleType(c.arg:lower())
		if state == nil then
			return "esp: box | skeleton | health | distance | tracer | chams"
		end
		return "esp " .. c.arg:lower() .. " " .. onoff(state)
	end,
}
add{
	name = "fullbright",
	alias = { "fb" },
	group = "World",
	help = "Remove all darkness",
	bindable = true,
	run = function()
		world.toggleFullbright()
		return "fullbright " .. onoff(world.fullbright)
	end,
}
add{
	name = "nofog",
	group = "World",
	help = "Remove fog",
	bindable = true,
	run = function()
		world.toggleNofog()
		return "fog removal " .. onoff(world.nofog)
	end,
}
add{
	name = "xray",
	group = "Visuals",
	help = "See through the map",
	bindable = true,
	run = function()
		world.toggleXray()
		return "x-ray " .. onoff(world.xrayOn)
	end,
}
add{
	name = "infbaseplate",
	alias = { "infinitebaseplate" },
	group = "World",
	help = "Infinite baseplate",
	bindable = true,
	run = function()
		world.toggleInfBaseplate()
	end,
}
add{
	name = "menu",
	group = "Hub",
	help = "Show / hide the hub",
	bindable = true,
	run = function()
		if main.Visible then
			H.popOut(main, function()
				main.Visible = false
			end)
		else
			main.Visible = true
			H.popIn(main)
		end
	end,
}
add{
	name = "prefix",
	alias = { "setprefix" },
	args = "<string>",
	group = "Hub",
	help = "Change the command prefix",
	run = function(c)
		if not c.arg or c.arg == "" then
			return "Please enter a proper prefix."
		end

		_G.prefix = c.arg
		writefile("twinkhub/prefix.txt", tostring(c.arg))
		return "Prefix changed to '" .. c.arg .. "'"
	end,
}
add{
	name = "alias",
	args = "<command> <name>",
	group = "Hub",
	help = "Make your own name for a command. Also: alias list / alias remove <name|command> / alias clear",
	run = function(c)
		local first, rest = c.arg:match("^(%S*)%s*(.-)$")
		first = first:lower()

		-- alias / alias help / alias list -> open the grouped window
		if first == "" or first == "help" or first == "list" then
			openAliasList()
			return
		end

		if first == "clear" then
			for a in pairs(UserAliases) do
				UserAliases[a] = nil
			end
			saveAliases()
			return "aliases cleared"
		end

		if first == "remove" or first == "rm" or first == "del" then
			local target = (rest:match("^(%S+)") or ""):lower()
			if target == "" then
				return "usage: alias remove <name|command>"
			end
			-- exact alias name -> drop just that one
			if UserAliases[target] then
				UserAliases[target] = nil
				saveAliases()
				return "removed alias '" .. target .. "'"
			end
			-- otherwise treat it as a command and drop every alias under it
			local spec = CMDS[target]
			local wantLabel = spec and commandLabel(spec) or target
			local removed = 0
			for aliasName, cmdName in pairs(UserAliases) do
				local label = CMDS[cmdName] and commandLabel(CMDS[cmdName]) or cmdName
				if label == wantLabel then
					UserAliases[aliasName] = nil
					removed = removed + 1
				end
			end
			if removed > 0 then
				saveAliases()
				return "removed " .. removed .. " alias" .. (removed == 1 and "" or "es") .. " for '" .. wantLabel .. "'"
			end
			return "no alias '" .. target .. "'"
		end

		-- otherwise: alias <command> <name>
		local cmdName = first
		local aliasName = (rest:match("^(%S+)") or ""):lower()
		if aliasName == "" then
			return "usage: alias <command> <name>"
		end
		local spec = CMDS[cmdName]
		if not spec then
			return "unknown command: " .. cmdName
		end
		if CMDS[aliasName] then
			return "'" .. aliasName .. "' is already a command"
		end
		-- store the command's most descriptive name, so alias.json and the list read
		-- `walkspeed` / `jumppower` rather than the terse `ws` / `jp` you may have typed
		local label = commandLabel(spec)
		UserAliases[aliasName] = label
		saveAliases()
		return "alias '" .. aliasName .. "' -> " .. label
	end,
}
add{
	name = "license",
	group = "Hub",
	help = "Read the TTCH license",
	run = function()
		H.openLicense()
	end,
}
add{
	name = "credits",
	alias = { "cred" },
	group = "Hub",
	help = "Show the credits splash",
	run = function()
		if H.credits then
			H.credits(5)
		end
	end,
}

-- ---------------- values ----------------
add{
	name = "ws",
	alias = { "walkspeed" },
	args = "<n>",
	group = "Movement",
	help = "Walk speed (0-500)",
	run = function(c)
		if not c.n then
			return "needs a number"
		end
		Move.setWalkSpeed(c.n)
		return "Set walkspeed to " .. Move.getWalkSpeed()
	end,
}
add{
	name = "jp",
	alias = { "jumppower" },
	args = "<n>",
	group = "Movement",
	help = "Jump power (0-500)",
	run = function(c)
		if not c.n then
			return "needs a number"
		end
		Move.setJumpPower(c.n)
		return "Set jumppower to " .. Move.getJumpPower()
	end,
}
add{
	name = "fov",
	args = "<n|reset>",
	group = "Camera",
	help = "Field of view (1-120), or reset",
	run = function(c)
		if c.arg:lower() == "reset" or c.arg == "" then
			world.fov = 70
			world.fovBox.Text = "70"
			world.applyFov()
			return "fov reset"
		end
		if not c.n then
			return "needs a number or 'reset'"
		end
		world.fov = H.clampV(c.n, 1, 120)
		world.fovBox.Text = tostring(world.fov)
		world.applyFov()
		return "fov " .. world.fov
	end,
}
add{
	name = "hitbox",
	args = "<n>",
	group = "Combat",
	help = "Hitbox size (1-10)",
	run = function(c)
		if not c.n then
			return "needs a number"
		end
		Hitbox.setSize(c.n)
		return "hitbox " .. Hitbox.getSize()
	end,
}
add{
	name = "brightness",
	args = "<n>",
	group = "World",
	help = "Lighting brightness (0-lots)",
	run = function(c)
		if not c.n then
			return "needs a number"
		end
		return "brightness " .. world.setBrightness(c.n)
	end,
}
add{
	name = "time",
	args = "<0-24>",
	group = "World",
	help = "Time of day, 24hr clock",
	run = function(c)
		if not c.n then
			return "needs an hour"
		end
		return "time " .. world.setTime(c.n)
	end,
}

-- ---------------- players ----------------
add{
	name = "tp",
	alias = { "goto" },
	args = "<player>",
	group = "Players",
	help = "Teleport to a player",
	run = function(c)
		local t = hubFindPlayer(c.arg)
		local thrp = t and t.Character and t.Character:FindFirstChild("HumanoidRootPart")
		local myhrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if not (thrp and myhrp) then
			return "player not found"
		end
		myhrp.CFrame = thrp.CFrame + Vector3.new(0, 0, 3)
		return "teleported to " .. t.Name
	end,
}
add{
	name = "sp",
	args = "<player>",
	group = "Players",
	help = "Spectate a player",
	run = function(c)
		local t = hubFindPlayer(c.arg)
		local thum = t and t.Character and t.Character:FindFirstChildOfClass("Humanoid")
		if not thum then
			return "player not found"
		end
		workspace.CurrentCamera.CameraSubject = thum
		return "spectating " .. t.Name
	end,
}
add{
	name = "unsp",
	group = "Players",
	help = "Stop spectating",
	run = function()
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			workspace.CurrentCamera.CameraSubject = hum
		end
		return "stopped spectating"
	end,
}
add{
	name = "clicktp",
	group = "Players",
	help = "Open the Click TP window",
	bindable = true,
	run = openClickTp,
}
add{
	name = "vcmute",
	alias = { "mute" },
	args = "<player>",
	group = "Players",
	help = "Mute a player's VC audio",
	run = function(c)
		local t = hubFindPlayer(c.arg)
		if not t then
			return "player not found"
		end
		-- AudioDeviceInput has no Volume property (setting it throws) - the mute control
		-- is the Muted bool. The input can sit under the character OR the player object.
		local n = 0
		for _, root in ipairs({ t.Character, t }) do
			if root then
				for _, v in ipairs(root:GetDescendants()) do
					if v:IsA("AudioDeviceInput") then
						pcall(function()
							v.Muted = true
						end)
						n = n + 1
					end
				end
			end
		end
		if n == 0 then
			return t.Name .. " has no VC audio (not in voice?)"
		end
		return "muted " .. t.Name
	end,
}
add{
	name = "vcunmute",
	alias = { "unmute" },
	args = "<player>",
	group = "Players",
	help = "Unmute a player's VC audio",
	run = function(c)
		local t = hubFindPlayer(c.arg)
		if not t then
			return "player not found"
		end
		local n = 0
		for _, root in ipairs({ t.Character, t }) do
			if root then
				for _, v in ipairs(root:GetDescendants()) do
					if v:IsA("AudioDeviceInput") then
						pcall(function()
							v.Muted = false
						end)
						n = n + 1
					end
				end
			end
		end
		if n == 0 then
			return t.Name .. " has no VC audio (not in voice?)"
		end
		return "unmuted " .. t.Name
	end,
}

-- ---------------- binds ----------------
add{
	name = "bind",
	args = "<action> <key>",
	group = "Binds",
	help = "Bind a key. Also: bind help / bind list / bind clear",
	run = function(c)
		local action, keyName = c.arg:match("^(%S*)%s*(.-)$")
		action = action:lower()
		if action == "" or action == "help" then
			openBindHelp()
			return
		end
		if action == "list" then
			local out = {}
			for k, cmdName in pairs(Binds) do
				out[#out + 1] = k .. "=" .. cmdName
			end
			return #out > 0 and table.concat(out, " ") or "no binds set"
		end
		if action == "clear" then
			for k in pairs(Binds) do
				Binds[k] = nil
			end
			H.refreshKeys()
			pcall(hubSaveConfig)
			return "binds cleared"
		end
		local spec = CMDS[action]
		if not (spec and spec.bindable) then
			return "can't bind that - try: bind help"
		end
		if keyName == "" then
			return "usage: bind " .. action .. " <key>"
		end
		local kc = hubKeyFromName(keyName)
		if not kc then
			return "unknown key: " .. keyName
		end
		H.setBind(spec.name, kc.Name)
		pcall(hubSaveConfig)
		return "bound " .. kc.Name .. " -> " .. spec.name
	end,
}
add{
	name = "unbind",
	args = "<key>",
	group = "Binds",
	help = "Remove one bind",
	run = function(c)
		local kc = hubKeyFromName(c.arg)
		if not (kc and Binds[kc.Name]) then
			return "nothing bound to that key"
		end
		Binds[kc.Name] = nil
		H.refreshKeys()
		pcall(hubSaveConfig)
		return "unbound " .. kc.Name
	end,
}

-- ---------------- other ----------------
add{
	name = "reset",
	alias = { "respawn" },
	group = "Self",
	help = "Respawn your character",
	bindable = true,
	run = function()
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if not hum then
			return "no character"
		end
		hum.Health = 0
		return "respawning"
	end,
}
add{
	name = "print",
	args = "<text>",
	group = "Scripts",
	help = "Echo text back in the bar",
	run = function(c)
		if c.arg == "" then
			return "needs some text"
		end
		print("[hub] " .. c.arg)
		return c.arg
	end,
}
add{
    name = "antivc",
	alias = { "antivcb", "vcbypass" },
    group = "Scripts",
    help = "Anti-VC (fixing)",
    fixing = true, -- the search list draws FIXING over this row
    run = function()
        return "anti-VC is being fixed"
    end,
}
add{
	name = "rejoin",
	group = "Server",
	help = "Rejoin the same server",
	bindable = true,
	run = function()
		local ts = game:GetService("TeleportService")
		local ok = pcall(function()
			if #Players:GetPlayers() <= 1 then
				ts:Teleport(game.PlaceId, player) -- last one out: a place teleport is all we can do
			else
				ts:TeleportToPlaceInstance(game.PlaceId, game.JobId, player)
			end
		end)
		return ok and "rejoining..." or "rejoin failed"
	end,
}
add{
	name = "runcode",
	alias = { "lua" },
	args = "<code>",
	group = "Scripts",
	help = "Execute Lua",
	run = function(c)
		if c.arg == "" then
			return "needs code"
		end
		local fn, err = loadstring(c.arg)
		if not fn then
			return "load error: " .. tostring(err)
		end
		local ok, res = pcall(fn)
		return ok and "ran ok" or ("error: " .. tostring(res))
	end,
}
add{
	name = "cmdbar",
	group = "Scripts",
	help = "Open the floating command bar",
	bindable = true,
	run = openCmdBar,
}
add{
	name = "help",
	group = "Scripts",
	help = "Open this menu",
	bindable = true,
	run = openHelp,
}
add{
	name = "unload",
	group = "Server",
	help = "Remove the hub",
	bindable = true,
	run = function()
		if _G.ScriptHubCleanup then
			_G.ScriptHubCleanup()
		end
	end,
}
add{
	name = "autohold",
	alias = { "ah" },
	group = "Combat",
	help = "Hold left mouse button (toggle)",
	bindable = true,
	run = function()
		if not (H.AutoHold and H.AutoHold.toggle) then
			return "auto hold unavailable"
		end
		H.AutoHold.toggle()
		if not H.AutoHold.available() then
			return "auto hold: no virtual-input API in this executor"
		end
		return "auto hold " .. (H.AutoHold.isOn() and "on" or "off")
	end,
}
add{
	name = "aimlock",
	alias = { "aim" },
	group = "Combat",
	help = "Lock your camera onto the nearest player (toggle)",
	bindable = true,
	run = function()
		if not (H.Aimlock and H.Aimlock.toggle) then
			return "aimlock unavailable"
		end
		H.Aimlock.toggle()
		return "aimlock " .. (H.Aimlock.isOn() and "on" or "off")
	end,
}

-- ---------------- new command helpers ----------------
-- executor loader: fetch a URL and run it, reporting failures the way the Tools tab does
local function loadUrl(url)
	if not loadstring then
		return "no loadstring"
	end
	local ok, err = pcall(function()
		loadstring(game:HttpGet(url))()
	end)
	return ok and "loaded" or ("failed: " .. tostring(err))
end

-- send to whichever chat system the game runs (new TextChatService or legacy)
local function sendChat(msg)
	local TCS = game:GetService("TextChatService")
	if TCS.ChatVersion == Enum.ChatVersion.TextChatService then
		local channels = TCS:FindFirstChild("TextChannels")
		local ch = channels and channels:FindFirstChild("RBXGeneral")
		if ch then
			ch:SendAsync(msg)
			return true
		end
		return false
	end
	local ev = game:GetService("ReplicatedStorage"):FindFirstChild("DefaultChatSystemChatEvents")
	local say = ev and ev:FindFirstChild("SayMessageRequest")
	if say then
		say:FireServer(msg, "All")
		return true
	end
	return false
end

-- pull the public server list and teleport to another instance; wantSmall picks the emptiest
local function hopTo(wantSmall)
	local TS = game:GetService("TeleportService")
	local HS = game:GetService("HttpService")
	local ok, data = pcall(function()
		return HS:JSONDecode(game:HttpGet(
			"https://games.roblox.com/v1/games/" .. game.PlaceId .. "/servers/Public?sortOrder=Asc&limit=100"
		))
	end)
	if not ok or type(data) ~= "table" or type(data.data) ~= "table" then
		return "server list unavailable"
	end
	local best
	for _, s in ipairs(data.data) do
		if s.id ~= game.JobId and s.playing and s.maxPlayers and s.playing < s.maxPlayers then
			if wantSmall then
				if not best or s.playing < best.playing then
					best = s
				end
			else
				best = s
				break
			end
		end
	end
	if not best then
		return "no other servers found"
	end
	pcall(function()
		TS:TeleportToPlaceInstance(game.PlaceId, best.id, player)
	end)
	return "teleporting..."
end

-- ---------------- Board Notifier ----------------
-- Ported from the standalone Board Notifier script and dressed in the hub theme: the same
-- watch / log / change-text behaviour, but built with make()/round()/COL so it repaints on a
-- theme change like everything else, and wired through connect() so hub Unload tears it down.
-- Toggles: run the command once to open, again to close.
--
-- Game-specific paths (this only does anything in the game the board lives in):
--   text label  : workspace.map.school.input.activate.title.thing
--   change input: PlayerGui.map.object.hub.bg.adjust  (holds a TextBox)
local function openBoardNotifier()
	-- toggle off if already open
	local existing = gui:FindFirstChild("BoardNotifier")
	if existing then
		H.popOut(existing, function()
			existing:Destroy() -- AncestryChanged handler tears down the logs window + connections
		end)
		return "Board Notifier closed"
	end

	-- safe path walk: return nil rather than erroring when the board isn't in this game
	local function findText()
		local node = workspace
		for _, part in ipairs({ "map", "school", "input", "activate", "title", "thing" }) do
			node = node and node:FindFirstChild(part)
		end
		return node
	end

	local function findAdjust()
		local pg = player:FindFirstChildOfClass("PlayerGui")
		local node = pg
		for _, part in ipairs({ "map", "object", "hub", "bg", "adjust" }) do
			node = node and node:FindFirstChild(part)
		end
		return node
	end

	local thing = findText()
	if not thing then
		H.notify({ title = "Board Notifier", text = "Board not found in this game.", kind = "error" })
		return "board not found"
	end

	local toggled = true
	local logsShown = false
	local lastText = tostring(thing.Text)
	local logOrder = 0
	local localConns = {} -- disconnect these when the window closes

	-- Registers a connection for the close/unload teardown. Two call styles:
	--   track(connect(sig, fn))  -- wrap an already-made connection
	--   track(sig, fn)           -- connect + track in one (also matches makeDraggable's conn arg)
	local function track(sig, fn)
		local c = fn and connect(sig, fn) or sig
		localConns[#localConns + 1] = c
		return c
	end

	-- ---- main window ----
	local win = make("Frame", {
		Name = "BoardNotifier",
		Size = UDim2.new(0, 340, 0, 250),
		Position = UDim2.new(0.5, -170, 0.5, -125),
		BackgroundColor3 = COL.bg,
		BorderSizePixel = 0,
		Active = true,
	}, gui)
	round(win, 10)
	make("UIStroke", { Color = COL.stroke, Thickness = 1 }, win)
	make("UIScale", { Scale = 1 }, win) -- so popIn/popOut have a scale to animate

	local bar = make("TextLabel", {
		Size = UDim2.new(1, -44, 0, 34),
		Position = UDim2.new(0, 14, 0, 2),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextColor3 = COL.text,
		Text = "Board Notifier",
		TextXAlignment = Enum.TextXAlignment.Left,
	}, win)
	bar.Active = true

	-- board-style yellow minimize + red close; the default close destroys the window and the
	-- AncestryChanged handler below tears down the logs window + connections
	H.chrome(win, {
		header = 40,
		title = bar,
	})

	local currentLabel = make("TextLabel", {
		Size = UDim2.new(1, -20, 0, 48),
		Position = UDim2.new(0, 10, 0, 44),
		BackgroundColor3 = COL.element,
		BorderSizePixel = 0,
		Font = Enum.Font.Gotham,
		TextSize = 13,
		TextColor3 = COL.text,
		Text = "Current: " .. lastText,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
	}, win)
	round(currentLabel, 6)

	local toggleBtn = make("TextButton", {
		Size = UDim2.new(0, 155, 0, 36),
		Position = UDim2.new(0, 10, 0, 102),
		BackgroundColor3 = COL.accent,
		BorderSizePixel = 0,
		Font = Enum.Font.GothamBold,
		TextSize = 13,
		TextColor3 = Color3.new(1, 1, 1),
		Text = "Watcher: ON",
		AutoButtonColor = false,
	}, win)
	round(toggleBtn, 6)

	local getBtn = make("TextButton", {
		Size = UDim2.new(0, 155, 0, 36),
		Position = UDim2.new(1, -165, 0, 102),
		BackgroundColor3 = COL.element,
		BorderSizePixel = 0,
		Font = Enum.Font.GothamBold,
		TextSize = 13,
		TextColor3 = COL.text,
		Text = "Get Current Text",
		AutoButtonColor = false,
	}, win)
	round(getBtn, 6)

	local changeBtn = make("TextButton", {
		Size = UDim2.new(1, -20, 0, 36),
		Position = UDim2.new(0, 10, 0, 146),
		BackgroundColor3 = COL.element,
		BorderSizePixel = 0,
		Font = Enum.Font.GothamBold,
		TextSize = 13,
		TextColor3 = COL.text,
		Text = "Change Board Text",
		AutoButtonColor = false,
	}, win)
	round(changeBtn, 6)

	local logsBtn = make("TextButton", {
		Size = UDim2.new(1, -20, 0, 36),
		Position = UDim2.new(0, 10, 0, 190),
		BackgroundColor3 = COL.element,
		BorderSizePixel = 0,
		Font = Enum.Font.GothamBold,
		TextSize = 13,
		TextColor3 = COL.text,
		Text = "Logs",
		AutoButtonColor = false,
	}, win)
	round(logsBtn, 6)

	-- ---- logs window (built lazily so it shares the theme + drag helpers) ----
	local logsWin, logScroll
	local function buildLogs()
		logsWin = make("Frame", {
			Name = "BoardNotifierLogs",
			Size = UDim2.new(0, 420, 0, 320),
			Position = UDim2.new(0.5, -210, 0.5, -160),
			BackgroundColor3 = COL.bg,
			BorderSizePixel = 0,
			Active = true,
			Visible = false,
		}, gui)
		round(logsWin, 10)
		make("UIStroke", { Color = COL.stroke, Thickness = 1 }, logsWin)
		make("UIScale", { Scale = 1 }, logsWin) -- so popIn/popOut have a scale to animate

		local logsBar = make("TextLabel", {
			Size = UDim2.new(1, -44, 0, 34),
			Position = UDim2.new(0, 14, 0, 2),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamBold,
			TextSize = 15,
			TextColor3 = COL.text,
			Text = "Board Logs",
			TextXAlignment = Enum.TextXAlignment.Left,
		}, logsWin)
		logsBar.Active = true

		-- close just hides the logs window (the notifier keeps running); plus minimize
		H.chrome(logsWin, {
			header = 40,
			title = logsBar,
			onClose = function()
				logsShown = false
				logsWin.Visible = false
			end,
		})

		logScroll = make("ScrollingFrame", {
			Size = UDim2.new(1, -20, 1, -44),
			Position = UDim2.new(0, 10, 0, 40),
			BackgroundColor3 = COL.element,
			BorderSizePixel = 0,
			ScrollBarThickness = 4,
			ScrollBarImageColor3 = COL.sub,
			CanvasSize = UDim2.new(0, 0, 0, 0),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
		}, logsWin)
		round(logScroll, 6)
		make("UIListLayout", {
			Padding = UDim.new(0, 4),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}, logScroll)
		make("UIPadding", {
			PaddingTop = UDim.new(0, 8),
			PaddingBottom = UDim.new(0, 20), -- extra room so the last log isn't jammed at the edge
			PaddingLeft = UDim.new(0, 8),
			PaddingRight = UDim.new(0, 8),
		}, logScroll)

		H.makeDraggable(logsWin, logsBar, track)
	end

	local function addLog(text)
		if not logsWin then
			buildLogs()
		end
		logOrder += 1
		make("TextLabel", {
			Name = "Log_" .. logOrder,
			Size = UDim2.new(1, -5, 0, 32),
			BackgroundTransparency = 1,
			Font = Enum.Font.Code,
			TextSize = 12,
			TextColor3 = COL.sub,
			Text = "[" .. os.date("%I:%M:%S %p") .. "] -- " .. tostring(text),
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Center,
			LayoutOrder = logOrder,
		}, logScroll)
	end

	-- ---- behaviour ----
	track(connect(toggleBtn.MouseButton1Click, function()
		click()
		toggled = not toggled
		if toggled then
			toggleBtn.Text = "Watcher: ON"
			toggleBtn.BackgroundColor3 = COL.accent
			lastText = tostring(thing.Text)
			H.notify({ title = "Board Notifier", text = "Watcher enabled", kind = "success" })
		else
			toggleBtn.Text = "Watcher: OFF"
			toggleBtn.BackgroundColor3 = COL.off
			H.notify({ title = "Board Notifier", text = "Watcher disabled", kind = "warn" })
		end
	end))

	track(connect(getBtn.MouseButton1Click, function()
		click()
		local text = tostring(thing.Text)
		currentLabel.Text = "Current: " .. text
		H.notify({ title = "Board Notifier", text = "Current: " .. text })
	end))

	track(connect(changeBtn.MouseButton1Click, function()
		click()
		local adjust = findAdjust()
		if not adjust then
			H.notify({ title = "Board Notifier", text = "Change input not found.", kind = "error" })
			return
		end
		-- reveal the whole ancestor chain so the built-in box can take focus
		local node = adjust
		while node do
			if node:IsA("GuiObject") then
				node.Visible = true
			elseif node:IsA("LayerCollector") then
				node.Enabled = true
			end
			node = node.Parent
		end
		task.wait()
		local box
		for _, o in ipairs(adjust:GetDescendants()) do
			if o:IsA("TextBox") then
				box = o
				break
			end
		end
		if box then
			box.Visible = true
			box.TextEditable = true
			box:CaptureFocus()
		else
			H.notify({ title = "Board Notifier", text = "No input box found.", kind = "error" })
		end
	end))

	track(connect(logsBtn.MouseButton1Click, function()
		click()
		if not logsWin then
			buildLogs()
		end
		logsShown = not logsShown
		if logsShown then
			logsWin.Visible = true
			H.popIn(logsWin)
		else
			H.popOut(logsWin, function()
				logsWin.Visible = false
			end)
		end
	end))

	track(connect(thing:GetPropertyChangedSignal("Text"), function()
		local newText = tostring(thing.Text)
		currentLabel.Text = "Current: " .. newText
		if newText ~= lastText then
			addLog(newText)
			if toggled then
				H.notify({ title = "Board Notifier", text = "New text: " .. newText })
			end
		end
		lastText = newText
	end))

	-- when the window is destroyed (hub Unload, or the toggle re-run), drop the watcher
	-- connections and the logs window with it
	track(connect(win.AncestryChanged, function(_, parent)
		if not parent then
			for _, c in ipairs(localConns) do
				pcall(function()
					c:Disconnect()
				end)
			end
			if logsWin then
				logsWin:Destroy()
			end
		end
	end))

	H.makeDraggable(win, bar, track)
	H.animateAll(win)
	H.popIn(win)
	H.notify({ title = "Board Notifier", text = "Loaded successfully.", kind = "success" })
	return "Board Notifier opened"
end

add{
	name = "boardnotifier",
	alias = { "boardnotis", "boardnoti" },
	group = "World",
	help = "Watch, log & change the school board text",
	bindable = true,
	run = openBoardNotifier,
}

-- ---------------- Movement ----------------
add{
	name = "airwalk",
	args = "<offset>",
	group = "Movement",
	help = "Walk on air. A number sets the drop below your feet",
	bindable = true,
	run = function(c)
		if c.n then
			Extra.airSetOffset(c.n)
			if not Extra.airIsOn() then
				Extra.airSet(true)
			end
			return "airwalk offset " .. c.n
		end
		Extra.airToggle()
		return "airwalk " .. onoff(Extra.airIsOn())
	end,
}
add{
	name = "airwalkgui",
	alias = { "awgui" },
	group = "Movement",
	help = "Open the airwalk window (toggle, offset, keybind)",
	run = function()
		Extra.openAirwalk()
	end,
}
add{
	name = "executor",
	alias = { "exec" },
	group = "Tools",
	help = "Open the in-game Lua script executor",
	bindable = true,
	run = function()
		Extra.openExecutor()
	end,
}
add{
	name = "platform",
	alias = { "hover" },
	group = "Movement",
	help = "Hang at your current height, don't fall",
	bindable = true,
	run = function()
		Extra.platToggle()
		return "platform hover " .. onoff(Extra.platIsOn())
	end,
}
add{
	name = "hipheight",
	alias = { "hip" },
	args = "<n>",
	group = "Movement",
	help = "Float this many studs above the ground",
	run = function(c)
		if not c.n then
			return "needs a number"
		end
		return "hip height " .. Extra.setHip(c.n)
	end,
}
add{
	name = "antivoid",
	group = "Movement",
	help = "Teleport back up if you fall out of the map",
	bindable = true,
	run = function()
		Extra.voidToggle()
		return "anti-void " .. onoff(Extra.voidIsOn())
	end,
}

-- ---------------- World ----------------
add{
	name = "day",
	group = "World",
	help = "Set the time to midday",
	bindable = true,
	run = function()
		return "time " .. world.setTime(14)
	end,
}
add{
	name = "night",
	group = "World",
	help = "Set the time to midnight",
	bindable = true,
	run = function()
		return "time " .. world.setTime(0)
	end,
}
add{
	name = "ambient",
	args = "<RRGGBB>",
	group = "World",
	help = "Set the ambient light colour",
	run = function(c)
		local hex = (c.arg or ""):gsub("#", ""):gsub("%s", "")
		if #hex ~= 6 or hex:match("%X") then
			return "usage: ambient RRGGBB"
		end
		local r, g, b = tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16)
		local L = game:GetService("Lighting")
		local col = Color3.fromRGB(r, g, b)
		L.Ambient = col
		L.OutdoorAmbient = col
		return "ambient set"
	end,
}

-- ---------------- Camera ----------------
add{
	name = "freecam",
	alias = { "fc" },
	group = "Camera",
	help = "Detached free camera (WASD, E/Q up-down, Shift faster)",
	bindable = true,
	run = function()
		Extra.freecamToggle()
		return "freecam " .. onoff(Extra.freecamIsOn())
	end,
}
add{
	name = "firstperson",
	alias = { "fp" },
	group = "Camera",
	help = "Lock to first person",
	bindable = true,
	run = function()
		player.CameraMode = Enum.CameraMode.LockFirstPerson
		return "first person"
	end,
}
add{
	name = "thirdperson",
	alias = { "tp3" },
	group = "Camera",
	help = "Unlock third person and max the zoom",
	bindable = true,
	run = function()
		player.CameraMode = Enum.CameraMode.Classic
		player.CameraMaxZoomDistance = 128
		return "third person"
	end,
}
add{
	name = "fixcam",
	group = "Camera",
	help = "Reset the camera to normal",
	bindable = true,
	run = function()
		local cam = workspace.CurrentCamera
		cam.CameraType = Enum.CameraType.Custom
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			cam.CameraSubject = hum
		end
		return "camera reset"
	end,
}
add{
	name = "lockfov",
	group = "Camera",
	help = "Hold the FOV against game changes",
	bindable = true,
	run = function()
		Extra.lockFovToggle()
		return "lock fov " .. onoff(Extra.lockFovIsOn())
	end,
}

-- ---------------- Players ----------------
add{
	name = "tppos",
	args = "<x,y,z>",
	group = "Players",
	help = "Teleport to raw coordinates",
	run = function(c)
		local x, y, z = c.arg:match("(-?%d+%.?%d*)[, ]+(-?%d+%.?%d*)[, ]+(-?%d+%.?%d*)")
		local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if not (x and hrp) then
			return "usage: tppos x,y,z"
		end
		hrp.CFrame = CFrame.new(tonumber(x), tonumber(y), tonumber(z))
		return "teleported"
	end,
}
add{
	name = "getpos",
	alias = { "pos" },
	group = "Players",
	help = "Print + copy your position",
	run = function()
		local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if not hrp then
			return "no character"
		end
		local p = hrp.Position
		local s = string.format("%.1f, %.1f, %.1f", p.X, p.Y, p.Z)
		if setclipboard then
			pcall(setclipboard, s)
		end
		return s
	end,
}
add{
	name = "players",
	alias = { "plist" },
	group = "Players",
	help = "Open the players window",
	run = function()
		Extra.openPlayers()
	end,
}
add{
	name = "playerinfo",
	alias = { "plrinfo" },
	args = "<player>",
	group = "Players",
	help = "Live info window for a player (blank = you)",
	bindable = true,
	run = function(c)
		Extra.openPlayerInfo(c.arg)
	end,
}
add{
	name = "notifs",
	alias = { "joinleave", "jl" },
	args = "<on/off>",
	group = "Players",
	help = "Toast when players join or leave the server",
	bindable = true,
	run = function(c)
		local a = (c.arg or ""):lower()
		if a == "on" or a == "1" or a == "true" then
			Extra.notifSet(true)
		elseif a == "off" or a == "0" or a == "false" then
			Extra.notifSet(false)
		else
			Extra.notifToggle()
		end
		return "join/leave notifications " .. onoff(Extra.notifIsOn())
	end,
}
add{
	name = "friendtoasts",
	alias = { "friendnotifs", "ft" },
	args = "<on/off>",
	group = "Players",
	help = "Toast + ding only when a friend joins or leaves",
	bindable = true,
	run = function(c)
		local a = (c.arg or ""):lower()
		if a == "on" or a == "1" or a == "true" then
			Extra.friendSet(true)
		elseif a == "off" or a == "0" or a == "false" then
			Extra.friendSet(false)
		else
			Extra.friendToggle()
		end
		return "friend toasts " .. onoff(Extra.friendIsOn())
	end,
}
-- ---------------- Self ----------------
add{
	name = "refresh",
	alias = { "re" },
	group = "Self",
	help = "Respawn but keep your position",
	bindable = true,
	run = function()
		local ch = player.Character
		local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
		if not hrp then
			return "no character"
		end
		local cf = hrp.CFrame
		player.CharacterAdded:Once(function(c)
			local h = c:WaitForChild("HumanoidRootPart")
			task.wait(0.15)
			h.CFrame = cf
		end)
		local hum = ch:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.Health = 0
		end
		return "refreshing"
	end,
}
add{
	name = "invisible",
	alias = { "inv" },
	group = "Self",
	help = "Open the invisibility window",
	run = function()
		Extra.openInvis()
	end,
}
add{
	name = "antifling",
	group = "Self",
	help = "Resist fling attacks",
	bindable = true,
	run = function()
		world.toggleAntifling() -- drives the World-tab switch, which calls antiflingSet
		return "anti-fling " .. onoff(Extra.antiflingIsOn())
	end,
}

-- ---------------- Server ----------------
add{
	name = "serverhop",
	alias = { "shop" },
	group = "Server",
	help = "Hop to a different server",
	run = function()
		return hopTo(false)
	end,
}
add{
	name = "smallserver",
	group = "Server",
	help = "Join the emptiest available server",
	run = function()
		return hopTo(true)
	end,
}
add{
	name = "serverinfo",
	group = "Server",
	help = "Open the server info window",
	run = function()
		Extra.openServerInfo()
	end,
}
add{
	name = "copyid",
	args = "<player>",
	group = "Server",
	help = "Copy a player's user id",
	run = function(c)
		local t = hubFindPlayer(c.arg)
		if not t then
			return "player not found"
		end
		if setclipboard then
			pcall(setclipboard, tostring(t.UserId))
		end
		return "copied " .. t.UserId
	end,
}
add{
	name = "antiafk",
	alias = { "afk" },
	group = "Server",
	help = "Block the 20-minute idle kick",
	bindable = true,
	run = function()
		if _G.HubAntiAfk then
			_G.HubAntiAfk:Disconnect()
			_G.HubAntiAfk = nil
			return "anti-afk off"
		end
		local vu = game:GetService("VirtualUser")
		_G.HubAntiAfk = player.Idled:Connect(function()
			vu:CaptureController()
			vu:ClickButton2(Vector2.new())
		end)
		return "anti-afk on"
	end,
}
add{
	name = "fpscap",
	args = "<n>",
	group = "Server",
	help = "Cap your FPS (executor feature)",
	run = function(c)
		if not c.n then
			return "needs a number"
		end
		if not setfpscap then
			return "no setfpscap on this executor"
		end
		setfpscap(c.n)
		return "fps cap " .. c.n
	end,
}
add{
	name = "fps",
	group = "Server",
	help = "Show / hide the FPS + ping overlay",
	bindable = true,
	run = function()
		local g = H.guiHost:FindFirstChild("FpsPingGui")
		if not g then
			return "no fps overlay"
		end
		g.Enabled = not g.Enabled
		return "fps overlay " .. onoff(g.Enabled)
	end,
}
add{
	name = "ping",
	group = "Server",
	help = "Print your ping",
	run = function()
		return "ping " .. math.floor(player:GetNetworkPing() * 1000 + 0.5) .. "ms"
	end,
}

-- ---------------- Chat ----------------
add{
	name = "chat",
	args = "<msg>",
	group = "Chat",
	help = "Send a chat message",
	run = function(c)
		if c.arg == "" then
			return "needs a message"
		end
		return sendChat(c.arg) and "sent" or "chat failed"
	end,
}
add{
	name = "spam",
	args = "<msg>",
	group = "Chat",
	help = "Repeat a message every second (run again to stop)",
	run = function(c)
		if _G.HubSpam then
			_G.HubSpam = false
			return "spam off"
		end
		if c.arg == "" then
			return "needs a message"
		end
		_G.HubSpam = true
		task.spawn(function()
			while _G.HubSpam do
				pcall(sendChat, c.arg)
				task.wait(1)
			end
		end)
		return "spamming (run spam again to stop)"
	end,
}
add{
	name = "clearchat",
	group = "Chat",
	help = "Push your chat history off-screen",
	run = function()
		for _ = 1, 40 do
			pcall(function()
				game:GetService("StarterGui"):SetCore("ChatMakeSystemMessage", { Text = " " })
			end)
		end
		return "chat cleared"
	end,
}
add{
	name = "cl",
	alias = { "chatlogs", "chatlog" },
	group = "Chat",
	help = "Open/close the Chat Logs window (Logging tab)",
	bindable = true,
	run = function()
		return H.Logging.toggleChat()
	end,
}
add{
	name = "jll",
	alias = { "jllogs", "joinlogs" },
	group = "Players",
	help = "Open/close the J/L Logs window: joins + leaves (Logging tab)",
	bindable = true,
	run = function()
		return H.Logging.toggleJL()
	end,
}

-- ---------------- Scripts ----------------
-- These URLs point at long-standing community utilities; if one 404s, swap the URL.
add{
	name = "run",
	args = "<url>",
	group = "Scripts",
	help = "HttpGet + run a remote script",
	run = function(c)
		if c.arg == "" then
			return "needs a url"
		end
		return loadUrl(c.arg)
	end,
}
add{
	name = "dex",
	group = "Scripts",
	help = "Load the DEX explorer",
	run = function()
		return loadUrl("https://raw.githubusercontent.com/infyiff/backup/main/dex.lua")
	end,
}
add{
	name = "dex++",
	group = "Scripts",
	help = "Load the DEX++ explorer",
	run = function()
		return loadUrl("https://github.com/AZYsGithub/DexPlusPlus/releases/latest/download/out.lua")
	end,
}
add{
	name = "infyield",
	alias = { "iy" },
	group = "Scripts",
	help = "Load Infinite Yield",
	run = function()
		return loadUrl("https://raw.githubusercontent.com/EdgeIY/infiniteyield/master/source")
	end,
}
add{
	name = "remotespy",
	group = "Scripts",
	help = "Load a remote-event logger",
	run = function()
		return loadUrl("https://raw.githubusercontent.com/78n/SimpleSpy/master/SimpleSpySource.lua")
	end,
}
add{
	name = "ninjalegends",
	alias = { "nl" },
	group = "Scripts",
	help = "Load the Ninja Legends auto farm",
	run = function()
		if game.GameId ~= 1335695570 then
			return "join Ninja Legends first"
		end
		return loadUrl("https://pastefy.app/hBJK1C86/raw")
	end,
}
add{
	name = "dogs",
	group = "Scripts",
	help = "Load the Dogs game script (Inf Stamina + Scan)",
	run = function()
		local fn, err = loadstring(H.toolSources["dogs"], "=dogs") -- bundled: the repo is private
		if not fn then
			return "dogs: " .. tostring(err)
		end
		task.spawn(fn)
		return "loaded Dogs script"
	end,
}
add{
	name = "car-obby",
	group = "Scripts",
	help = "Load the Car Obby utility (Speed, ESP, Noclip, Auto Drive, Pumpkins)",
	run = function()
		local fn, err = loadstring(H.toolSources["car-obby"], "=car-obby")
		if not fn then
			return "car-obby: " .. tostring(err)
		end
		task.spawn(fn)
		return "loaded Car Obby utility"
	end,
}
add{
	name = "fecheck",
	group = "Scripts",
	help = "Report whether the game is FilteringEnabled",
	run = function()
		return workspace.FilteringEnabled and "FE is ON (filtering enabled)" or "FE is OFF"
	end,
}
-- ---------------- debug commands ----------------
-- Registered only for the Debug user IDs (same gate as the Debug tab), so for everyone else
-- they don't exist at all. Flagged `debug = true`: hidden from `help`, listed by `debughelp`.
if isAdmin then
	local Stats = game:GetService("Stats")
	local dbgFrozen = false

	local function copyOut(v)
		if setclipboard then
			pcall(setclipboard, tostring(v))
			return "copied: " .. tostring(v)
		end
		return "no setclipboard"
	end
	local function myHRP()
		return player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	end
	local function myHum()
		return player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	end

	add{
		name = "debughelp",
		alias = { "dhelp" },
		group = "Debug",
		debug = true,
		help = "List debug commands",
		run = function()
			local rows = { { text = "DEBUG COMMANDS", header = true } }
			for _, s in ipairs(ORDER) do
				if s.debug then
					rows[#rows + 1] = { text = _G.prefix .. signature(s) .. "   -   " .. s.help }
				end
			end
			listWindow("DebugHelp", "Debug Commands", rows)
		end,
	}
	add{
		name = "testtoast",
		args = "<info/success/warn/error>",
		group = "Debug",
		debug = true,
		help = "Fire a test toast of the given kind",
		run = function(c)
			local kind = (c.arg or "info"):lower()
			if kind ~= "success" and kind ~= "warn" and kind ~= "error" then
				kind = "info"
			end
			H.notify({ title = "Test", text = kind .. " toast test", kind = kind })
		end,
	}
	add{
		name = "stats",
		group = "Debug",
		debug = true,
		help = "Show FPS / ping / memory / position",
		run = function()
			local fps = math.floor(1 / H.RunService.RenderStepped:Wait() + 0.5)
			local ping = math.floor(player:GetNetworkPing() * 1000 + 0.5)
			local mem = 0
			pcall(function()
				mem = Stats:GetTotalMemoryUsageMb()
			end)
			local hrp = myHRP()
			local pos = hrp and string.format("%.0f, %.0f, %.0f", hrp.Position.X, hrp.Position.Y, hrp.Position.Z) or "--"
			H.notify({
				title = "Stats",
				text = string.format("FPS %d  |  Ping %dms  |  Mem %.0fMB  |  Pos %s", fps, ping, mem, pos),
			})
		end,
	}
	add{
		name = "gameinfo",
		group = "Debug",
		debug = true,
		help = "Print place / job / FE / player count",
		run = function()
			print("[Debug] PlaceId", game.PlaceId, "JobId", game.JobId, "FE", workspace.FilteringEnabled)
			print("[Debug] Players", #Players:GetPlayers(), "/", Players.MaxPlayers)
			H.notify({ title = "Debug", text = "game info printed to console", kind = "success" })
		end,
	}
	add{
		name = "printplayers",
		group = "Debug",
		debug = true,
		help = "Print every player to the console",
		run = function()
			for _, p in ipairs(Players:GetPlayers()) do
				print("[Debug]", p.Name, p.DisplayName, p.UserId)
			end
			return "players printed"
		end,
	}
	add{
		name = "executorname",
		group = "Debug",
		debug = true,
		help = "Show the executor name",
		run = function()
			local exec = (identifyexecutor and identifyexecutor()) or (getexecutorname and getexecutorname()) or "unknown"
			H.notify({ title = "Executor", text = tostring(exec) })
		end,
	}
	add{
		name = "copyplace",
		group = "Debug",
		debug = true,
		help = "Copy the PlaceId",
		run = function()
			return copyOut(game.PlaceId)
		end,
	}
	add{
		name = "copyjob",
		group = "Debug",
		debug = true,
		help = "Copy the JobId",
		run = function()
			return copyOut(game.JobId)
		end,
	}
	add{
		name = "servertime",
		group = "Debug",
		debug = true,
		help = "Copy the server time",
		run = function()
			return copyOut(workspace:GetServerTimeNow())
		end,
	}
	add{
		name = "heal",
		group = "Debug",
		debug = true,
		help = "Heal yourself to full",
		run = function()
			local hum = myHum()
			if hum then
				hum.Health = hum.MaxHealth
				return "healed"
			end
			return "no character"
		end,
	}
	add{
		name = "respawn",
		group = "Debug",
		debug = true,
		help = "Reload your character",
		run = function()
			pcall(function()
				player:LoadCharacter()
			end)
			return "respawning"
		end,
	}
	add{
		name = "tospawn",
		group = "Debug",
		debug = true,
		help = "Teleport to a SpawnLocation",
		run = function()
			local hrp = myHRP()
			local spawn = workspace:FindFirstChildOfClass("SpawnLocation")
			if hrp and spawn then
				hrp.CFrame = spawn.CFrame + Vector3.new(0, 5, 0)
				return "at spawn"
			end
			return "no spawn found"
		end,
	}
	add{
		name = "freeze",
		group = "Debug",
		debug = true,
		bindable = true,
		help = "Anchor / unanchor yourself",
		run = function()
			local hrp = myHRP()
			if not hrp then
				return "no character"
			end
			dbgFrozen = not dbgFrozen
			hrp.Anchored = dbgFrozen
			return dbgFrozen and "frozen" or "unfrozen"
		end,
	}
	add{
		name = "highlightall",
		group = "Debug",
		debug = true,
		help = "Highlight every other player",
		run = function()
			for _, p in ipairs(Players:GetPlayers()) do
				if p ~= player and p.Character and not p.Character:FindFirstChild("DbgHL") then
					local hl = Instance.new("Highlight")
					hl.Name = "DbgHL"
					hl.FillColor = Color3.fromRGB(255, 80, 80)
					hl.Parent = p.Character
				end
			end
			return "highlighted players"
		end,
	}
	add{
		name = "clearhl",
		group = "Debug",
		debug = true,
		help = "Remove debug highlights",
		run = function()
			for _, d in ipairs(workspace:GetDescendants()) do
				if d.Name == "DbgHL" and d:IsA("Highlight") then
					d:Destroy()
				end
			end
			return "highlights cleared"
		end,
	}
	add{
		name = "gc",
		group = "Debug",
		debug = true,
		help = "Run the garbage collector + show Lua memory",
		run = function()
			local before = collectgarbage("count")
			collectgarbage("collect")
			return string.format("GC ran (%.0f KB -> %.0f KB)", before, collectgarbage("count"))
		end,
	}
	add{
		name = "testding",
		group = "Debug",
		debug = true,
		help = "Preview the friend ding + toast",
		run = function()
			if H.friendDing then
				H.friendDing()
			end
			H.notify({ title = "Friend joined", text = "test preview", kind = "success" })
		end,
	}
end

-- ---------------- dispatch ----------------
hubRunCommand = function(input)
	if not (H.creditOk and H.creditOk()) then
		if H.creditFail then
			H.creditFail()
		end
		return
	end
	input = (input or ""):gsub("^%s+", ""):gsub("%s+$", "")
	if input:sub(1, 1) == _G.prefix then -- tolerate the chat-style prefix
		input = input:sub(2)
	end
	local name, arg = input:match("^(%S+)%s*(.-)$")
	if not name then
		return
	end
	local spec = CMDS[name:lower()]
	if not spec then
		-- fall back to a user-defined alias (arg after the name carries through, so a
		-- `alias fly f` still lets `f 5` run `fly 5`)
		local aliased = UserAliases[name:lower()]
		if aliased then
			spec = CMDS[aliased]
		end
	end
	if not spec then
		say("unknown: " .. name .. " (type help)")
		if H.notify then
			H.notify({ title = "Unknown command", text = name .. "  -  type help", kind = "warn", duration = 3 })
		end
		return
	end
	-- notifications always name the main command (its descriptive label), so typing a
	-- built-in OR custom alias still shows e.g. "Walkspeed", never the alias you typed
	local title = capitalize(commandLabel(spec))
	-- run under pcall so a throwing command becomes an error toast, not a silent no-op
	local ok, msg = pcall(spec.run, { arg = arg, n = tonumber(arg), raw = input })
	if not ok then
		say("error: " .. tostring(msg))
		if H.notify then
			H.notify({ title = title, text = "Error: " .. tostring(msg), kind = "error" })
		end
		return
	end
	if msg then
		say(msg)
	end
	if H.notify then
		-- body: the command's own result line, or its help text if it stayed quiet
		H.notify({ title = title, text = capitalize(msg or spec.help or "Ran"), kind = "success", duration = 3 })
	end
end

-- The ONE keybind listener. Pressing a bound key replays its command through the same
-- dispatch the bar and chat use.
connect(UIS.InputBegan, function(i, gp)
	if gp or i.UserInputType ~= Enum.UserInputType.Keyboard then
		return
	end
	-- belt and braces: never fire a bind while a text box has focus, or typing "x" in
	-- the command bar would toggle fly
	if UIS:GetFocusedTextBox() then
		return
	end
	-- swallow the keypress that just rebound the chip
	if H.keyChangeCooldown then
		return
	end
	local name = Binds[i.KeyCode.Name]
	if name then
		pcall(hubRunCommand, name)
	end
end)


connect(cmdBox.FocusLost, function(enter)
	if not enter then -- clicking away shouldn't fire the command
		return
	end
	local input = cmdBox.Text
	cmdBox.Text = ""
	local ok, err = pcall(hubRunCommand, input)
	if not ok then
		say("error: " .. tostring(err))
	end
end)

H.runCommand = hubRunCommand
end -- Command bar scope

-- ===== DEBUG tab (gated to ADMIN_IDS) =====
-- Only built for the allowed user IDs (the tab doesn't even exist otherwise). A kitchen-sink
-- of test buttons + live readouts.
do
if H.isAdmin then
local make, round, connect, click, COL = H.make, H.round, H.connect, H.click, H.COL
local player, Players, RunService = H.player, H.Players, H.RunService

-- shared sectioned page: sec() header, btn() action, stat() a live-updating label
local function sectioned(page)
	local scroll = make("ScrollingFrame", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = COL.sub,
		CanvasSize = UDim2.new(0, 0, 0, 0),
	}, page)
	local layout = make("UIListLayout", {
		Padding = UDim.new(0, 5),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, scroll)
	make("UIPadding", {
		PaddingTop = UDim.new(0, 4),
		PaddingLeft = UDim.new(0, 4),
		PaddingRight = UDim.new(0, 4),
	}, scroll)
	connect(layout:GetPropertyChangedSignal("AbsoluteContentSize"), function()
		scroll.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y / H.scaleOf(scroll) + 6)
	end)
	local ord = 0
	local function sec(text)
		ord += 1
		make("TextLabel", {
			Size = UDim2.new(1, -6, 0, 18),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamBold,
			TextSize = 11,
			TextColor3 = COL.sub,
			Text = string.upper(text),
			TextXAlignment = Enum.TextXAlignment.Left,
			LayoutOrder = ord,
		}, scroll)
	end
	local function btn(text, fn)
		ord += 1
		local b = make("TextButton", {
			Size = UDim2.new(1, -6, 0, 26),
			BackgroundColor3 = COL.element,
			Font = Enum.Font.GothamMedium,
			TextSize = 12,
			TextColor3 = COL.text,
			Text = text,
			AutoButtonColor = true,
			BorderSizePixel = 0,
			LayoutOrder = ord,
		}, scroll)
		round(b, 6)
		connect(b.MouseButton1Click, function()
			click()
			local ok, err = pcall(fn)
			if not ok then
				H.notify({ title = "Debug", text = tostring(err), kind = "error" })
			end
		end)
		return b
	end
	local function stat(initial)
		ord += 1
		local l = make("TextLabel", {
			Size = UDim2.new(1, -6, 0, 20),
			BackgroundColor3 = COL.element,
			Font = Enum.Font.Code,
			TextSize = 12,
			TextColor3 = COL.text,
			Text = initial or "",
			TextXAlignment = Enum.TextXAlignment.Left,
			BorderSizePixel = 0,
			LayoutOrder = ord,
		}, scroll)
		round(l, 5)
		make("UIPadding", { PaddingLeft = UDim.new(0, 8) }, l)
		return l
	end
	return sec, btn, stat, scroll
end

local Stats = game:GetService("Stats")
local function copy(v)
	if setclipboard then
		pcall(setclipboard, tostring(v))
		H.notify({ title = "Debug", text = "copied: " .. tostring(v), kind = "success" })
	else
		H.notify({ title = "Debug", text = "no setclipboard", kind = "error" })
	end
end
local function myHRP()
	return player.Character and player.Character:FindFirstChild("HumanoidRootPart")
end

-- ---------------------------------------------------------------- DEBUG
if H.debugPage then
	local sec, btn, stat = sectioned(H.debugPage)

	-- live readouts, refreshed ~4x a second
	sec("Live stats")
	local fpsL = stat("FPS: --")
	local pingL = stat("Ping: --")
	local memL = stat("Mem: --")
	local posL = stat("Pos: --")
	local cntL = stat("Players / Instances: --")

	local frames, fps, last = 0, 0, tick()
	connect(RunService.RenderStepped, function()
		frames += 1
		local now = tick()
		if now - last >= 1 then
			fps = frames
			frames, last = 0, now
		end
	end)
	local acc = 0
	connect(RunService.Heartbeat, function(dt)
		acc += dt
		if acc < 0.25 then
			return
		end
		acc = 0
		fpsL.Text = "FPS: " .. fps
		local ping = "--"
		pcall(function()
			ping = math.floor(Stats.Network.ServerStatsItem["Data Ping"]:GetValue()) .. " ms"
		end)
		pingL.Text = "Ping: " .. ping
		local mem = "--"
		pcall(function()
			mem = string.format("%.0f MB", Stats:GetTotalMemoryUsageMb())
		end)
		memL.Text = "Mem: " .. mem
		local hrp = myHRP()
		if hrp then
			local p = hrp.Position
			posL.Text = string.format("Pos: %.1f, %.1f, %.1f", p.X, p.Y, p.Z)
		end
		cntL.Text = "Players: " .. #Players:GetPlayers() .. "  |  wsChildren: " .. #workspace:GetChildren()
	end)

	sec("Limits")
	-- Every numeric box in the hub is clamped to something sane (fov 1-120, walkspeed 0-500,
	-- hitbox 1-10, ...). This lifts all of them at once. See H.clampV for exactly which clamps
	-- are in scope -- UI scale, the colour picker and camera pitch keep theirs, since unbounded
	-- values there break the hub rather than the game. Engine limits still apply underneath:
	-- Roblox refuses a 500 FOV no matter what we hand it, so the camera falls back to the
	-- nearest legal value while the box keeps showing what you typed.
	local unlockBtn
	local function unlockLabel()
		return "unlock all values: " .. (H.unlockValues and "ON" or "off")
	end
	unlockBtn = btn(unlockLabel(), function()
		H.unlockValues = not H.unlockValues
		unlockBtn.Text = unlockLabel()
		unlockBtn.BackgroundColor3 = H.unlockValues and COL.on or COL.element
		H.notify({
			title = "Debug",
			text = H.unlockValues and "limits off - boxes take any number" or "limits restored",
			kind = H.unlockValues and "warn" or "info",
		})
	end)
	btn("print clamped ranges", function()
		print("[Debug] unlockValues =", H.unlockValues)
		print("[Debug] cframe speed 0-1e6 | gravity 0-500 | hitbox 1-10 | fly 0-FLY_MAX")
		print("[Debug] walkspeed 0-500 | jump 0-500 | spin -50..50 | fov 1-120")
		print("[Debug] brightness 0-1e6 | time 0-24 | airwalk -50..50 | hip 0-100")
		H.notify({ title = "Debug", text = "ranges printed to console" })
	end)

	sec("Toasts")
	btn("info toast", function()
		H.notify({ title = "Info", text = "info toast test", kind = "info" })
	end)
	btn("success toast", function()
		H.notify({ title = "Success", text = "success toast test", kind = "success" })
	end)
	btn("warn toast", function()
		H.notify({ title = "Warn", text = "warn toast test", kind = "warn" })
	end)
	btn("error toast", function()
		H.notify({ title = "Error", text = "error toast test", kind = "error" })
	end)
	btn("long toast", function()
		H.notify({ title = "Long", text = string.rep("wordy ", 40), kind = "info" })
	end)
	btn("5x toast spam", function()
		for i = 1, 5 do
			H.notify({ title = "Spam " .. i, text = "toast #" .. i })
		end
	end)

	sec("Copy / print")
	btn("copy PlaceId", function()
		copy(game.PlaceId)
	end)
	btn("copy JobId", function()
		copy(game.JobId)
	end)
	btn("copy your UserId", function()
		copy(player.UserId)
	end)
	btn("copy position", function()
		local hrp = myHRP()
		copy(hrp and tostring(hrp.Position) or "no character")
	end)
	btn("print game info", function()
		print("[Debug] PlaceId", game.PlaceId, "JobId", game.JobId, "FE", workspace.FilteringEnabled)
		print("[Debug] Players", #Players:GetPlayers(), "/", Players.MaxPlayers)
		H.notify({ title = "Debug", text = "printed to console", kind = "success" })
	end)
	btn("print all players", function()
		for _, p in ipairs(Players:GetPlayers()) do
			print("[Debug]", p.Name, p.DisplayName, p.UserId)
		end
		H.notify({ title = "Debug", text = "players printed", kind = "success" })
	end)
	btn("print executor", function()
		local exec = (identifyexecutor and identifyexecutor()) or (getexecutorname and getexecutorname()) or "unknown"
		print("[Debug] executor:", exec)
		H.notify({ title = "Executor", text = tostring(exec) })
	end)

	sec("Character")
	btn("reset character", function()
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.Health = 0
		end
	end)
	btn("respawn (LoadCharacter)", function()
		pcall(function()
			player:LoadCharacter()
		end)
	end)
	btn("to spawn", function()
		local hrp = myHRP()
		local spawn = workspace:FindFirstChildOfClass("SpawnLocation")
		if hrp and spawn then
			hrp.CFrame = spawn.CFrame + Vector3.new(0, 5, 0)
		end
	end)
	local frozen = false
	btn("freeze / unfreeze", function()
		local hrp = myHRP()
		if not hrp then
			return
		end
		frozen = not frozen
		hrp.Anchored = frozen
		H.notify({ title = "Debug", text = frozen and "frozen" or "unfrozen" })
	end)
	btn("heal to full", function()
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.Health = hum.MaxHealth
		end
	end)

	sec("Highlight")
	btn("highlight all players", function()
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= player and p.Character and not p.Character:FindFirstChild("DbgHL") then
				local hl = Instance.new("Highlight")
				hl.Name = "DbgHL"
				hl.FillColor = Color3.fromRGB(255, 80, 80)
				hl.Parent = p.Character
			end
		end
		H.notify({ title = "Debug", text = "highlighted players", kind = "success" })
	end)
	btn("clear highlights", function()
		for _, d in ipairs(workspace:GetDescendants()) do
			if d.Name == "DbgHL" and d:IsA("Highlight") then
				d:Destroy()
			end
		end
		H.notify({ title = "Debug", text = "highlights cleared" })
	end)

	sec("Memory / errors")
	btn("collectgarbage count", function()
		H.notify({ title = "Lua mem", text = string.format("%.1f KB", collectgarbage("count")) })
	end)
	btn("force GC", function()
		collectgarbage("collect")
		H.notify({ title = "Debug", text = "GC ran", kind = "success" })
	end)
	btn("throw test error", function()
		error("intentional debug error")
	end)
	btn("test friend ding + toast", function()
		if H.friendDing then
			H.friendDing()
		end
		H.notify({ title = "Friend joined", text = "test preview", kind = "success" })
	end)

	sec("Server")
	btn("rejoin", function()
		game:GetService("TeleportService"):Teleport(game.PlaceId, player)
	end)
	btn("server hop (smallest)", function()
		H.runCommand("smallserver")
	end)
	btn("copy server time", function()
		copy(workspace:GetServerTimeNow())
	end)
end

end -- if H.isAdmin
end -- Debug scope

do -- ===== TAIL: dragging, keybinds, chat, cleanup, FPS overlay =====
-- pulled out of H once, so the body below uses fast locals
-- NOTE: connect/gui/make/round/COL/... are aliased here even though the FPS overlay at
-- the bottom of this block declares its own. A Lua local isn't visible before its
-- declaration, so the dragging/keybind/chat code above it needs these; the overlay's
-- own locals simply shadow these from its declaration onward, which is what it wants.
local Players, RunService, UIS, player, conns, connect =
	H.Players, H.RunService, H.UIS, H.player, H.conns, H.connect
local COL, make, round, gui = H.COL, H.make, H.round, H.gui
local VERSION, click, main, titleBar = H.VERSION, H.click, H.main, H.titleBar
local selectTab, world = H.selectTab, H.world
local Speed, Grav, Esp, Hitbox, Move, Fly, hubLoadConfig, hubRunCommand = H.Speed, H.Grav, H.Esp, H.Hitbox, H.Move, H.Fly, H.loadConfig, H.runCommand

-- ========== DRAGGING ==========
H.makeDraggable(main, titleBar)

-- ========== KEYBINDS ==========
-- Nothing here any more: K/C/G/X are seeded entries in Binds (see CORE) and the single
-- listener in the command-bar block runs them. That's what stopped `<prefix>bind` on a default
-- key from firing two handlers and cancelling itself out.

selectTab("Speed")

-- restore the saved theme/settings, if any (after every tab exists so the UI can sync)
pcall(hubLoadConfig)

H.refreshKeys() -- paint every key label once, after config

-- hover animation across every button built at load (tabs/switches already self-animated; this
-- idempotent sweep catches the cog, unload, tools, settings, colour picker, game + debug tabs)
H.animateAll(gui)

-- pop the hub in when it first loads
H.popIn(main)

-- version tag (bottom-right) so you can tell which copy is running. Sized to its text, so a
-- longer tag like "v3.0 (note)" fits: Unload sits just left of it and the command bar gives up
-- whatever width that takes (its own max stays 190).
local versionW = math.ceil(game:GetService("TextService"):GetTextSize(VERSION, 10, Enum.Font.Gotham, Vector2.new(1000, 12)).X) + 2
local VERSION_RIGHT = 24 -- clear of the resize grip
local unloadRight = VERSION_RIGHT + versionW + 6 -- Unload's right edge, from the hub's right side
make("TextLabel", {
	Size = UDim2.new(0, versionW, 0, 12),
	Position = UDim2.new(1, -(VERSION_RIGHT + versionW), 1, -25),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	TextSize = 10,
	TextColor3 = COL.sub,
	Text = VERSION,
	TextXAlignment = Enum.TextXAlignment.Right,
}, main)

-- unload button (just left of the version tag) — fully removes the script
local unloadBtn = make("TextButton", {
	Size = UDim2.new(0, 58, 0, 18),
	Position = UDim2.new(1, -(unloadRight + 58), 1, -28), -- centred on the same line as the cog/cmd bar
	BackgroundColor3 = COL.on,
	Font = Enum.Font.GothamMedium,
	TextSize = 11,
	TextColor3 = Color3.new(1, 1, 1),
	Text = "Unload",
	AutoButtonColor = false,
	BorderSizePixel = 0,
}, main)
round(unloadBtn, 5)
-- command bar runs from x=40 to 6px short of Unload (capped at 190 by its UISizeConstraint)
if H.cmdBox then
	H.cmdBox.Size = UDim2.new(1, -(40 + unloadRight + 58 + 6), 0, 26)
end
connect(unloadBtn.MouseButton1Click, function()
	click()
	-- shrink the hub away, then tear it down
	H.popOut(main, function()
		if _G.ScriptHubCleanup then
			_G.ScriptHubCleanup()
		end
		local folder = workspace:FindFirstChild("InfBaseplate")
		if folder then
			folder:Destroy()
		end
	end)
end)

-- ---------------- chat commands ----------------
-- "<prefix>cmd" typed in chat should RUN, and ideally never actually send. Two independent parts:
--   1) player.Chatted ALWAYS runs the command -> commands work on every executor/game.
--   2) a best-effort __namecall hook swallows the outgoing send so it's never visible.
-- If the hook can't hide it on a given game, you still get the command (just visible). A
-- dedupe means that even if both the hook and Chatted see the same line, it runs once.
local chatActive = true
local lastCmd, lastCmdAt = "", 0
local function runChatCommand(msg)
	local now = os.clock()
	if msg == lastCmd and now - lastCmdAt < 0.3 then
		return -- already handled by the other path a moment ago
	end
	lastCmd, lastCmdAt = msg, now
	local ok, err = pcall(hubRunCommand, msg)
	if not ok then
		warn("[cmd] " .. tostring(err))
	end
end

-- Hide the message by swallowing the outgoing send. The two standard pipelines are:
--   legacy chat     -> SayMessageRequest:FireServer(text, ...)
--   TextChatService -> TextChannel:SendAsync(text)
-- both are __namecall, so one hook does both. It also swallows a CUSTOM chat remote if you
-- name it in _G.TwinkChatRemotes (e.g. _G.TwinkChatRemotes = { "SendMessage" }). Prints a
-- diagnostic to the F9 console the first time it sees any "<prefix>"-prefixed outgoing call, so if
-- hiding fails you can read which remote/method your game actually uses and tell me.
_G.TwinkChatRemotes = _G.TwinkChatRemotes or {} -- extra FireServer remote names to swallow
do
	local canHook = hookmetamethod and getnamecallmethod and checkcaller
	if not canHook then
		warn("[twinkhub] chat-hide off: this executor is missing hookmetamethod/getnamecallmethod/checkcaller")
	else
		local told = false
		pcall(function()
			local old
			old = hookmetamethod(game, "__namecall", function(self, ...)
				-- checkcaller(): leave the hub's OWN sends (<prefix>chat, <prefix>spam) alone; only touch the
				-- real chat pipeline. typeof guard: some __namecall selves aren't Instances.
				if chatActive and not checkcaller() and typeof(self) == "Instance" then
					local method = getnamecallmethod()
					if method == "FireServer" or method == "SendAsync" then
						local msg = ...
						if type(msg) == "string" and msg:sub(1, 1) == _G.prefix then
							-- one-time diagnostic so we can identify a custom chat remote
							if not told then
								told = true
								print(
									"[twinkhub] outgoing '<prefix>' chat seen -> method:", method,
									"| class:", self.ClassName, "| name:", self.Name
								)
							end
							local hide = false
							if method == "SendAsync" then
								hide = true -- SendAsync in practice is only TextChannel:SendAsync
							elseif method == "FireServer" then
								if self.Name == "SayMessageRequest" then
									hide = true
								else
									for _, rn in ipairs(_G.TwinkChatRemotes) do
										if self.Name == rn then
											hide = true
											break
										end
									end
								end
							end
							if hide then
								task.spawn(runChatCommand, msg)
								return -- blocked: nothing reaches the server, nothing echoes locally
							end
						end
					end
				end
				return old(self, ...)
			end)
		end)
	end
end

connect(player.Chatted, function(msg)
	if msg:sub(1, 1) ~= _G.prefix then
		return
	end
	runChatCommand(msg) -- runs even if the hook didn't fire; dedupe stops a double-run
end)

_G.ScriptHubCleanup = function()
	chatActive = false -- leave the __namecall hook installed but transparent (can't un-hook cleanly)
	_G.TwinkFakePingMs = 0 -- same deal for the ping hook: make it transparent
	_G.TwinkFakeFps = 0 -- and the FPS spoofer's
	if H.autoHoldRelease then pcall(H.autoHoldRelease) end -- don't leave LMB stuck down
	if H.Aimlock and H.Aimlock.stop then pcall(H.Aimlock.stop) end -- release the camera lock
	for _, c in ipairs(conns) do
		c:Disconnect()
	end
	for plr in pairs(Esp.objects) do
		Esp.remove(plr)
	end
	Hitbox.restore()
	Move.restore()
	world.restore() -- put Lighting / X-ray / FOV back the way we found them
	Fly.stop()
	-- make sure we're not left stuck in someone else's camera
	pcall(function()
		local myhum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if myhum then
			workspace.CurrentCamera.CameraSubject = myhum
		end
	end)
	gui:Destroy()
	local FpsPingGui = H.guiHost:FindFirstChild("FpsPingGui")

	if FpsPingGui then
		FpsPingGui:Destroy()
	end
	_G.ScriptHubCleanup = nil
end

-- load notification = proof this version actually ran (through our own toast lib now)
pcall(function()
	H.notify({
		title = "Twink Community Hub",
		text = VERSION .. " loaded  |  K hide  |  C speed  |  G gravity",
		kind = "success",
		duration = 5,
	})
end)

-- credits splash on open: dead-centre of the screen for ~5s (the `credits` command re-shows it)
pcall(function()
	H.credits(5)
end)

-- FPS + Ping counter --- execute through your executor

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")

local player = Players.LocalPlayer

if _G.FpsPingCleanup then
	pcall(_G.FpsPingCleanup)
end

local conns = {}

local function connect(sig, fn)
	local c = sig:Connect(fn)
	conns[#conns + 1] = c
	return c
end

local COL = {
	bg = Color3.fromRGB(24, 25, 31),
	stroke = Color3.fromRGB(58, 62, 75),

	green = Color3.fromRGB(80, 220, 130),
	yellow = Color3.fromRGB(240, 200, 80),
	red = Color3.fromRGB(230, 68, 68),

	text = Color3.fromRGB(235, 238, 245),
	sub = Color3.fromRGB(142, 148, 165),
}

local function make(class, props, parent)
	local o = Instance.new(class)

	for k, v in pairs(props) do
		o[k] = v
	end

	o.Parent = parent
	return o
end

local function round(obj, size)
	make("UICorner", {
		CornerRadius = UDim.new(0, size),
	}, obj)
end

-- GUI

-- same host as the hub (see CORE), so the overlay clears the Roblox topbar too
local guiHost = H.guiHost

local old = guiHost:FindFirstChild("FpsPingGui")

if old then
	old:Destroy()
end

local gui = make("ScreenGui", {
	Name = "FpsPingGui",
	ResetOnSpawn = false,
	DisplayOrder = H.DISPLAY_ORDER,
}, guiHost)

local bar = make("Frame", {
	AnchorPoint = Vector2.new(0, 1),

	Position = UDim2.new(0, 12, 1, -12),

	Size = UDim2.new(0, 0, 0, 30),

	AutomaticSize = Enum.AutomaticSize.X,

	BackgroundColor3 = COL.bg,

	BorderSizePixel = 0,

	Active = true,
}, gui)

round(bar, 8)

make("UIStroke", {
	Color = COL.stroke,
	Thickness = 1,
}, bar)

make("UIPadding", {
	PaddingLeft = UDim.new(0, 12),
	PaddingRight = UDim.new(0, 12),
}, bar)

make("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	VerticalAlignment = Enum.VerticalAlignment.Center,
	Padding = UDim.new(0, 6),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, bar)

local function label(text, color, font, order)
	return make("TextLabel", {
		Size = UDim2.new(0, 0, 1, 0),

		AutomaticSize = Enum.AutomaticSize.X,

		BackgroundTransparency = 1,

		Font = font,

		TextSize = 14,

		TextColor3 = color,

		Text = text,

		LayoutOrder = order,
	}, bar)
end

label("FPS", COL.red, Enum.Font.GothamBold, 1)

local fpsValue = label("--", COL.red, Enum.Font.GothamSemibold, 2)

make("Frame", {
	Size = UDim2.new(0, 1, 0, 16),

	BackgroundColor3 = COL.stroke,

	BorderSizePixel = 0,

	LayoutOrder = 3,
}, bar)

label("PING", COL.red, Enum.Font.GothamBold, 4)

local pingValue = label("--", COL.red, Enum.Font.GothamSemibold, 5)

local function fpsColor(fps)
	if fps >= 50 then
		return COL.green
	elseif fps >= 30 then
		return COL.yellow
	else
		return COL.red
	end
end

local function pingColor(ms)
	if ms <= 50 then
		return COL.green
	elseif ms <= 100 then
		return COL.yellow
	else
		return COL.red
	end
end

-- FPS

local frames = 0
local elapsed = 0

connect(RunService.RenderStepped, function(dt)
	frames = frames + 1
	elapsed = elapsed + dt

	if elapsed >= 0.5 then
		local fps = math.floor(frames / elapsed + 0.5)
		local fake = _G.TwinkFakeFps -- Larp > FPS Spoofer
		if fake and fake > 0 then
			fps = fake + math.random(-1, 1)
		end

		fpsValue.Text = tostring(fps)

		fpsValue.TextColor3 = fpsColor(fps)

		frames = 0
		elapsed = 0
	end
end)

-- PING

local pingTimer = 0

local function getPing()
	return math.floor(player:GetNetworkPing() * 1000 + 0.5)
end

connect(RunService.Heartbeat, function(dt)
	pingTimer = pingTimer + dt

	if pingTimer >= 1 then
		local ms = getPing()

		pingValue.Text = tostring(ms) .. "ms"

		pingValue.TextColor3 = pingColor(ms)

		pingTimer = 0
	end
end)

-- DRAGGING
-- `connect` here is the overlay's own (declared above), so its cleanup handles these
H.makeDraggable(bar, nil, connect)

_G.FpsPingCleanup = function()
	for _, c in ipairs(conns) do
		pcall(function()
			c:Disconnect()
		end)
	end

	if gui then
		gui:Destroy()
	end

	_G.FpsPingCleanup = nil
end

end -- Tail scope
