-- RacChampPosterClient (Script, RunContext = Client via meta)  -- Grok Bot "RAC builder", Dec 17 2026 ~8 AM PT
-- Draws the champion poster: decodes the embedded pixels in the sibling ModuleScript ChampPosterPixels (288x384 RGB8,
-- base64) once on this client into one EditableImage and assigns it to Workspace.RacChampPoster.ChampPosterPaper
-- .ChampPosterGui.ChampPosterImage with Content.fromObject. On failure it logs RACCHAMP|CLIENT|FAILED and the paper
-- stays plain black.
local AssetService = game:GetService("AssetService")

local function log(fmt, ...)
	print("RACCHAMP|" .. string.format(fmt, ...))
end

task.spawn(function()
	local t0 = os.clock()
	local ok, err = pcall(function()
		local pm = workspace:WaitForChild("RacChampPoster", 180)
		if not pm then error("RacChampPoster not found") end
		local paper = pm:WaitForChild("ChampPosterPaper", 30)
		local gui = paper and paper:WaitForChild("ChampPosterGui", 30)
		local img = gui and gui:WaitForChild("ChampPosterImage", 30)
		if not img then error("ChampPosterImage not found") end
		local mod = script.Parent:WaitForChild("ChampPosterPixels", 30)
		if not mod then error("ChampPosterPixels module not found") end
		local px = require(mod)
		local w, h, data = px.Width, px.Height, px.Data

		-- base64 decode
		local lut = table.create(256, -1)
		local chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
		for i = 1, #chars do
			lut[string.byte(chars, i)] = i - 1
		end
		local n = #data
		local rgb = buffer.create(math.floor(n / 4) * 3 + 3)
		local o = 0
		local i = 1
		while i <= n do
			local a = lut[string.byte(data, i)]
			local b = lut[string.byte(data, i + 1)]
			local c = lut[string.byte(data, i + 2)]
			local d = lut[string.byte(data, i + 3)]
			if not a or not b or a < 0 or b < 0 then break end
			buffer.writeu8(rgb, o, bit32.bor(bit32.lshift(a, 2), bit32.rshift(b, 4)))
			o += 1
			if c and c >= 0 then
				buffer.writeu8(rgb, o, bit32.band(bit32.bor(bit32.lshift(b, 4), bit32.rshift(c, 2)), 255))
				o += 1
				if d and d >= 0 then
					buffer.writeu8(rgb, o, bit32.band(bit32.bor(bit32.lshift(c, 6), d), 255))
					o += 1
				end
			end
			i += 4
		end
		if o ~= w * h * 3 then
			error(("decoded %d bytes, expected %d"):format(o, w * h * 3))
		end
		local rgba = buffer.create(w * h * 4)
		for k = 0, w * h - 1 do
			buffer.writeu8(rgba, k * 4, buffer.readu8(rgb, k * 3))
			buffer.writeu8(rgba, k * 4 + 1, buffer.readu8(rgb, k * 3 + 1))
			buffer.writeu8(rgba, k * 4 + 2, buffer.readu8(rgb, k * 3 + 2))
			buffer.writeu8(rgba, k * 4 + 3, 255)
		end
		rgb = nil
		local ei = AssetService:CreateEditableImage({ Size = Vector2.new(w, h) })
		if not ei then error("CreateEditableImage returned nil (memory budget?)") end
		ei:WritePixelsBuffer(Vector2.zero, Vector2.new(w, h), rgba)
		img.ImageContent = Content.fromObject(ei)
		local pos = paper.Position
		log("CLIENT|drawn|%dx%d EditableImage on %s|paper at %.2f,%.2f,%.2f|LightInfluence %s|%.2fs",
			w, h, img:GetFullName(), pos.X, pos.Y, pos.Z, tostring(gui.LightInfluence), os.clock() - t0)
	end)
	if not ok then
		log("CLIENT|FAILED|%s", tostring(err))
	end
end)
