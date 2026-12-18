# Merge Rehearsal

An animation-only preview for Zeron. It rehearses a fictional merge from `feature/branch-graph` into `main`: reveal the branch line and commits, then resolve three sample conflicts in sequence. **Play / replay** starts from scratch, and **Reset** restores the conflict list. With the operating system's reduced-motion setting, Play shows the resolved state immediately.

## Preview locally

This folder is **unsigned development source**. It is not an entry in the repository's one-click install list. Create a local plugin in Zeron (or use the documented `create_plugin` MCP tool) with ID `merge-rehearsal`, name **Merge Rehearsal**, and permission `ui.add`. Copy `init.luau` into that local plugin, keeping the SDK Zeron generated and its own manifest/signing metadata. Review the plugin in Settings → Plugins.

In a Zeron chat, ask the assistant to return the following fenced block verbatim:

~~~~markdown
```merge-rehearsal
sample
```
~~~~

The card is placed after this assistant code block. Existing messages, unrelated fenced blocks and user messages are untouched; there is no autoplay. It does not parse the block's data, run Git or GitHub operations, access the shell, read your repository or request network permission.

## Development

From the repository root, run `python3 merge-rehearsal/tests/test_rehearsal.py /path/to/luau`. The test evaluates the real plugin entry with local Zeron/UI mocks: render scope, play, stagger ordering, reset, replay, independent cards and reduced motion. To check native rendering separately, run `plugin_status { id = "merge-rehearsal", snapshot = true }` through Zeron MCP, look for one match when the marker is present, and play/replay/reset in the window.
