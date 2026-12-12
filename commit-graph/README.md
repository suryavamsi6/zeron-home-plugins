# Commit graph

![Sample commit calendar with a daily activity legend](../screenshots/commit-graph.png)

A calendar below the new-chat composer for the selected project's Git checkout. The graph fits up to 53 weeks. The count and color scale reflect the dates on screen. Hover over a square for its date and count.

By default the graph counts commits reachable from HEAD. Enable **All branches** in plugin settings to include other refs. The graph refreshes every 30 seconds on the home screen. Disable **Show the graph** to stop polling.

Uses Git on the project's device. The service checks absolute POSIX or Windows drive paths against Zeron's current project and chat folders before reading history. UNC paths are not supported.
