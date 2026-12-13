--!strict
-- Drivable rovers in the rover bay, for exploring the planet.
--
-- * Walk up to a rover's door and hold E to drive (or ride along). W/S drive,
--   A/D steer, Space gets out.
-- * The cabin has air (a "Pressurised" zone that moves with the rover), so
--   you can cross the planet without watching your tank.
-- * A rover on its side is turned back upright, and one left empty far from
--   the bay is towed home after a while. The "Recall rovers" panel in the
--   bay brings every empty rover back at once.
--
-- The rover is a real physics vehicle: a heavy chassis on four motor-driven
-- wheels, the front two on steering hinges. The server reads the driver's
-- seat (Throttle/Steer) and sets the motors; the driver's computer simulates
-- the physics so it feels responsive.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local MissionConfig = require(Shared:WaitForChild("MissionConfig"))
local Log = require(Shared:WaitForChild("Util"):WaitForChild("Log")) :: any

local Missions = script.Parent.Parent:WaitForChild("Missions")
local Spots = require(Missions:WaitForChild("Spots"))

type Rover = {
	model: Model,
	chassis: Part,
	seat: VehicleSeat,
	passenger: Seat,
	drive: { HingeConstraint },
	steer: { HingeConstraint },
	home: CFrame,
	emptySince: number,
	tippedSince: number?,
}

local R = MissionConfig.Rover

local WHEEL_DIAMETER = 4.4
local WHEEL_WIDTH = 1.6
local CHASSIS = Vector3.new(7.4, 1.4, 14)
-- Wheel centres relative to the chassis centre.
local WHEEL_X = CHASSIS.X / 2 + WHEEL_WIDTH / 2 + 0.3
local WHEEL_Y = -0.6
local WHEEL_Z = 4.8

local HULL = Color3.fromRGB(236, 238, 242)
local GRAPHITE = Color3.fromRGB(38, 42, 52)
local ACCENT = Color3.fromRGB(255, 150, 60)

local RoverSystem = {}

local rovers: { Rover } = {}

