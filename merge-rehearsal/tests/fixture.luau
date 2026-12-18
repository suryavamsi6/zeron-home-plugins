local placement, pickPlacement, reviewPlacement
local activeSession, activePage, activeRoute, activeMessage
local messages = {}
local opened = {}
local appReduced, systemReduced = false, false
local timelines, effects, disposes = {}, {}, {}
function require(name)
	if name == "./zeron" then
		return function(id)
			assert(id == "merge-rehearsal")
			return {
				place = function(spec)
					if spec.at == "#chat-composer" then assert(not reviewPlacement); reviewPlacement = spec
					elseif spec.at == "#transcript >> .message-assistant >> .message-actions" then assert(not pickPlacement); pickPlacement = spec
					else assert(not placement); placement = spec end
				end,
				live = function(key)
					assert(key == "session" or key == "message")
					local sessionAtMount = activeSession
					local messageAtMount = activeMessage
					return if key == "message" then function() return messages[messageAtMount] end
						else function() return sessionAtMount end
				end,
				context_of = function(key, id) assert(key == "message"); return messages[id] end,
				open_url = function(url) table.insert(opened, url) end,
			}
		end
	elseif name == "./pull_request" then
		return loadReview()
	elseif name == "./pull_request_link" then
		return loadLinks()
	elseif name == "@ds/motion" then
		local function reduced() return appReduced or systemReduced end
		return { reduced = reduced, reduced_now = reduced }
	end
	assert(name == "@ds/button", name)
	return function(props) props.kind = "button"; return props end
end
local function state(value)
	return {
		get = function() return value end,
		peek = function() return value end,
		set = function(_, nextValue) value = nextValue end,
	}
end
local function node(kind)
	return function(props) props.kind = kind; return props end
