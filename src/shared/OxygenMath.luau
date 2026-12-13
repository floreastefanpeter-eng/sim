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

-- True when the level is low enough for the HUD warning (but not when the
-- player has no tank at all).
function OxygenMath.isLow(oxygen: number, maxOxygen: number, warningFraction: number): boolean
	return maxOxygen > 0 and oxygen <= maxOxygen * warningFraction
end

return OxygenMath
