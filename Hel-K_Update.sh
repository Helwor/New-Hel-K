#!/usr/bin/env bash
# =====================================================================
#  Hel-K_Update.sh - installs or updates Hel-K (Linux and macOS)
#  Source: https://github.com/Helwor/New-Hel-K
#
#  HOW TO USE
#    1. Create a NEW EMPTY folder INSIDE your game install
#       (for example a folder named Hel-K, next to the LuaUI folder).
#    2. Put this file alone in it, then run:   bash Hel-K_Update.sh
#    3. To update Hel-K later, just run it again.
#
#  OPTIONS
#    --dry-run   shows everything that would be done, changes nothing
#
#  NOTE FOR THE MAINTAINER: keep LF line endings for this file
#  (.gitattributes line:   *.sh text eol=lf ).
#  Needs: bash, curl or wget, unzip (or bsdtar or python3), cmp, find.
# =====================================================================

# ---------------------------------------------------------------------
#  SETTINGS
# ---------------------------------------------------------------------
REPO_OWNER='Helwor'
REPO_NAME='New-Hel-K'
BRANCH='main'
ZIP_URL="https://github.com/$REPO_OWNER/$REPO_NAME/archive/$BRANCH.zip"

LAUNCHER_REL='-helk_launcher.lua'                      # where the launcher is inside the package
LAUNCHER_DEST_REL='LuaUI/Widgets/-helk_launcher.lua'   # where it must go in the game folder
MANIFEST_NAME='helk_manifest.txt'                      # list of installed files, kept in the Hel-K folder
EXCLUDE_FILES=('.gitignore' '.gitattributes')          # package files that are never installed
REQUIRED_FILES=('helk_core.lua' 'Core/lib_funcs.lua' "$LAUNCHER_REL")   # the package is refused without them
GAME_NAMED_DIRS='luaui widgets utilities luamenu include configs config'  # Hel-K must not live in these

MAX_COMMIT_LOOKUPS=30      # GitHub allows only 60 anonymous requests per hour
ASK_CONFIRMATION=0         # 1 = ask "Continue? (y/N)" before changing anything

# ---------------------------------------------------------------------
#  OPTIONS, COLORS, COUNTERS
# ---------------------------------------------------------------------
DRY=0
for a in "$@"; do [ "$a" = '--dry-run' ] && DRY=1; done

if [ -t 1 ]; then
    C_RED=$'\033[31m'; C_GREEN=$'\033[32m'; C_YELLOW=$'\033[33m'
    C_CYAN=$'\033[36m'; C_GREY=$'\033[90m'; C_MAG=$'\033[35m'; C_OFF=$'\033[0m'
else
    C_RED=''; C_GREEN=''; C_YELLOW=''; C_CYAN=''; C_GREY=''; C_MAG=''; C_OFF=''
fi

N_NEW=0; N_UPDATED=0; N_SAME=0; N_REMOVED=0
LOOKUPS=0; API_DOWN=0; CAP_NOTIFIED=0
RESULT=''; RETIRED=0; TMP=''

# ---------------------------------------------------------------------
#  SMALL HELPERS
# ---------------------------------------------------------------------
say() {   # say "text" [color]
    if [ -n "${2:-}" ]; then printf '%s%s%s\n' "$2" "$1" "$C_OFF"; else printf '%s\n' "$1"; fi
}

fail() {
    echo
    say "ERROR: $1" "$C_RED"
    exit 1
}

cleanup() { [ -n "$TMP" ] && [ -d "$TMP" ] && rm -rf "$TMP"; }

fetch() {   # fetch URL OUTPUT_FILE  (curl or wget)
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL -H 'User-Agent: Hel-K-Updater' ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} -o "$2" "$1"
    elif command -v wget >/dev/null 2>&1; then
        wget -q --header='User-Agent: Hel-K-Updater' ${GITHUB_TOKEN:+--header="Authorization: Bearer $GITHUB_TOKEN"} -O "$2" "$1"
    else
        return 1
    fi
}

same_content() {   # identical files, line endings (CRLF / LF) ignored, case counts
    cmp -s <(tr -d '\r' < "$1") <(tr -d '\r' < "$2")
}

