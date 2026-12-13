
--checkmap
local placeId = game.PlaceId
local World1 = placeId == 2753915549
local World2 = placeId == 4442272183  or placeId == 79091703265657
local World3 = placeId == 7449423635 or placeId == 100117331123089
if not (World1 or World2 or World3) then
	game:GetService("Players").LocalPlayer:Kick("Supported Blox Fruits")
end



local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")

local LocalPlayer = Players.LocalPlayer
local PlaceId = game.PlaceId
local httpRequest = syn and syn.request or http_request or request
if not httpRequest then
	return
end

-- ============================================================
--  Cau hinh / mau sac / trang thai
-- ============================================================
local UI = {
	BLUR = false,
	SHEEN = false,
	GLASS_ALPHA = 0.3, -- do trong suot cua cua so (0 = dac, 1 = vo hinh). Tang len neu muon kinh trong hon
}

local CFG = {
	CACHE_TIME = 60,
	MAX_SHOW = 50,
	PAGE_DELAY = 5,
	RETRY_MAX = 4,
	RETRY_BASE = 2,
	RETRY_JITTER = 5,
	RATE_COOLDOWN = 30,
}

local Theme = {
	WHITE = Color3.fromRGB(255, 255, 255),
	TINT = Color3.fromRGB(14, 19, 34),
	TINT_HI = Color3.fromRGB(58, 78, 122),
	CYAN = Color3.fromRGB(0, 212, 255),
	GREEN = Color3.fromRGB(0, 204, 102),
	GREEN_GLOW = Color3.fromRGB(0, 255, 136),
	AMBER = Color3.fromRGB(255, 170, 0),
	RED = Color3.fromRGB(255, 68, 85),
	BLUE = Color3.fromRGB(90, 140, 255),
	TEXT_PRI = Color3.fromRGB(242, 245, 252),
	TEXT_MID = Color3.fromRGB(178, 192, 218),
	TEXT_SEC = Color3.fromRGB(140, 156, 190),
	TEXT_DIM = Color3.fromRGB(105, 120, 152),
}

local state = { servers = {}, cursor = nil, finished = false, lastUpdate = 0, pages = 0 }

local DOT = "\194\183" -- ·
local DASH = "\226\128\148" -- —
local ELLIPSIS = "\226\128\166" -- …
local HOURGLASS = "\226\143\179" -- ⏳

local HEADER_H = 50
local TOOLBAR_H = 44
local FOOTER_H = 24
local BANNER_H = 30
local ROW_H = 58
local LIST_TOP = HEADER_H + TOOLBAR_H
local WIN_RADIUS = 20

-- ============================================================
--  Ham tien ich
-- ============================================================
local function create(className, props, parent)
	local inst = Instance.new(className)
	for k, v in pairs(props or {}) do
		inst[k] = v
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

local function corner(radius, parent)
	return create("UICorner", { CornerRadius = UDim.new(0, radius) }, parent)
end

local function stroke(thickness, color, transparency, parent)
	return create("UIStroke", {
		Thickness = thickness,
		Color = color,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, parent)
end

-- Vien kinh: sang o goc tren-trai, toi dan, sang nhe o goc duoi-phai
local function rim(parent, thickness, tl, br)
	local s = stroke(thickness, Theme.WHITE, 0, parent)
	local g = create("UIGradient", {
		Rotation = 45,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, tl),
			NumberSequenceKeypoint.new(0.4, 0.9),
			NumberSequenceKeypoint.new(0.7, 0.92),
			NumberSequenceKeypoint.new(1, br),
		}),
	}, s)
	return s, g
end

local function tween(obj, props, duration, style, direction)
	TweenService:Create(
		obj,
		TweenInfo.new(duration or 0.15, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out),
		props
	):Play()
end

-- Nut kinh: nen mau nhat trong suot + vien mau, nhan thi co lai + sang len
local function glassButton(parent, props, tint, textColor, radius)
	props.BackgroundColor3 = tint
	props.BackgroundTransparency = 0.78
	props.BorderSizePixel = 0
	props.TextColor3 = textColor
	props.Font = props.Font or Enum.Font.GothamBold
	props.AutoButtonColor = false
	local btn = create("TextButton", props, parent)
	corner(radius, btn)
	local edge = stroke(1, tint, 0.55, btn)
	local sc = create("UIScale", { Scale = 1 }, btn)
	btn.MouseEnter:Connect(function()
		tween(btn, { BackgroundTransparency = 0.64 })
		tween(edge, { Transparency = 0.3 })
	end)
	btn.MouseLeave:Connect(function()
		tween(btn, { BackgroundTransparency = 0.78 })
		tween(edge, { Transparency = 0.55 })
		tween(sc, { Scale = 1 }, 0.12)
	end)
	btn.MouseButton1Down:Connect(function()
		tween(sc, { Scale = 0.95 }, 0.08)
		tween(btn, { BackgroundTransparency = 0.52 }, 0.08)
	end)
	btn.MouseButton1Up:Connect(function()
		tween(sc, { Scale = 1 }, 0.16, Enum.EasingStyle.Back)
		tween(btn, { BackgroundTransparency = 0.78 }, 0.2)
	end)
	return btn
