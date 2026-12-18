local zeron = require("./zeron")("merge-rehearsal")
local Button = require("@ds/button")

local files = {
	{ name = "src/components/BranchGraph.tsx", result = "Keep both changes" },
	{ name = "src/styles/tokens.css", result = "Keep incoming tokens" },
	{ name = "tests/branch-graph.test.ts", result = "Keep updated assertions" },
}

local function caption(value, color)
	return ui.text { value, color = color or "$text.secondary", text_size = "$font.size.xs" }
end

local function card()
	local stage = ui.use_state(0)
	local active = nil
	local line = ui.ref()
	local dots = { ui.ref(), ui.ref(), ui.ref() }
	local rows = { ui.ref(), ui.ref(), ui.ref() }

	local function stop()
		if active then active:revert() end
		active = nil
	end

	local function play()
		stop()
		stage:set(0)
		if ui.prefers and ui.prefers.reduced_motion:peek() then
			stage:set(3)
			return
		end
		local timeline = anime.createTimeline({ autoplay = false })
		timeline:add(line, { scaleX = { 0.15, 1 }, opacity = { 0.2, 1 }, duration = 370, ease = "out(3)" }, 0)
		for i, target in ipairs(dots) do
			timeline:add(target, { scale = { 0.5, 1 }, opacity = { 0.25, 1 }, duration = 245, ease = "out(3)" }, 105 + i * 85)
		end
		for i, target in ipairs(rows) do
			local ordinal = i
			local offset = 435 + (i - 1) * 205
			timeline:call(function() stage:set(ordinal) end, offset)
			timeline:add(target, { x = { 8, 0 }, opacity = { 0.52, 1 }, duration = 280, ease = "out(3)" }, offset)
		end
		active = timeline
		timeline:play()
	end

	local function reset()
		stop()
		stage:set(0)
	end

	local list = { gap = "$space.2", w_full = true }
	for i, file in ipairs(files) do
		local ordinal = i
		table.insert(list, ui.column {
			ref = rows[i], w_full = true, gap = "$space.1", p = "$space.2",
			bg = "$surface.raised", rounded = "$radius.sm",
			ui.text { file.name, color = "$text.primary", text_size = "$font.size.sm" },
			caption(function()
				return if stage:get() >= ordinal then "Resolved • " .. file.result else "Conflict • resolution pending"
			end),
		})
	end

	local function dot(ref, active)
		return ui.div { ref = ref, w = 9, h = 9, rounded = 5, bg = active and "$accent" or "$text.secondary" }
	end

	return ui.column {
		w_full = true, gap = "$space.3", p = "$space.4",
		bg = "$surface.raised", border = 1, border_color = "$border", rounded = "$radius.lg",
		caption("MERGE REHEARSAL  /  SAMPLE DATA", "$accent"),
		ui.text { "A clean merge, one file at a time", color = "$text.primary", text_size = "$font.size.lg" },
		caption("feature/branch-graph into main · no repository changes"),
		ui.row {
			gap = "$space.3",
			ui.column {
				w = 94, gap = "$space.2",
				caption("main"),
				caption("feature branch"),
			},
			ui.div {
				w = 130, h = 39, relative = true,
				ui.div { absolute = true, left = 7, top = 8, w = 115, h = 2, bg = "$border" },
				ui.div { absolute = true, left = 35, top = 9, w = 2, h = 19, bg = "$accent" },
				ui.div { ref = line, absolute = true, left = 35, top = 27, w = 87, h = 2, bg = "$accent" },
				ui.div { absolute = true, left = 3, top = 4, dot(nil, false) },
				ui.div { absolute = true, left = 31, top = 4, dot(dots[1], true) },
				ui.div { absolute = true, left = 69, top = 23, dot(dots[2], true) },
				ui.div { absolute = true, left = 117, top = 23, dot(dots[3], true) },
			},
		},
		caption(function()
			local count = stage:get()
			return if count == 3 then "3 of 3 resolved · simulation complete" else string.format("%d of 3 resolved", count)
		end),
		ui.column(list),
		ui.row {
			gap = "$space.2",
			Button { "Play / replay", on_click = play },
			Button { "Reset", tone = "secondary", on_click = reset },
		},
	}
end

zeron.place {
	at = ".message-assistant >> .md-code.lang-merge-rehearsal",
	after = card,
}
