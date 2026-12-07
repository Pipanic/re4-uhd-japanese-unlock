# RE4 UHD Japanese language unlock

Makes **Japanese** a working language option in the worldwide Steam release of
*Resident Evil 4* (2005) / Ultimate HD Edition (app 254700).

Steam lists Japanese for this game, and the worldwide copy already ships the complete
Japanese text, fonts, menus and button prompts. The game just never maps Steam's
`japanese` setting to its built-in Japanese mode, so selecting it does nothing useful.
This patch adds that missing mapping.

With the patch applied and Steam's language set to Japanese you get Japanese menus,
item text and subtitles (including in pre-rendered cutscenes), and the Subtitles option
works the same way as in the other non-English languages. Voices stay English, as in every
release. Every other language, English included, behaves exactly as before.

## Install (Windows)

Nothing extra to install. It uses PowerShell, which comes with Windows.

1. Download this repository: the green **Code** button, then **Download ZIP**. Unzip it anywhere.
2. Close the game.
3. Double-click **`Install Japanese.bat`**.
   It finds your game through Steam automatically, saves a backup of the original exe
   (`Bin32\bio4.exe.original_backup`) and patches it. If it can't find the game, copy the
   unzipped files into the game folder (the one containing `Bin32` and `BIO4`) and run it again.
4. In Steam: right-click **Resident Evil 4 → Properties → General → Language → 日本語 (Japanese)**.
   Nothing is downloaded; Steam just tells the game the new language.
5. Play as usual from Steam.

A Steam update or "Verify integrity of game files" puts the original exe back. Just
double-click `Install Japanese.bat` again.

If Windows shows a "Windows protected your PC" warning, click **More info → Run anyway**. The
`.bat` files are two-line launchers for `japanese_patch.ps1`, a plain-text script you can open
and read first.

## Uninstall

Double-click **`Uninstall Japanese.bat`**. It restores the original bytes exactly. Verifying the
game files in Steam also works.

## Steam Deck / Linux / Python

`japanese_patch.py` does exactly the same thing for anyone with Python 3 (no extra packages).
Run it from the game folder:

```
python3 japanese_patch.py            # install
python3 japanese_patch.py --revert   # uninstall
```

You can also give either script the exe's path:
`python3 japanese_patch.py "/path/to/Bin32/bio4.exe"`, or for PowerShell, `-ExePath "..."`.

## Requirements

- The Steam version of Resident Evil 4 (2005), current build (Steam build 10112090).
  Stock `Bin32\bio4.exe` SHA-256:
  `19aed4af0ab06a748ff8744d45ac5580fcd6be6b6b7e944b1ab8822a00c8ee4a`

Both scripts check every byte they would change before writing. With a different exe version
they stop, tell you so, and change nothing.

## Compatibility

- **re4_tweaks**: works alongside it (tested with 1.9.1). re4_tweaks' optional
  "4GB / Large Address Aware" exe patch only changes the exe header, so the two don't conflict
  and the script still recognises a patched exe.
- re4_tweaks also adds English subtitles for some cutscenes through its `sideload` folder. If a
  cutscene shows English text while Japanese is selected, renaming
  `Bin32\re4_tweaks\sideload` will tell you whether that's the cause.
- **RE4 HD Project**: not tested.

## How it works

The worldwide exe still contains the Japanese code paths; only the Steam-language mapping
leaves Japanese out.

- `0x6AA480` reads `SteamApps()->GetCurrentGameLanguage()` and maps it to a small code:
  english 1, german 3, french 4, spanish 5, italian 6, tchinese 7, schinese 8.
  Anything else, including `japanese`, falls back to 7. Code **2**, the one left out, is
  merged into English everywhere.
- Two places turn that code into the game's internal language byte (`[[0xC06F40]+8]`), where
  **0 is Japanese** (it selects `JAPANESE_WIN32.dct`, the `*_j` fonts and so on):
  the switch at `0x9638AD`, and the re-apply at `0x652200` (via the converter at `0x975DB0`).

The patch:

1. Extends the end of the language-compare chain with a check for `"japanese"` that returns 2.
   This is new code in unused padding at `0x6AA610`.
2. Makes code 2 produce internal language 0 at `0x9638C8`, in `0x975DB0`'s jump table, and in
   the fallback of `0x652200`. The fallback uses a short jump into padding at `0x6522A4`.

`bio4.exe` is ASLR-enabled, so all new code is position-independent, and no changed byte
overlaps a relocation entry except one jump-table slot, where the loader's fix-up is what
keeps it correct. About 95 bytes change in total.

## Disclaimer

Unofficial fan patch, not affiliated with or endorsed by Capcom. It contains no game code or
assets: it only changes a few bytes in your own copy of the game. Back up your files; use at
your own risk.

## License

MIT, see [LICENSE](LICENSE).