end

local function jitter()
	return math.random() * CFG.RETRY_JITTER
end

local function toHex(c)
	return string.format(
		"#%02X%02X%02X",
		math.floor(c.R * 255 + 0.5),
		math.floor(c.G * 255 + 0.5),
		math.floor(c.B * 255 + 0.5)
	)
end

-- ============================================================
--  ScreenGui
-- ============================================================
local function resolveGuiParent()
	local ok, parent = pcall(function()
		return (gethui and gethui()) or game:GetService("CoreGui")
	end)
	if ok and parent then
		return parent
	end
	return LocalPlayer:WaitForChild("PlayerGui")
end

local guiParent = resolveGuiParent()
local containers = { guiParent }
local okCore, coreGui = pcall(function()
	return game:GetService("CoreGui")
end)
if okCore and coreGui and coreGui ~= guiParent then
	table.insert(containers, coreGui)
end
for _, container in ipairs(containers) do
	pcall(function()
		local old = container:FindFirstChild("SB_UI")
		if old then
			old:Destroy()
		end
	end)
end
pcall(function()
	local oldBlur = Lighting:FindFirstChild("SB_Blur")
	if oldBlur then
		oldBlur:Destroy()
	end
end)

local gui = create("ScreenGui", {
	Name = "SB_UI",
	ResetOnSpawn = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	IgnoreGuiInset = true,
	DisplayOrder = 999,
}, guiParent)

local function screenSize()
	local s = gui.AbsoluteSize
	if s.X < 1 or s.Y < 1 then
		local cam = workspace.CurrentCamera
		return cam and cam.ViewportSize or Vector2.new(800, 400)
	end
	return s
end

-- Dua doi tuong ve lai neu bi tha ra ngoai man hinh
local function keepOnScreen(obj)
	local screen = screenSize()
	local p, s = obj.AbsolutePosition, obj.AbsoluteSize
	local mx, my = math.min(60, s.X), math.min(60, s.Y)
	local nx = math.clamp(p.X, mx - s.X, screen.X - mx)
	local ny = math.clamp(p.Y, 0, screen.Y - my)
	if nx ~= p.X or ny ~= p.Y then
		obj.Position = obj.Position + UDim2.fromOffset(nx - p.X, ny - p.Y)
	end
end

-- Keo tha bang chuot / ngon tay theo CA HAI TRUC (ngang + doc).
-- handles: 1 object hoac bang cac object. onTap chay khi nha ra ma khong keo.
local function makeDraggable(handles, target, onTap)
	if typeof(handles) ~= "table" then
		handles = { handles }
	end
	local dragging, startInput, dragStart, startPos, moved = false, nil, nil, nil, false

	local function begin(input)
		local t = input.UserInputType
		if t ~= Enum.UserInputType.MouseButton1 and t ~= Enum.UserInputType.Touch then
			return
		end
		dragging = true
		moved = false
		startInput = input
		dragStart = input.Position
		startPos = target.Position
	end

	for _, h in ipairs(handles) do
		h.InputBegan:Connect(begin)
	end

	UserInputService.InputChanged:Connect(function(input)
		if not dragging or not startInput then
			return
		end
		local isTouch = startInput.UserInputType == Enum.UserInputType.Touch
		local isMove = (isTouch and input == startInput)
			or (not isTouch and input.UserInputType == Enum.UserInputType.MouseMovement)
		if not isMove then
			return
		end

		local delta = input.Position - dragStart
		if delta.Magnitude > 6 then
			moved = true
		end
		if not moved then
			return
		end

		target.Position = UDim2.new(
			startPos.X.Scale,
			startPos.X.Offset + delta.X,
			startPos.Y.Scale,
			startPos.Y.Offset + delta.Y
		)
	end)

	UserInputService.InputEnded:Connect(function(input)
		if not dragging or not startInput then
			return
		end
		local isTouch = startInput.UserInputType == Enum.UserInputType.Touch
		if (isTouch and input == startInput) or (not isTouch and input.UserInputType == Enum.UserInputType.MouseButton1) then
			dragging = false
			startInput = nil
			keepOnScreen(target)
			if not moved and onTap then
				onTap()
			end
		end
	end)
end

-- ============================================================
--  Cua so chinh (kinh)
-- ============================================================
local window = create("Frame", {
	Name = "Window",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0.5, 0),
	Size = UDim2.new(0.92, 0, 0.8, 0),
	BackgroundColor3 = Theme.WHITE,
	BackgroundTransparency = UI.GLASS_ALPHA,
	BorderSizePixel = 0,
	ClipsDescendants = true,
	Active = true,
}, gui)
create("UISizeConstraint", { MinSize = Vector2.new(280, 240), MaxSize = Vector2.new(540, 520) }, window)
local windowScale = create("UIScale", { Scale = 1 }, window)
corner(WIN_RADIUS, window)
create("UIGradient", { Rotation = 65, Color = ColorSequence.new(Theme.TINT_HI, Theme.TINT) }, window)
local _, rimGradient = rim(window, 1.3, 0.25, 0.55)

