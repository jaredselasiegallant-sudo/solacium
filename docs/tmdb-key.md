# TMDB API key

Posters and details come from TMDB. Release builds include a Solacium API key, so this works out of the box.

You can use your own free key instead in Settings. That also keeps things working if the built-in key ever stops working:

1. Create an account at [themoviedb.org](https://www.themoviedb.org/signup).
2. Go to [Settings -> API](https://www.themoviedb.org/settings/api) and request a developer key.
3. Paste either the API Key or the API Read Access Token into Solacium Settings.

Builds without a built-in key walk you through these steps on first run. Without any key, Solacium still works but only shows file names.

## Building with the built-in key

The key isn't in this repository. The build scripts read it from the `YOURFLIX_TMDB_KEY` environment variable, or from a `.tmdb-key` file in the project root (git-ignored), and compile it in with `--dart-define=TMDB_KEY=...`.

If you fork Solacium, please register your own key for your builds. See [Building from source](building.md) for the build scripts.

---

[Back to the README](../README.md) · [All docs](README.md)