extract_zip() {   # extract_zip ZIP DEST
    mkdir -p "$2" || return 1
    if command -v unzip >/dev/null 2>&1; then unzip -q -o "$1" -d "$2"
    elif command -v bsdtar >/dev/null 2>&1; then bsdtar -xf "$1" -C "$2"
    elif command -v python3 >/dev/null 2>&1; then python3 -m zipfile -e "$1" "$2"
    else return 1
    fi
}

is_excluded() {
    local e
    for e in "${EXCLUDE_FILES[@]}"; do [ "$1" = "$e" ] && return 0; done
    return 1
}

has_arg() {   # has_arg WORD ARGS...
    local w=$1 a
    shift
    for a in "$@"; do [ "$a" = "$w" ] && return 0; done
    return 1
}

make_exec_if_script() { case "$1" in *.sh) chmod +x "$1" 2>/dev/null ;; esac; }

manifest_line() {   # manifest_line REL SRC   -> PATH<TAB>SHA512<TAB>SIZE
    local hash size
    if command -v sha512sum >/dev/null 2>&1; then hash=$(sha512sum < "$2")
    else hash=$(shasum -a 512 < "$2")
    fi
    size=$(wc -c < "$2")
    printf '%s\t%s\t%s\n' "$1" "${hash%% *}" "$((size))"   # $(( )) strips macOS padding
}

# ---------------------------------------------------------------------
#  GITHUB COMMIT INFORMATION (only informative, never required)
# ---------------------------------------------------------------------
commit_info() {   # commit_info REPO_RELATIVE_PATH   -> prints the last commit of this file
    [ -n "${HELK_NO_API:-}" ] && return
    [ "$API_DOWN" = 1 ] && return
    if [ "$LOOKUPS" -ge "$MAX_COMMIT_LOOKUPS" ]; then
        if [ "$CAP_NOTIFIED" = 0 ]; then
            CAP_NOTIFIED=1
            say '    (commit info skipped for the next files: GitHub limits anonymous requests)' "$C_GREY"
        fi
        return
    fi
    LOOKUPS=$((LOOKUPS + 1))
    local enc json sha date msg
    enc=$(printf '%s' "$1" | sed 's/ /%20/g; s/\[/%5B/g; s/\]/%5D/g')
    json="$TMP/api.json"
    if ! fetch "https://api.github.com/repos/$REPO_OWNER/$REPO_NAME/commits?path=$enc&per_page=1&sha=$BRANCH" "$json"; then
        API_DOWN=1
        say '    (commit info unavailable: rate limit or network problem, not asking again)' "$C_GREY"
        return
    fi
    sha=$(grep -m1 -o '"sha": *"[0-9a-f]*"' "$json" | sed 's/.*"\([0-9a-f]*\)"$/\1/' | cut -c1-7)
    date=$(grep -m1 -o '"date": *"[^"]*"' "$json" | sed 's/.*"\([^"]*\)"$/\1/' | tr 'T' ' ' | tr -d 'Z' | cut -c1-16)
    msg=$(grep -m1 -o '"message": *"[^"]*"' "$json" | sed 's/^"message": *"//; s/"$//; s/\\n.*//')
    if [ -z "$sha" ]; then say '    no commit found for this file' "$C_GREY"
    else say "    last commit: $date - $msg ($sha)" "$C_CYAN"
    fi
}

# ---------------------------------------------------------------------
#  FILE OPERATIONS (nothing is ever deleted: files are renamed)
# ---------------------------------------------------------------------
retire_file() {   # renames a file to name.removedN
    local n=1
    while [ -e "$1.removed$n" ]; do n=$((n + 1)); done
    [ "$DRY" = 0 ] && mv "$1" "$1.removed$n"
}

retire_listed() {   # retire_listed MANIFEST BASEDIR   (sets RETIRED = number of files found)
    RETIRED=0
    local line rel
    while IFS= read -r line || [ -n "$line" ]; do
        rel=$(printf '%s' "$line" | tr -d '\r' | cut -f1 | tr '\\' '/' | sed 's/^ *//; s/ *$//')
        case "$rel" in ''|'#'*) continue ;; esac
        case "/$rel/" in *"/../"*) continue ;; esac        # never leave the base folder
        if [ -f "$2/$rel" ]; then
            retire_file "$2/$rel"
            say "REMOVED: $rel" "$C_RED"
            RETIRED=$((RETIRED + 1))
        fi
    done < "$1"
}