-- Lop sang phan xa o nua tren cua so
local sheen = create("Frame", {
	Name = "Sheen",
	Size = UDim2.new(1, 0, 0.45, 0),
	BackgroundColor3 = Theme.WHITE,
	BorderSizePixel = 0,
}, window)
corner(WIN_RADIUS, sheen)
create("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(0.9, 1) }, sheen)

-- ---------- Header ----------
local header = create("Frame", {
	Name = "Header",
	Size = UDim2.new(1, 0, 0, HEADER_H),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	Active = true,
}, window)

create("TextLabel", {
	Position = UDim2.new(0, 18, 0, 7),
	Size = UDim2.new(1, -110, 0, 18),
	BackgroundTransparency = 1,
	RichText = true,
	Text = 'Server Browser <font color="' .. toHex(Theme.TEXT_SEC) .. '" size="11">by @Verbsco</font>',
	TextColor3 = Theme.TEXT_PRI,
	Font = Enum.Font.GothamBold,
	TextSize = 15,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
}, header)

local statusDot = create("Frame", {
	Position = UDim2.new(0, 18, 0, 33),
	Size = UDim2.new(0, 7, 0, 7),
	BackgroundColor3 = Theme.TEXT_DIM,
	BorderSizePixel = 0,
}, header)
corner(99, statusDot)

local statusLabel = create("TextLabel", {
	Position = UDim2.new(0, 31, 0, 28),
	Size = UDim2.new(1, -135, 0, 18),
	BackgroundTransparency = 1,
	Text = "READY",
	TextColor3 = Theme.TEXT_MID,
	Font = Enum.Font.Gotham,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
}, header)

local closeBtn = glassButton(header, {
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -12, 0.5, 0),
	Size = UDim2.fromOffset(34, 34),
	Text = "X",
	TextSize = 13,
}, Theme.RED, Color3.fromRGB(255, 130, 145), 17)

local hideBtn = glassButton(header, {
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -52, 0.5, 0),
	Size = UDim2.fromOffset(34, 34),
	Text = DASH,
	TextSize = 16,
}, Theme.BLUE, Color3.fromRGB(175, 205, 255), 17)

-- tay nam: goi y co the keo menu
local grabber = create("Frame", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 3),
	Size = UDim2.fromOffset(34, 3),
	BackgroundColor3 = Theme.WHITE,
	BackgroundTransparency = 0.7,
	BorderSizePixel = 0,
}, header)
corner(2, grabber)

-- duong ke mo duoi header
create("Frame", {
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, 0),
	Size = UDim2.new(1, -28, 0, 1),
	BackgroundColor3 = Theme.WHITE,
	BackgroundTransparency = 0.88,
	BorderSizePixel = 0,
}, header)

-- ---------- Toolbar ----------
local toolbar = create("Frame", {
	Name = "Toolbar",
	Position = UDim2.new(0, 0, 0, HEADER_H),
	Size = UDim2.new(1, 0, 0, TOOLBAR_H),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
}, window)
create("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	Padding = UDim.new(0, 6),
	SortOrder = Enum.SortOrder.LayoutOrder,
	VerticalAlignment = Enum.VerticalAlignment.Center,
}, toolbar)
create("UIPadding", {
	PaddingLeft = UDim.new(0, 12),
	PaddingRight = UDim.new(0, 12),
	PaddingTop = UDim.new(0, 5),
	PaddingBottom = UDim.new(0, 5),
}, toolbar)

local function toolbarButton(text, tint, textColor, order)
	return glassButton(toolbar, {
		Size = UDim2.new(1 / 3, -4, 1, 0),
		Text = text,
		TextSize = 12,
		LayoutOrder = order,
	}, tint, textColor, 17)
end

local refreshBtn = toolbarButton("REFRESH", Theme.BLUE, Color3.fromRGB(165, 195, 255), 1)
local moreBtn = toolbarButton("LOAD MORE", Theme.GREEN, Theme.GREEN_GLOW, 2)
local resetBtn = toolbarButton("RESET", Theme.RED, Color3.fromRGB(255, 125, 140), 3)

