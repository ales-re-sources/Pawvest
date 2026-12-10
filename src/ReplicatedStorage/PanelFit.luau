-- PanelFit: fits legacy garden panels to short screens, i.e. a phone held in landscape (about 375-430 px
-- high), where the panels designed for a desktop window ran off the bottom. On a short screen a panel is scaled down a
-- little (UIScale, never below MIN_SCALE) and the rest is solved by the panel itself: it scrolls or compacts what does not
-- fit. Tall screens get scale 1, so nothing changes there.
--   Scale()            UIScale value for a panel
--   ViewportHeight()   the settled viewport height (yields once per session)

local PanelFit = {}

local MIN_SCALE = 0.7

-- the camera's viewport is a placeholder (1 x 1 or a half-sized window) for the first frames of a session: wait until
-- it has held one real value for a moment, then keep that (the panels are laid out once)
local settledHeight = nil
local function viewportHeight(): number
	if settledHeight then
		return settledHeight
	end
	local camera = workspace.CurrentCamera
	local deadline = os.clock() + 3
	local last, since = 0, os.clock()
	while os.clock() < deadline do
		local y = camera.ViewportSize.Y
		if y ~= last then
			last, since = y, os.clock()
		end
		if y > 100 and os.clock() - since >= 0.4 then
			break
		end
		task.wait()
	end
	settledHeight = if last > 100 then last else 600
	return settledHeight
end

PanelFit.ViewportHeight = viewportHeight -- yields until the viewport has settled (once per session)

function PanelFit.Scale(): number
	return math.clamp(viewportHeight() / 600, MIN_SCALE, 1)
end

return PanelFit
