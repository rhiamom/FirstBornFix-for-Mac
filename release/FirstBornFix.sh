#!/bin/zsh
# FirstBornFix for Mac v2.0.1
# Fixes "First-Born Syndrome" in The Sims 2 Super Collection (Mac App Store, v1.2.5):
# babies born after the first one in a play session no longer copy that baby's genes.
#
#   Install:    sudo zsh FirstBornFix.sh
#   Uninstall:  sudo zsh FirstBornFix.sh --uninstall
#   Status:     zsh FirstBornFix.sh --status
#
# How it works: the game's genetics random-number generator gets a new seed
# from the clock every time a baby's DNA is made, the same idea as the Windows
# Sims2RPC fix by LazyDuchess. 58 bytes of Sims2XP_Exe change. The original
# file is backed up first, and it is put back exactly on uninstall.
setopt err_exit no_unset pipe_fail

SELF=${0:A}
APP="${FBF_APP:-/Applications/The Sims 2.app}"
EXE="$APP/Contents/MacOS/Sims2XP_Exe"
BACKUP_DIR="/Library/Application Support/FirstBornFix"
BACKUP="$BACKUP_DIR/Sims2XP_Exe.original"

ORIG_SHA="fbaec1385da6993f80047e5b5a53f9a2d3bb37243f37d23f96d73c724513ca48"   # Aspyr 1.2.5
PATCHED_SHA="1c54ef2ef6b8202b505e45ae34f8f6a7e3af0a73c95b94a2a986604ed41e0df7" # after patch, before re-signing

# file offset : new bytes (58 bytes in all; the cave is padded with int3)
CAVE="488d7f10beffffffffe802813effe83d5be4ffe906140000cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
PATCH_BLOCKS=(
  "0x163C0BE:eb36"
  "0x163C0C0:$CAVE"
  "0x163D4D9:e9e2ebffff"
)

ENTITLEMENTS='<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>com.apple.security.app-sandbox</key><true/>
<key>com.apple.security.inherit</key><true/>
</dict></plist>'

say()  { print -- "$*"; }
die()  { print -u2 -- "ERROR: $*"; exit 1; }
sha()  { shasum -a 256 "$1" | awk '{print $1}'; }
need_root() { [[ $EUID -eq 0 ]] || die "run it with sudo:  sudo zsh \"$SELF\"${1:+ $1}"; }
game_closed() { ! pgrep -qf "Sims2XP_Exe|AppBundleExe" || die "quit The Sims 2 first"; }

