# Merge Rehearsal

An opt-in, animated sample pull request inside a Zeron chat. **Play / replay** opens the sample PR, inserts one merge-main commit into the vertical history and resolves its three conflicts in place. Once the sample checks are green, **Simulate merge** makes the PR **Merged**. **Reset** returns to the original list. Hover a conflict row for its file and resolution details.

New phrases briefly cycle through characters and settle into their final wording. The decoration never changes what assistive technology reads, and does not replay when switching themes. The card uses the current Zeron surface, status and typography tokens, including the palette's merged accent and monospace font. With Zeron's or the operating system's reduced-motion preference enabled, playback and the simulated merge jump directly to their final states.

## Preview locally

This folder is **unsigned development source**. It is not an entry in the repository's one-click install list. Create a local plugin in Zeron (or use the documented `create_plugin` MCP tool) with ID `merge-rehearsal`, name **Merge Rehearsal**, and permissions `ui.add`, `messages.read`, and `links.open`. Copy `init.luau`, `pull_request.luau`, and `pull_request_link.luau` into that local plugin, keeping the SDK Zeron generated and its own manifest/signing metadata. Review the plugin in Settings → Plugins.

In a Zeron chat, ask the assistant to return the following fenced block verbatim:

~~~~markdown
```merge-rehearsal
sample
```
~~~~

The card is placed after this assistant code block. Existing messages, unrelated fenced blocks and user messages are untouched; there is no autoplay. It does not parse the block's data, run Git or GitHub operations, access the shell, read your repository or request network permission. The simulated **Merge** action and sample checks are separate from the real GitHub review link.

## Create PR (review on GitHub)

Hover the completed assistant reply containing the GitHub link. In its message actions, **Create PR** opens a review above the composer. No project folder or Git Changes view is required. Confirm the exact repository, branch, base when supplied, and HTTPS destination, then choose **Open on GitHub**. GitHub checks the comparison and lets you review and submit it yourself. The plugin never verifies branch status, commits, pushes, submits, or merges. It does not replay sample animation as real progress.

The plugin only reacts to a single distinct explicit `https://github.com/<owner>/<repo>/pull/new/<branch>` or `https://github.com/<owner>/<repo>/compare/<base>...<head>` link (including GitHub's optional `?expand=1` on a compare). Ordinary inline Markdown links, autolinks, and bare URLs are supported within a conservative syntax; quoted, code, user, malformed, and ambiguous multiple-link cases fail closed. The action follows stock Zeron's completed-message hover controls and needs no separate checkout. The composer does not guess a link from chat history or read a different lane whose reply is unavailable. Changing the chat, project, or selected message destination clears the pending review.

`messages.read` grants the plugin access to the open chat's message text in Zeron. This plugin reads only the exact assistant reply that owns the action, and rechecks that reply after selection; it does not scan other chats or store message text. `links.open` permits only the reviewed `github.com` destination used here. No `files.read`, terminal, network, or GitHub API permission is requested. Review the permission upgrade in Settings → Plugins before enabling it.

## Development

From the repository root, run `python3 merge-rehearsal/tests/test_rehearsal.py /path/to/luau`. The test evaluates the real entry with local host mocks: existing rehearsal, exact reply/action placements, URL validation and ambiguity, mouse-action lifetime, route/session isolation, cancellation and single-use browser confirmation. For a native check, open a chat in stock Zeron with the plugin enabled, ask an assistant to reply with a synthetic GitHub PR form link, and hover that reply. Verify the action isn't shown during generation, on a user message, or in the Git Changes view. Select **Create PR**, inspect the review above the composer, and use **Dismiss** without opening the browser. Switch chats while a review is open and check that it clears.
