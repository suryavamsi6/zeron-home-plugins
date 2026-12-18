-- Direct PR submission for an existing GitHub branch. No filesystem or Git.
local M = {}

local REPO = "[A-Za-z0-9_.%-]+"
local PRJQ = '[.html_url, .number, .state, .head.repo.full_name, .head.ref, .base.repo.full_name, .base.ref] | @tsv'
local LISTJQ = 'if length == 0 then "none" elif length == 1 then .[0] | (' .. PRJQ .. ') else "ambiguous" end'
local REPOJQ = '[.full_name, .default_branch, .archived, .disabled] | @tsv'
local REFJQ = '[.name, .commit.sha] | @tsv'
local CMPJQ = '[.status, .ahead_by, .total_commits] | @tsv'
local HOLD = false -- one write or reconciliation per plugin VM, even across UI mounts
local UNKNOWN = {}
local unknownCount = 0

local function repository(value)
	if type(value) ~= "string" or #value > 140 then return nil end
	local owner, repo = string.match(value, "^([A-Za-z0-9][A-Za-z0-9%-]*)/(" .. REPO .. ")$")
	if not owner or #owner > 39 or #repo > 100 or repo == "." or repo == ".." then return nil end
	return value, owner
end

local function branch(value)
	if type(value) ~= "string" or #value == 0 or #value > 240
		or string.find(value, "[^A-Za-z0-9_./%+%@%-]") or string.find(value, "..", 1, true)
		or string.find(value, "//", 1, true) or string.sub(value, 1, 1) == "-"
		or string.sub(value, 1, 1) == "/" or string.sub(value, -1) == "/" or string.sub(value, -1) == "."
		or value == "@" or string.sub(value, 1, 5) == "refs/"
	then return nil end
	for part in string.gmatch(value, "[^/]+") do
		if string.sub(part, 1, 1) == "." or string.sub(part, -5) == ".lock" then return nil end
	end
	return value
end

local function escape(value)
	return (string.gsub(value, "[^A-Za-z0-9%._%-]", function(c)
		return string.format("%%%02X", string.byte(c))
	end))
end

local function title(value, head)
	if value == nil then return "Merge " .. head end
	if type(value) ~= "string" or #value < 1 or #value > 256 or not utf8.len(value)
		or string.find(value, "[%z%c]") or not string.find(value, "%S") then return nil end
	return value
end

local function input(candidate)
	if type(candidate) ~= "table" then return nil end
	local repo, owner = repository(candidate.repo)
	local head = branch(candidate.head)
	local base = if candidate.base == nil then nil else branch(candidate.base)
	local prTitle = head and title(candidate.title, head)
	if not repo or not head or not prTitle or (candidate.base ~= nil and not base) or head == base then return nil end
	return { repo = repo, owner = owner, head = head, base = base, title = prTitle }
end

local function same(a, b)
	return type(a) == "string" and type(b) == "string" and string.lower(a) == string.lower(b)
end

local function fields(value, count)
	if type(value) ~= "string" or #value > 4096 or string.find(value, "[\r\n]") then return nil end
	local parts = string.split(value, "\t")
	if #parts == count then return parts end
	return nil
end

local function positive(s)
	return type(s) == "string" and #s <= 14 and string.match(s, "^[1-9]%d*$") and tonumber(s) or nil
end

local function pull(value, ctx, existing)
	local fieldsOf = fields(value, 7)
	if not fieldsOf then return nil end
	local url, number, status, headRepo, head, baseRepo, base = table.unpack(fieldsOf)
	local repoInUrl, numberInUrl = string.match(url, "^https://github%.com/([^/]+/[^/]+)/pull/([1-9]%d*)$")
	if not repoInUrl or not same(repoInUrl, ctx.repo) or not positive(number) or number ~= numberInUrl
		or status ~= "open" or not same(headRepo, ctx.repo) or not same(baseRepo, ctx.repo)
		or head ~= ctx.head or base ~= ctx.base then return nil end
	return { url = url, number = tonumber(number), existing = existing, recovered = false }
