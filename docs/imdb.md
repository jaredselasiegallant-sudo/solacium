# Using IMDb instead of TMDB

TMDB is the default source, and it gives you the most: backdrops, cast photos and episode thumbnails. If you prefer IMDb plots and IMDb ratings, you can switch to IMDb with your own key.

IMDb doesn't hand out API keys to individuals, so Solacium gets IMDb data through [OMDb](https://www.omdbapi.com/), an independent service with free keys. To set it up:

1. Request a key on the [OMDb API key page](https://www.omdbapi.com/apikey.aspx). The free plan allows 1,000 requests a day.
2. Open the activation link OMDb emails you.
3. In Solacium, go to Settings -> IMDb, paste the key and click **Test & Save**.
4. In Settings -> Movie and TV details, pick **IMDb**.

Solacium then fetches your titles again from IMDb. A movie takes 1 request and a TV show 1 more per season, so most libraries fit in a day. If you hit the daily limit, Solacium stops and keeps the details it has. Click Refresh all details the next day to finish.

A few things to know before you switch:

- IMDb data has posters, but no backdrops, cast photos or episode thumbnails. Episodes get titles only.
- The IMDb option stays greyed out until you add a key. Without one, Solacium always uses TMDB.
- IMDb details are only available in English, so the [language setting](language.md) has no effect.
- Removing your IMDb key switches Solacium back to TMDB.

---

[Back to the README](../README.md) · [All docs](README.md)
