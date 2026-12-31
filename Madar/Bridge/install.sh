#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
dest="$HOME/.local/share/madar-bridge"
python3 -m venv "$dest"
"$dest/bin/python" -m pip install 'keyring==25.6.0'
cp madar-mcp-bridge "$dest/bridge.py"
printf '#!/bin/sh\nexec "$HOME/.local/share/madar-bridge/bin/python" "$HOME/.local/share/madar-bridge/bridge.py" "$@"\n' > "$dest/madar-mcp-bridge"
chmod 700 "$dest/madar-mcp-bridge"
echo "$dest/madar-mcp-bridge"
