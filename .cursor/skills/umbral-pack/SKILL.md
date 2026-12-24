---
name: umbral-pack
description: Pack script, shader, and player changes into the playable app without rebaking scenes. Use when the user says deploy, pack, ship, play, relaunch, or after visual/gameplay edits they will test.
---

# Pack

**Always put the playable build on the Desktop** when done (Windows or Mac). Do not leave it only under `build/`.

## Windows (on the Windows machine; this checkout is a Mac)

```powershell
godot --headless --path . --import --quit
godot --headless --path . --export-release "Windows" "build/windows/UmbralReaches.exe"
$desk = [Environment]::GetFolderPath("Desktop")
New-Item -ItemType Directory -Force -Path "$desk\Umbral Reaches" | Out-Null
Copy-Item "build\windows\UmbralReaches.exe" "$desk\Umbral Reaches\UmbralReaches.exe" -Force
```

Play from `Desktop\Umbral Reaches\UmbralReaches.exe`. Quote the Desktop copy time.

## Mac app: one command (24 Dec)

`tools/deploy_mac.sh` does the whole of it and says where it stopped: pushes the branch (`--no-push` leaves it out), fetches Godot 4.7.2's
export templates once (checked against Godot's own checksum), imports, prunes and bakes the Realm (skipped when nothing it is made from has
changed; `--rebake` forces it), exports the `macOS` preset in a window (its shaders baked for Metal; again headless without them if that
fails), writes `LICENSES.txt` into the bundle, signs it for this Mac, starts it once from its own pack in a home folder of its own, and only
then replaces `/Applications/Umbral Reaches.app` and links it on the Desktop. Logs: `build/deploy_logs`. Luke starts it by double-clicking
`~/Developer/Deploy Umbral Reaches.command`. On 24 Dec there was no app left in Applications to swap a pack into, which is all the route
below can do; use that one only for a quick swap of the pack into an app this script has installed (an export pack of the `macOS` preset).

## Mac app: swapping the pack

The owner plays `/Applications/Umbral Reaches.app`. (Moved from ~/Downloads/UmbralReaches on 24 Nov: macOS had wedged that path, and every Cmd+Q there left a dead "Running in Background" Dock tile; copies at any other path quit cleanly. Never move it back.) That bundle loads a **Linux** `.pck`, not a macOS export. After visual or gameplay changes, pack — do not ask them to run from the editor. Also copy/symlink the playable onto the Desktop when packing on Mac.

## Do not

- Headless-rebake `world/main.tscn` (wipes MultiMesh AABBs).
- Rewrite the Mach-O by hand. Godot already signed the binary; later `lipo`/strip/rezip breaks Gatekeeper. (The `macOS` preset is exported by `tools/deploy_mac.sh` only.)
- `pkill` the owner's Godot editor.
- Rebake just to ship a script, shader, or player change.

## Realm cache (before packing)

Dev and test runs no longer write `res://art/realm_cache/` (r30): misses go to `user://realm_cache/`.
Only a run with `-- --bake-cache` writes the shipped cache and its `_salts.bin`. Before a pack that
follows generator edits (RockKit, TreeGen, flora, lore, ...), prune the stale entries, then bake:

```sh
HOME=${TMPDIR:-/tmp}/bake_home godot --headless --path . res://zz/storage_cache.tscn -- --prune
# the game's night: WINDOWED, with the loading screen, so the Realm streams (RealmStream) as it does in play. The placement
# cache keys on `--stream` and the far wayside cells' generators run after the cover, so a headless bake alone leaves every
# shipped launch cold (150+ s on the first start after an update): bake_cache drains the stream before it quits.
tools/run_capture.sh godot --path . res://zz/bake_cache.tscn -- --bake-cache --loading
# the tests' night (everything built where it stands): optional, for a pack that is also run headless
HOME=${TMPDIR:-/tmp}/bake_home godot --headless --path . res://zz/realm_walks.tscn -- --bake-cache --save-dir=${TMPDIR:-/tmp}/bake_saves
```

The export ships what the bake wrote: the `export_filter="all_resources"` presets take every `.res` under `art/realm_cache/`, and
`include_filter` adds its `.bin` entries and `_salts.bin` (the folder is gitignored: it exists only on the machine that baked it, and
the pack ships whatever it holds, stale or not; bake after the LAST code change, since the placement entries key on every script
under `core/world`, `core/life`, `core/enemy` and the Ossuary). Check a baked pack's first launch: `LOADING` should print
`PCACHE { ... "hit" ... }` for all four passes and `FLORA cached`, never `miss`.

Any scene that builds the Realm (and streams the Ossuary) bakes what it builds; `storage_cache`
(no flag) reports what is left stale or duplicated. The bake holds the land (heights and the meshes' splat:
`land|heights`, `land|meshes`), the flora's placement, RockKit's meshes and convex hulls (`hull|*`), trees, chunk
splits and the nav. A packed build that finds them all is playable in ~15 s on this Mac; to time one, put the
release binary beside the pack under the same name (a release binary refuses `--main-pack`) and run it with
`--headless -- --boot-only` (prints `BOOT playable_ms`). (Since 9 Dec every other harness flag is ignored in a release build; `MainHarness.wanted` lets `--boot-only` through.)

## Pack

Gate first: `tools/run_tests.sh` must end `ALL n PASS` (each test runs in a scratch HOME; never against the owner's saves).

```sh
godot --headless --path . --import --quit
godot --headless --path . --export-pack "Linux" "/tmp/Umbral Reaches.pck"
cp "/tmp/Umbral Reaches.pck" "/Applications/Umbral Reaches.app/Contents/Resources/Umbral Reaches.pck"
codesign --force --deep --sign - "/Applications/Umbral Reaches.app"
touch "/Applications/Umbral Reaches.app"
date "+%H:%M:%S"
```

Godot is `/opt/homebrew/bin/godot` or `/Applications/Godot.app/Contents/MacOS/Godot`. Bundle id: `com.umbralreaches.prototype`.

## After pack

Tell them to **quit and relaunch**. Quote the Finder timestamp from `date`. Finder can keep an old icon for a bit — say so.

`godot --check-only` hangs. Do not use it to validate the pack.
