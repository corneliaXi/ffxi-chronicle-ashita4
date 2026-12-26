# Chronicle for Ashita v4

A port of [Chronicle 2.3.5](https://github.com/jintawk/ffxi-chronicle) by Jintawk (BSD 3-Clause, see `LICENSE`) from Windower
to Ashita v4: quests, missions and Records of Eminence, with BG-wiki's walkthroughs, in the game's own windows.

## Install

1. Download `chronicle-ashita4-….zip` from the [latest release](https://github.com/corneliaXi/ffxi-chronicle-ashita4/releases/latest)
   and extract the `chronicle` folder into `Ashita/addons/`, so that `Ashita/addons/chronicle/chronicle.lua` exists.
2. In game: `/addon load chronicle`
3. Zone once. That is when the server sends your quest log.

`/cr` shows or hides the window, and `/cr help` lists the commands. They are the original's, with `/cr` instead of `//cr`.

## Where your data is kept

`Ashita/config/addons/chronicle/` holds the settings for each character, the window's position and your progress. Updating the
addon folder does not touch any of it. Pictures downloaded from BG-wiki are kept in `addons/chronicle/data/pics/`.

## What was changed

| File | What |
|---|---|
| `chronicle.lua`, `ashita/` | New: the Windower API the addon uses, built on Ashita's |
| `libs/LuaCore.dll` | New, source in `ashita/src/`: `_chronicle.dll` looks for the Lua functions in a DLL of this name, and Ashita does not export them |
| `core/main.lua` | The original `chronicle.lua`; only messages changed (`//cr` became `/cr`) |
| `core/nui.lua`, `ui/screens/settings.lua` | One line each: the mouse scale and a message |
| `test/` | The tests load `core/main.lua` and follow the changes above |

Everything else, `libs/_chronicle.dll` included, is the original, unchanged.

## If something does not work

`/cr status` says whether the drawing, the keyboard and the controller were found in the game, and why if not. Errors are shown
once in chat and in full in Ashita's console. Please do not report problems with this port to the original repository: its author
did not make it.

## Credits and licence

- **Chronicle:** by [Jintawk](https://github.com/jintawk/ffxi-chronicle), BSD 3-Clause. The port is under the same licence, in `LICENSE`.
- **Drawing:** [nui](https://github.com/jintawk/nui), also by Jintawk, BSD 3-Clause, built into `libs/_chronicle.dll`. The source of
  that DLL is in `plugin/`.
- **Walkthrough text and pictures:** by the contributors of [BG-wiki](https://www.bg-wiki.com). The pictures are not in the
  repository: each page downloads its own the first time it shows them.
- **`certs/cacert.pem`:** Mozilla's list of certificates, extracted by the [curl project](https://curl.se/docs/caextract.html),
  Mozilla Public License 2.0.

Final Fantasy XI is a trademark of Square Enix. This project is not affiliated with or endorsed by Square Enix.