-- ---------- Danh sach ----------
local list = create("ScrollingFrame", {
	Name = "List",
	Position = UDim2.new(0, 4, 0, LIST_TOP),
	Size = UDim2.new(1, -8, 1, -(LIST_TOP + FOOTER_H)),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 3,
	ScrollBarImageColor3 = Theme.WHITE,
	ScrollBarImageTransparency = 0.6,
	CanvasSize = UDim2.new(0, 0, 0, 0),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ScrollingDirection = Enum.ScrollingDirection.Y,
	ScrollingEnabled = true,
	Active = true,
	ElasticBehavior = Enum.ElasticBehavior.WhenScrollable,
}, window)
create("UIListLayout", { Padding = UDim.new(0, 7), SortOrder = Enum.SortOrder.LayoutOrder }, list)
create("UIPadding", {
	PaddingTop = UDim.new(0, 6),
	PaddingLeft = UDim.new(0, 6),
	PaddingRight = UDim.new(0, 8),
	PaddingBottom = UDim.new(0, 8),
}, list)

-- ---------- Footer ----------
local footer = create("Frame", {
	Name = "Footer",
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 0, 1, 0),
	Size = UDim2.new(1, 0, 0, FOOTER_H),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
}, window)

local placeLabel = create("TextLabel", {
	Position = UDim2.new(0, 18, 0, 0),
	Size = UDim2.new(0.58, -18, 1, 0),
	BackgroundTransparency = 1,
	Text = "PLACE " .. DOT .. " " .. tostring(PlaceId),
	TextColor3 = Theme.TEXT_SEC,
	Font = Enum.Font.Gotham,
	TextSize = 10,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
}, footer)

local countLabel = create("TextLabel", {
	Position = UDim2.new(0.58, 0, 0, 0),
	Size = UDim2.new(0.42, -18, 1, 0),
	BackgroundTransparency = 1,
	Text = "SHOWING 0 / 0",
	TextColor3 = Theme.TEXT_SEC,
	Font = Enum.Font.Gotham,
	TextSize = 10,
	TextXAlignment = Enum.TextXAlignment.Right,
	TextTruncate = Enum.TextTruncate.AtEnd,
}, footer)

-- ---------- Lop phu "dang quet" ----------
local overlay = create("Frame", {
	Name = "ScanOverlay",
	Position = UDim2.new(0, 0, 0, LIST_TOP),
	Size = UDim2.new(1, 0, 1, -(LIST_TOP + FOOTER_H)),
	BackgroundColor3 = Theme.TINT,
	BackgroundTransparency = 0.45,
	BorderSizePixel = 0,
	ZIndex = 20,
	Visible = false,
}, window)

local overlayLabel = create("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0.5, 0),
	Size = UDim2.new(1, -32, 0, 64),
	BackgroundTransparency = 1,
	Text = "SCANNING SERVERS...",
	TextColor3 = Theme.CYAN,
	Font = Enum.Font.GothamBold,
	TextSize = 13,
	TextWrapped = true,
	ZIndex = 21,
}, overlay)

-- ---------- Banner 429 ----------
local banner = create("Frame", {
	Name = "RateBanner",
	Position = UDim2.new(0, 10, 0, LIST_TOP + 2),
	Size = UDim2.new(1, -20, 0, BANNER_H),
	BackgroundColor3 = Theme.AMBER,
	BackgroundTransparency = 0.84,
	BorderSizePixel = 0,
	ZIndex = 15,
	Visible = false,
}, window)
corner(15, banner)
stroke(1, Theme.AMBER, 0.45, banner)

local bannerLabel = create("TextLabel", {
	Position = UDim2.new(0, 12, 0, 0),
	Size = UDim2.new(1, -24, 1, 0),
	BackgroundTransparency = 1,
	Text = HOURGLASS .. " 429 RATE LIMITED " .. DASH .. " WAITING...",
	TextColor3 = Theme.AMBER,
	Font = Enum.Font.GothamBold,
	TextSize = 11,
	TextWrapped = true,
	ZIndex = 16,
}, banner)

local function showBanner(text)
	bannerLabel.Text = text
	banner.Visible = true
	list.Position = UDim2.new(0, 4, 0, LIST_TOP + BANNER_H + 4)
	list.Size = UDim2.new(1, -8, 1, -(LIST_TOP + FOOTER_H + BANNER_H + 4))
end

local function hideBanner()
	banner.Visible = false
	list.Position = UDim2.new(0, 4, 0, LIST_TOP)
	list.Size = UDim2.new(1, -8, 1, -(LIST_TOP + FOOTER_H))
end

-- ---------- Toast (vien thuoc kinh) ----------
local toastFrame = create("Frame", {
	Name = "Toast",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -(FOOTER_H + 8)),
	Size = UDim2.new(1, -28, 0, 42),
	BackgroundColor3 = Theme.TINT,
	BackgroundTransparency = 0.12,
	BorderSizePixel = 0,
	ZIndex = 30,
	Visible = false,
}, window)
corner(16, toastFrame)
rim(toastFrame, 1, 0.2, 0.5)

local toastLabel = create("TextLabel", {
	Position = UDim2.new(0, 14, 0, 0),
	Size = UDim2.new(1, -28, 1, 0),
	BackgroundTransparency = 1,
	Text = "READY",
	TextColor3 = Theme.CYAN,
	Font = Enum.Font.GothamBold,
	TextSize = 11,
	TextWrapped = true,
	ZIndex = 31,
}, toastFrame)

