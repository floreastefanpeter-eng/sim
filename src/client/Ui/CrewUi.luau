--!strict
-- Small UI kit shared by the shop and quarters panels: dark glass panels with
-- a warm accent, rounded buttons, and the right-hand HUD buttons.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local CrewUi = {}

CrewUi.BG = Color3.fromRGB(18, 20, 28)
CrewUi.CARD = Color3.fromRGB(30, 33, 44)
CrewUi.CARD_HOVER = Color3.fromRGB(40, 44, 58)
CrewUi.TEXT = Color3.fromRGB(236, 238, 244)
CrewUi.MUTED = Color3.fromRGB(150, 156, 172)
CrewUi.ACCENT = Color3.fromRGB(255, 186, 92)
CrewUi.GOOD = Color3.fromRGB(110, 230, 150)
CrewUi.BAD = Color3.fromRGB(255, 110, 110)
CrewUi.ROBUX = Color3.fromRGB(80, 200, 120)

function CrewUi.corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

function CrewUi.stroke(parent: Instance, color: Color3, transparency: number?)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Transparency = transparency or 0.6
	s.Thickness = 1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
end

function CrewUi.padding(parent: Instance, pixels: number)
	local p = Instance.new("UIPadding")
	p.PaddingLeft = UDim.new(0, pixels)
	p.PaddingRight = UDim.new(0, pixels)
	p.PaddingTop = UDim.new(0, pixels)
	p.PaddingBottom = UDim.new(0, pixels)
	p.Parent = parent
end

function CrewUi.label(
	parent: Instance,
	text: string,
	size: number,
	color: Color3?,
	bold: boolean?
): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Text = text
	l.TextSize = size
	l.TextColor3 = color or CrewUi.TEXT
	l.Font = if bold then Enum.Font.GothamBold else Enum.Font.Gotham
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextWrapped = true
	l.RichText = true
	l.Parent = parent
	return l
end

function CrewUi.button(
	parent: Instance,
	text: string,
	color: Color3,
	textColor: Color3?
): TextButton
	local b = Instance.new("TextButton")
	b.AutoButtonColor = true
	b.BackgroundColor3 = color
	b.Text = text
	b.TextSize = 14
	b.TextColor3 = textColor or Color3.fromRGB(20, 20, 26)
	b.Font = Enum.Font.GothamBold
	b.Parent = parent
	CrewUi.corner(b, 8)
	return b
end

function CrewUi.screenGui(name: string, order: number): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = order
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return gui
end

-- A centred panel with a title bar and a close button. The close button is
-- Modal, which frees the mouse while the panel is open in first person.
function CrewUi.panel(
	gui: ScreenGui,
	title: string,
	width: number,
	height: number
): (Frame, TextLabel, TextButton)
	local frame = Instance.new("Frame")
	frame.Name = "Panel"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromOffset(width, height)
	frame.BackgroundColor3 = CrewUi.BG
	frame.BackgroundTransparency = 0.04
	frame.Visible = false
	frame.Parent = gui
	CrewUi.corner(frame, 14)
	CrewUi.stroke(frame, CrewUi.ACCENT, 0.7)
	local constraint = Instance.new("UISizeConstraint")
	constraint.MaxSize = Vector2.new(width, height)
	constraint.Parent = frame
	-- Shrink on small screens.
	local scale = Instance.new("UIScale")
	scale.Parent = frame
	local camera = workspace.CurrentCamera
	local function rescale()
		local view = camera.ViewportSize
		scale.Scale = math.min(1, (view.X - 20) / width, (view.Y - 20) / height)
	end
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	rescale()

	local heading = CrewUi.label(frame, title, 20, CrewUi.TEXT, true)
	heading.Position = UDim2.fromOffset(18, 12)
	heading.Size = UDim2.new(1, -140, 0, 28)

	local close = CrewUi.button(frame, "✕", CrewUi.CARD, CrewUi.TEXT)
	close.Name = "Close"
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -12, 0, 10)
	close.Size = UDim2.fromOffset(32, 32)
	close.Modal = true
	return frame, heading, close
end

-- The stack of buttons on the left edge of the screen.
local hud: Frame? = nil
function CrewUi.hudButton(text: string, order: number): TextButton
	if not hud then
		local gui = CrewUi.screenGui("CrewHud", 5)
		local stack = Instance.new("Frame")
		stack.Name = "Stack"
		stack.AnchorPoint = Vector2.new(0, 0.5)
		stack.Position = UDim2.new(0, 12, 0.6, 0)
		stack.Size = UDim2.fromOffset(92, 220)
		stack.BackgroundTransparency = 1
		stack.Parent = gui
		local layout = Instance.new("UIListLayout")
		layout.Padding = UDim.new(0, 8)
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
		layout.Parent = stack
		hud = stack
	end
	local b = CrewUi.button(hud :: Frame, text, CrewUi.BG, CrewUi.TEXT)
	b.LayoutOrder = order
	b.Size = UDim2.fromOffset(92, 34)
	b.BackgroundTransparency = 0.15
	b.TextSize = 13
	CrewUi.stroke(b, CrewUi.ACCENT, 0.5)
	return b
end

-- A short message that fades out.
function CrewUi.toast(label: TextLabel, text: string, good: boolean)
	label.Text = text
	label.TextColor3 = if good then CrewUi.GOOD else CrewUi.BAD
	label.TextTransparency = 0
	local id = (label:GetAttribute("ToastId") or 0) :: number + 1
	label:SetAttribute("ToastId", id)
	task.delay(2.5, function()
		if label:GetAttribute("ToastId") == id then
			TweenService:Create(label, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
		end
	end)
end

return CrewUi
