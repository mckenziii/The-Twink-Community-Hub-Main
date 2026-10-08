-- TTCH key prompt for jnkie. Paste this whole file into the hub script's **UI Source** box on
-- jnkie (the hub itself goes in **Original Code**). jnkie runs UI Source first; it has to set
-- getgenv().SCRIPT_KEY and finish, then the protected loader checks that key and runs the hub.
-- This is public code: nothing secret goes in here (service/provider/user id are not secrets).
--
-- Skipped entirely if a key was already set before the loadstring, e.g.
--   getgenv().SCRIPT_KEY = "your key"; loadstring(game:HttpGet("<jnkie loader>"))()
-- The last key typed in is saved to twinkhub/jnkie_key.txt and pre-filled next time.

-- Fill these from the jnkie dashboard to make "Get Key" work. Left blank, the button just
-- says it isn't set up yet; typing a key in still works without them.
local CONFIG = {
	-- service/provider are numbers on purpose: jnkie reads a numeric *string* as a name first
	service = 101958, -- service ID
	identifier = "1215564", -- jnkie USER id (not Roblox/Discord); the SDK wants a string
	provider = 26727, -- provider ID for the get-key link
}

local KEY_FILE = "twinkhub/jnkie_key.txt"

local COL = {
	bg = Color3.fromRGB(19, 20, 26),
	element = Color3.fromRGB(38, 41, 52),
	stroke = Color3.fromRGB(55, 60, 74),
	accent = Color3.fromRGB(108, 128, 255),
	on = Color3.fromRGB(235, 76, 76),
	text = Color3.fromRGB(238, 241, 248),
	sub = Color3.fromRGB(139, 146, 165),
}

local function make(class, props, parent)
	local i = Instance.new(class)
	for k, v in pairs(props) do
		i[k] = v
	end
	i.Parent = parent
	return i
end

local function round(inst, r)
	make("UICorner", { CornerRadius = UDim.new(0, r) }, inst)
end

local function savedKey()
	local ok, k = pcall(function()
		return isfile and isfile(KEY_FILE) and readfile(KEY_FILE)
	end)
	return ok and type(k) == "string" and k:match("^%s*(.-)%s*$") or ""
end

local function saveKey(k)
	pcall(function()
		if isfolder and not isfolder("twinkhub") then
			makefolder("twinkhub")
		end
		writefile(KEY_FILE, k)
	end)
end

-- builds the prompt, waits for Submit/Cancel, tears it down; returns the key or nil
local function askForKey()
	-- gethui keeps it out of the game's own CoreGui scans where the executor supports it
	local parentGui = (gethui and gethui()) or game:GetService("CoreGui")
	local screenGui = make("ScreenGui", {
		Name = "TTCHKey",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 999,
	}, parentGui)

	local card = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		Size = UDim2.new(0, 360, 0, 196),
		BackgroundColor3 = COL.bg,
		BorderSizePixel = 0,
	}, screenGui)
	round(card, 14)
	make("UIStroke", { Color = COL.accent, Thickness = 1.5 }, card)

	make("TextLabel", {
		Size = UDim2.new(1, -24, 0, 26),
		Position = UDim2.new(0, 12, 0, 14),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextSize = 19,
		TextColor3 = COL.text,
		Text = "The Twink Community Hub",
	}, card)

	local status = make("TextLabel", {
		Size = UDim2.new(1, -24, 0, 18),
		Position = UDim2.new(0, 12, 0, 42),
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		TextSize = 12,
		TextColor3 = COL.sub,
		Text = "Enter your key to continue",
	}, card)

	local keyBox = make("TextBox", {
		Size = UDim2.new(1, -24, 0, 34),
		Position = UDim2.new(0, 12, 0, 70),
		BackgroundColor3 = COL.element,
		BorderSizePixel = 0,
		Font = Enum.Font.Gotham,
		TextSize = 13,
		TextColor3 = COL.text,
		PlaceholderText = "paste key here",
		PlaceholderColor3 = COL.sub,
		Text = savedKey(),
		ClearTextOnFocus = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, card)
	round(keyBox, 8)
	make("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, keyBox)

	local function button(text, x, w, color)
		local b = make("TextButton", {
			Size = UDim2.new(0, w, 0, 32),
			Position = UDim2.new(0, x, 0, 116),
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			Font = Enum.Font.GothamMedium,
			TextSize = 13,
			TextColor3 = COL.text,
			Text = text,
			AutoButtonColor = true,
		}, card)
		round(b, 8)
		return b
	end

	local submitBtn = button("Submit", 12, 160, COL.accent)
	local getKeyBtn = button("Get Key", 180, 168, COL.element)
	local closeBtn = make("TextButton", {
		Size = UDim2.new(1, -24, 0, 22),
		Position = UDim2.new(0, 12, 0, 160),
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		TextSize = 12,
		TextColor3 = COL.sub,
		Text = "Cancel",
	}, card)

	-- Get Key: ask jnkie for a key link and copy it (needs CONFIG filled in)
	local fetching = false
	getKeyBtn.Activated:Connect(function()
		if fetching then
			return
		end
		if CONFIG.service == "" or CONFIG.identifier == "" or CONFIG.provider == "" then
			status.Text = "Get Key isn't set up yet - ask in the Discord for a key"
			status.TextColor3 = COL.on
			return
		end
		fetching = true
		getKeyBtn.Text = "..."
		local ok, link, err = pcall(function()
			local Junkie = loadstring(game:HttpGet("https://jnkie.com/sdk/library.lua"))()
			Junkie.service = CONFIG.service
			Junkie.identifier = CONFIG.identifier
			Junkie.provider = CONFIG.provider
			return Junkie.get_key_link()
		end)
		if ok and link then
			if setclipboard then
				pcall(setclipboard, link)
				status.Text = "Key link copied - open it in your browser"
			else
				keyBox.Text = link
				status.Text = "Open this link in your browser to get a key"
			end
			status.TextColor3 = COL.accent
		else
			status.Text = (not ok or err == "RATE_LIMITTED") and "Couldn't get a key link - wait a bit and retry"
				or "Couldn't get a key link"
			status.TextColor3 = COL.on
			warn("[TTCH key] get_key_link:", ok and err or link)
		end
		getKeyBtn.Text = "Get Key"
		fetching = false
	end)

	-- wait for Submit (with a key) or Cancel; Enter in the box counts as Submit
	local done, selectedKey = false, nil
	local function submit()
		if done then
			return
		end
		local k = keyBox.Text:match("^%s*(.-)%s*$")
		if k == "" or k:find("^https?://") then
			status.Text = "Paste your key first"
			status.TextColor3 = COL.on
			return
		end
		selectedKey, done = k, true
	end
	submitBtn.Activated:Connect(submit)
	keyBox.FocusLost:Connect(function(enter)
		if enter then
			submit()
		end
	end)
	closeBtn.Activated:Connect(function()
		done = true
	end)

	repeat
		task.wait()
	until done
	screenGui:Destroy()
	return selectedKey
end

-- No top-level return on the success paths: jnkie treats a top-level return in UI Source as
-- "stop the loader", so only Cancel may return.
if not (getgenv().SCRIPT_KEY and getgenv().SCRIPT_KEY ~= "") then -- skip if passed in already
	local key = askForKey()
	if not key then
		getgenv().UI_CLOSED = true
		return -- cancelled: stops the loader, the hub doesn't run
	end
	saveKey(key)
	getgenv().SCRIPT_KEY = key
end
-- UI Source ends here; jnkie's protected loader checks the key and runs the hub next.