local toastTask
local function toast(text, color)
	if toastTask then
		pcall(task.cancel, toastTask)
	end
	toastLabel.Text = text
	toastLabel.TextColor3 = color or Theme.CYAN
	toastFrame.Visible = true
	toastTask = task.delay(3.5, function()
		toastFrame.Visible = false
	end)
end

local function setStatus(text, color)
	statusLabel.Text = text
	statusDot.BackgroundColor3 = color or Theme.TEXT_DIM
end

-- ============================================================
--  Nut tron kinh dong / mo menu
-- ============================================================
local toggleBtn = create("TextButton", {
	Name = "Toggle",
	AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.new(0, 8, 0.4, 0),
	Size = UDim2.fromOffset(46, 46),
	BackgroundColor3 = Theme.WHITE,
	BackgroundTransparency = 0.25,
	BorderSizePixel = 0,
	Text = "",
	AutoButtonColor = false,
	ZIndex = 50,
}, gui)
corner(23, toggleBtn)
rim(toggleBtn, 1.5, 0.1, 0.45)
create("UIGradient", { Rotation = 60, Color = ColorSequence.new(Theme.TINT_HI, Theme.TINT) }, toggleBtn)
do
	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(800, 400)
	if vp.X < vp.Y then
		toggleBtn.Position = UDim2.new(0, 8, 0.09, 0)
	end
end

local toggleBars = {}
for i = 1, 3 do
	local bar = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, (i - 2) * 7),
		Size = UDim2.fromOffset(20, 3),
		BackgroundColor3 = Theme.TEXT_PRI,
		BorderSizePixel = 0,
		ZIndex = 51,
	}, toggleBtn)
	corner(2, bar)
	toggleBars[i] = bar
end

-- 3 gach <-> dau X
local function applyIcon(open, instant)
	local info = instant and TweenInfo.new(0) or TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(toggleBars[1], info, {
		Position = UDim2.new(0.5, 0, 0.5, open and 0 or -7),
		Rotation = open and 45 or 0,
	}):Play()
	TweenService:Create(toggleBars[2], info, { BackgroundTransparency = open and 1 or 0 }):Play()
	TweenService:Create(toggleBars[3], info, {
		Position = UDim2.new(0.5, 0, 0.5, open and 0 or 7),
		Rotation = open and -45 or 0,
	}):Play()
	TweenService:Create(toggleBtn, info, { BackgroundTransparency = open and 0.12 or 0.25 }):Play()
end

-- ---------- Hieu ung tuy chon ----------
local blur
if UI.BLUR then
	pcall(function()
		blur = Instance.new("BlurEffect")
		blur.Name = "SB_Blur"
		blur.Size = 0
		blur.Parent = Lighting
	end)
end

local sheenTween
if UI.SHEEN then
	sheenTween = TweenService:Create(
		rimGradient,
		TweenInfo.new(8, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, -1),
		{ Rotation = 405 }
	)
	sheenTween:Play()
end

gui.Destroying:Connect(function()
	if sheenTween then
		sheenTween:Cancel()
	end
	if blur then
		blur:Destroy()
	end
end)

local isOpen = true
local openToken = 0
local function setOpen(open)
	isOpen = open
	openToken += 1
	local token = openToken
	if open then
		window.Visible = true
		windowScale.Scale = 0.92
		tween(windowScale, { Scale = 1 }, 0.22, Enum.EasingStyle.Back)
		task.defer(keepOnScreen, window)
		if sheenTween then
			sheenTween:Play()
		end
	else
		tween(windowScale, { Scale = 0.92 }, 0.12)
		task.delay(0.12, function()
			if openToken == token then
				window.Visible = false
				if sheenTween then
					sheenTween:Pause()
				end
			end
		end)
	end
	if blur then
		tween(blur, { Size = open and 14 or 0 }, 0.25)
	end
	applyIcon(open)
end

applyIcon(true, true)
if blur then
	blur.Size = 14
end

-- Chi keo menu bang header de khong chan cuon danh sach ben trong
makeDraggable(header, window)
makeDraggable(toggleBtn, toggleBtn, function()
	setOpen(not isOpen)
end)

hideBtn.Activated:Connect(function()
	setOpen(false)
end)
closeBtn.Activated:Connect(function()
	gui:Destroy()
end)

-- ============================================================
--  Request co retry + xu ly 429
-- ============================================================
local function errorText(code)
	return ({
		RATE_LIMIT = "429 RATE LIMITED " .. DASH .. " TOO MANY REQUESTS",
		FORBIDDEN = "403 FORBIDDEN " .. DASH .. " ACCESS BLOCKED",
		UNAUTHORIZED = "401 UNAUTHORIZED",
		SERVER_ERROR = "5xx ROBLOX SERVER ERROR",
		NETWORK_ERROR = "NETWORK / EXECUTOR ERROR",
		INVALID_JSON = "INVALID JSON RESPONSE",
		EMPTY_BODY = "EMPTY RESPONSE BODY",
	})[code] or ("REQUEST FAILED: " .. tostring(code))