end
ui = {
	use_state = state, ref = function() return {} end,
	state = function(key, value) assert(key == "merge-rehearsal.pr-selection"); return state(value) end,
	computed = function(fn) return { get = fn } end,
	shared = function(key)
		assert(key == "zeron.page_session" or key == "zeron.route")
		return { get = function() return if key == "zeron.route" then activeRoute else activePage end }
	end,
	column = node("column"), row = node("row"), div = node("div"), text = node("text"),
	show = function(test, child) return { kind = "conditional", test = test, child } end,
	effect = function(fn) table.insert(effects, fn); fn() end,
	on_cleanup = function(fn) table.insert(disposes, fn) end,
}
anime = {
	createTimeline = function(config)
		assert(config.autoplay == false)
		local t = { callbacks = {}, animations = {}, reverted = false, started = false }
		function t:add(target, props, at) table.insert(self.animations, { target, props, at }) end
		function t:call(fn, at) table.insert(self.callbacks, { fn = fn, at = at, order = #self.callbacks + 1 }) end
		function t:play()
			self.started = true
			table.sort(self.callbacks, function(a, b) return a.at < b.at or (a.at == b.at and a.order < b.order) end)
		end
		function t:revert() self.reverted = true end
		table.insert(timelines, t)
		return t
	end,
}
local function visit(tree, fn, showAll)
	if tree.kind == "conditional" and not showAll and not tree.test() then return end
	fn(tree)
	for _, child in ipairs(tree) do
		if type(child) == "table" then visit(child, fn, showAll) end
	end
end
local function find(tree, predicate)
	local found
	visit(tree, function(n) if not found and predicate(n) then found = n end end)
	return found
end
local function countText(tree, label)
	local count = 0
	visit(tree, function(n)
		if n.kind == "text" and (if type(n[1]) == "function" then n[1]() else n[1]) == label then count += 1 end
	end)
	return count
end
local function has(tree, label) return countText(tree, label) > 0 end
local function button(tree, label)
	return assert(find(tree, function(n) return n.kind == "button" and n[1] == label end), label).on_click
end
local function untilAt(timeline, time)
	for _, event in ipairs(timeline.callbacks) do
		if event.at <= time and not event.fired then event.fired = true; event.fn() end
	end
end
local function glyphs(tree, label)
	local stable = assert(find(tree, function(n) return n.role == "status" and n.label == label end), label)
	assert(stable[1].aria_hidden == true, "accessible wording is on the stable status wrapper")
	local decorative = find(stable, function(n) return n.kind == "text" and type(n[1]) == "function" end)
	if decorative then
		assert(decorative.aria_hidden == true and decorative.pointer_events == "none")
		return decorative[1]()
	end
	assert(stable[1].opacity() == 1)
	return stable[1][1]
end
local function assertScramble(before, after)
	assert(before ~= after and #before == #after)
	for i = 1, #after do
		local character = string.sub(after, i, i)
		if not string.match(character, "[A-Za-z]") then
			assert(string.sub(before, i, i) == character, "punctuation and spaces retain their slots")
		end
	end
end
-- REAL_PLUGIN_ENTRY --
assert(placement.at == ".message-assistant >> .md-code.lang-merge-rehearsal")
local card, unrelated = placement.after(), placement.after()
local pending = "Conflict · resolution pending"
assert(#timelines == 0 and has(card, "Sample PR") and countText(card, pending) == 3)
assert(not has(card, "Merge main into feature/branch-graph"))

local function themePaint(name)
	local used = {}
	visit(card, function(n)
		for _, key in ipairs({ "bg", "color", "border_color", "font" }) do
			local value = n[key]
			if type(value) == "function" then value = value() end
			if value ~= nil then
				assert(type(value) == "string" and string.sub(value, 1, 1) == "$", "hard-coded theme property " .. key)
				used[value] = name .. ":" .. value
			end
		end
	end, true)
	return used
end

button(card, "Play / replay")()
local first = timelines[1]
assert(first.started and #first.animations == 6 and has(card, "Preparing"))
untilAt(first, 380)
assert(has(card, "Open") and has(card, "3 conflicts"))
local label = "Pull request opened"
local seed1 = glyphs(card, label)
assertScramble(seed1, label)
untilAt(first, 452)
local seed2 = glyphs(card, label)
assertScramble(seed2, label)
assert(seed1 ~= seed2)
assert(themePaint("light")["$surface.raised"] == "light:$surface.raised")
assert(themePaint("dark")["$zeron.pr.merged"] == "dark:$zeron.pr.merged")
assert(themePaint("custom")["$font.mono"] == "custom:$font.mono")
assert(#timelines == 1 and glyphs(card, label) == seed2, "repaint must not restart or advance motion")
untilAt(first, 668)
assert(glyphs(card, label) == label)
untilAt(first, 1310)
assert(countText(card, "Merge main into feature/branch-graph") == 1 and has(card, "3 conflicts"))
untilAt(first, 1730)
assert(has(card, "2 conflicts") and has(card, "Resolving · 1 of 3 resolved"))
assertScramble(glyphs(card, "Keep both changes"), "Keep both changes")
untilAt(first, 2305)
assert(has(card, "1 conflict") and has(card, "Resolving · 2 of 3 resolved"))
assert(glyphs(card, "Keep both changes") == "Keep both changes", "older text must not decode again")
untilAt(first, 2880)
assert(has(card, "0 conflicts") and countText(card, pending) == 0)
untilAt(first, 3620)
assert(has(card, "Ready to merge (simulation only)") and has(card, "Tests · 42 passed"))
assert(has(card, "Lint passed") and has(card, "Types passed") and has(card, "Preview ready"))
assert(has(unrelated, "Sample PR") and countText(unrelated, pending) == 3)

button(card, "Simulate merge")()
local second = timelines[2]
assert(first.reverted and has(card, "Simulating the merge"))
untilAt(second, 320)
local merged = "Merged into main (simulation only)"
assertScramble(glyphs(card, merged), merged)
untilAt(second, 650)
assert(glyphs(card, merged) == merged)

button(card, "Play / replay")()
local third = timelines[3]
assert(second.reverted)
untilAt(third, 380)
assert(glyphs(card, label) == seed1, "replay must be deterministic")
button(card, "Reset")()
untilAt(third, 9999)
assert(third.reverted and has(card, "Sample PR") and countText(card, pending) == 3)

appReduced = true
button(card, "Play / replay")()
assert(#timelines == 3 and has(card, "Ready to merge (simulation only)"))
assert(glyphs(card, "Keep both changes") == "Keep both changes")
button(card, "Simulate merge")()
assert(#timelines == 3 and glyphs(card, merged) == merged)
appReduced = false
button(card, "Play / replay")()
local fourth = timelines[4]
untilAt(fourth, 380)
systemReduced = true
effects[2]()
untilAt(fourth, 9999)
assert(fourth.reverted and has(card, "Ready to merge (simulation only)") and #timelines == 4)
systemReduced = false
effects[2]()
assert(#timelines == 4, "restoring animation must not replay existing text")

button(card, "Play / replay")()
local fifth = timelines[5]
disposes[1]()
untilAt(fifth, 9999)
assert(fifth.reverted and has(card, "Preparing"), "unmounted callbacks must be inert")
assert(has(unrelated, "Sample PR"))
print("PASS: exact marker, independent cards, vertical history, deterministic and accessible decode, semantic theme repaint, app/OS reduced motion, replay, reset and cleanup")

local Links = loadLinks()
local create = "https://github.com/suryavamsi6/wcleaner/pull/new/docs/readme-refresh"
local compare = "https://github.com/example/main_repo/compare/main...changes/new%2Bapi?expand=1"
local allowed = {
	{ create, "suryavamsi6/wcleaner", nil, "docs/readme-refresh" },
	{ compare, "example/main_repo", "main", "changes/new+api" },
	{ "https://github.com/owner/repo/pull/new/topic%2Fbranch", "owner/repo", nil, "topic/branch" },
	{ "https://github.com/owner/repo/compare/develop...upstream/v2", "owner/repo", "develop", "upstream/v2" },
}
for _, fixture in ipairs(allowed) do
	local result = assert(Links.parse(fixture[1]))
	assert(result.url == fixture[1] and result.repo == fixture[2] and result.base == fixture[3] and result.head == fixture[4])
end
for _, reject in ipairs({
	"http://github.com/owner/repo/pull/new/main",
	"https://github.com.evil.invalid/owner/repo/pull/new/topic",
	"https://github.com@evil.invalid/owner/repo/pull/new/topic",
	"https://evil.invalid/?https://github.com/owner/repo/pull/new/topic",
	"https://github.com:443/owner/repo/pull/new/topic",
	"https://github.com/owner/repo/pull/42",
	"https://github.com/owner/repo/issues/new",
	"https://github.com/owner/repo/pull/new/topic?open=redirect",
	"https://github.com/owner/repo/pull/new/topic?expand=1",
	"https://github.com/owner/repo/pull/new/topic#field",
	"https://github.com/owner/repo/pull/new/%2e%2e%2ffoo",
	"https://github.com/owner/repo/pull/new/%252fother",
	"https://github.com/owner/repo/pull/new/%2Fexample",
	"https://github.com/owner/repo/pull/new/team//topic",
	"https://github.com/owner/repo/pull/new/team/../../topic",
	"https://github.com/owner/repo/pull/new/feature%0aevil",
	"https://github.com/owner/repo/pull/new/feature\\evil",
	"https://github.com/owner/repo/pull/new/feature/.profile",
	"https://github.com/owner/repo/pull/new/feature/A.lock",
	"https://github.com/owner/../pull/new/topic",
	"https://github.com/owner/repo/compare/main...main",
	"https://github.com/owner/repo/compare/main....topic",
	"https://github.com/owner/repo/compare/main...topic...another",
	"https://github.com/owner/repo/compare/main...other:topic",
	"https://github.com/owner/repo/compare/main...topic?expand=1&redirect=other",
	"https://github.com/owner/repo/compare/main...topic%23issue",
	"https://github.com/owner/repo/compare/main...topic\nnext",
	"https://github.com/owner/repo/pull/new/" .. string.rep("x", 241),
}) do
	assert(not Links.parse(reject), reject)
end
assert(Links.find(create).url == create)
assert(Links.find("Open the [pull request](" .. create .. ") here.").url == create)
assert(Links.find("Open <" .. create .. ">").url == create)
assert(Links.find("PR URL: " .. create .. "\n" .. create).url == create)
assert(Links.find("Use the steps below.\n\n- [Review it](" .. compare .. ")").url == compare)
assert(Links.find("> Prior unrelated quote\n\n" .. create).url == create)
for _, rejected in ipairs({
	create .. "\n" .. compare, "> " .. create, "> Earlier reply\n" .. create, " - > [Review](" .. create .. ")",
	"Previously:\n  > [Review](" .. create .. ")", "`" .. create .. "`",
	"```markdown\n[Review](" .. create .. ")\n```",
	"~~~text\n[Review](" .. create .. ")\n~~~",
	"    " .. create, "![](" .. create .. ")", "![image](" .. create .. ")",
	"[" .. create .. "](https://not-github.invalid)", "[" .. create .. "]",
	"<!--\n[Hidden](" .. create .. ")\n-->", "<details>\n[Hidden](" .. create .. ")\n</details>",
	"\\[Escaped](" .. create .. ")", "[Almost](" .. create .. "#bad)", string.rep("x", 65536) .. create,
}) do assert(not Links.find(rejected), rejected) end
print("PASS: exact permitted GitHub create/compare links, branch labels, quoted/code/image/HTML and ambiguous false positives")

local function action(tree, label)
	return find(tree, function(n) return n.kind == "button" and n[1] == label end)
end
local function openFrom(tree)
	return action(tree, "Open on GitHub")
end
local function at(session, id, project)
	activePage, activeRoute = session, { name = "session", session = session, project = project }
	activeSession, activeMessage = { id = session }, id
end

assert(pickPlacement.at == "#transcript >> .message-assistant >> .message-actions")
assert(reviewPlacement.at == "#chat-composer")
messages["reply-a"] = { id = "reply-a", role = "assistant", text = "[Open the pull request](" .. create .. ")" }
messages["reply-b"] = { id = "reply-b", role = "assistant", text = compare }
messages["user-a"] = { id = "user-a", role = "user", text = create }
at("chat-a", "reply-a", "project-a")
local composer = reviewPlacement.before()
assert(not openFrom(composer) and #opened == 0)
local pick = pickPlacement.after()
assert(action(pick, "Create PR") and not openFrom(composer) and #opened == 0, "not automatic browser or composer action")
activeMessage = "user-a"
assert(not action(pickPlacement.after(), "Create PR"), "user message cannot offer a link")
activeMessage = "unpublished-lane-reply"
assert(not action(pickPlacement.after(), "Create PR"), "unpublished pane fails closed")
activeSession, activeMessage = { id = "chat-b" }, "reply-b"
assert(not action(pickPlacement.after(), "Create PR"), "other session fails closed")
button(pick, "Create PR")()
assert(openFrom(composer) and #opened == 0)
assert(has(composer, "Repository: suryavamsi6/wcleaner") and has(composer, "Branch: docs/readme-refresh"))
assert(has(composer, create) and not has(composer, "Base: main"))
local confirm = button(composer, "Open on GitHub")
button(composer, "Dismiss")()
confirm()
assert(#opened == 0 and not openFrom(composer))

button(pick, "Create PR")()
confirm()
confirm()
assert(#opened == 1 and opened[1] == create and not openFrom(composer), "only exact displayed URL opens, once")

button(pick, "Create PR")()
messages["reply-a"].text = compare
confirm()
assert(#opened == 1 and not openFrom(composer), "a changed source reply cannot open either URL with an old approval")
for _, effect in ipairs(effects) do effect() end
messages["reply-a"].text = create
assert(not openFrom(composer), "stale review cannot reappear")

button(pick, "Create PR")()
at("chat-b", "reply-b", "project-b")
local anotherComposer = reviewPlacement.before()
confirm()
assert(#opened == 1 and not openFrom(composer) and not openFrom(anotherComposer), "no cross-chat review")
for _, effect in ipairs(effects) do effect() end
local anotherPick = pickPlacement.after()
button(anotherPick, "Create PR")()
assert(openFrom(anotherComposer) and has(anotherComposer, "Base: main") and has(anotherComposer, compare))
assert(not openFrom(composer))
local confirmB = button(anotherComposer, "Open on GitHub")
activeRoute.project = "new-project"
confirmB()
assert(#opened == 1 and not openFrom(anotherComposer), "project route change disarms old review")
for _, effect in ipairs(effects) do effect() end
activeRoute.project = "project-b"
assert(not openFrom(anotherComposer))
button(anotherPick, "Create PR")()
confirmB()
assert(#opened == 2 and opened[2] == compare)

at("chat-a", "reply-a", "project-a")
assert(not openFrom(composer), "returning to a chat does not reuse approval")
local oldPick = pickPlacement.after()
local cleanup = disposes[#disposes]
local selectOld = button(oldPick, "Create PR")
cleanup()
selectOld()
assert(not openFrom(composer), "unmounted reply callbacks stay inert")
assert(#timelines == 5, "real handoff does not replay a simulated outcome")
print("PASS: completed reply placement, explicit read-only review above composer, unknown/other session and user rejection, no cross-chat leak, stale/cancelled and unmounted actions inert")
