# Where things are stored

| What | Where |
|---|---|
| Settings and your own API keys | `~/.config/yourflix/config.json` (readable only by you) |
| Library index and watch progress | `~/.local/share/yourflix/` |
| Cached posters and images | `~/.cache/yourflix/images/` |

On Windows, settings are in `%APPDATA%\YourFlix\config.json`, and the library index, watch progress and images are in `%LOCALAPPDATA%\YourFlix\`.

Settings -> Storage shows how much space each of these takes. It's measured in the background when you open Settings, so it doesn't slow anything down. Your video files aren't counted.

Once your library is loaded, details and images are cached in these folders, so Solacium works without an internet connection. Fetching details for new titles, Refresh all details and watching trailers need one.

Uninstalling Solacium keeps these folders. Delete them if you want to remove your library and settings too.

---

[Back to the README](../README.md) · [All docs](README.md)
