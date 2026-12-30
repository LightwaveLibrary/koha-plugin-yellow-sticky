<picture>
  <source media="(prefers-color-scheme: dark)" srcset="brand/yellowsticky-logo-dark.svg">
  <img src="brand/yellowsticky-logo-light.svg" alt="Koha Yellow Sticky" width="460">
</picture>

# Koha Yellow Sticky

Yellow sticky notes for the Koha staff home page. Anyone on staff can stick a note up for
everyone else: "Book drop key is in the top drawer", "Storytime moved to the community room".
It hangs in the top right corner, curled at the edge like real paper, until someone reads it
and peels it off.

## How it works

- **Add a note.** A yellow **Add a sticky note** button sits at the bottom of the main menu.
  Click it, write the note on a blank sticky, and click **Stick it** (or press Ctrl+Enter / ⌘+Enter).
- **It sticks to the corner.** The note flies to the top right corner of the home page and stays
  there for every staff member. New notes go on top, the older ones peek out underneath, and a
  small badge shows how many are on the board.
- **Click to read.** Clicking a note zooms it to the middle of the screen, big enough to read
  comfortably, with who wrote it and when.
- **Links work.** Web addresses in a note (`https://…`, `http://…`, `www.…`, or an IP address such
  as `192.168.1.20:8080`) become links once the note is zoomed. They open in a new tab, and
  the note stays up.
- **Notes from other plugins.** [Koha Shout](https://github.com/LightwaveLibrary/koha-plugin-shout) can send a
  note along with a news post. The note links to the news item and comes down with it. How another
  plugin does this is described above `stick` in `YellowSticky.pm`.
- **Click again to peel it off.** The note dissolves away and is gone for good, for everyone.
  Changed your mind? Press Esc or click outside the note and it goes back on the stack.
- **Up to 10 notes.** When the board is full, the button says so until someone removes one.

- **Six languages.** English, Spanish, French, Welsh, Scottish Gaelic and Irish, the same as
  Koha OfflinePlus. The notes follow each staff member's Koha language, with nothing to set up.
  The non-English text is a draft waiting for review by native speakers
  ([docs/translating.md](docs/translating.md)).

Notes only show on the staff home page, not on any other Koha page. They are shared by the
whole staff interface (every library and every staff member sees the same board).

## Install

Requires Koha 24.05 or later.

1. Download `koha-yellow-sticky-<version>.kpz` from the latest [release](../../releases), or build it
   with `plugin/build.sh` (it writes `dist/koha-yellow-sticky-<version>.kpz`).
2. In Koha, make sure plugins are enabled (`enable_plugins` in `koha-conf.xml`).
3. Go to **Administration › Manage plugins › Upload plugin** and upload the `.kpz`.

Uploading a newer `.kpz` over an installed plugin keeps every note on the board.
Uninstalling the plugin deletes its notes.

## Who can use it

Any staff member with the **catalogue** permission (the basic "staff access" permission) can
see, add and remove notes. That is checked by Koha's REST API on every request.

## What it stores

| Table | Purpose |
|---|---|
| `notes` | Each note's text (up to 500 characters), who wrote it and when, and for notes from other plugins the news item and dates |

## Under the hood

- `intranet_js` puts one small script (and its styles) on staff pages. The script checks it is on
  the home page (`body#main_intranet-main`) and does nothing anywhere else. It needs no libraries.
- The notes are read and written through plugin REST routes:
  `GET /api/v1/contrib/yellowsticky/notes`, `POST …/notes` and `DELETE …/notes/{id}`.
- The look is pure CSS: no images. Motion is turned down for anyone who asks their computer
  for reduced motion.

## Try it without Koha

`demo/build.sh` writes `demo/index.html`, a stand-in for the staff home page with the plugin's
real script on it and a pretend API kept in the browser. Open it in any browser, and use its
language menu to see each translation.

## Promotional page

`site/` holds the plugin's page for the koha.pro family, with the live demo built in.
`python3 site/build.py` rebuilds it after `demo/build.sh`; then host `site/index.html` and
`site/demo.html` side by side.

## Develop

```
cd plugin
prove -I. -It/lib t/        # note rules, REST spec, page script and translations, no Koha needed
node t/links.js             # which web addresses in a note become links
./build.sh
```

`t/board.t` also runs the notes against a real MariaDB when `YELLOWSTICKY_TEST_DSN` is set (CI does this).

## Meet Stickley

<img src="brand/stickley.svg" alt="Stickley" width="140" align="right">

Stickley is the plugin's mascot: a cheerful sticky note with a curled corner, waving with one hand
and holding a pencil in the other, always ready to take a message. The artwork is in [brand/](brand/)
as SVG (for print and the web) and PNG.

## License

Koha Yellow Sticky is free software: you can redistribute it and/or modify it under the terms of
the GNU General Public License as published by the Free Software Foundation, either version 3 of
the License, or (at your option) any later version, the same license as Koha itself. See
[LICENSE](LICENSE).