install_file() {   # install_file SRC DST LABEL REPO_REL SHOW_COMMITS  (sets RESULT)
    local src=$1 dst=$2 label=$3 repo=$4 show=$5 n=1
    if [ ! -e "$dst" ]; then
        if [ "$DRY" = 0 ]; then
            mkdir -p "$(dirname "$dst")" && cp "$src" "$dst" || fail "Cannot write $dst"
            make_exec_if_script "$dst"
        fi
        say "NEW:     $label" "$C_GREEN"
        [ "$show" = 1 ] && commit_info "$repo"
        RESULT=NEW; return
    fi
    if same_content "$src" "$dst"; then RESULT=SAME; return; fi
    while [ -e "$dst.backup$n" ]; do n=$((n + 1)); done
    if [ "$DRY" = 0 ]; then
        mv "$dst" "$dst.backup$n" && cp "$src" "$dst" || fail "Cannot update $dst"
        make_exec_if_script "$dst"
    fi
    say "UPDATED: $label (backup $n)" "$C_YELLOW"
    [ "$show" = 1 ] && commit_info "$repo"
    RESULT=UPDATED
}

# ---------------------------------------------------------------------
#  LOCATING THINGS
# ---------------------------------------------------------------------
find_game_root() {   # first PARENT folder that contains a LuaUI folder (Hel-K itself has one)
    local d
    d=$(dirname "$1")
    while [ -n "$d" ] && [ "$d" != '/' ] && [ "$d" != '.' ]; do
        if [ -d "$d/LuaUI" ]; then printf '%s' "$d"; return 0; fi
        d=$(dirname "$d")
    done
    return 1
}

game_named_dir() {   # prints the folder name if it is one of the game folders
    local name lower w
    name=$(basename "$1")
    lower=$(printf '%s' "$name" | tr 'A-Z' 'a-z')
    for w in $GAME_NAMED_DIRS; do [ "$lower" = "$w" ] && { printf '%s' "$name"; return 0; }; done
    return 1
}

# ---------------------------------------------------------------------
#  MAIN
# ---------------------------------------------------------------------
main() {
    local SELF X ROOT BAD MANIFEST_PATH FIRST others OLD_MANIFEST LEGACY_CORE
    local pkgs pkg r rel line f dst k n showc ans

    SELF=$(basename "${BASH_SOURCE[0]}")
    X=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)

    echo
    say '=== Hel-K installation / update ===' ''
    [ "$DRY" = 1 ] && say 'DRY RUN: nothing will be changed in your folders (only a temporary download is made).' "$C_MAG"

    # ---- 1. Where are we? -----------------------------------------------
    if BAD=$(game_named_dir "$X"); then
        if [ "$DRY" = 1 ]; then
            say "WARN: this script was launched in a game named folder ($BAD): an installation would be refused." "$C_YELLOW"
        else
            fail "Hel-K must live in its own folder: '$BAD' belongs to the game.
Put this script in a NEW CUSTOM EMPTY folder inside your game install and run it again."
        fi
    fi

    ROOT=$(find_game_root "$X") || ROOT=''
    if [ -z "$ROOT" ]; then
        if [ "$DRY" = 1 ]; then
            say 'WARN: no parent folder contains LuaUI, so this is not inside a game install. The migration and launcher steps are skipped in this dry run.' "$C_YELLOW"
        else
            fail "This folder is not inside a game install (no parent folder contains LuaUI).
Put this script in a NEW EMPTY folder inside your game install and run it again."
        fi
    fi

    MANIFEST_PATH="$X/$MANIFEST_NAME"
    FIRST=0
    if [ ! -f "$MANIFEST_PATH" ]; then
        FIRST=1
        others=$(ls -A "$X" | awk -v s="$SELF" '$0 != s && index($0, s ".backup") != 1' | head -n 1)
        if [ -n "$others" ] && [ ! -f "$X/helk_core.lua" ]; then
            fail "A first installation needs a NEW EMPTY folder, and this folder already contains other files.
