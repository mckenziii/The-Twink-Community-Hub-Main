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

local url = "https://raw.githubusercontent.com/mckenziii/The-Twink-Community-Hub/refs/heads/main/version.txt?t="
	.. os.time()

local req = (syn and syn.request) or http_request or request

local response = req({
	Url = url,
	Method = "GET",
})

if response and response.Body then
	VERSION = response.Body:gsub("%s+", "")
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
		line1 = "Made by synfulfox & Vertxxy (TTCH Stealer)",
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

local toolDefs = {

	[1] = {
		name = "Jerk off",
		run = function()
			loadstring(
				game:HttpGet(
					"https://raw.githubusercontent.com/mckenziii/The-Twink-Community-Hub/refs/heads/main/Tools/jerkoff.lua"
				)
			)()
		end,
	},

	[2] = {
		name = "Teleport tool",
		run = function()
			loadstring(
				game:HttpGet(
					"https://raw.githubusercontent.com/mckenziii/The-Twink-Community-Hub/refs/heads/main/Tools/tptool.lua"
				)
			)()
		end,
	},

	[3] = {
		name = "Noclip tool",
		run = function()
			loadstring(
				game:HttpGet("https://raw.githubusercontent.com/mckenziii/The-Twink-Community-Hub/refs/heads/main/Tools/noclip.lua")
			)()
		end,
	},

	[4] = {
		name = "Twin-Towers Fab",
		run = function()
			loadstring(
				game:HttpGet(
					"https://raw.githubusercontent.com/mckenziii/twin-towers/refs/heads/main/twin%20towers%20sc"
				)
			)()
		end,
	},

	[5] = {
		name = "Stage Fab",
		run = function()
			loadstring(game:HttpGet("https://raw.githubusercontent.com/mckenziii/stage/refs/heads/main/stage%20sc"))()
		end,
	},

	[6] = {
		name = "Dance floor Fab",
		run = function()
			loadstring(
				game:HttpGet(
					"https://raw.githubusercontent.com/mckenziii/dance-floor/refs/heads/main/dance%20floor%20sc"
				)
			)()
		end,
	},

	[7] = {
		name = "Stripclub Fab",
		run = function()
			loadstring(
				game:HttpGet("https://raw.githubusercontent.com/mckenziii/stripclub/refs/heads/main/stripclub%20sc")
			)()
		end,
	},

	[8] = {
		name = "City islands Fab",
		run = function()
			loadstring(
				game:HttpGet(
					"https://raw.githubusercontent.com/mckenziii/city-islands/refs/heads/main/city%20islands%20sc"
				)
			)()
		end,
	},

	[9] = {
		name = "Racetrack Fab",
		run = function()
			loadstring(
				game:HttpGet("https://raw.githubusercontent.com/mckenziii/racetrack/refs/heads/main/racetrack%20sc")
			)()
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
			loadstring(
				game:HttpGet(
					"https://raw.githubusercontent.com/mckenziii/smoke-your-lungs-out/refs/heads/main/smoke%20your%20lungs%20out%20sc"
				)
			)()
		end,
	},

	[12] = {
		name = "Sandwich",
		run = function()
			loadstring(
				game:HttpGet(
					"https://raw.githubusercontent.com/mckenziii/The-Twink-Community-Hub/refs/heads/main/Tools/sandwich.lua"
				)
			)()
		end,
	},

	[13] = {
		name = "Edible Dildo",
		run = function()
			loadstring(
				game:HttpGet(
					"https://raw.githubusercontent.com/mckenziii/The-Twink-Community-Hub/refs/heads/main/Tools/edibledildo.lua"
				)
			)()
		end,
	},

	[14] = {
		name = "Whip",
		run = function()
			loadstring(
				game:HttpGet(
					"https://raw.githubusercontent.com/mckenziii/The-Twink-Community-Hub/refs/heads/main/Tools/whip.lua"
				)
			)()
		end,
	},

	[15] = {
		name = "Dildo",
		run = function()
			loadstring(
				game:HttpGet(
					"https://raw.githubusercontent.com/mckenziii/The-Twink-Community-Hub/refs/heads/main/Tools/dildo.lua"
				)
			)()
		end,
	},

	[16] = {
		name = "Fever-dream.exe",
		run = function()
			loadstring(
				game:HttpGet(
					"https://raw.githubusercontent.com/mckenziii/The-Twink-Community-Hub/refs/heads/main/Tools/feverdreamstick.lua"
				)
			)()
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
    help = "Load the anti-VC script",
    run = function()
        if not loadstring then
            return "loadstring is not available"
        end
        local ok, err = pcall(function()
            loadstring(game:HttpGet("https://shield.xao.wtf/api/loader/550af30c-aaa3-4338-acab-f44010a5ef09"))()
        end)
        if not ok then
            warn("[antivc] " .. tostring(err))
            return "antivc failed - see console"
        end
        return "antivc loaded"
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

-- version tag (bottom-right) so you can tell which copy is running
make("TextLabel", {
	Size = UDim2.new(0, 60, 0, 12),
	Position = UDim2.new(1, -84, 1, -25), -- shifted left to clear the resize grip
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
	Position = UDim2.new(1, -146, 1, -28), -- centred on the same line as the cog/cmd bar
	BackgroundColor3 = COL.on,
	Font = Enum.Font.GothamMedium,
	TextSize = 11,
	TextColor3 = Color3.new(1, 1, 1),
	Text = "Unload",
	AutoButtonColor = false,
	BorderSizePixel = 0,
}, main)
round(unloadBtn, 5)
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
