"""Run the plugin entry against small Zeron mocks with the Luau CLI."""
import subprocess
import sys
import tempfile
from pathlib import Path

folder = Path(__file__).resolve().parents[1]
tests = Path(__file__).with_name("fixture.luau").read_text(encoding="utf-8")
mocks, checks = tests.split("-- REAL_PLUGIN_ENTRY --", 1)
entry = (folder / "init.luau").read_text(encoding="utf-8")
links = (folder / "pull_request_link.luau").read_text(encoding="utf-8")
review = (folder / "pull_request.luau").read_text(encoding="utf-8")
with tempfile.TemporaryDirectory() as temp:
    script = Path(temp) / "rehearsal.luau"
    script.write_text(mocks + "\nfunction loadLinks()\n" + links + "\nend\nfunction loadReview()\n" + review + "\nend\ndo\n" + entry + "\nend\n" + checks, encoding="utf-8")
    subprocess.run([sys.argv[1], str(script)], check=True)
