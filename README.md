# FirstBornFix for Mac

A fix for **First-Born Syndrome** in **The Sims 2 Super Collection** from the Mac App Store.

## The problem
Have a baby, then have another baby in a later play session. The second baby comes out with the same genes as the first: the same personality numbers and the same inherited looks. Twins born together come out different, but each session's first baby repeats the previous one.

This happens because the game's genetics random-number generator always starts each session in the same place.

## The fix
FirstBornFix reseeds the genetics random-number generator from the clock every time a baby's DNA is made. Every baby gets a fresh roll.

This is the same idea LazyDuchess used for Windows in her Sims2RPC fix, adapted to the Mac game. It changes 58 bytes in the game's program file. Nothing in your saves, neighborhoods or Downloads folder is touched.

### Tested
In a new neighborhood with parents of opposite skin tones:
- Baby 1 came out Neat 10, Outgoing 2, Active 4, Playful 3, Nice 10, with lighter skin.
- Baby 2, born in a later session, came out 4 / 9 / 10 / 8 / 6, with darker skin.

Without the fix, the two would have been identical.

## Requirements
- **The Sims 2 Super Collection from the Mac App Store, version 1.2.5** (the last version), installed in `/Applications`.
- An administrator password. The game lives in a system folder, so changing it needs `sudo`.

The installer checks your game file's fingerprint (SHA-256) and changes nothing unless it's exactly the expected 1.2.5 file. This fix will not work on Origin/EA App, Steam, or Windows versions of the game.

## Install (the easy way)
1. Quit The Sims 2.
2. Download **FirstBornFix-2.0.0.dmg** from the **Releases** section of this page and open it.
3. Double-click **FirstBornFix**. It is signed and notarized by Apple, so it opens normally.
4. Click **Install**, then type your Mac password in the box macOS shows.
5. You should see **FirstBornFix installed.** Start the game as usual.

To check or remove the fix later, open FirstBornFix again. The window shows the current status and has an **Uninstall** button.

Uninstalling puts back the untouched original game file. The installer saved that copy in `/Library/Application Support/FirstBornFix/`.

## Install with Terminal (alternative)
1. Quit The Sims 2.
2. Download `FirstBornFix.sh` from the **Releases** section. It goes to your Downloads folder.
3. Open **Terminal**: press ⌘-Space, type `Terminal`, and press Return. Then paste:
   ```bash
   sudo zsh ~/Downloads/FirstBornFix.sh
   ```
   Type your Mac password when asked. Nothing appears on screen while you type it; that's normal. Press Return.

To check the status:
```bash
zsh ~/Downloads/FirstBornFix.sh --status
```
To uninstall:
```bash
sudo zsh ~/Downloads/FirstBornFix.sh --uninstall
```

## After a game update
If the App Store ever updates The Sims 2, the update replaces the game file and the fix goes away. Running the installer again will refuse to touch the new version, because the fix needs to be checked against each new build first.

## Troubleshooting
- **"Quit The Sims 2 first"**: the game is still running. Quit it (⌘Q) and try again.
- **"not the Mac App Store version 1.2.5"**: your game file is a different version, or it was already changed by something else. The fix leaves it alone.
- **macOS says the game "is damaged and can't be opened"** after installing: open FirstBornFix and click Uninstall, or run the Terminal uninstall command. Your game is back to the original. Then please report it, including your macOS version.

## How it works (technical)
In the game program `Sims2XP_Exe`, the genetics manager (`cTSGeneticsManager`) keeps a simple random-number generator (rand-style LCG) that decides, trait by trait, whether a baby copies Mom, copies Dad, or rolls at random.
- **Stock behavior:** at startup, the game seeds that generator from the number of milliseconds since launch. That number comes out the same every session.
- **The patch:**
  1. It skips the constructor's timer reseed, so the startup seed stays time-based.
  2. It hooks the start of the baby-DNA function (vtable slot 12) to call the generator's own seed routine with `-1`. That value means "seed from `time()` and `clock()`."
- **Patch locations (file offsets):** `0x163C0BE` (2 bytes), `0x163C0C0` (54-byte cave), `0x163D4D9` (5 bytes).
- **Signing:** the patched file is re-signed ad hoc with the game's original two entitlements (`app-sandbox`, `inherit`), so it still uses your normal save folder.

To check the patch without installing anything, run `zsh FirstBornFix.sh --patch-copy ORIGINAL OUTPUT`. It patches a copy of an original file and verifies the result's fingerprint.

## Credits
- LazyDuchess, for Sims2RPC, which showed that reseeding the genetics random-number generator cures First-Born Syndrome.
- Reverse engineering and Mac port: GramzeSweatshop.

## License
GPL-3.0. See [LICENSE](LICENSE).

The Sims 2 is © Electronic Arts. The Mac version is by Aspyr. This project is not affiliated with either. No game code is distributed: the script only changes your own copy.
