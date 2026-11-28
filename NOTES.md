# FirstBornFix for Mac

Goal: fix Sims 2 "First-Born Syndrome" (genetics RNG sequence not advancing
between sessions) on the Mac App Store Super Collection, porting the idea
behind LazyDuchess's Sims2RPC fix.

## Findings: installed game (checked 2026-11-24)
- /Applications/The Sims 2.app, bundle id com.aspyr.sims2.appstore, v1.2.5
- AppBundleExe (2.3 MB): Aspyr launcher/wrapper, the bundle's main executable
- Sims2XP_Exe (36 MB): the actual game, Mach-O x86_64 (runs under Rosetta on arm64)
- Both signed by Aspyr (team VF8SGH77F7), CodeDirectory flags=0x0:
  NO hardened runtime -> no library validation, DYLD_* env vars not stripped
- Sandboxed (com.apple.security.app-sandbox); saves live in
  ~/Library/Containers/com.aspyr.sims2.appstore/
- Not encrypted (no LC_ENCRYPTION_INFO) -> readable in Ghidra
- Stripped: only ~1215 symbols, no RNG/genetics names. Must find the
  function by pattern/behaviour, using Windows Sims2RPC as a reference.

## Rules
- Never modify /Applications/The Sims 2.app. Work on a copy only.
- Back up the Containers save folder before any test launch.

## Tools (installed 2026-11-24)
- Ghidra 12.2 via `brew install ghidra` (pulls openjdk@25, keg-only, so
  plain `java` is still not on PATH; that's fine)
- GUI: `ghidraRun`
- Headless: `tools/ghidra-headless` (wrapper that sets JAVA_HOME)

## Symptom
The first child is fine. Every LATER child who is the first birth of a new
play session gets the same genes as that first-born, so siblings born in
separate sessions come out near-identical.

### Open question: does the sequence advance between births in ONE session?
- A (wiki): yes. Only the first birth of each new session repeats.
- B (user's experience): no. Every birth repeats; only twins differ (two
  draws inside one birth).
Decide from the code: is the generator's position kept in memory across
births, or reset/re-seeded each time the genetics code runs?
Design choice: seed at EACH BIRTH (when the genetics draw happens), not only
at launch. That fixes both A and B.

## Cause (Sims Wiki)
"the genetics sequence restarts from the same place every time The Sims 2 is
loaded". Rolling the pacifier / CAS dice advances it within the session.
=> Likely a genetics RNG seeded with a constant at startup. Fix idea: seed
it from the clock (or advance it a random number of steps) at startup.
Sims2RPC's source is NOT public (github.com/LazyDuchess/Sims2RPC.com is only
the website), so we have to find it ourselves.

## Static findings in Sims2XP_Exe (file offsets)
- No rand/srand/arc4random imports: the game has its own RNG code.
- RTTI class names survive (very helpful despite stripped symbols):
  nTSGenetics::cTSGeneticsManager, cITSGeneticsManager, cTSSimDNA,
  cTSNeighborGeneticDataTable, nTSUICAS::cTSUICASComponentGenetics
- Mersenne Twister constants: 0x9908B0DF @ 0xa24417/0xa24463/0xa244b2,
  0x9D2C5680 @ 0xa2456b; LCG 1103515245 @ 0xa24219 (likely MT seeding)
- MSVC-style LCG (214013/2531011) @ 0xae67f/0xae685
- Park-Miller 16807 @ 0x681385; 48271 appears 12x (probably unrelated)

## ROOT CAUSE (found 2026-11-24, Ghidra on Sims2XP_Exe 1.2.5)
nTSGenetics::cTSGeneticsManager (vtable 0x10207d198) owns an LCG at this+0x10
  next:  0x100a24210  x = x*1103515245 + 12345, returns x>>16
  below: 0x100a24180  (n * next) >> 32
  seed:  0x100a241d0  seed==-1 -> time() ^ (clock()<<16|clock())
