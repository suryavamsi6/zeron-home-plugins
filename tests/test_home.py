"""Run the home plugins' production Luau helpers with isolated Zeron fixtures."""

import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PRELUDE = r'''
local roots = { [[C:\Work\app]], "/home/test/project" }
local sdk = {
    place = function() end,
    serve = function() end,
    folders = function() return {await = function() return roots end} end,
    projects = function() return {} end,
    sessions = function() return {
        a = {updated = 1700000000000, status = "awaitingInput"},
        b = {updated = 1700000001, status = "waiting"},
        c = {updated = 1800000000, archived = true},
    } end,
}
local function require(path)
    if path == "./zeron" then return function() return sdk end end
    return {}
end
'''
CASES = {
    'commit-graph/service.luau': r'''
assert(check_cwd([[c:\Work\app\src]]) == "C:/Work/app/src")
assert(check_cwd("/home/test/project/") == "/home/test/project")
for _, path in {"C:relative", "C:/Work/app2", [[C:\Work\app\..\other]],
    "/home/test/project/../private", "/home/test/projects", "//server/share"} do
    assert(not pcall(check_cwd, path), path)
end
roots = {}
assert(not pcall(check_cwd, "C:/Work/app"))
''',
    'home-greeting/init.luau': r'''
assert(first_name({name = "  Ada Lovelace "}) == "Ada")
assert(first_name({name = " ", username = "user"}) == "user")
assert(first_name({}) == nil)
assert(greet(4) == "Working late" and greet(5) == "Good morning")
''',
    'home-activity/init.luau': r'''
local rows = chat_rows()
assert(#rows == 2 and rows[1].id == "b" and rows[2].attention)
local repo = {name = "test/repo"}
local push = event_row({repo = repo, type = "PushEvent", payload = {ref = "refs/heads/topic/a", head = "abc123"}})
assert(push.title == "Pushed to topic/a" and push.url == "https://github.com/test/repo/commit/abc123")
local pr = event_row({repo = repo, type = "PullRequestEvent", payload = {number = 42, action = "opened"}})
assert(pr.title == "Opened pull request #42" and pr.url == "https://github.com/test/repo/pull/42")
assert(not event_row({repo = {name = "bad url"}}))
''',
}

with tempfile.TemporaryDirectory() as directory:
    for filename, checks in CASES.items():
        script = Path(directory) / 'case.luau'
        source = (ROOT / filename).read_text(encoding='utf-8')
        script.write_text(PRELUDE + source + '\n' + checks, encoding='utf-8')
        subprocess.run([sys.argv[1] if len(sys.argv) > 1 else 'luau', str(script)], check=True)
        print('PASS', filename)
