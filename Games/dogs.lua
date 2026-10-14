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
