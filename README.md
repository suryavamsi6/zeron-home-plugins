# Zeron home plugins

Five signed plugins for Zeron:

![The three plugins on a new chat: a greeting, a commit graph under the composer, and recent Zeron and GitHub activity](screenshot.png)

| Plugin | What it shows |
| --- | --- |
| [Android Mirror](android-mirror/) | Interactive Android side panel and eight adb tools for agents (Windows, local author setup). |
| [Home activity](home-activity/) | Recent Zeron chats and GitHub account events, with links to each. |
| [Home greeting](home-greeting/) | A greeting that follows the time of day and your profile name. |
| [Commit graph](commit-graph/) | A calendar of commits in the selected project's checkout. |
| [Pi tokens per second](pi-tps/) | The rate of pi's last reply in a chat, in the composer's toolbar. |

## Install

In Zeron, open **Settings → Plugins → Install** and paste the link for each plugin you want:

- [Home activity](https://github.com/suryavamsi6/zeron-home-plugins/tree/main/home-activity)
- [Home greeting](https://github.com/suryavamsi6/zeron-home-plugins/tree/main/home-greeting)
- [Commit graph](https://github.com/suryavamsi6/zeron-home-plugins/tree/main/commit-graph)
- [Pi tokens per second](https://github.com/suryavamsi6/zeron-home-plugins/tree/main/pi-tps)

**Android Mirror:** see [setup and signing limitations](android-mirror/#setup) before installing. The live panel writes frames inside the plugin folder and needs a locally authored copy.

Git is required to install from a repository. Zeron verifies each plugin's signature and asks you to review its permissions. Approve the plugins you want in Zeron. Updates can be reviewed and installed from Settings → Plugins.

Home activity also needs the [GitHub CLI](https://cli.github.com/), signed in with `gh auth login`. It runs `gh` as your user and can show private GitHub events accessible to that account. Commit graph runs `git` on the device that hosts the selected project. Pi tokens per second runs `find`, `tail` and `jq` to read pi's own session files. Zeron's permissions screen describes the access requested by each plugin.

The plugins use Zeron's plugin API and the current layout. They may need an update if that layout changes in a future version of Zeron.