end

local function fetchPage(url, hasCache)
	local rateHits = 0
	for attempt = 0, CFG.RETRY_MAX do
		local ok, res = pcall(function()
			return httpRequest({
				Url = url,
				Method = "GET",
				Headers = { ["User-Agent"] = "Mozilla/5.0", Accept = "application/json" },
			})
		end)
		if not ok or not res then
			return nil, "NETWORK_ERROR"
		end

		local status = res.StatusCode or res.Status or 0

		if status == 429 then
			rateHits += 1
			if attempt >= CFG.RETRY_MAX then
				return nil, "RATE_LIMIT"
			end
			local delaySec = if rateHits >= 2
				then CFG.RATE_COOLDOWN + jitter()
				else math.pow(CFG.RETRY_BASE, attempt + 1) + jitter()
			local msg = string.format(
				HOURGLASS .. " 429 RATE LIMITED " .. DASH .. " WAITING %.0fs THEN RETRYING (%d/%d)",
				delaySec,
				attempt + 1,
				CFG.RETRY_MAX
			)
			if hasCache then
				showBanner(msg)
				overlay.Visible = false
			else
				overlay.Visible = true
				overlayLabel.Text = msg
			end
			setStatus("RATE LIMITED " .. DASH .. " WAITING " .. math.floor(delaySec) .. "s", Theme.AMBER)
			toast(string.format(HOURGLASS .. " 429 " .. DASH .. " RETRYING IN %.0fs", delaySec), Theme.AMBER)

			local remaining = math.floor(delaySec)
			task.spawn(function()
				while remaining > 0 do
					task.wait(1)
					remaining -= 1
					local t = string.format(
						HOURGLASS .. " 429 RATE LIMITED " .. DASH .. " %.0fs REMAINING (%d/%d)",
						remaining,
						attempt + 1,
						CFG.RETRY_MAX
					)
					if hasCache then
						if banner.Visible then
							bannerLabel.Text = t
						end
					elseif overlay.Visible then
						overlayLabel.Text = t
					end
				end
			end)
			task.wait(delaySec)
			if hasCache then
				hideBanner()
			end
			continue
		end

		if status == 403 then
			return nil, "FORBIDDEN"
		end
		if status == 401 then
			return nil, "UNAUTHORIZED"
		end
		if status >= 500 then
			return nil, "SERVER_ERROR"
		end
		if status ~= 200 and status ~= 0 then
			return nil, "HTTP_" .. tostring(status)
		end
		if not res.Body or res.Body == "" then
			return nil, "EMPTY_BODY"
		end

		local decodedOk, decoded = pcall(HttpService.JSONDecode, HttpService, res.Body)
		if not decodedOk or not decoded then
			return nil, "INVALID_JSON"
		end
		return decoded, nil
	end
	return nil, "RATE_LIMIT"
end

-- ============================================================
--  Hien thi danh sach
-- ============================================================
local function clearList()
	for _, child in ipairs(list:GetChildren()) do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
end

local function sortServers()
	table.sort(state.servers, function(a, b)
		local pa, pb = a.playing or 999, b.playing or 999
		if pa ~= pb then
			return pa < pb
		end
		return (a.ping or 999) < (b.ping or 999)
	end)
end

local function pingColor(ping)
	if ping < 100 then
		return Theme.GREEN_GLOW
	elseif ping < 200 then
		return Theme.AMBER
	end
	return Theme.RED
end

local function loadColor(ratio)
	if ratio > 0.8 then
		return Theme.RED
	elseif ratio > 0.5 then
		return Theme.AMBER
	end
	return Theme.CYAN
end

local function copyToClipboard(text)
	local fn = setclipboard or toclipboard or toClipboard
	if type(fn) ~= "function" then
		return false, "CLIPBOARD NOT SUPPORTED"
	end
	return pcall(fn, tostring(text))
end

