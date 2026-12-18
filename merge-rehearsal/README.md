# Merge Rehearsal

An opt-in, animated sample pull request inside a Zeron chat. **Play / replay** opens the sample PR, inserts one merge-main commit into the vertical history and resolves its three conflicts in place. Once the sample checks are green, **Simulate merge** makes the PR **Merged**. **Reset** returns to the original list. Hover a conflict row for its file and resolution details.

New phrases briefly cycle through characters and settle into their final wording. The decoration never changes what assistive technology reads, and does not replay when switching themes. The card uses the current Zeron surface, status and typography tokens, including the palette's merged accent and monospace font. With Zeron's or the operating system's reduced-motion preference enabled, playback and the simulated merge jump directly to their final states.

## Preview locally

This folder is **unsigned development source**. It is not an entry in the repository's one-click install list. Create a local plugin in Zeron (or use the documented `create_plugin` MCP tool) with ID `merge-rehearsal`, name **Merge Rehearsal**, and permissions `ui.add`, `files.read`, and `links.open`. Copy both `init.luau` and `pull_request.luau` into that local plugin, keeping the SDK Zeron generated and its own manifest/signing metadata. Review the plugin in Settings → Plugins.

In a Zeron chat, ask the assistant to return the following fenced block verbatim:

~~~~markdown
```merge-rehearsal
sample
```
~~~~

The card is placed after this assistant code block. Existing messages, unrelated fenced blocks and user messages are untouched; there is no autoplay. It does not parse the block's data, run Git or GitHub operations, access the shell, read your repository or request network permission. The simulated **Merge** action and sample checks are separate from the real GitHub review link.

## Create PR (review on GitHub)

In the current chat's **Git Changes** panel, **Create PR** appears only when stock Zeron reports a GitHub-backed feature branch with known commits ahead of a different base on the same remote. The local branch must match its tracking branch (no unpushed or unseen remote commits in Zeron's latest local tracking snapshot). Detached, missing, mismatched or ambiguous branch information hides the control. The plugin does not fetch, so GitHub is authoritative if its state has changed since the last local refresh.

Click the button to inspect the exact repository, base and comparison branch, then choose **Open GitHub compare**. Review and submit in GitHub yourself. This plugin never commits, pushes, submits a pull request, or merges. Uncommitted edits are not included in the comparison.

Zeron requires `files.read` to place an item in its built-in Git branch slot. This plugin uses only the host's branch context, never file contents. `links.open` allows the reviewed HTTPS URL on `github.com`; no terminal or network permission is requested. Review the permission upgrade in Settings → Plugins before enabling it.

## Development

From the repository root, run `python3 merge-rehearsal/tests/test_rehearsal.py /path/to/luau`. The test evaluates the real plugin entry with local Zeron/UI mocks: marker scope, the branch and check sequence, deterministic reveal, stable accessible wording, token-based palette repaint, replay/reset, independent cards, cleanup, both reduced-motion paths, and the built-in branch placement with benign ready, unpushed, unknown, malicious-URL and stale checkout fixtures. To check native rendering separately, run `plugin_status { id = "merge-rehearsal", snapshot = true }` through Zeron MCP, look for one match when the marker is present, and play/replay/reset in the window. Check light, dark and a custom theme; change the theme while playing and enable Reduce motion during a second playback.
