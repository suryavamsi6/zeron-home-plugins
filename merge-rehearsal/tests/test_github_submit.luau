local Direct = require("../github_submit")
local repo = "example/test-repo"
local root = "repos/" .. repo
local base, head = "main", "docs/readme-refresh"
local baseSha, headSha = string.rep("a", 40), string.rep("b", 40)
local goodURL = "https://github.com/" .. repo .. "/pull/62"

local function row(h, b, url, number, headRepo, baseRepo)
	return table.concat({url or goodURL, number or "62", "open", headRepo or repo,
		h or head, baseRepo or repo, b or base}, "\t")
end

local function fake(opts)
	opts = opts or {}
	local f = {
		calls = {}, pending = {}, posts = 0, listings = 0, current = true,
		ghHead = headSha, ghDefault = base,
	}
	local function execute(argv, settings, callback)
		assert(argv[1] == "api" and argv[2] == "--hostname=github.com")
		assert(argv[4] == "--header=Accept: application/vnd.github+json")
		assert(string.sub(argv[5], 1, 5) == "--jq=")
		assert(settings.timeout == 12 or settings.timeout == 25)
		assert(settings.stdin == nil and settings.env == nil and settings.cwd == nil)
		assert(argv[3] == "--method=GET" or argv[3] == "--method=POST")
		table.insert(f.calls, argv)
		if opts.delay then table.insert(f.pending, {argv, callback}); return end
		f:complete(argv, callback)
	end
	function f:complete(argv, callback)
		local status, body = 0, ""
		if argv[3] == "--method=POST" then
			self.posts += 1
			assert(argv[6] == root .. "/pulls" and #argv == 9)
			assert(argv[7] == "--raw-field=head=" .. (opts.head or head))
			assert(argv[8] == "--raw-field=base=" .. (opts.base or base))
			assert(argv[9] == "--raw-field=title=" .. (opts.title or ("Merge " .. (opts.head or head))))
			status = opts.postStatus or 0
			body = opts.postReply or row(opts.head, opts.base)
		elseif argv[6] == root then
			body = opts.repoReply or (repo .. "\t" .. self.ghDefault .. "\tfalse\tfalse")
		elseif argv[6] == root .. "/pulls" then
			self.listings += 1
			assert(#argv == 10 and argv[7] == "--raw-field=state=open" and argv[8] == "--raw-field=per_page=2")
			assert(argv[9] == "--raw-field=head=example:" .. (opts.head or head))
			assert(argv[10] == "--raw-field=base=" .. (opts.base or base))
			body = if self.posts > 0 then opts.afterPostList or "none" else opts.list or "none"
		elseif argv[6] == root .. "/branches/" .. (opts.base or base) then
			body = (opts.base or base) .. "\t" .. baseSha
		elseif argv[6] == root .. "/branches/" .. string.gsub(opts.head or head, "/", "%%2F") then
			body = (opts.head or head) .. "\t" .. self.ghHead
		elseif argv[6] == root .. "/compare/" .. baseSha .. "..." .. self.ghHead then
			body = opts.compare or "ahead\t2\t2"
		else error("Unexpected argv endpoint " .. tostring(argv[6])) end
		callback({status=status,stdout=body .. "\r\n",stderr="not exposed"})
	end
	function f:next()
		local p = assert(table.remove(self.pending, 1), "no pending call")
		self:complete(p[1], p[2])
	end
	function f:drain()
		local limit = 12
		while #self.pending > 0 do
			assert(limit > 0)
			limit -= 1
			self:next()
		end
	end
	f.engine = Direct.new(execute, function() return f.current end)
	return f
end

local function prepare(f, choice)
	local value, why
	f.engine:prepare(choice or {repo=repo,head=head}, function(v,e) value,why=v,e end)
	return value,why
end
local function send(f, plan)
	local value, why
	f.engine:submit(plan, function(v,e) value,why=v,e end)
	return value,why
end

local f = fake()
local plan = assert(prepare(f))
assert(plan.base == base and plan.head == head and plan.repo == repo and plan.ahead == 2 and f.posts == 0)
assert(plan.title == "Merge docs/readme-refresh" and not plan.existing)
assert(not pcall(function() plan.base = "malicious" end))
local wrong, wrongReason = send(f, table.clone(plan))
assert(not wrong and wrongReason and f.posts == 0)
local good = assert(send(f, plan))
assert(good.url == goodURL and good.number == 62 and not good.existing and not good.recovered and f.posts == 1)
assert(not send(f, plan) and f.posts == 1)

for _, bad in ipairs({
	{repo="https://github.com/" .. repo, head=head},
	{repo="evil.invalid/example/repos", head=head},
	{repo="ex%2fample/wc", head=head},
	{repo="example/..", head=head},
	{repo=repo,head="--repo=evil/branch"},
	{repo=repo,head="fork:" .. head},
	{repo=repo,head="refs/heads/sneaky"},
	{repo=repo,head="../escape"},
	{repo=repo,head="docs//escape"},
	{repo=repo,head="docs/index.lock"},
	{repo=repo,head="docs/.hidden"},
	{repo=repo,head="main",base="main"},
	{repo=repo,head=head,base="master/../danger"},
	{repo=repo,head=head,title="before\n--after"},
	{repo=repo,head=head,title="before\0after"},
	{repo=repo,head=head,title=string.rep("a",257)},
	{repo=repo,head=string.rep("a",241)},
}) do
	f = fake()
	local declined, why = prepare(f,bad)
	assert(not declined and why and #f.calls == 0)
end

local title = '@body.txt --repo="some/other" ; literal'
f = fake({title=title,base="release"})
plan = assert(prepare(f,{repo=repo,head=head,base="release",title=title}))
assert(plan.base == "release" and plan.title == title)
assert(send(f,plan) and f.posts == 1)

f = fake({repoReply=repo .. "\tmain\ttrue\tfalse"})
assert(not prepare(f) and f.posts == 0)
f = fake({compare="behind\t0\t0"})
assert(not prepare(f) and f.posts == 0)
f = fake({compare="ahead\t1\t2"})
assert(not prepare(f) and f.posts == 0)
f = fake({compare="diverged\t2\t2"})
assert(prepare(f) and f.posts == 0)
f = fake()
plan = assert(prepare(f))
f.ghHead = string.rep("c",40)
assert(not send(f,plan) and f.posts == 0)
f = fake()
plan = assert(prepare(f))
f.ghDefault = "same-head"
assert(not send(f,plan) and f.posts == 0)

f = fake({list=row()})
plan = assert(prepare(f))
assert(plan.existing == goodURL and #f.calls == 2)
assert(send(f,plan).existing and f.posts == 0)
f = fake({list="ambiguous"})
assert(not prepare(f) and #f.calls == 2 and f.posts == 0)
f = fake({list=row(head,base,"https://else.invalid/"..repo.."/pull/62")})
assert(not prepare(f) and f.posts == 0)

f = fake({delay=true})
local currentPlan, result, errorMessage
f.engine:prepare({repo=repo,head=head},function(value) currentPlan=value end)
assert(f.posts == 0 and not currentPlan and #f.pending == 1)
f:drain()
assert(currentPlan)
f.engine:submit(currentPlan,function(value,error) result,errorMessage=value,error end)
local other = fake()
local otherPlan = assert(prepare(other))
local blocked, message = send(other, otherPlan)
assert(not blocked and message and other.posts == 0)
f.current = false
f:next()
assert(f.posts == 0 and not result and not errorMessage and #f.pending == 0)
assert(send(other,otherPlan) and other.posts == 1)

f = fake({delay=true})
currentPlan = nil
f.engine:prepare({repo=repo,head=head},function(value) currentPlan=value end)
f.engine:cancel()
f:next()
assert(not currentPlan and #f.calls == 1 and #f.pending == 0)

f = fake({postStatus=-1, afterPostList=row()})
plan = assert(prepare(f))
local recovered = assert(send(f,plan))
assert(recovered.url == goodURL and recovered.recovered and f.posts == 1 and f.listings == 3)

for _, case in ipairs({
	{ head="docs/invalid-host", postReply=row("docs/invalid-host",base,"https://github.com.evil.invalid/"..repo.."/pull/62") },
	{ head="docs/invalid-number", postReply=row("docs/invalid-number",base,nil,"63") },
	{ head="docs/invalid-repo", postReply=row("docs/invalid-repo",base,nil,nil,"different/repo") },
	{ head="docs/invalid-head", postReply=row("other/head") },
	{ head="docs/ambiguous-timeout", postStatus=-1, postReply="" },
}) do
	f = fake(case)
	local target={repo=repo,head=case.head}
	plan = assert(prepare(f,target))
	local unavailable, why = send(f,plan)
	assert(not unavailable and string.find(why,"no retry",1,true) and f.posts == 1 and f.listings == 3)
	local again = assert(prepare(f,target))
	assert(not send(f,again) and f.posts == 1)
end
print("PASS: approved exact fields, input bounds, one-flight and stale scope, only fixed GH host/API argv, no implicit Git, verified existing/result URL, one reconcile and no blind retry")

-- Test the exact stock adapter's command/method and promise failure handoff.
local sent, receive = {}, nil
local response = { status = 0, stdout = "ok" }
local adapter = Direct.stock({
	run = function(name, argv, opts)
		table.insert(sent, {name=name,argv=argv,opts=opts})
		return { after = function(_, good, bad) if response then good(response) else bad() end end }
	end,
})
local fixed = {"api", "--hostname=github.com", "--method=GET", "repos/example/repo"}
local opts = { timeout = 12 }
adapter(fixed, opts, function(value) receive=value end)
assert(#sent==1 and sent[1].name=="gh" and sent[1].argv==fixed and sent[1].opts==opts and receive==response)
response = nil
adapter(fixed, opts, function(value) receive=value end)
assert(#sent==2 and receive==nil)
print("PASS: stock GH adapter uses only the named command and reports promise rejection")