-- The server dang the kinh
local function buildRow(server, rank)
	local isTop = rank == 1
	local baseT = isTop and 0.86 or 0.93
	local baseStrokeT = isTop and 0.5 or 0.84
	local accent = isTop and Theme.CYAN or Theme.WHITE

	local row = create("Frame", {
		Size = UDim2.new(1, 0, 0, ROW_H),
		BackgroundColor3 = accent,
		BackgroundTransparency = baseT,
		BorderSizePixel = 0,
		LayoutOrder = rank,
	}, list)
	corner(16, row)
	create("UIGradient", { Rotation = 20, Transparency = NumberSequence.new(0, 0.55) }, row)
	local rowStroke = stroke(1, accent, baseStrokeT, row)

	row.MouseEnter:Connect(function()
		tween(row, { BackgroundTransparency = baseT - 0.05 })
		tween(rowStroke, { Transparency = baseStrokeT - 0.25 })
	end)
	row.MouseLeave:Connect(function()
		tween(row, { BackgroundTransparency = baseT })
		tween(rowStroke, { Transparency = baseStrokeT })
	end)

	-- So thu tu
	create("TextLabel", {
		Position = UDim2.new(0, 14, 0, 0),
		Size = UDim2.new(0, 26, 1, 0),
		BackgroundTransparency = 1,
		Text = string.format("%02d", rank),
		TextColor3 = isTop and Theme.CYAN or Theme.TEXT_SEC,
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, row)

	-- Job ID
	create("TextLabel", {
		Position = UDim2.new(0, 44, 0, 8),
		Size = UDim2.new(1, -216, 0, 14),
		BackgroundTransparency = 1,
		Text = tostring(server.id):sub(1, 18) .. "...",
		TextColor3 = Theme.TEXT_SEC,
		Font = Enum.Font.Code,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, row)

	-- So nguoi choi
	local playing, maxPlayers = server.playing or 0, server.maxPlayers or 20
	local ratio = playing / math.max(maxPlayers, 1)
	create("TextLabel", {
		Position = UDim2.new(0, 44, 0, 22),
		Size = UDim2.new(1, -216, 0, 22),
		BackgroundTransparency = 1,
		RichText = true,
		Text = string.format(
			'<font color="%s" size="16"><b>%d</b></font><font color="%s"> / %d players</font>',
			toHex(Theme.TEXT_PRI),
			playing,
			toHex(Theme.TEXT_MID),
			maxPlayers
		),
		TextColor3 = Theme.TEXT_PRI,
		Font = Enum.Font.Gotham,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, row)

	-- Thanh muc do day
	local barBg = create("Frame", {
		Position = UDim2.new(0, 44, 0, 47),
		Size = UDim2.new(1, -216, 0, 3),
		BackgroundColor3 = Theme.WHITE,
		BackgroundTransparency = 0.86,
		BorderSizePixel = 0,
	}, row)
	corner(2, barBg)
	local barFill = create("Frame", {
		Size = UDim2.new(math.clamp(ratio, 0, 1), 0, 1, 0),
		BackgroundColor3 = loadColor(ratio),
		BorderSizePixel = 0,
	}, barBg)
	corner(2, barFill)

	-- Ping
	local ping = server.ping or 999
	create("TextLabel", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -118, 0, 0),
		Size = UDim2.new(0, 48, 1, 0),
		BackgroundTransparency = 1,
		Text = ping .. "ms",
		TextColor3 = pingColor(ping),
		Font = Enum.Font.GothamBold,
		TextSize = 10,
		TextXAlignment = Enum.TextXAlignment.Right,
	}, row)

	-- Nut COPY ID
	local copyBtn = glassButton(row, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -62, 0.5, 0),
		Size = UDim2.new(0, 46, 0, 28),
		Text = "COPY",
		TextSize = 10,
	}, Theme.CYAN, Theme.CYAN, 14)
	copyBtn.Activated:Connect(function()
		local serverId = tostring(server.id or "")
		if serverId == "" then
			toast("INVALID SERVER ID", Theme.RED)
			return
		end
		local ok, err = copyToClipboard(serverId)
		if ok then
			toast("COPIED ID: " .. serverId:sub(1, 16) .. "...", Theme.CYAN)
		else
			toast("COPY FAILED: " .. tostring(err), Theme.RED)
		end
	end)

	-- Nut JOIN
	local joinBtn = glassButton(row, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.new(0, 46, 0, 28),
		Text = "JOIN",
		TextSize = 10,
	}, Theme.GREEN, Theme.GREEN_GLOW, 14)
	joinBtn.Activated:Connect(function()
		toast("TELEPORTING TO " .. tostring(server.id):sub(1, 16) .. "...", Theme.CYAN)
		local ok, err = pcall(function()
			ReplicatedStorage.__ServerBrowser:InvokeServer("teleport", server.id)
		end)
		if not ok then
			toast("TELEPORT FAILED: " .. tostring(err), Theme.RED)
			setStatus("TELEPORT FAILED", Theme.RED)
		end
	end)
end

local function render()
	clearList()
	sortServers()
	local total = #state.servers
	local shown = math.min(total, CFG.MAX_SHOW)
	for i = 1, shown do
		buildRow(state.servers[i], i)
	end
	countLabel.Text = "SHOWING " .. shown .. " / " .. total
	placeLabel.Text = "PLACE " .. DOT .. " " .. tostring(PlaceId) .. " " .. DOT .. " PAGE " .. tostring(state.pages)
	if state.finished then
		setStatus("CACHE DONE " .. DASH .. " " .. total .. " SERVERS", Theme.GREEN_GLOW)
	else
		setStatus("CACHE SAVED " .. DASH .. " " .. total .. " SERVERS " .. DASH .. " PAGE " .. state.pages, Theme.CYAN)
	end
end