# macOS (Ventura and later) "App Management" protects unmodified App Store apps:
# even sudo gets "Operation not permitted" unless Terminal is allowed.
can_write_app() {
  local probe="${EXE:h}/.fbf-probe"
  if ! { : > "$probe"; } 2>/dev/null; then
    die "macOS is protecting The Sims 2 from changes (App Management). Nothing was changed.
To allow it, once:
  1. Open System Settings > Privacy & Security > App Management.
  2. Turn on Terminal (click + and choose Applications > Utilities > Terminal if it isn't listed).
  3. Quit Terminal completely (Command-Q), open it again, and run the same command.
You can turn Terminal off there again afterwards."
  fi
  rm -f "$probe"
}

read_hex() { xxd -p -s "$(( $2 ))" -l "$3" "$1" | tr -d '\n'; }

# Patch the file in place. The input must be the untouched 1.2.5 file.
patch_file() {
  local f=$1 blk off hex
  for blk in $PATCH_BLOCKS; do
    off=${blk%%:*}; hex=${blk#*:}
    print -n -- "$hex" | xxd -r -p | dd of="$f" bs=1 seek="$(( off ))" conv=notrunc 2>/dev/null
  done
  [[ "$(sha "$f")" == "$PATCHED_SHA" ]] || die "patch result did not verify; nothing was installed"
}

is_patched() {
  local f=$1 blk off hex
  for blk in $PATCH_BLOCKS; do
    off=${blk%%:*}; hex=${blk#*:}
    [[ "$(read_hex "$f" "$off" $(( ${#hex} / 2 )))" == "$hex" ]] || return 1
  done
}

status() {
  [[ -f "$EXE" ]] || die "The Sims 2 not found at: $APP"
  if [[ "$(sha "$EXE")" == "$ORIG_SHA" ]]; then say "Not installed (game is the original Aspyr 1.2.5)."
  elif is_patched "$EXE"; then say "Installed."
  else say "Unknown: this is not the Mac App Store 1.2.5 game file."; fi
  [[ -f "$BACKUP" ]] && say "Backup: $BACKUP"
  return 0
}

install() {
  need_root
  [[ -f "$EXE" ]] || die "The Sims 2 not found at: $APP
(This fix is for the Mac App Store Super Collection only.)"
  game_closed
  local cur; cur=$(sha "$EXE")
  if [[ "$cur" != "$ORIG_SHA" ]]; then
    is_patched "$EXE" && { say "FirstBornFix is already installed."; exit 0; }
    die "your Sims2XP_Exe is not the Mac App Store version 1.2.5 this fix was made for
(sha256 $cur). Nothing was changed."
  fi

  can_write_app
  mkdir -p "$BACKUP_DIR"
  cp -p "$EXE" "$BACKUP"
  [[ "$(sha "$BACKUP")" == "$ORIG_SHA" ]] || die "backup did not verify; nothing was changed"
  say "Backed up the original to: $BACKUP"

  tmp="$EXE.fbf-tmp"; ent=$(mktemp -t fbf-ent)
  trap 'rm -f "${tmp:-}" "${ent:-}"' EXIT
  cp -p "$EXE" "$tmp"
  patch_file "$tmp"
  print -r -- "$ENTITLEMENTS" > "$ent"
  codesign --force --sign - --entitlements "$ent" "$tmp" 2>/dev/null || die "re-signing failed; nothing was installed"
  codesign --verify "$tmp" || die "signature check failed; nothing was installed"
  chown root:wheel "$tmp"; chmod 755 "$tmp"
  mv -f "$tmp" "$EXE"
  say "FirstBornFix installed. Start the game as usual."
  [[ -n "${FBF_GUI:-}" ]] || say "To remove it:  sudo zsh \"$SELF\" --uninstall"
}

uninstall() {
  need_root --uninstall
  game_closed
  [[ -f "$BACKUP" ]] || die "no backup found at $BACKUP"
  [[ "$(sha "$BACKUP")" == "$ORIG_SHA" ]] || die "the backup is not the original file; nothing was changed"
  if [[ -f "$EXE" && "$(sha "$EXE")" == "$ORIG_SHA" ]]; then
    say "The game is already the original. Nothing to do."; exit 0
  fi
  if [[ -f "$EXE" ]] && ! is_patched "$EXE"; then
    die "the game file isn't the FirstBornFix version (maybe the game was updated?). Nothing was changed."
  fi
  can_write_app
  cp -p "$BACKUP" "$EXE.fbf-tmp" && mv -f "$EXE.fbf-tmp" "$EXE"
  chown root:wheel "$EXE"
  say "Original game file restored. FirstBornFix removed."
  say "(The backup is kept in $BACKUP_DIR; you can delete that folder.)"
}

case "${1:-}" in
  "")            install ;;
  --uninstall)   uninstall ;;
  --status)      status ;;
  --patch-copy)  # for checking: patch a COPY of an original file, no sudo needed
                 [[ $# -eq 3 ]] || die "usage: zsh $SELF --patch-copy ORIGINAL OUTPUT"
                 [[ "$(sha "$2")" == "$ORIG_SHA" ]] || die "$2 is not the original 1.2.5 file"
                 cp "$2" "$3"; patch_file "$3"; say "Patched copy written to $3 (verified)" ;;
  -h|--help)     sed -n '2,13p' "$SELF" | sed 's/^# \{0,1\}//' ;;
  *)             die "unknown option $1 (try --help)" ;;
esac
