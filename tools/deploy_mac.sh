#!/bin/bash
# Build the Mac app from this checkout and put it in /Applications, with everything it needs on the way:
#   tools/deploy_mac.sh               push the branch, fetch Godot's export templates (once), import, bake the world, export, check, install
#   tools/deploy_mac.sh --no-push     the same without the push
#   tools/deploy_mac.sh --rebake      bake the world again even though nothing it is made from has changed
# The app is a real release export (the "macOS" preset, its shaders baked for Metal), not the editor's binary with a pack beside it
# (docs/PROBLEMS.md, 10 Dec). Saves live in ~/Library/Application Support/UmbralReaches and are never touched: every run made here
# uses a home folder of its own. The installed app is replaced only by one that has started from its own pack.
# Runs on macOS's own bash 3.2. A step that is already done is skipped, so a run that stopped can simply be started again.
set -u
VERSION=4.7.2.stable
TPZ_URL="https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_export_templates.tpz"
TPZ_SHA=ca4d71c4d7b81dfc15d1a98baa07534aa95b03fdda78a0075b06672e1648d2e5f40980c9adc28d23e1b92e732ee7bf3461997aa804af74ec2fcd7a93ccb84079
NAME="Umbral Reaches"
APP="/Applications/$NAME.app"
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT" || exit 1
LOGS="$ROOT/build/deploy_logs"
WORK="${TMPDIR:-/tmp}/umbral_deploy"
mkdir -p "$LOGS" "$WORK/home"
PUSH=1; REBAKE=0
for a in "$@"; do case "$a" in --no-push) PUSH=0 ;; --rebake) REBAKE=1 ;; esac; done

say() { printf '\n\033[1m%s\033[0m\n' "$*"; }
note() { printf '   %s\n' "$*"; }
die() { printf '\n\033[1;31mSTOPPED: %s\033[0m\n' "$1"; [ -n "${2:-}" ] && { echo "The last lines of $2:"; tail -15 "$2" | cut -c1-200; }; exit 1; }
took() { local s=$((SECONDS - T0)); note "done in $((s / 60)) min $((s % 60)) s"; }

# watched <log> <silent seconds> <command...>: run it, a dot every 10 s; stop it when its log has not grown for that long.
watched() {
	local log="$1" quiet="$2" last=0 size=0 since=$SECONDS pid
	shift 2
	"$@" > "$log" 2>&1 &
	pid=$!
	while kill -0 $pid 2>/dev/null; do
		sleep 2
		size=$(stat -f %z "$log" 2>/dev/null || stat -c %s "$log")
		[ "$size" != "$last" ] && { last=$size; since=$SECONDS; }
		[ $(( (SECONDS - T0) % 10 )) -lt 2 ] && printf '.'
		if [ $((SECONDS - since)) -gt "$quiet" ]; then echo; note "no sign of life for $((quiet / 60)) minutes: stopped"; kill -9 $pid 2>/dev/null; wait $pid 2>/dev/null; return 124; fi
	done
	echo
	wait $pid
}

# ---- 0. what is needed
[ "$(uname)" = Darwin ] || [ "${DEPLOY_ANYWHERE:-0}" = 1 ] || die "this builds the Mac app: run it on the Mac"
GODOT="${GODOT:-}"
if [ -z "$GODOT" ]; then
	for g in /Applications/Godot.app/Contents/MacOS/Godot "$HOME/Applications/Godot.app/Contents/MacOS/Godot" "$(command -v godot 2>/dev/null)"; do
		[ -n "$g" ] && [ -x "$g" ] && { GODOT="$g"; break; }
	done
fi
[ -n "$GODOT" ] || die "Godot is not installed. Get 4.7.2 from https://godotengine.org/download and put it in Applications"
have="$("$GODOT" --version 2>/dev/null | tail -1)"
case "$have" in "$VERSION"*) ;; *) die "this Godot is ${have:-unreadable}; the game needs $VERSION (https://godotengine.org/download/archive/4.7.2-stable)" ;; esac
free=$(df -Pk "$ROOT" | awk 'NR==2 {print int($4 / 1048576)}')
[ "$free" -ge 25 ] || die "only $free GB free on the disk; the build needs 25"
command -v caffeinate >/dev/null && caffeinate -dims -w $$ &
note "Godot $have, $free GB free, building $(git rev-parse --short HEAD)"