local function resetCache()
	state.servers = {}
	state.cursor = nil
	state.finished = false
	state.lastUpdate = 0
	state.pages = 0
	hideBanner()
	clearList()
	countLabel.Text = "SHOWING 0 / 0"
	placeLabel.Text = "PLACE " .. DOT .. " " .. tostring(PlaceId)
	setStatus("CACHE RESET", Theme.RED)
	toast("CACHE RESET", Theme.RED)
end

-- ============================================================
--  Tai server
-- ============================================================
local busy = false

local function setButtonsEnabled(enabled)
	for _, b in ipairs({ refreshBtn, moreBtn, resetBtn }) do
		b.Active = enabled
		b.TextTransparency = enabled and 0 or 0.5
	end
end

local function loadServers(maxPages, doReset)
	if busy then
		return
	end
	busy = true
	if doReset then
		resetCache()
	end
	setButtonsEnabled(false)
	refreshBtn.Text = "LOADING"
	moreBtn.Text = "WAIT"

	local pagesDone, lastErr = 0, nil
	repeat
		if state.finished or not gui.Parent then
			break
		end
		pagesDone += 1
		state.pages += 1

		local hasCache = #state.servers > 0
		if hasCache then
			overlay.Visible = false
		else
			overlay.Visible = true
			overlayLabel.Text = "SCANNING PAGE " .. state.pages .. ELLIPSIS
		end
		setStatus("PAGE " .. state.pages .. " " .. DASH .. " " .. #state.servers .. " FOUND", Theme.AMBER)

		local baseUrl = ("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100"):format(PlaceId)
		local url = if state.cursor then baseUrl .. "&cursor=" .. HttpService:UrlEncode(state.cursor) else baseUrl
		local data, err = fetchPage(url, hasCache)

		if not data then
			local msg = errorText(err)
			if not hasCache then
				overlayLabel.Text = msg
			end
			setStatus(msg, Theme.RED)
			toast(msg, Theme.RED)
			lastErr = err
			break
		end

		for _, s in ipairs(data.data or {}) do
			if s.id and s.id ~= game.JobId then
				local playing, maxP = s.playing or 0, s.maxPlayers or 0
				if maxP == 0 or playing < maxP then
					table.insert(state.servers, s)
				end
			end
		end

		state.cursor = data.nextPageCursor
		state.lastUpdate = tick()
		if not state.cursor or state.cursor == "" then
			state.finished = true
			state.cursor = nil
		end

		if not state.finished and pagesDone < maxPages then
			local msg = string.format("PAGE %d DONE " .. DASH .. " WAITING %.1fs" .. ELLIPSIS, state.pages, CFG.PAGE_DELAY)
			if #state.servers > 0 then
				render()
				showBanner(msg)
			else
				overlayLabel.Text = msg
			end
			setStatus(msg, Theme.CYAN)
			task.wait(CFG.PAGE_DELAY)
			hideBanner()
		end
	until pagesDone >= maxPages

	if not gui.Parent then
		busy = false
		return
	end

	overlay.Visible = false
	hideBanner()
	render()

	if lastErr then
		if #state.servers > 0 then
			toast(errorText(lastErr) .. " " .. DASH .. " SHOWING " .. #state.servers .. " CACHED", Theme.AMBER)
			setStatus(errorText(lastErr) .. " | PARTIAL " .. #state.servers, Theme.AMBER)
		else
			setStatus(errorText(lastErr), Theme.RED)
		end
	elseif state.finished then
		setStatus("FULL SCAN DONE " .. DASH .. " " .. #state.servers .. " SERVERS", Theme.GREEN_GLOW)
		toast("SCAN COMPLETE " .. DASH .. " " .. #state.servers .. " SERVERS", Theme.GREEN_GLOW)
	else
		setStatus("PAGE SAVED " .. DASH .. " TAP LOAD MORE TO CONTINUE", Theme.CYAN)
	end

	setButtonsEnabled(true)
	refreshBtn.Text = "REFRESH"
	moreBtn.Text = "LOAD MORE"
	busy = false
end

-- ============================================================
--  Su kien nut
-- ============================================================
refreshBtn.Activated:Connect(function()
	task.spawn(function()
		local age = tick() - state.lastUpdate
		if #state.servers > 0 and age <= CFG.CACHE_TIME then
			render()
			toast("CACHE STILL FRESH (" .. math.floor(CFG.CACHE_TIME - age) .. "s) " .. DASH .. " RESET TO RELOAD", Theme.CYAN)
			return
		end
		loadServers(2, true)
	end)
end)

moreBtn.Activated:Connect(function()
	task.spawn(function()
		if state.finished then
			toast("ALL PAGES LOADED " .. DASH .. " NO MORE SERVERS", Theme.AMBER)
			setStatus("NO MORE PAGES", Theme.AMBER)
			return
		end
		loadServers(2, false)
	end)
end)

resetBtn.Activated:Connect(function()
	if not busy then
		resetCache()
	end
end)

-- Chay lan dau
task.spawn(function()
	loadServers(2, true)
end)

