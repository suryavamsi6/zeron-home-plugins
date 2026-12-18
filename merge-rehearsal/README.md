# Merge Rehearsal

An opt-in, animated sample pull request inside a Zeron chat. **Play / replay** opens the sample PR, inserts one merge-main commit into the vertical history and resolves its three conflicts in place. Once the sample checks are green, **Simulate merge** makes the PR **Merged**. **Reset** returns to the original list. Hover a conflict row for its file and resolution details.

New phrases briefly cycle through characters and settle into their final wording. The decoration never changes what assistive technology reads, and does not replay when switching themes. The card uses the current Zeron surface, status and typography tokens, including the palette's merged accent and monospace font. With Zeron's or the operating system's reduced-motion preference enabled, playback and the simulated merge jump directly to their final states.

## Preview locally

This folder is **unsigned development source**. It is not an entry in the repository's one-click install list. Create a local plugin in Zeron (or use the documented `create_plugin` MCP tool) with ID `merge-rehearsal`, name **Merge Rehearsal**, and permissions `ui.add`, `messages.read`, `links.open`, and `commands` with only `gh` allowed. Copy `init.luau`, `pull_request.luau`, `pull_request_link.luau`, and `github_submit.luau` into that local plugin, keeping the SDK Zeron generated and its own manifest/signing metadata. Review the plugin in Settings → Plugins.

In a Zeron chat, ask the assistant to return the following fenced block verbatim:

~~~~markdown
```merge-rehearsal
sample
```
~~~~

The card is placed after this assistant code block. Existing messages, unrelated fenced blocks and user messages are untouched; there is no autoplay. It does not parse the block's data, run Git or GitHub operations, access the shell, read your repository or request network permission. The simulated **Merge** action and sample checks are separate from the real GitHub review link.

## Create a real pull request

Hover a completed assistant reply containing one supported GitHub PR form link. **Create PR** checks the exact repository and already-pushed branches through the GitHub CLI, then shows a compact animated card above the composer. Read the verified repository, head, base, and proposed title. **Create pull request** submits that plan to GitHub only after this separate click. The plugin does not stage changes, commit, push, or merge. If there is already a matching PR, the card offers **View pull request** instead. When direct creation is unavailable, **Open GitHub form manually** is an explicit fallback; it does not submit anything.

The CLI must already be installed and signed in on the device running the plugin. The only command listed is `gh`. The implementation sends fixed GitHub.com API calls using structured arguments, checks scope and current branch comparison again before submitting, and never retries an unconfirmed write. A chat/branch-link change disarms selection. A request already handed to GitHub cannot be recalled. The sample animation never represents real check runs or a real merge.

Supported destinations are a single distinct `https://github.com/<owner>/<repo>/pull/new/<branch>` or `https://github.com/<owner>/<repo>/compare/<base>...<head>`, optionally with GitHub's `?expand=1` on a comparison. Bare URLs, ordinary Markdown links, Markdown URLs wrapped in angle brackets, and identical visible-URL/destination combinations are supported. Disguised URLs, images, quotes, code, user messages, and ambiguous multiple links fail closed. `messages.read` is used only for the exact assistant reply owning the clicked action; the plugin does not store message text.

## Development

Run `python3 merge-rehearsal/tests/test_rehearsal.py /path/to/luau` and `/path/to/luau merge-rehearsal/tests/test_github_submit.luau`. Both use mocked I/O and never contact GitHub. The first covers placement, motion, scoping, and the two-step card workflow. The second covers the stock adapter, exact reviewed submission, write isolation, existing PRs, stale results, and no blind retry. For a native verification without creating a PR, test a disposable or existing GitHub branch, hover the reply, click **Create PR**, inspect the card and choose **Dismiss**. The exact native viewport placement should be verified on stock Zeron.
