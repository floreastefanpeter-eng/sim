--!strict
-- Pure oxygen rules with no Roblox services, so they are easy to reason
-- about and to test. The server's OxygenSystem calls these every tick.

local OxygenMath = {}

export type Rates = {
	drainPerSecond: number,
	refillPerSecond: number,
}

-- Returns the new oxygen level after `dt` seconds.
function OxygenMath.step(
	oxygen: number,
	maxOxygen: number,
	pressurised: boolean,
	dt: number,
	rates: Rates
): number
	local delta = if pressurised then rates.refillPerSecond * dt else -rates.drainPerSecond * dt
	return math.clamp(oxygen + delta, 0, maxOxygen)
end

-- True when `point` is inside the box described by `cframe` and `size`.
-- Works for rotated parts.
function OxygenMath.isPointInBox(point: Vector3, cframe: CFrame, size: Vector3): boolean
	local localPoint = cframe:PointToObjectSpace(point)
	local half = size / 2
	return math.abs(localPoint.X) <= half.X
		and math.abs(localPoint.Y) <= half.Y
		and math.abs(localPoint.Z) <= half.Z
end

-- True when `point` is inside an upright-or-rotated cylinder part. Roblox
-- cylinders run along their X axis; the round part is in Y and Z.
function OxygenMath.isPointInCylinder(point: Vector3, cframe: CFrame, size: Vector3): boolean
	local localPoint = cframe:PointToObjectSpace(point)
	local radius = math.min(size.Y, size.Z) / 2
	return math.abs(localPoint.X) <= size.X / 2
		and localPoint.Y * localPoint.Y + localPoint.Z * localPoint.Z <= radius * radius
end

-- True when `point` is inside the part's shape (box or cylinder).
function OxygenMath.isPointInPart(
	point: Vector3,
	cframe: CFrame,
	size: Vector3,
	isCylinder: boolean
): boolean
	if isCylinder then
		return OxygenMath.isPointInCylinder(point, cframe, size)
	end
	return OxygenMath.isPointInBox(point, cframe, size)
end

-- True when the level is low enough for the HUD warning (but not when the
-- player has no tank at all).
function OxygenMath.isLow(oxygen: number, maxOxygen: number, warningFraction: number): boolean
	return maxOxygen > 0 and oxygen <= maxOxygen * warningFraction
end

return OxygenMath