# ---- 1. GitHub
if [ $PUSH = 1 ]; then
	say "1 of 6  Upload to GitHub"
	T0=$SECONDS
	if ! git lfs version >/dev/null 2>&1; then
		command -v brew >/dev/null 2>&1 && { note "installing git-lfs"; brew install git-lfs; }
	fi
	branch="$(git rev-parse --abbrev-ref HEAD)"
	if git lfs version >/dev/null 2>&1 && git lfs install --local >/dev/null && git push origin "$branch"; then took
	else note "the upload did not finish; the app is built all the same (tell Claude what the lines above say)"; PUSH=failed; fi
fi
if git lfs ls-files -n 2>/dev/null | awk 'NR % 40 == 1' | while read -r f; do [ -f "$f" ] && head -c 60 "$f" | grep -q git-lfs.github.com && echo "$f"; done | grep -q .; then
	note "fetching the big files"
	git lfs pull || die "the models and pictures are not on this machine"
fi

# ---- 2. Godot's export templates (the release build of the engine)
say "2 of 6  Godot's release engine"
case "$(uname)" in Darwin) TPL="$HOME/Library/Application Support/Godot/export_templates/$VERSION" ;; *) TPL="$HOME/.local/share/godot/export_templates/$VERSION" ;; esac
if [ -f "$TPL/macos.zip" ]; then note "already here"; else
	T0=$SECONDS
	sum() { (shasum -a 512 "$WORK/templates.tpz" 2>/dev/null || sha512sum "$WORK/templates.tpz" 2>/dev/null) | awk '{print $1}'; }
	if [ "$(sum)" != "$TPZ_SHA" ]; then
		note "downloading 1.3 GB from Godot's own releases on GitHub (once; it goes on where it stopped)"
		curl -fL --retry 5 --retry-delay 3 -C - --progress-bar -o "$WORK/templates.tpz" "$TPZ_URL" || die "the download failed: check the connection and start this again"
		[ "$(sum)" = "$TPZ_SHA" ] || { rm -f "$WORK/templates.tpz"; die "the download does not match Godot's checksum; start this again"; }
	fi
	mkdir -p "$TPL"
	unzip -oqj "$WORK/templates.tpz" 'templates/*' -d "$TPL" || die "the templates could not be unpacked"
	rm -f "$WORK/templates.tpz"
	took
fi

# ---- 3. import
say "3 of 6  Import the models, pictures and sounds (the first time takes a while)"
T0=$SECONDS
watched "$LOGS/import.log" 1800 "$GODOT" --headless --path "$ROOT" --import || die "the import failed" "$LOGS/import.log"
[ -f .godot/global_script_class_cache.cfg ] || die "the import wrote nothing" "$LOGS/import.log"
bad=$(find . -path ./.godot -prune -o -name '*.import' -print | xargs grep -l '^valid=false' 2>/dev/null | head -5)
[ -z "$bad" ] || note "could not be imported: $bad"
took

# ---- 4. the world, baked
say "4 of 6  Bake the world"
key="$( (git rev-parse HEAD:core HEAD:world HEAD:ui HEAD:autoload HEAD:art HEAD:project.godot; echo $VERSION) | (shasum 2>/dev/null || sha1sum) | awk '{print $1}')"
if [ $REBAKE = 0 ] && [ "$(cat .godot/umbral_baked 2>/dev/null)" = "$key" ] && [ "$(ls art/realm_cache/*.bin 2>/dev/null | wc -l)" -gt 0 ]; then note "already baked for this version"; else
	T0=$SECONDS
	note "a game window opens and builds the whole world, then closes by itself: leave it in front, uncovered"
	HOME="$WORK/home" "$GODOT" --headless --path "$ROOT" res://zz/storage_cache.tscn -- --prune > "$LOGS/prune.log" 2>&1
	ok=0
	for try in 1 2; do
		HOME="$WORK/home" watched "$LOGS/bake.log" 900 "$GODOT" --path "$ROOT" res://zz/bake_cache.tscn -- --bake-cache --loading
		grep -q 'BAKE realm built; cache written' "$LOGS/bake.log" && { ok=1; break; }
		[ $try = 1 ] && note "the bake did not finish; once more (what it made is kept)"
	done
	[ $ok = 1 ] || die "the world could not be baked" "$LOGS/bake.log"
	HOME="$WORK/home" "$GODOT" --headless --path "$ROOT" res://zz/storage_cache.tscn -- --prune > "$LOGS/prune.log" 2>&1
	note "$(grep -m1 'CACHE res' "$LOGS/prune.log")"
	echo "$key" > .godot/umbral_baked
	took
fi