end

local function stateKey(ctx)
	return string.lower(ctx.repo) .. "\t" .. ctx.base .. "\t" .. ctx.head
end

-- Executor interface: run(argv, opts, done) calls done(status record, optional error).
-- Only use the stock adapter below at runtime; the injected executor is for unit tests.
function M.stock(zeron)
	return function(argv, opts, done)
		zeron.run("gh", argv, opts):after(function(result) done(result) end, function() done(nil) end)
	end
end

function M.new(run, isCurrent)
	local generation = 0
	local approved = nil
	local busy = false
	local submitting = false
	local self = {}

	local function now(id)
		if id ~= generation then return false end
		local ok, current = pcall(isCurrent)
		return ok and current == true
	end

	local function call(method, endpoint, projection, extra, done)
		local argv = {
			"api", "--hostname=github.com", "--method=" .. method, "--header=Accept: application/vnd.github+json",
			"--jq=" .. projection, endpoint,
		}
		for _, flag in ipairs(extra or {}) do table.insert(argv, flag) end
		local once = false
		local function receive(result)
			if once then return end
			once = true
			if type(result) ~= "table" or result.status ~= 0 or type(result.stdout) ~= "string" or #result.stdout > 4098
			then done(nil) else done((string.gsub(result.stdout, "\r?\n$", ""))) end
		end
		local launched = pcall(run, argv, { timeout = if method == "POST" then 25 else 12 }, receive)
		if not launched then receive(nil) end
	end

	local function lookup(ctx, done)
		call("GET", "repos/" .. ctx.repo .. "/pulls", LISTJQ, {
			"--raw-field=state=open", "--raw-field=per_page=2",
			"--raw-field=head=" .. ctx.owner .. ":" .. ctx.head, "--raw-field=base=" .. ctx.base,
		}, function(result)
			if result == "none" then done(nil, true); return end
			local found = pull(result, ctx, true)
			done(found, found ~= nil)
		end)
	end

	local function refresh(request, id, done)
		local function ref(ctx, name, cb)
			call("GET", "repos/" .. ctx.repo .. "/branches/" .. escape(name), REFJQ, nil, function(result)
				local e = fields(result, 2)
				cb(if e and e[1] == name and #e[2] == 40 and string.match(e[2], "^%x+$") then e[2] else nil)
			end)
		end
		call("GET", "repos/" .. request.repo, REPOJQ, nil, function(result)
			if not now(id) then done(nil, "This review is no longer active."); return end
			local repoInfo = fields(result, 4)
			if not repoInfo or not same(repoInfo[1], request.repo) or repoInfo[3] ~= "false" or repoInfo[4] ~= "false" then
				done(nil, "GitHub did not confirm access to an active repository. Check that gh is signed in on this device.")
				return
			end
			local canonical, owner = repository(repoInfo[1])
			local default = branch(repoInfo[2])
			local base = request.base or default
			if not canonical or not base or base == request.head then done(nil, "The head and base must be distinct verified branches."); return end
			local ctx = { repo = canonical, owner = owner, head = request.head, base = base, title = request.title }
			lookup(ctx, function(existing, clear)
				if not now(id) then done(nil, "This review is no longer active."); return end
				if not clear then done(nil, "GitHub did not confirm whether a pull request already exists."); return end
				if existing then ctx.existing = existing; done(ctx); return end
				ref(ctx, base, function(baseSha)
					if not now(id) then done(nil, "This review is no longer active."); return end
					if not baseSha then done(nil, "GitHub could not verify the base branch."); return end
					ref(ctx, ctx.head, function(headSha)
						if not now(id) then done(nil, "This review is no longer active."); return end
						if not headSha then done(nil, "GitHub could not verify the already-pushed head branch."); return end
						if headSha == baseSha then done(nil, "There are no commits to propose between these branches."); return end
						call("GET", "repos/" .. ctx.repo .. "/compare/" .. baseSha .. "..." .. headSha,
							CMPJQ, { "--raw-field=per_page=1" }, function(result)
								if not now(id) then done(nil, "This review is no longer active."); return end
								local p = fields(result, 3)
								local ahead, total = p and positive(p[2]), p and positive(p[3])
								if not p or (p[1] ~= "ahead" and p[1] ~= "diverged") or not ahead or ahead ~= total then
									done(nil, "GitHub did not confirm commits ahead of this base."); return
								end
								ctx.baseSha, ctx.headSha, ctx.ahead = baseSha, headSha, ahead
								done(ctx)
							end)
					end)
				end)
			end)
		end)
	end

	function self:cancel()
		generation += 1
		approved = nil
		if not submitting then busy = false end
	end

	function self:prepare(candidate, done)
		if busy then done(nil, "A GitHub operation is already in progress."); return end
		local request = input(candidate)
		if not request then done(nil, "Invalid or unsupported GitHub repository, branches, or title."); return end
		generation += 1
		local id = generation
		approved = nil
		if not now(id) then done(nil, "This review is no longer active."); return end
		busy = true
		refresh(request, id, function(ctx, why)
			if id ~= generation then return end
			busy = false
			if not now(id) then return end
			if not ctx then done(nil, why); return end
			local review = table.freeze({
				repo = ctx.repo, head = ctx.head, base = ctx.base, title = ctx.title, ahead = ctx.ahead,
				existing = if ctx.existing then ctx.existing.url else nil,
			})
			approved = { review = review, request = request, ctx = ctx }
			done(review)
		end)
	end

	function self:submit(review, done)
		local id = generation
		if busy or HOLD then done(nil, "A GitHub operation is already in progress."); return end
		if not approved or review ~= approved.review or not now(id) then done(nil, "Review this pull request again before submitting."); return end
		local verified = approved
		approved = nil -- *before* any async operation: no double click reuse
		HOLD, busy, submitting = true, true, true
		local function finish(result, why)
			HOLD, busy, submitting = false, false, false
			if now(id) then done(result, why) end
		end
		refresh(verified.request, id, function(ctx, why)
			if not now(id) then finish(nil, "This review is no longer active."); return end
			if not ctx then finish(nil, why); return end
			local original = verified.ctx
			if not same(ctx.repo, original.repo) or ctx.base ~= original.base or ctx.head ~= original.head or ctx.title ~= original.title then
				finish(nil, "The destination changed on GitHub. Review it again."); return
			end
			if ctx.existing then
				if original.existing and original.existing.url ~= ctx.existing.url then
					finish(nil, "The existing pull request changed. Review the new destination first."); return
				end
				finish(ctx.existing); return
			end
			if original.existing or ctx.baseSha ~= original.baseSha or ctx.headSha ~= original.headSha or ctx.ahead ~= original.ahead then
				finish(nil, "The branches changed on GitHub. Review the new comparison first."); return
			end
			local key = stateKey(ctx)
			if UNKNOWN[key] or unknownCount >= 128 then
				finish(nil, "A prior submission is unconfirmed. Check GitHub directly before submitting again."); return
			end
			call("POST", "repos/" .. ctx.repo .. "/pulls", PRJQ, {
				"--raw-field=head=" .. ctx.head, "--raw-field=base=" .. ctx.base, "--raw-field=title=" .. ctx.title,
			}, function(result)
				local created = pull(result, ctx, false)
				if created then finish(created); return end
				-- POST outcome unknown: one read-only reconcile, never repeat POST.
				lookup(ctx, function(found)
					if found then found.recovered = true; finish(found); return end
					if not UNKNOWN[key] then UNKNOWN[key] = true; unknownCount += 1 end
					finish(nil, "GitHub did not confirm submission. Check GitHub directly; no retry was sent.")
				end)
			end)
		end)
	end

	return self
end

return M