Create a new empty folder inside your game install, put this script in it and run it again."
        fi
    fi

    OLD_MANIFEST=''; LEGACY_CORE=''
    if [ -n "$ROOT" ]; then
        [ -f "$ROOT/$MANIFEST_NAME" ] && OLD_MANIFEST="$ROOT/$MANIFEST_NAME"
        [ -f "$ROOT/LuaUI/Widgets/Include/helk_core.lua" ] && LEGACY_CORE="$ROOT/LuaUI/Widgets/Include/helk_core.lua"
    fi

    say "Hel-K folder : $X"
    [ -n "$ROOT" ] && say "Game folder  : $ROOT"
    if [ "$FIRST" = 1 ]; then say 'Mode         : first installation'; else say 'Mode         : update'; fi
    [ -n "$OLD_MANIFEST" ] && say 'Old install  : found in the game folder (it will be retired)' "$C_YELLOW"

    if [ "$ASK_CONFIRMATION" = 1 ] && [ "$FIRST" = 1 ] && [ "$DRY" = 0 ]; then
        read -r -p 'Continue? (y/N) ' ans
        case "$ans" in [yYoO]*) ;; *) say 'Cancelled, nothing was changed.'; return 0 ;; esac
    fi

    TMP=$(mktemp -d 2>/dev/null || mktemp -d -t helk) || fail 'Cannot create a temporary folder.'
    trap cleanup EXIT

    # ---- 2. Download and check the package BEFORE touching anything -----------
    if [ -n "${HELK_TEST_ZIP:-}" ]; then
        cp "$HELK_TEST_ZIP" "$TMP/helk.zip"                      # for tests only
    else
        echo
        say 'Downloading Hel-K ...' ''
        fetch "$ZIP_URL" "$TMP/helk.zip" || fail 'Download failed (check your connection; curl or wget is required).'
    fi
    extract_zip "$TMP/helk.zip" "$TMP/unzipped" || fail 'Cannot extract the package (unzip, bsdtar or python3 is required).'
    pkgs=$(find "$TMP/unzipped" -mindepth 1 -maxdepth 1 -type d)
    [ "$(printf '%s\n' "$pkgs" | grep -c .)" = 1 ] || fail 'The downloaded package has an unexpected content. Nothing was changed.'
    pkg=$pkgs

    for r in "${REQUIRED_FILES[@]}"; do
        [ -f "$pkg/$r" ] || fail "The downloaded package is incomplete or has an unexpected layout (missing $r). Nothing was changed."
    done

    # ---- 2b. A newer version of this very script? ----------------------------
    # If the package holds a different Hel-K_Update.sh than the one running,
    # install it and restart with it. '--self-updated', given to the restarted
    # copy, prevents any loop.
    if ! has_arg '--self-updated' "$@" && [ -f "$pkg/Hel-K_Update.sh" ] && [ -f "$X/$SELF" ] \
       && ! same_content "$pkg/Hel-K_Update.sh" "$X/$SELF"; then
        echo
        say 'A new version of this script is available.' "$C_YELLOW"
        if [ "$DRY" = 1 ]; then
            say 'DRY RUN: a real run would install it and restart with it. Stopping here, nothing was changed.' "$C_MAG"
            return 0
        fi
        install_file "$pkg/Hel-K_Update.sh" "$X/$SELF" "$SELF" 'Hel-K_Update.sh' 0
        say 'Restarting with the new version ...' "$C_YELLOW"
        cleanup; trap - EXIT
        exec bash "$X/$SELF" --self-updated "$@"
    fi
    ( cd "$pkg" && find . -type f | sed 's|^\./||' ) | while IFS= read -r rel; do
        is_excluded "$rel" || printf '%s\n' "$rel"
    done | LC_ALL=C sort > "$TMP/pkglist"
    say "Package ready: $(grep -c . "$TMP/pkglist") files."

    # ---- 3. Retire the old installation (old layout, game folder) -------------
    if [ -n "$OLD_MANIFEST" ]; then
        echo
        say 'Retiring the files of the old Hel-K installation found in the game folder ...' "$C_YELLOW"
        retire_listed "$OLD_MANIFEST" "$ROOT"
        N_REMOVED=$((N_REMOVED + RETIRED))
        if [ "$DRY" = 0 ]; then
            k=1
            while [ -e "$OLD_MANIFEST.old$k" ]; do k=$((k + 1)); done
            mv "$OLD_MANIFEST" "$OLD_MANIFEST.old$k"
        fi
        say "$RETIRED old file(s) renamed to .removedN (nothing was deleted)." "$C_YELLOW"
    elif [ -n "$LEGACY_CORE" ]; then
        echo
        say 'WARN: an old Hel-K core file was found in the game folder but no old file list:' "$C_YELLOW"
        say "      $LEGACY_CORE" "$C_YELLOW"
        say '      Old Hel-K files may still sit in LuaUI/Widgets and could start Hel-K by themselves.' "$C_YELLOW"
        say '      Please remove them by hand.' "$C_YELLOW"
    fi

    # ---- 4. Files that no longer exist in the package -------------------------
    if [ "$FIRST" = 0 ]; then
        while IFS= read -r line || [ -n "$line" ]; do
            rel=$(printf '%s' "$line" | tr -d '\r' | cut -f1 | tr '\\' '/' | sed 's/^ *//; s/ *$//')
            case "$rel" in ''|'#'*) continue ;; esac
            case "/$rel/" in *"/../"*) continue ;; esac
            if ! grep -qxF -- "$rel" "$TMP/pkglist" && [ -f "$X/$rel" ]; then
                retire_file "$X/$rel"
                say "REMOVED: $rel" "$C_RED"
                N_REMOVED=$((N_REMOVED + 1))
            fi
        done < "$MANIFEST_PATH"
    fi

    # ---- 5. Install / update the Hel-K folder ---------------------------------
    echo
    showc=0; [ "$FIRST" = 0 ] && showc=1
    while IFS= read -r rel; do
        install_file "$pkg/$rel" "$X/$rel" "$rel" "$rel" "$showc"
        case "$RESULT" in
            NEW) N_NEW=$((N_NEW + 1)) ;;
            UPDATED) N_UPDATED=$((N_UPDATED + 1)) ;;
            SAME) N_SAME=$((N_SAME + 1)) ;;
        esac
    done < "$TMP/pkglist"

    # ---- 6. The launcher goes OUTSIDE the Hel-K folder -------------------------
    echo
    if [ -n "$ROOT" ]; then
        install_file "$pkg/$LAUNCHER_REL" "$ROOT/$LAUNCHER_DEST_REL" "launcher -> $LAUNCHER_DEST_REL" "$LAUNCHER_REL" "$showc"
        [ "$RESULT" = SAME ] && say 'Launcher is up to date.'
    else
        say 'Launcher step skipped (no game folder found).' "$C_YELLOW"
    fi

    # ---- 7. Remember what was installed ----------------------------------------
    if [ "$DRY" = 0 ]; then
        local out="$TMP/pkglist"        # fallback: old format, paths only
        if command -v sha512sum >/dev/null 2>&1 || command -v shasum >/dev/null 2>&1; then
            while IFS= read -r rel; do
                manifest_line "$rel" "$pkg/$rel"
            done < "$TMP/pkglist" > "$TMP/manifest"
            out="$TMP/manifest"
        fi
        cp "$out" "$MANIFEST_PATH" || fail "Cannot write $MANIFEST_PATH"
    fi

    # ---- 8. Summary ------------------------------------------------------------
    echo
    say "Summary: $N_NEW new, $N_UPDATED updated, $N_SAME unchanged, $N_REMOVED removed." ''
    if [ "$DRY" = 1 ]; then say 'DRY RUN finished: nothing was changed.' "$C_MAG"
    else say 'Done! Start the game and look for [Hel-K Launcher] in the infolog.' "$C_GREEN"
    fi
    return 0
}

# ---------------------------------------------------------------------
#  OPTIONAL, DISABLED: uninstall (renames only the launcher, so Hel-K no
#  longer starts; the Hel-K folder is left untouched). To enable it,
#  remove the leading '# ' of the lines below and run:  bash Hel-K_Update.sh --uninstall
# ---------------------------------------------------------------------
# if [ "${1:-}" = '--uninstall' ]; then
#     X=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
#     R=$(find_game_root "$X") || { echo 'No game folder found.'; exit 1; }
#     [ -f "$R/$LAUNCHER_DEST_REL" ] && { retire_file "$R/$LAUNCHER_DEST_REL"; echo 'Launcher disabled (renamed). Hel-K will not start.'; } || echo 'Launcher not found: nothing to do.'
#     exit 0
# fi

# Everything above is read before anything runs, so this file can safely
# overwrite itself during an update. Nothing may follow the next line.
main "$@"; exit $?