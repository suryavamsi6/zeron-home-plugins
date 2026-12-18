local placement
local reduced = false
local timelineCount = 0
local timelines = {}
function require(name)
	if name == "./zeron" then
		return function(id)
			assert(id == "merge-rehearsal")
			return { place = function(spec) placement = spec end }
		end
	end
	assert(name == "@ds/button")
	return function(props) props.kind = "button"; return props end
end
local function state(value)
	return {
		peek = function() return value end,
		get = function() return value end,
		set = function(_, nextValue) value = nextValue end,
	}
end
local function node(kind)
	return function(props) props.kind = kind; return props end
end
ui = {
	use_state = state, ref = function() return {} end,
	column = node("column"), row = node("row"), div = node("div"), text = node("text"),
	prefers = { reduced_motion = { peek = function() return reduced end } },
}
anime = {
	createTimeline = function(config)
		assert(config.autoplay == false)
		timelineCount += 1
		local t = { callbacks = {}, animations = {}, reverted = false, started = false }
		function t:add(target, props, at) table.insert(self.animations, { target, props, at }) end
		function t:call(fn, at) table.insert(self.callbacks, { fn, at }) end
		function t:play() self.started = true end
		function t:revert() self.reverted = true end
		table.insert(timelines, t)
		return t
	end,
}
local function locate(tree, predicate)
	if predicate(tree) then return tree end
	for _, child in ipairs(tree) do
		if type(child) == "table" then
			local item = locate(child, predicate)
			if item then return item end
		end
	end
	return nil
end
-- REAL_PLUGIN_ENTRY --
assert(placement.at == ".message-assistant >> .md-code.lang-merge-rehearsal")
local card = placement.after()
local unrelated = placement.after()
local function button(target, label)
	return assert(locate(target, function(n) return n.kind == "button" and n[1] == label end)).on_click
end
local function has(target, caption)
	return locate(target, function(n)
		return n.kind == "text" and type(n[1]) == "function" and n[1]() == caption
	end) ~= nil
end
assert(timelineCount == 0)
assert(has(card, "0 of 3 resolved"))
button(card, "Play / replay")()
assert(timelineCount == 1 and timelines[1].started)
local t = timelines[1]
assert(#t.animations == 7 and #t.callbacks == 3)
assert(t.callbacks[1][2] < t.callbacks[2][2] and t.callbacks[2][2] < t.callbacks[3][2])
t.callbacks[1][1]()
assert(has(card, "1 of 3 resolved") and has(card, "Resolved • Keep both changes"))
assert(has(unrelated, "0 of 3 resolved"))
t.callbacks[2][1]()
t.callbacks[3][1]()
assert(has(card, "3 of 3 resolved · simulation complete"))
button(card, "Play / replay")()
assert(t.reverted and timelineCount == 2 and has(card, "0 of 3 resolved"))
button(card, "Reset")()
assert(timelines[2].reverted and has(card, "0 of 3 resolved"))
reduced = true
button(card, "Play / replay")()
assert(timelineCount == 2 and has(card, "3 of 3 resolved · simulation complete"))
print("PASS: placement, idle, distinct instances, stagger, replay, reset, reduced motion")
