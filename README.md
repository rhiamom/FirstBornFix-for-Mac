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

## Install
It takes a couple of minutes, using the Terminal app that comes with every Mac.

**1. Quit The Sims 2.**

**2. One-time setup: let Terminal change apps.** macOS protects App Store apps from changes, even with your password, unless you allow it.
- Open **System Settings → Privacy & Security → App Management**.
- Turn on **Terminal**. If it isn't listed, click **+** and choose **Applications → Utilities → Terminal**.
- If Terminal is open, quit it completely (⌘Q), so the new setting takes effect.

If you skip this step, the installer will stop without changing anything and explain what to do.

**3. Open Terminal** (press ⌘-Space, type `Terminal`, press Return). Paste this line and press Return:
```bash
curl -fL -o ~/Downloads/FirstBornFix.sh https://github.com/rhiamom/FirstBornFix-for-Mac/releases/latest/download/FirstBornFix.sh && sudo zsh ~/Downloads/FirstBornFix.sh
```
This downloads the installer to your Downloads folder and runs it.

**4. Type your Mac password** when asked, then press Return. Nothing appears on screen while you type it; that's normal.

**5.** You should see **FirstBornFix installed.** Start the game as usual.

You can turn Terminal off in App Management again afterwards. You'll need it on again to uninstall.

To check whether the fix is installed:
```bash
zsh ~/Downloads/FirstBornFix.sh --status
```

## Uninstall
With Terminal allowed in App Management, as in step 2:
```bash
sudo zsh ~/Downloads/FirstBornFix.sh --uninstall
```
This puts back the untouched original game file. The installer saved that copy in `/Library/Application Support/FirstBornFix/`.

If you've deleted `FirstBornFix.sh` from Downloads, download it again from the **Releases** section of this page.

## After a game update
If the App Store ever updates The Sims 2, the update replaces the game file and the fix goes away. Running the installer again will refuse to touch the new version, because the fix needs to be checked against each new build first.

## Troubleshooting
- **"macOS is protecting The Sims 2 from changes (App Management)"**: do step 2 of Install. Make sure you quit and reopened Terminal afterwards.
- **"Operation not permitted"**: same as above. Turn on Terminal in App Management.
- **"Quit The Sims 2 first"**: the game is still running. Quit it (⌘Q) and try again.
- **"not the Mac App Store version 1.2.5"**: your game file is a different version, or something else already changed it. The fix leaves it alone.
- **"curl: (22) … 404"**: the download link didn't work. Download `FirstBornFix.sh` from the Releases section by hand, then run `sudo zsh ~/Downloads/FirstBornFix.sh`.
- **macOS says the game "is damaged and can't be opened"** after installing: uninstall, and your game is back to the original. Then please open an issue on this page, including your macOS version. In testing, both a modded and a clean, freshly downloaded copy launched normally.

## How it works (technical)
In the game program `Sims2XP_Exe`, the genetics manager (`cTSGeneticsManager`) keeps a simple random-number generator (rand-style LCG) that decides, trait by trait, whether a baby copies Mom, copies Dad, or rolls at random.
- **Stock behavior:** at startup, the game seeds that generator from the number of milliseconds since launch. That number comes out the same every session.
- **The patch:**
  1. It skips the constructor's timer reseed, so the startup seed stays time-based.
  2. It hooks the start of the baby-DNA function (vtable slot 12) to call the generator's own seed routine with `-1`. That value means "seed from `time()` and `clock()`."
- **Patch locations (file offsets):** `0x163C0BE` (2 bytes), `0x163C0C0` (54-byte cave), `0x163D4D9` (5 bytes).
- **Signing:** the patched file is re-signed ad hoc with the game's original two entitlements (`app-sandbox`, `inherit`), so it still uses your normal save folder.

The `app/` folder holds an experimental double-click front end. It isn't distributed, because macOS's App Management protection blocks the way it gets administrator rights.

To check the patch without installing anything, run `zsh FirstBornFix.sh --patch-copy ORIGINAL OUTPUT`. It patches a copy of an original file and verifies the result's fingerprint.

## Credits
- LazyDuchess, for Sims2RPC, which showed that reseeding the genetics random-number generator cures First-Born Syndrome.
- Reverse engineering and Mac port: GramzeSweatshop.

## License
GPL-3.0. See [LICENSE](LICENSE).

The Sims 2 is © Electronic Arts. The Mac version is by Aspyr. This project is not affiliated with either. No game code is distributed: the script only changes your own copy.
