-- ModuleScript: ReplicatedStorage/JayModules/RacEnding/Sequence
-- Pure timing & cinematic camera math for the RAC ending showcase.
-- Kept engine-independent so both EndingClient and offline Lune tests evaluate the exact same shots.

local Sequence = {}

local function clamp(x, lo, hi)
	if x < lo then return lo end
	if x > hi then return hi end
	return x
end

local function lerp(a, b, u)
	return a + (b - a) * u
end

-- Smooth cubic ease-in-out
function Sequence.easeInOut(u)
	u = clamp(u, 0, 1)
	if u < 0.5 then
		return 4 * u * u * u
	end
	local t = -2 * u + 2
	return 1 - (t * t * t) / 2
end

function Sequence.totalDuration(shots)
	local sum = 0
	for _, s in ipairs(shots or {}) do
		sum += s.duration or 0
	end
	return sum
end

-- Given elapsed seconds since showcase start, returns:
-- { done = bool, shotIndex = number|nil, alpha = number, yawDeg = number, radius = number, height = number, fov = number, lookYOffset = number }
function Sequence.evaluate(shots, elapsed)
	local t = math.max(0, elapsed or 0)
	local cursor = 0
	for i, s in ipairs(shots or {}) do
		local dur = math.max(0.001, s.duration or 0)
		if t < cursor + dur then
			local raw = (t - cursor) / dur
			local u = Sequence.easeInOut(raw)
			return {
				done = false,
				shotIndex = i,
				alpha = u,
				yawDeg = lerp(s.yawFrom, s.yawTo, u),
				radius = lerp(s.radiusFrom, s.radiusTo, u),
				height = lerp(s.heightFrom, s.heightTo, u),
				fov = lerp(s.fovFrom, s.fovTo, u),
				lookYOffset = s.lookYOffset or 0,
			}
		end
		cursor += dur
	end
	return { done = true, shotIndex = nil }
end

-- Compute camera world position and look target around a focal point and forward direction (+Z = front of dancers).
-- Works with plain { x, y, z } tables OR Roblox Vector3 (any object with X, Y, Z).
function Sequence.cameraCoords(focusX, focusY, focusZ, forwardX, forwardZ, sample)
	local len = math.sqrt(forwardX * forwardX + forwardZ * forwardZ)
	local fx, fz = 0, 1
	if len > 0.001 then
		fx, fz = forwardX / len, forwardZ / len
	end
	-- Right vector perpendicular to forward in XZ plane
	local rx, rz = fz, -fx
	local yaw = math.rad(sample.yawDeg)
	local dirX = fx * math.cos(yaw) + rx * math.sin(yaw)
	local dirZ = fz * math.cos(yaw) + rz * math.sin(yaw)
	local camX = focusX + dirX * sample.radius
	local camY = focusY + sample.height - 3.4 -- height is world-above-floor; focusY already includes ~3.4
	local camZ = focusZ + dirZ * sample.radius
	local lookY = focusY + (sample.lookYOffset or 0)
	return camX, camY, camZ, focusX, lookY, focusZ
end

return Sequence
