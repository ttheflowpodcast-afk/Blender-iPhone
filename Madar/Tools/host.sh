#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
: "${BLENDER:?Set BLENDER to the Blender 5.2 executable}"
mkdir -p build
export MADAR_CASE=$(mktemp -d "${TMPDIR:-/tmp}/madar.XXXXXXXX")
export HOME="$MADAR_CASE" XDG_RUNTIME_DIR="$MADAR_CASE" LIBGL_ALWAYS_SOFTWARE=1
echo "$MADAR_CASE"
echo "$MADAR_CASE" >build/madar-last
if [[ "${MADAR_KIT:-0}" == 1 ]]; then
  scripts="$MADAR_PACKAGE/Assets/5.2/scripts"
else
  scripts="$PWD/build/madar-test"
  mkdir -p "$scripts/startup"
  ln -sfn "$PWD/Madar/Engine" "$scripts/startup/madar"
  bash Madar/Tools/wire.sh
fi
flags=(-t 3 --disable-autoexec --python-exit-code 1)
"$BLENDER" -b --factory-startup "${flags[@]}" -P Madar/Tests/fixture.py
dir="$HOME/Documents/Madar/Projects/أرشيف تجريبي"
mkdir -p "$dir"
cp "$MADAR_CASE/أرشيف تجريبي/"{Input.blend,لون.png} "$dir/"
shasum -a 256 "$MADAR_CASE/أرشيف تجريبي/Input.blend" "$dir/Input.blend" "$dir/لون.png" >"$HOME/original.sha"
mkdir -p "$HOME/Documents/Madar/Inbox"
cp Madar/Resources/Kora.blend "$HOME/Documents/Madar/Inbox/"
python3 - <<'ZIP'
from pathlib import Path
import zipfile,os
base=Path.home()/'Documents/Madar'
with zipfile.ZipFile(base/'Inbox'/'Multiple.zip','w') as z:
    for name in ['One.blend','Two.blend']:
        z.write(base/'Projects/أرشيف تجريبي/Input.blend','أرشيف/'+name)
    z.write(base/'Projects/أرشيف تجريبي/لون.png','أرشيف/لون.png')
ZIP
export BLENDER_USER_SCRIPTS="$scripts"
timeout 180 xvfb-run -a -s "-screen 0 ${SIZE:-390x844}x24 -nolisten tcp" "$BLENDER" "${flags[@]}" --python-expr "import sys;sys.path.insert(0,'$PWD/Madar/Tests')" -P Madar/Tests/event_loop.py
unset BLENDER_USER_SCRIPTS
shasum -a 256 -c "$HOME/original.sha"
"$BLENDER" -b "${flags[@]}" "$dir/RoundTrip.blend" -P Madar/Tests/reopen.py