Constructor 0x10163c080:
  10163c0b0  seed(this+0x10, -1)              ; good: clock-based seed
  10163c0b9  look up service 0x68e9565a / iface 0x48e9562e = cGZTimerService
  10163c0d5  test rax,rax
  10163c0d8  jz 10163c0f6   (74 1c)           ; skip if no timer service
  10163c0e9  call [vtbl+0x28] -> cGZTimerService+0x30 (elapsed ms since
             launch, 0 at start, each tick clamped to 2000 ms)
  10163c0f1  seed(this+0x10, elapsed_ms)      ; OVERWRITES the clock seed
=> Seed is "ms since launch at the moment the manager is built": early in
   startup, so (near-)identical every launch -> First-Born Syndrome.
Baby DNA = vtable slot 12 (0x10163d4b0): draws from this+0x10, never
re-seeds. So within one session births advance the sequence (wiki's case A)
as long as the manager lives all session. Twins = consecutive draws.
NOT verified at runtime: exactly when the constructor runs (static only).

## Proposed patch (1 byte)
Sims2XP_Exe file offset 0x163c0d8: 74 -> EB  (jz -> jmp)
Always skips the timer re-seed, keeping the time()^clock() seed.

## Signing
Sims2XP_Exe entitlements: only app-sandbox + inherit (neither restricted),
so an ad-hoc re-sign of just that file with the same two entitlements should
launch. AppBundleExe (owns the sandbox container) stays Aspyr-signed and
untouched, so the save container identity shouldn't change. Unknown: whether
AppBundleExe checks the child's signature. Test on an APFS clone (cp -c,
instant, ~no extra disk) of the app, never the original.
Container folder is TCC-protected (ls -> Operation not permitted): back up
saves via Finder or grant Full Disk Access to the terminal.

## Test copy (built 2026-11-24)
`tools/make-patched-copy.sh` -> `test/The Sims 2 FirstBornFix.app`
- APFS clone of /Applications/The Sims 2.app (shares disk blocks; du shows
  8.1G but free space unchanged). Original untouched (sha256 same).
- Only code change: 0x163c0d8 74->EB. Other diffs = Mach-O header sig size +
  new ad-hoc signature at EOF.
- Sims2XP_Exe: ad-hoc, entitlements app-sandbox + inherit; verifies OK.
- AppBundleExe: still Aspyr (VF8SGH77F7).
- Bundle seal invalid on the copy, BUT the original's seal was already
  invalid from the user's own mods (Graphics Rules.sgr.bak, CEP/BV catalog
  packages) and the game runs, so seal isn't enforced at launch.
- Same bundle id as the original: launch the copy by double-clicking it in
  Finder, not via Launchpad/Spotlight (which may pick either).
- Test copy deleted 2026-11-24 after the in-place patch worked.

## Test copy result (2026-11-24)
Blocked: "damaged and can't be opened". The copy carries com.apple.provenance
(created by a non-App-Store process), so Gatekeeper assesses it and the bundle
seal is invalid. Launching AppBundleExe directly from Terminal: launcher
starts, then gets killed ("zsh: killed") with the same dialog.
Next options: (A) xattr -d com.apple.provenance on the copy (needs user OK),
(B) tools/patch-original.sh: patch the installed app in place, run by the
user with sudo in Terminal.app; backup in backup/, undo with
tools/restore-original.sh.

## INSTALLED (2026-11-24)
User ran tools/patch-original.sh with sudo in Terminal.app; game launches.
Verified: patch site 4885c0eb1c488d7de8, Sims2XP_Exe ad-hoc signed and valid,
2 entitlements kept, launcher still Aspyr-signed. Backup of the original in
backup/Sims2XP_Exe.original (sha256 fbaec138...). The installed exe also has
com.apple.provenance but launches fine (Gatekeeper only blocks the bundle
when the bundle itself is tagged).
NOT YET VERIFIED: that genetics actually vary across sessions (in-game test).
An App Store update will replace Sims2XP_Exe: re-run the script (it checks
the version first; a new version needs a new offset).

