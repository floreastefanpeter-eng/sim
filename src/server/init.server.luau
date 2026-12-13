--!strict
-- AstronautSim server entry point. Two-phase bootstrap: init() every system
-- (set up state, no cross-system calls), then start() every system.

local Systems = script:FindFirstChild("Systems")

local loaded: { [string]: any } = {}
if Systems then
	for _, child in Systems:GetChildren() do
		if child:IsA("ModuleScript") then
			loaded[child.Name] = require(child) :: any
		end
	end
end

-- Each init runs protected, so one broken module can't stop the others
-- from loading. Its error still shows in the Output window.
for name, system in loaded do
	if typeof(system.init) == "function" then
		local ok, err = pcall(system.init)
		if not ok then
			warn(`[AstronautSim] {name}.init failed: {err}`)
		end
	end
end

for _, system in loaded do
	if typeof(system.start) == "function" then
		task.spawn(system.start)
	end
end

print("[AstronautSim] server started")