local function weld(a: BasePart, b: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = a
	w.Part1 = b
	w.Parent = a
end

-- A body part welded to the chassis: massless so the chassis keeps the
-- weight low and the rover stable.
local function body(
	rover: Model,
	chassis: BasePart,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = chassis.CFrame * offset
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Massless = true
	p.Anchored = false
	p.Parent = rover
	weld(chassis, p)
	return p
end

local function attachment(parent: BasePart, cf: CFrame, name: string): Attachment
	local a = Instance.new("Attachment")
	a.Name = name
	a.CFrame = cf
	a.Parent = parent
	return a
end

-- The rover faces -Z (its LookVector): the windscreen is at the front.
local function buildRover(home: CFrame, index: number): Rover
	local model = Instance.new("Model")
	model.Name = `Rover{index}`

	local chassis = Instance.new("Part")
	chassis.Name = "Chassis"
	chassis.Size = CHASSIS
	chassis.CFrame = home
	chassis.Color = HULL
	chassis.Material = Enum.Material.SmoothPlastic
	-- Heavy and low: hard to tip over.
	chassis.CustomPhysicalProperties = PhysicalProperties.new(6, 0.3, 0.1)
	chassis.Parent = model
	model.PrimaryPart = chassis

	local top = CHASSIS.Y / 2
	-- Cabin: floor at the chassis top, a roof, pillars, glass all round
	-- except the back wall.
	local cabinH, cabinL, cabinZ = 5.2, 7.6, -1.6
	body(
		model,
		chassis,
		"Roof",
		Vector3.new(CHASSIS.X, 0.4, cabinL + 0.4),
		CFrame.new(0, top + cabinH + 0.2, cabinZ),
		HULL
	)
	body(
		model,
		chassis,
		"RoofStripe",
		Vector3.new(CHASSIS.X + 0.05, 0.25, cabinL + 0.45),
		CFrame.new(0, top + cabinH - 0.1, cabinZ),
		ACCENT,
		Enum.Material.Neon
	)
	body(
		model,
		chassis,
		"BackWall",
		Vector3.new(CHASSIS.X, cabinH, 0.4),
		CFrame.new(0, top + cabinH / 2, cabinZ + cabinL / 2),
		HULL
	)
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			body(
				model,
				chassis,
				"Pillar",
				Vector3.new(0.4, cabinH, 0.4),
				CFrame.new(
					x * (CHASSIS.X / 2 - 0.2),
					top + cabinH / 2,
					cabinZ + z * (cabinL / 2 - 0.2)
				),
				GRAPHITE
			)
		end
		-- Side windows with the door under them.
		body(
			model,
			chassis,
			"DoorPanel",
			Vector3.new(0.3, 2.2, cabinL - 0.8),
			CFrame.new(x * (CHASSIS.X / 2 - 0.15), top + 1.1, cabinZ),
			HULL
		)
		local side = body(
			model,
			chassis,
			"SideWindow",
			Vector3.new(0.2, cabinH - 2.2, cabinL - 0.8),
			CFrame.new(x * (CHASSIS.X / 2 - 0.1), top + 2.2 + (cabinH - 2.2) / 2, cabinZ),
			Color3.fromRGB(120, 100, 170),
			Enum.Material.Glass
		)
		side.Transparency = 0.55
	end
	local front = body(
		model,
		chassis,
		"Windscreen",
		Vector3.new(CHASSIS.X - 0.8, cabinH - 1.2, 0.2),
		CFrame.new(0, top + 1.2 + (cabinH - 1.2) / 2, cabinZ - cabinL / 2 + 0.1),
		Color3.fromRGB(120, 100, 170),
		Enum.Material.Glass
	)
	front.Transparency = 0.6
	body(
		model,
		chassis,
		"Dashboard",
		Vector3.new(CHASSIS.X - 0.8, 1.2, 1),
		CFrame.new(0, top + 0.6, cabinZ - cabinL / 2 + 0.7),
		GRAPHITE
	)
	local screen = body(
		model,
		chassis,
		"DashScreen",
		Vector3.new(2.4, 0.08, 0.8),
		CFrame.new(0, top + 1.25, cabinZ - cabinL / 2 + 0.75) * CFrame.Angles(math.rad(20), 0, 0),
		Color3.fromRGB(90, 220, 255),
		Enum.Material.Neon
	)
	screen.CanCollide = false
	-- Nose and cargo deck.
	body(
		model,
		chassis,
		"Nose",
		Vector3.new(CHASSIS.X, 1, 2.4),
		CFrame.new(0, top + 0.5, -CHASSIS.Z / 2 + 1.2),
		HULL
	)
	body(
		model,
		chassis,
		"CargoRail",
		Vector3.new(CHASSIS.X, 0.8, 0.3),
		CFrame.new(0, top + 0.4, CHASSIS.Z / 2 - 0.15),
		GRAPHITE
	)
	for _, x in { -1, 1 } do
		local lamp = body(
			model,
			chassis,
			"Headlight",
			Vector3.new(1.2, 0.5, 0.1),
			CFrame.new(x * 2.3, top + 0.6, -CHASSIS.Z / 2 - 0.05),
			Color3.fromRGB(226, 240, 255),
			Enum.Material.Neon
		)
		lamp.CanCollide = false
		local spot = Instance.new("SpotLight")
		spot.Face = Enum.NormalId.Front
		spot.Range = 60
		spot.Angle = 70
		spot.Brightness = 3
		spot.Shadows = true
		spot.Parent = lamp
		local tail = body(
			model,
			chassis,
			"TailLight",
			Vector3.new(1, 0.4, 0.1),
			CFrame.new(x * 2.8, top + 0.4, CHASSIS.Z / 2 + 0.05),
			Color3.fromRGB(255, 60, 50),
			Enum.Material.Neon
		)
		tail.CanCollide = false
	end
	-- Fenders over the wheels.
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			body(
				model,
				chassis,
				"Fender",
				Vector3.new(WHEEL_WIDTH + 0.4, 0.3, WHEEL_DIAMETER + 0.6),
				CFrame.new(x * WHEEL_X, WHEEL_Y + WHEEL_DIAMETER / 2 + 0.5, z * WHEEL_Z),
				GRAPHITE
			)
		end
	end

	-- Seats: driver on the left, passenger on the right.
	local seat = Instance.new("VehicleSeat")
	seat.Name = "DriverSeat"
	seat.Size = Vector3.new(2, 0.6, 2)
	seat.CFrame = chassis.CFrame * CFrame.new(-1.6, top + 0.3, cabinZ + 0.8)
	seat.Color = GRAPHITE
	seat.Massless = true
	seat.MaxSpeed = R.MAX_SPEED
	seat.Torque = 0
	seat.TurnSpeed = 0
	seat.HeadsUpDisplay = false
	seat.Parent = model
	weld(chassis, seat)
	local passenger = Instance.new("Seat")
	passenger.Name = "PassengerSeat"
	passenger.Size = Vector3.new(2, 0.6, 2)
	passenger.CFrame = chassis.CFrame * CFrame.new(1.6, top + 0.3, cabinZ + 0.8)
	passenger.Color = GRAPHITE
	passenger.Massless = true
	passenger.Parent = model
	weld(chassis, passenger)

	if R.PRESSURISED_CABIN then
		local air = body(
			model,
			chassis,
			"CabinAir",
			Vector3.new(CHASSIS.X - 0.6, cabinH, cabinL - 0.6),
			CFrame.new(0, top + cabinH / 2, cabinZ),
			Color3.new(1, 1, 1)
		)
		air.Transparency = 1
		air.CanCollide = false
		air.CanQuery = false
		air.CanTouch = false
		CollectionService:AddTag(air, Config.Oxygen.PRESSURISED_TAG)
	end

	-- Wheels.
	local drive: { HingeConstraint } = {}
	local steer: { HingeConstraint } = {}
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			local isFront = z < 0
			local at = CFrame.new(x * WHEEL_X, WHEEL_Y, z * WHEEL_Z)
			local wheel = Instance.new("Part")
			wheel.Name = if isFront then "FrontWheel" else "RearWheel"
			wheel.Shape = Enum.PartType.Cylinder
			wheel.Size = Vector3.new(WHEEL_WIDTH, WHEEL_DIAMETER, WHEEL_DIAMETER)
			wheel.CFrame = chassis.CFrame * at
			wheel.Color = GRAPHITE
			wheel.Material = Enum.Material.Rubber
			wheel.CustomPhysicalProperties = PhysicalProperties.new(1.2, 1.6, 0, 100, 1)
			wheel.Parent = model
			local hub = Instance.new("Part")
			hub.Name = "Hub"
			hub.Shape = Enum.PartType.Cylinder
			hub.Size = Vector3.new(WHEEL_WIDTH + 0.1, 2, 2)
			hub.CFrame = wheel.CFrame
			hub.Color = ACCENT
			hub.Massless = true
			hub.CanCollide = false
			hub.Parent = model
			weld(wheel, hub)

			-- The wheel spins on its X axis.
			local axle0: BasePart = chassis
			if isFront then
				-- A small knuckle turns on a vertical axis for steering.
				local knuckle = Instance.new("Part")
				knuckle.Name = "Knuckle"
				knuckle.Size = Vector3.new(0.4, 0.4, 0.4)
				knuckle.CFrame = chassis.CFrame * at
				knuckle.Transparency = 1
				knuckle.CanCollide = false
				knuckle.CanQuery = false
				knuckle.Parent = model
				local up = CFrame.Angles(0, 0, math.rad(90))
				local hinge = Instance.new("HingeConstraint")
				hinge.Name = "Steering"
				hinge.Attachment0 = attachment(chassis, at * up, "SteerChassis")
				hinge.Attachment1 = attachment(knuckle, up, "SteerKnuckle")
				hinge.ActuatorType = Enum.ActuatorType.Servo
				hinge.ServoMaxTorque = 1e6
				hinge.AngularSpeed = 4
				hinge.LimitsEnabled = true
				hinge.LowerAngle = -R.STEER_DEGREES - 2
				hinge.UpperAngle = R.STEER_DEGREES + 2
				hinge.Parent = knuckle
				table.insert(steer, hinge)
				axle0 = knuckle
			end
			local motor = Instance.new("HingeConstraint")
			motor.Name = "Motor"
			motor.Attachment0 =
				attachment(axle0, if axle0 == chassis then at else CFrame.identity, "Axle")
			motor.Attachment1 = attachment(wheel, CFrame.identity, "Axle")
			motor.ActuatorType = Enum.ActuatorType.Motor
			motor.MotorMaxTorque = R.BRAKE_TORQUE
			motor.MotorMaxAcceleration = R.ACCELERATION
			motor.AngularVelocity = 0
			motor.Parent = wheel
			table.insert(drive, motor)
		end
	end

	-- Hold-E prompts on the doors, for first-person players.
	for _, item in model:GetChildren() do
		if item.Name == "DoorPanel" and item:IsA("BasePart") then
			local isDriverSide = chassis.CFrame:PointToObjectSpace(item.Position).X < 0
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "EnterPrompt"
			prompt.ActionText = if isDriverSide then "Drive" else "Ride along"
			prompt.ObjectText = `Rover {index}`
			prompt.HoldDuration = 0.4
			prompt.MaxActivationDistance = 9
			prompt.RequiresLineOfSight = false
			prompt.Parent = item
			local target: Seat | VehicleSeat = if isDriverSide then seat else passenger
			prompt.Triggered:Connect(function(player: Player)
				local root, humanoid = Spots.aliveRoot(player)
				if not root or not humanoid or humanoid.Sit then
					return
				end
				if (root.Position - item.Position).Magnitude > 14 then
					return
				end
				-- Driver side taken: ride along instead.
				local chosen: Seat | VehicleSeat = target
				if chosen.Occupant then
					chosen = if chosen == seat then passenger else seat
				end
				if not chosen.Occupant then
					(chosen :: any):Sit(humanoid)
				end
			end)
		end
	end

	model.Parent = workspace
	return {
		model = model,
		chassis = chassis,
		seat = seat,
		passenger = passenger,
		drive = drive,
		steer = steer,
		home = home,
		emptySince = os.clock(),
		tippedSince = nil,
	}
end

-- Driving ---------------------------------------------------------------------

local function wheelSpeed(speed: number): number
	return speed / (WHEEL_DIAMETER / 2)
end

local function updateMotors(rover: Rover)
	local throttle = rover.seat.ThrottleFloat
	local steerInput = rover.seat.SteerFloat
	if not rover.seat.Occupant then
		throttle, steerInput = 0, 0
	end
	-- Forward is -Z. A wheel spinning negatively about +X rolls towards -Z.
	local target = if throttle > 0
		then throttle * R.MAX_SPEED
		elseif throttle < 0 then throttle * R.REVERSE_SPEED
		else 0
	for _, motor in rover.drive do
		motor.AngularVelocity = -wheelSpeed(target) * R.DRIVE_DIRECTION
		motor.MotorMaxTorque = if throttle ~= 0 then R.MOTOR_TORQUE else R.BRAKE_TORQUE
	end
	for _, hinge in rover.steer do
		hinge.TargetAngle = -steerInput * R.STEER_DEGREES
	end
end

local function placeAt(rover: Rover, cf: CFrame)
	rover.model:PivotTo(cf)
	for _, item in rover.model:GetDescendants() do
		if item:IsA("BasePart") then
			item.AssemblyLinearVelocity = Vector3.zero
			item.AssemblyAngularVelocity = Vector3.zero
		end
	end
end

local function isEmpty(rover: Rover): boolean
	return rover.seat.Occupant == nil and rover.passenger.Occupant == nil
end

function RoverSystem.recallAll()
	for _, rover in rovers do
		if isEmpty(rover) then
			placeAt(rover, rover.home)
		end
	end
end

-- Getting out: put the character next to the rover, not inside the roof.
local function watchSeat(rover: Rover, seat: Seat | VehicleSeat, side: number)
	local last: Humanoid? = nil
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		local occupant = seat.Occupant
		if occupant then
			last = occupant
			if seat == rover.seat then
				local player = Players:GetPlayerFromCharacter(occupant.Parent :: Model)
				if player then
					pcall(function()
						rover.chassis:SetNetworkOwner(player)
					end)
				end
			end
		else
			local humanoid = last
			last = nil
			if seat == rover.seat then
				pcall(function()
					rover.chassis:SetNetworkOwnershipAuto()
				end)
			end
			local character = humanoid and humanoid.Parent
			if character and character:IsA("Model") and humanoid and humanoid.Health > 0 then
				local exit = rover.chassis.CFrame
					* CFrame.new(side * (CHASSIS.X / 2 + 3.5), 2, -1.6)
				task.defer(function()
					character:PivotTo(CFrame.new(exit.Position) * rover.chassis.CFrame.Rotation)
				end)
			end
			rover.emptySince = os.clock()
		end
	end)
end

local function checkRover(rover: Rover)
	local chassis = rover.chassis
	if not chassis.Parent then
		return
	end
	-- Fell through the world.
	if chassis.Position.Y < workspace.FallenPartsDestroyHeight + 50 then
		placeAt(rover, rover.home)
		return
	end
	-- Tipped over: turn it upright where it is.
	local up = chassis.CFrame.UpVector.Y
	if up < 0.35 then
		rover.tippedSince = rover.tippedSince or os.clock()
		if os.clock() - (rover.tippedSince :: number) > R.FLIPPED_SECONDS then
			rover.tippedSince = nil
			local look = chassis.CFrame.LookVector
			local flat = Vector3.new(look.X, 0, look.Z)
			if flat.Magnitude < 0.1 then
				flat = Vector3.new(0, 0, -1)
			end
			local position = chassis.Position + Vector3.new(0, 5, 0)
			placeAt(rover, CFrame.lookAt(position, position + flat.Unit))
		end
	else
		rover.tippedSince = nil
	end
	-- Abandoned far away: tow it home.
	if isEmpty(rover) then
		local away = (chassis.Position - rover.home.Position).Magnitude
		if away > R.ABANDONED_DISTANCE and os.clock() - rover.emptySince > R.ABANDONED_SECONDS then
			placeAt(rover, rover.home)
			rover.emptySince = os.clock()
		end
	else
		rover.emptySince = os.clock()
	end
end

-- The rover bay ----------------------------------------------------------------------

local function recallPanel(bay: Instance, pad: BasePart)
	local floorY = pad.Position.Y + pad.Size.Y / 2
	local at = Vector3.new(pad.Position.X - 4, floorY, pad.Position.Z - pad.Size.Z / 2 + 2.2)
	local panel = Instance.new("Part")
	panel.Name = "RoverRecall"
	panel.Anchored = true
	panel.Size = Vector3.new(3, 4, 1)
	panel.CFrame = CFrame.lookAt(at + Vector3.new(0, 2, 0), at + Vector3.new(0, 2, 5))
	panel.Color = GRAPHITE
	panel.Parent = bay
	local light = Instance.new("Part")
	light.Name = "RecallLight"
	light.Anchored = true
	light.CanCollide = false
	light.Size = Vector3.new(2.4, 0.4, 0.1)
	light.CFrame = panel.CFrame * CFrame.new(0, 1.3, -0.55)
	light.Color = ACCENT
	light.Material = Enum.Material.Neon
	light.Parent = bay
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Recall rovers"
	prompt.ObjectText = "Rover dispatch"
	prompt.HoldDuration = 1
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = panel
	prompt.Triggered:Connect(function(player: Player)
		if Spots.isNear(player, panel.Position, 14) then
			RoverSystem.recallAll()
		end
	end)
end

function RoverSystem.init() end

function RoverSystem.start()
	if not R.ENABLED then
		return
	end
	local base = workspace:FindFirstChild("PlanetBase")
	local bay = base and base:FindFirstChild("RoverBay")
	local pad = bay and bay:FindFirstChild("Pad")
	if not bay or not pad or not pad:IsA("BasePart") then
		Log.info("RoverSystem", "No rover bay in this place, so no rovers")
		return
	end
	-- The bay's old parked rover was only a prop: the real ones replace it.
	local prop = bay:FindFirstChild("Rover")
	if prop then
		prop:Destroy()
	end
	recallPanel(bay, pad)
	-- Wait for the ground under the parking spots outside.
	local waited = 0
	while not workspace:GetAttribute(MissionConfig.TERRAIN_READY_ATTRIBUTE) and waited < 60 do
		waited += task.wait(1)
	end

	-- Parking spots: one inside the bay, the rest in a row in front of it.
	-- The rovers face south (+Z), out of the open front.
	local floorY = pad.Position.Y + pad.Size.Y / 2
	local rideHeight = -WHEEL_Y + WHEEL_DIAMETER / 2 + 0.4
	local facing = CFrame.Angles(0, math.pi, 0)
	-- Offsets from the pad's centre (X, Z) and whether the spot is inside.
	local slots = {
		{ x = -7, z = 2, inside = true },
		{ x = 7, z = 32, inside = false },
		{ x = -7, z = 32, inside = false },
		{ x = 21, z = 32, inside = false },
	}
	for i = 1, math.min(R.COUNT, #slots) do
		local slot = slots[i]
		local x = pad.Position.X + slot.x
		local z = pad.Position.Z + slot.z
		local y = floorY
		if not slot.inside then
			-- Outside the bay: stand on the ground there.
			local ground = Spots.terrainHeight(x, z)
			y = if ground then ground else 0
		end
		local home = CFrame.new(x, y + rideHeight, z) * facing
		local ok, result = pcall(buildRover, home, i)
		if ok then
			local rover = result :: Rover
			table.insert(rovers, rover)
			watchSeat(rover, rover.seat, -1)
			watchSeat(rover, rover.passenger, 1)
		else
			Log.warn("RoverSystem", `Rover {i} failed to build: {result}`)
		end
	end

	local checkTimer = 0
	while true do
		local dt = task.wait(0.1)
		for _, rover in rovers do
			updateMotors(rover)
		end
		checkTimer += dt
		if checkTimer >= 1 then
			checkTimer = 0
			for _, rover in rovers do
				checkRover(rover)
			end
		end
	end
end

return RoverSystem