# ---- 5. the app
say "5 of 6  Build the app"
T0=$SECONDS
OUT="$ROOT/build/macos/$NAME.app"
PACK="$OUT/Contents/Resources/$NAME.pck"
built() { [ -x "$OUT/Contents/MacOS/$NAME" ] && [ "$(du -sk "$PACK" 2>/dev/null | awk '{print $1}')" -gt "$(( $(du -sk art/realm_cache | awk '{print $1}') + 500000 ))" ]; }      # (the world's data and half a GB of art at least)
if [ "$(cat build/built_for 2>/dev/null)" = "$key" ] && built && codesign --verify --deep --strict "$OUT" 2>/dev/null; then note "already built for this version"; else
rm -f build/built_for
rm -rf "$ROOT/build/macos"; mkdir -p "$ROOT/build/macos"
[ -f build/.gdignore ] || touch build/.gdignore
# in a window: the shader baker needs the graphics card, and gives the app its shaders ready made (no compiling in play)
note "Godot's editor opens and closes by itself"
watched "$LOGS/export.log" 1800 "$GODOT" --path "$ROOT" --export-release "macOS" "$OUT"
if ! built; then
	note "again without the ready-made shaders"
	rm -rf "$OUT"
	watched "$LOGS/export2.log" 1800 "$GODOT" --headless --path "$ROOT" --export-release "macOS" "$OUT"
	built || die "the app could not be built" "$LOGS/export2.log"
fi
HOME="$WORK/home" "$GODOT" --headless --path "$ROOT" --script res://tools/write_licences.gd -- --out="$OUT/Contents/Resources/LICENSES.txt" > "$LOGS/licences.log" 2>&1
[ -s "$OUT/Contents/Resources/LICENSES.txt" ] || note "the licence texts were not written ($LOGS/licences.log)"
xattr -cr "$OUT" 2>/dev/null
codesign --force --deep --sign - "$OUT" >"$LOGS/sign.log" 2>&1 && codesign --verify --deep --strict "$OUT" >>"$LOGS/sign.log" 2>&1 || die "the app could not be signed" "$LOGS/sign.log"
note "$(du -sh "$OUT" | awk '{print $1}')"
took
echo "$key" > build/built_for
fi

# ---- 6. does it start? then install it
say "6 of 6  Start it once from its own files, then install it"
T0=$SECONDS
note "its window opens, loads the night and closes by itself"
rm -rf "$WORK/first"; mkdir -p "$WORK/first/Library/Application Support/UmbralReaches"      # (without it the engine cannot keep its shaders)
# The world is built when its own report is in the log ("REALM_PROF"). The app is asked to quit then, and is not waited for: on 24 Dec it
# had built the world in 85 s and then never closed, and the whole install hung on that.
HOME="$WORK/first" "$OUT/Contents/MacOS/$NAME" -- --boot-only > "$LOGS/first_start.log" 2>&1 &
game=$!
ok=0
while [ $((SECONDS - T0)) -lt 420 ]; do
	sleep 2
	[ $(( (SECONDS - T0) % 10 )) -lt 2 ] && printf '.'
	grep -qaE 'BOOT playable_ms|^REALM_PROF' "$LOGS/first_start.log" && { ok=1; break; }
	kill -0 $game 2>/dev/null || break
done
echo
grep -qaE 'BOOT playable_ms|^REALM_PROF' "$LOGS/first_start.log" && ok=1
[ $ok = 1 ] && note "the world stood after $((SECONDS - T0)) s"
for n in 1 2 3 4 5 6 7 8 9 10; do kill -0 $game 2>/dev/null || break; sleep 1; done
kill $game 2>/dev/null; sleep 1; kill -9 $game 2>/dev/null; wait $game 2>/dev/null
[ $ok = 1 ] || die "the app was built (build/macos) but did not start, so the installed one was left alone" "$LOGS/first_start.log"
while pgrep -f "$APP/Contents/MacOS/" >/dev/null 2>&1; do note "the game is open: close it, then press Return here"; read -r _; done
rm -rf "$APP" && mv "$OUT" "$APP" || die "it could not be moved into Applications; the app is in $ROOT/build/macos"
[ -e "$HOME/Desktop/$NAME.app" ] && [ ! -L "$HOME/Desktop/$NAME.app" ] || ln -sfn "$APP" "$HOME/Desktop/$NAME.app"
rm -rf "$WORK"
say "READY: $NAME is in Applications and on the Desktop ($(date '+%H:%M'))"
[ "$PUSH" = failed ] && note "The upload to GitHub still has to be done: start this again later, the rest is skipped."
[ "${DEPLOY_OPEN:-1}" = 1 ] && open "$APP"
exit 0
