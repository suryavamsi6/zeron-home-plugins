# Zeron home plugins

Five signed plugins for Zeron. [Screenshots](#screenshots) · [Installation](#install)

| Plugin | What it shows |
| --- | --- |
| [Android Mirror](android-mirror/) | Interactive Android side panel and eight adb tools for agents (Windows, local author setup). |
| [Home activity](home-activity/) | Recent Zeron chats and GitHub account events, with links to each. |
| [Home greeting](home-greeting/) | A greeting that follows the time of day and your profile name. |
| [Commit graph](commit-graph/) | A calendar of commits in the selected project's checkout. |
| [Pi tokens per second](pi-tps/) | An estimated live token rate in accent color and the measured rate after a reply finishes. |


**Development preview:** [Merge Rehearsal](merge-rehearsal/) animates a sample branch graph and conflict resolution in chat. It is unsigned and is not part of the install list.

## Screenshots

The four widgets below are rendered in Zeron with sample data. The two Pi rates show successive states side by side. Android Mirror shows a running emulator.

### [Home greeting](home-greeting/)

![An evening greeting addressed to Alex above the new-chat prompt](screenshots/home-greeting.png)

### [Commit graph](commit-graph/)

![Calendar with 693 commits, month labels and an intensity legend](screenshots/commit-graph.png)

### [Home activity](home-activity/)

![Recent chats with status indicators alongside GitHub pushes, issues, pull requests and releases](screenshots/home-activity.png)

### [Pi tokens per second](pi-tps/)

![Live estimate of about 96 tokens per second and completed rate of 82.7 tokens per second](screenshots/pi-tps.png)

### [Android Mirror](android-mirror/)

![Android app drawer in the Zeron side panel with pause, navigation and text controls](screenshots/android-mirror.png)

[View the original home screen with three plugins together](screenshot.png)

## Install

In Zeron, open **Settings → Plugins → Install** and paste the link for each plugin you want:

- [Home activity](https://github.com/suryavamsi6/zeron-home-plugins/tree/main/home-activity)
- [Home greeting](https://github.com/suryavamsi6/zeron-home-plugins/tree/main/home-greeting)
- [Commit graph](https://github.com/suryavamsi6/zeron-home-plugins/tree/main/commit-graph)
- [Pi tokens per second](https://github.com/suryavamsi6/zeron-home-plugins/tree/main/pi-tps)

**Android Mirror:** see [setup and signing limitations](android-mirror/#setup) before installing. The live panel writes frames inside the plugin folder and needs a locally authored copy.

Git is required to install from a repository. Zeron verifies each plugin's signature and asks you to review its permissions. Approve the plugins you want in Zeron. Updates can be reviewed and installed from Settings → Plugins.

Home activity also needs the [GitHub CLI](https://cli.github.com/), signed in with `gh auth login`. It runs `gh` as your user and can show private GitHub events accessible to that account. Commit graph runs `git` on the device that hosts the selected project. Pi tokens per second needs a Unix-like environment with GNU `find`, `tail` and `jq` to read pi's own session files. Zeron's permissions screen describes the access requested by each plugin.

## Development checks

With Python 3 and the Luau CLI, run `python3 tests/test_home.py /path/to/luau` and `python3 pi-tps/tests/test_rates.py /path/to/luau`. These tests use mocked Zeron I/O. Verify the final signed folders with `zeron plugin verify <folder>` before publishing.