## In-game test 1 (2026-11-24) - FIX NOT SUFFICIENT
Personality (my read of user's screenshots; Neat/Outgoing/Active/Playful/Nice)
  1 first-born (pre-patch):                 9-10 / 2 / 6 / 3 / 6
  2 born after patch:                       4 / 4 / 10 / 9 / 6
  3 girl, after patch, first after restart: 5 / 4 / 9-10 / 10 / 7
2 and 3 differ by <=1 point across a restart -> sessions still replay one
sequence. The patch changed WHICH numbers, not that they repeat.
Hypothesis: personality (and maybe face) comes from another RNG, likely the
lot simulator's RNG, whose state is saved with the lot and restored on load.
Next: find that RNG, check if its state is saved/loaded with the lot, and
mix the clock in on load. Current patch is harmless; leave installed.

## Re-reading test 1 (same day) - fix probably WORKS
Baby personality (0x10163d4b0): for each trait, LCG below(3):
  0 -> copy Mom's value, 1 -> copy Dad's, 2 -> random 1..10 (x100),
  capped by the 25-point budget. => siblings often share exact values.
Child 2 (first birth after patch) does NOT copy the first-born, which the
bug would have forced. 2 ~ 3 is explained by parent inheritance; a repeated
time()^clock() seed across a restart is essentially impossible.
To confirm: compare children 2 and 3 to BOTH parents' personality values.
Other finding: lot simulator tick 0x100ccbae0 swaps in the lot's own saved
RNG state (obj+0xc0) around each tick -> SimAntics Random is per-lot, saved.

## Batbox (FFS Lot Debugger, batbox/ffsdebugger.package, 2012)
"Interaction - CAS Randomizer" (BHAV 0x1009), menu "Fix.../Rerandomize Sim
Generator": dialog "ANTI-FIRSTBORN SIM RANDOMIZER ... Will Quit Without
Saving"; Random Number (op 0x08) -> loop Make New Character (op 0x13) N
times -> leave lot without saving. I.e. automated pacifier rolling: burns
draws from the engine genetics LCG, which keeps its position all session.
Confirms babies use the engine genetics LCG (the one patched).
tools/dbpf.py = minimal .package reader (list/dump, QFS decompress).

## Test data (2026-11-27)
Twin (pre-patch): 10/4/4/3/7.  Mom: 10/2/6/3/5.  Dad: 4/4/4/7-8/6-7.
Girl (child 3) now aged up: 10/2/6/3/6 => the FIRST Tuesday panel was the
girl, not the first-born (I had mislabeled them).
So first-born and child 2 = 4/4/10/9/6 and 5/4/10/10/7: near-identical,
and Active 10 / Playful 9-10 come from neither parent (random rolls).
Child 2: conceived (SimBlender) AND born after the patch -> the repeat
happened WITH the patch. Girl: after patch + restart -> different.
=> Patch alone is NOT sufficient (or SimBlender births use another path).
Bar readings are +/-1 (my parent totals exceed 25).
Next plan: re-sign Sims2XP_Exe with get-task-allow, attach lldb, watch the
genetics LCG state (manager+0x10) for writes and log seed values at a birth.

## Debugger setup (2026-11-27)
SimBlender (simblender/, TwoJeffs 0.94.3) "Have Baby With" (BHAV 0x103E/
0x103F) only STARTS a pregnancy (standard controller / global 0x01A9);
the game's own birth code makes the baby => SimBlender is not the variable.
lldb attach to an x86_64 (Rosetta) test program works (user approved the
Developer Tools prompt; Developer Mode itself left OFF).
Tools: tools/enable-debugging.sh (adds get-task-allow; --off removes),
tools/debug-genetics.sh (lldb waits for Sims2XP_Exe, loads tools/lldb/fbf.py,
logs ctor / seed() / vt9-12 hits with state + callers to logs/).
tools/bhav.py: BHAV decoder (handles 0x8009 header = 77 bytes).

## Sims2RPC's fix, decompiled (sims2rpc/, v1.13 zip from MTS, 2021-10-02)
mods/randomizer.asi (May 2021, final "Randomizer Fix"; 8 KB, imports
rand/srand/GetSystemTimeAsFileTime). At DLL load it writes into the Windows
game (32-bit addresses):
- Hook1 0x417fb1 -> cave 0x1b4503a: first call loads msvcrt rand/srand,
  seed = FileTime ^ tick (+ another value) -> srand, store in [0x149bff8].
  Later calls compute (rand()-0x4000)*0x20000 but then POP EAX restores the
  original value, so that noise is discarded; the original "add eax,esi;
  mov [ecx],eax" LCG step runs unchanged.
- Hook2 0x799a82 (after call 0x7999d8, probably lot/neighborhood load) ->
  writes the clock seed into [[0x14890a0]+0x7c]+8 (32-bit layout vptr,
  int, LCG = cTSGeneticsManager's LCG, matching the Mac's +0x10),
  [0x14890a8]+0xdc and [0x189bff8].
=> The effective fix: RE-SEED the genetics LCG from the clock AFTER LOAD.
   Mine only seeded at construction, and something resets it later.
Disassembly: analysis/rpc_cave.asm, analysis/rpc_hook2.asm.

## FirstBornFix v2 (built 2026-11-27, NOT yet installed or tested)
tools/fbf_patch.py builds it from the original; tools/install-v2.sh installs
it (sudo; --debug adds get-task-allow). Changes (all verified vs original):
- 0x10163c0be: EB 36  jmp over the ctor's dead timer-reseed code (v1 effect)
- cave 0x10163c0c0 (in the freed ctor bytes): lea rdi,[rdi+0x10];
  mov esi,-1; call seed 0x100a241d0; call 0x101481c10 (displaced, no args);
  jmp 0x10163d4de; int3 padding to 0x10163c0f5
- 0x10163d4d9 (MakeBabyDNA's first call): jmp cave
=> every baby's DNA starts from time()^clock(). Stack is 16-aligned at the
   hook; rdi already saved to [rbp-0x58]. lldb disassembly checked.

## v2 in-game test (new hood, started 2026-11-27)
Pip counts read from screenshots (±1; Mom and Dad both read as 27, so I'm probably over-counting by about 1 somewhere).
Panels were paired with the portrait sent right after each one.
- Mom:     Neat 10, Outgoing 2, Active 7, Playful 3, Nice 5   (≈ Virgo preset 9/2/6/3/5)
- Dad:     Neat 4,  Outgoing 4, Active 4, Playful 8, Nice 7
- Baby 1 (session 1, son, toddler): 10 / 2 / 4 / 3 / 10
  - Neat, Outgoing and Playful come from Mom; Active comes from Dad; Nice is a random roll (10).
- PENDING: baby 2 (new session). If v2 failed, baby 2 repeats 10/2/4/3/10 exactly
  (about 1 in a few hundred by chance). Cheesecake twins: check they differ from each other.
- Baby 2 (new session, daughter, toddler): 4 / 9 / 10 / 8 / 6
  - Neat and Playful come from Dad; Outgoing and Active are random rolls; Nice is 6 (between Mom's 5 and Dad's 7).
  - Completely different from baby 1 (10/2/4/3/10). Skin tone and look differ too.
  - RESULT: v2 fixes First-Born Syndrome in this test. Cheesecake twins not tested yet.

## Release package (release/)
- FirstBornFix.sh is shell only (zsh, xxd, dd, shasum, codesign), with install, --uninstall, --status and --patch-copy.
  - Its patch is byte-identical to tools/fbf_patch.py.
  - Patched file before re-signing: sha256 1c54ef2e…0df7.
  - Backup location: /Library/Application Support/FirstBornFix/.
- 2026-11-27: restored the original, then installed with the release script using sudo on the real game. Status reports Installed, the backup verifies, the signature is valid, and the game launched.
- Still untested: a pristine, unmodded install (bundle seal intact), which might trigger the "damaged" dialog. Needs a volunteer.
- App front end: app/FirstBornFix.applescript, built by build/release.sh (Developer ID, hardened runtime, DMG, notarytool profile "clean-installer").
  - 2026-11-27: build and signing work. Notarization was refused with HTTP 403 "agreement missing or expired"; still refused right after the user accepted the agreement.
  - Later retry: notarized, stapled, Gatekeeper accepts the DMG and the app ("Notarized Developer ID"). Output: build/FirstBornFix-2.0.0.dmg.

## Clean-install test (2026-11-27, paused for Shabbat)
State of the Mac right now:
- The Sims 2 was deleted and reinstalled from the App Store. It is a clean original:
  - seal intact; Sims2XP_Exe sha256 fbaec138…
  - launched fine unmodded
- FirstBornFix is NOT installed on the game.
  - /Library/Application Support/FirstBornFix/ holds the backup copy left by the failed attempts (harmless).
- The user's in-bundle mods are NOT restored yet.
  - 34 files are saved in bundle-mods/.
  - Restore with: sudo zsh tools/bundle-mods.sh restore
  - Do this only after the test, because it breaks the seal again.
- Saves and Downloads (in the container) are intact.
  - Extra backup: ~/Desktop/The Sims 2.zip (dated Nov 22).
- Other test leftovers:
  - FirstBornFix.app was copied to /Applications.
  - App Management is turned ON for it in System Settings.
  - The DMG is mounted, and a quarantined test copy is in ~/Downloads.

Finding: on a clean, sealed install, macOS App Management blocks writing into the bundle.
- The error is "cp: …Sims2XP_Exe.fbf-tmp: Operation not permitted", even as root.
- The old modded copy wasn't protected because its seal was already broken.
- Turning App Management on for FirstBornFix.app did NOT help.
  - Likely cause: `do shell script … with administrator privileges` runs through a system helper, so macOS doesn't attribute the write to the applet.
- Full Disk Access is irrelevant here: it controls reading private data, not modifying apps.

Next steps:
1. Terminal test. Run: sudo zsh ".../release/FirstBornFix.sh"
   - If blocked: turn on App Management for Terminal, quit and reopen Terminal (⌘Q), retry.
   - Then launch the game and check for the "damaged" dialog.
2. If Terminal works, make 2.0.1:
   - The app opens Terminal and runs the installer there (preferred), OR do the privileged copy differently.
   - The installer probes for write permission BEFORE backing up and prints App Management guidance.
   - The app gets an "Open Settings" button: x-apple.systempreferences:com.apple.preference.security?Privacy_AppBundles
   - The DMG gets an Applications shortcut.
   - The README gets the App Management step.
   - Then a new notarized build.
3. Restore the user's mods. Remove FirstBornFix.app from /Applications if not needed.
4. GitHub release (the repo is pushed; no release yet).

### Result (2026-11-28)
- Installed from Terminal on the clean, sealed copy with sudo. It worked, and **the game launched fine: no "damaged" dialog.**
- Terminal was NOT in App Management. It has Full Disk Access, which explains why it got through.
  - Players' Terminals usually lack Full Disk Access, so they will probably need App Management turned on for Terminal. Not yet verified without Full Disk Access.
- Decision: distribute as Terminal instructions plus FirstBornFix.sh. The app is shelved: its admin-helper route is blocked by App Management.
- The user's mods are still NOT restored. Restore with: sudo zsh tools/bundle-mods.sh restore
- Player-like test (2026-11-28):
  - With Terminal's Full Disk Access OFF, even the uninstall of the already-patched game was blocked. App Management protects the App Store app whether or not it has been modified.
  - With Full Disk Access OFF and App Management ON for Terminal (after quitting and reopening Terminal), install worked and the game launched fine.
  - => Players need only App Management for Terminal, for install and uninstall alike.
