# Solacium

Solacium is a fork of [YourFlix](https://github.com/itsfoss/yourflix) by It's FOSS.
It brings your local movies, TV shows and music into one desktop library, can launch your installed Steam games, and lets you discover titles through TMDB.

![Solacium home screen](docs/screenshots/home.jpg)

## Why Solacium

Jellyfin, Plex and Emby give your video collection a lovely interface with posters, summaries and "continue watching". But they're servers. You install them, keep them running, set up users and libraries, and open a browser or a client app to watch.

That makes sense if you stream to your TV and phone from a homelab. Not everyone wants that. Sometimes you just want to enjoy the movies and shows sitting on your own disk.

Solacium is a regular desktop app. Point it at your folders and it shows your movies and shows with posters, cast and ratings, and plays videos right inside the app. You can also browse local music, launch Steam games and discover titles on TMDB. There's no server, no account, and nothing running in the background once you close it.

> Solacium is in early development. It's made for Linux first, and there's an experimental Windows build.

## Features

The apps menu on Home opens three additional sections.

- **Music** remembers one folder and groups tracks by `Artist/Album/Track`. For singles at the folder root, use `Artist - Title`. Select the heart to save a track in Liked songs. Use the track menu to play it next or append it to the queue. Playback supports shuffle, repeat one or all, speed controls, audio details and a sleep timer. Music keeps playing while you browse. Select the track on Home to return to Music. Starting a video pauses music.
- **Games** finds Steam libraries and launches installed titles through Steam. For a custom installation, select a folder containing `steamapps`.
- **Discover** browses popular movies and shows or searches TMDB. Matching TMDB IDs open your local title. Other results link to TMDB. This section requires internet access and a configured TMDB key.

### Music controls

Open the player’s three-dot menu to adjust the five-band equalizer or enable crossfade for automatic track changes. These controls last for the session. Crossfade defaults to off, allows up to 12 seconds and skips repeat-one and end-of-track sleep timers.

Select Lyrics to read a timed UTF-8 file beside the audio file, such as `Song.lrc` for `Song.flac`. Select a line to seek. Lyrics are read locally.

The track menu can open a YouTube Music search in your browser. Only selecting that action sends the track title and artist to YouTube Music. Playback there is separate from Solacium.

### Video library

- Add any number of library folders from inside the app
- Movies and TV shows are recognised from file and folder names (`Movie Name (2010).mkv`, `Show/Season 1/Show.S01E02.mkv`, `1x02` and so on)
- Posters, backdrops, summaries, cast, genres, ratings, trailers and episode thumbnails from [TMDB](https://www.themoviedb.org/)
- Works out of the box with a built-in TMDB key, or use your own
- Titles, summaries and genres in English, Chinese, French, German, Italian, Japanese or Spanish
- Optional IMDb data (plots and IMDb ratings) with your own free key
- Browse your movies and TV shows by genre
- Fix Match when a title is detected wrongly
- See how much disk space Solacium's cache and data use, in Settings
- Continue Watching, resume where you left off, and next-episode autoplay
- Add movies or individual episodes to a playback queue. Open the queue from Home to reorder, remove or play items. The queue takes priority over next-episode autoplay and clears when the app closes.
- Save movies and shows to Watchlist or Favorites from the details page. Each list appears on Home when it has titles.
- Open Viewing history from the clock icon on Home to replay movies and individual episodes. History shows the latest progress per file, including titles marked watched.
- Choose a preferred subtitle language in Settings for tracks with language tags.
- Works offline once your library is loaded: details and images are cached on your computer
- Built-in player using libmpv, with hardware decoding and support for almost any format
- Subtitles: embedded tracks, `.srt`/`.ass`/`.vtt` files next to the video, or load one from a file; ASS styling is kept
- Audio track switching
- Keyboard shortcuts: `Space` play/pause, `←`/`→` seek 10s, `J`/`L` seek 30s, `↑`/`↓` volume, `M` mute, `F` fullscreen, `N` next episode, `Esc` back
- Your video files are never modified

## Screenshots

Your library, with Continue Watching, Recently Added, Movies, TV Shows and genre rows:

![Library rows](docs/screenshots/library.jpg)

Movie details, with resume, trailer, Fix Match and cast:

![Movie details](docs/screenshots/movie.jpg)

TV shows list their episodes with thumbnails, summaries and what you've already watched:

![Episode list](docs/screenshots/episodes.jpg)

## Installing Solacium

Download Solacium packages from this repository's [Releases page](https://github.com/jaredselasiegallant-sudo/solacium/releases). Release assets keep the legacy YourFlix filenames and install identifiers.

### Ubuntu, Debian and their derivatives

Download the `.deb` file and install it:

```bash
sudo apt install ./solacium_*_amd64.deb
```

It works on Ubuntu 24.04 and newer, Debian 13 and newer, and distributions based on them, like Linux Mint 22 and Pop!_OS 24.04. Solacium then shows up in your app menu. If the package did not configure the APT repository, install newer `.deb` files from the Releases page.

### AppImage, for any recent distribution

The AppImage is a single file with everything needed to play videos, so there's nothing else to install. Download it, make it executable and run it:

```bash
chmod +x Solacium-*-x86_64.AppImage
./Solacium-*-x86_64.AppImage
```

It needs glibc 2.38 or newer, which means Ubuntu 24.04, Debian 13, Fedora 39 or anything more recent. If it complains about FUSE, add `--appimage-extract-and-run` to the command. To update, download the new file and delete the old one.

### Tarball, with your system's mpv

Download the `.tar.xz` file. This Solacium build uses your system's mpv library to play videos, so install mpv from your distribution's packages first. Then extract the archive and run the installer:

```bash
tar -xJf solacium-*-linux-x64.tar.xz
cd solacium-*-linux-x64
./install.sh
```

This installs Solacium in your home directory with an app menu entry, no root needed. To update, run `install.sh` from the newer download. To remove it, run `./install.sh --uninstall`.

### Windows (experimental)

Download `Solacium-*-windows-x64-setup.exe`, or `Solacium-*-windows-x64.zip` for a portable copy. You don't need to install mpv.

The Windows build is experimental. The installer isn't signed, so Windows SmartScreen warns you about it: click **More info**, then **Run anyway**. If something doesn't work, please [open an issue](https://github.com/jaredselasiegallant-sudo/solacium/issues).

Each release also has a `SHA256SUMS` file if you want to verify your download.

## Building from source

See [Building from source](docs/building.md).

## FAQ

### How should I name my files?

Use the title and year for movies, like `Sintel (2010).mkv`, and a `Show/Season 1/Show.S01E01.mkv` layout for TV shows. Release tags like `1080p` are ignored. [More on naming your files](docs/naming-files.md).

### A title shows the wrong movie or show. How do I fix it?

Open the title and click Fix Match, then pick the right result. Your choice is kept when details are refreshed. [More on fixing a wrong match](docs/fix-match.md).

### Do I need a TMDB API key?

No. Release builds include a built-in key, so posters and details work out of the box. You can add your own free key in Settings if you prefer. [More on TMDB keys](docs/tmdb-key.md).

### Can I use IMDb instead of TMDB?

Yes, with your own free key from OMDb, since IMDb doesn't give keys to individuals. IMDb data has no backdrops, cast photos or episode thumbnails. [How to set up IMDb](docs/imdb.md).

### Does Solacium need an internet connection?

Only to fetch details for new titles and to watch trailers. Details and images are cached on your computer, so your library works offline. [More on where things are stored](docs/storage.md).

### How do I get updates?

Solacium checks for new versions once a day and tells you when one is out, with a link to download it. Automatic updates through Software Updater are coming for the `.deb`. [More on getting updates](docs/updates.md).

### Where does Solacium keep its data, and how much space does it use?

Settings go in `~/.config/yourflix`, your library in `~/.local/share/yourflix` and images in `~/.cache/yourflix`. Windows uses different folders. Settings -> Storage shows how much space each takes. [More on where things are stored](docs/storage.md).

### Where are the rest of the docs?

In the [docs folder](docs/README.md).

## Ideas for the future

These are ideas, not promises. Some may never happen.

- An option to add an OpenSubtitles API key and download subtitles automatically
- A help page inside the app
- Import and export of your library data and watch progress
- A maintenance check that removes unused thumbnail images and gets the disk space back

Have an idea or found a bug in Solacium? [Open an issue](https://github.com/jaredselasiegallant-sudo/solacium/issues). For the original YourFlix project, use the [It's FOSS contact form](https://itsfoss.com/contact-us/).

## Made with AI assistance

The original YourFlix project was developed with the help of AI coding tools. Solacium is in early development, so expect some rough edges. Bug reports are welcome.

## Support upstream YourFlix

YourFlix is free and open source. If you enjoy it, you can support our work with a donation on [Ko-fi](https://ko-fi.com/itsfoss).

## Credits

YourFlix is open source software developed by [It's FOSS](https://itsfoss.com/).

This product uses the TMDB API but is not endorsed or certified by TMDB. IMDb data is provided by [OMDb](https://www.omdbapi.com/).

Playback is powered by [mpv](https://mpv.io/) through [media_kit](https://github.com/media-kit/media-kit). The interface is built with [Flutter](https://flutter.dev/).

The screenshots show Blender Studio's [open movies](https://studio.blender.org/films/) (CC BY) and the series [Pioneer One](https://en.wikipedia.org/wiki/Pioneer_One) (CC BY-NC-SA), with artwork from TMDB.

## License

GPL-3.0. See [LICENSE](LICENSE).
