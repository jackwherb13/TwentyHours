--!strict
-- Pure movement math shared by the server and local rig controllers.
local Motion = {}

function Motion.doorWeight(depth: number, lateral: number, halfWidth: number, across: number): number
	-- Passing beside a doorway must never start a duck. Preserve clearances at rest under the lintel.
	if lateral > halfWidth + 0.15 or (depth > 1.25 and across < 0.45) then
		return 0
	end
	local t = math.clamp((5 - depth) / 3.8, 0, 1)
	return t * t * (3 - 2 * t)
end

function Motion.smooth(current: number, target: number, dt: number, rate: number): number
	return current + (target - current) * (1 - math.exp(-math.min(dt, 0.1) * rate))
end

function Motion.gait(speed: number, last: string, chase: boolean): string
	if speed < (last == "Idle" and 1.2 or 0.55) then
		return "Idle"
	end
	if chase and speed > (last == "Run" and 13 or 16) then
		return "Run"
	end
	return "Walk"
end

function Motion.advance(phase: number, speed: number, dt: number, running: boolean): number
	local distance = math.clamp(speed, 0, 30) * math.min(dt, 0.1)
	return (phase + distance * (if running then 12 / 23 else 8 / 17)) % (2 * math.pi)
end
return Motion
