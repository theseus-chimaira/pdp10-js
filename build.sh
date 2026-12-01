#!/bin/sh
# Build the host component and install into the selected PDP-10 prefix.
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
: "${PDP10_PREFIX:?set PDP10_PREFIX}"
export PDP10_PREFIX
: "${TMPDIR:=$HOME/tmp}"
export TMPDIR
mkdir -p "$TMPDIR" "$PDP10_PREFIX/bin"
: "${JOBS:=2}"
case "$JOBS" in ''|*[!0-9]*|0) echo "invalid JOBS" >&2; exit 2;; esac
command -v node >/dev/null
cd "$root"
mkdir -p "$PDP10_PREFIX/share"
for name in node.js pdp10.js fpp10.js io.js boot.js vt52.js; do
    node --check "$name"
done
dest=$(mktemp -d "$PDP10_PREFIX/share/pdp10-js-v1.XXXXXXXX")
# Retain the native and browser cores and bundled diagnostics.
for name in node.js pdp10.js fpp10.js io.js boot.js vt52.js pdp10.html pdp10.svg boot.mac latrobe_ki10.jpg README.md TODO.md assets diags; do
    cp -R "$name" "$dest/"
done
git rev-parse HEAD > "$dest/UPSTREAM-COMMIT-v1.txt"
alias="$PDP10_PREFIX/share/pdp10-js"
if [ -e "$alias" ] && [ ! -L "$alias" ]; then
    echo "refusing to replace non-symlink $alias" >&2; exit 1
fi
# os.replace renames a symlink itself, never a directory it refers to.
python3 - "$alias" "$dest" <<'PYJS'
import os, sys, tempfile
from pathlib import Path
alias, dest = map(Path, sys.argv[1:])
with tempfile.TemporaryDirectory(prefix=".pdp10-js-alias-v1.", dir=alias.parent) as tmp:
    link = Path(tmp) / "link"
    link.symlink_to(dest.name)
    os.replace(link, alias)
PYJS
launcher=$(mktemp "$TMPDIR/pdp10-js-launcher-v1.XXXXXXXX")
cat > "$launcher" <<'EOF'
#!/bin/sh
set -eu
bin=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
if [ "${1:-}" = --batch ]; then
    [ "$#" -eq 2 ] || exit 2
    exec "$bin/p10run-js-v1" pdp10-js "$2"
fi
exec node "$bin/../share/pdp10-js/node.js" "$@"
EOF
install_bin()
{
    dest="$PDP10_PREFIX/bin/$2"
    tmp=$(mktemp "$PDP10_PREFIX/bin/.$2-v1.XXXXXXXX")
    if install -m 755 "$1" "$tmp" && mv -f "$tmp" "$dest"; then
        return 0
    fi
    rm -f "$tmp"
    return 1
}
install_bin "$launcher" pdp10-js
rm -f "$launcher"
"$PDP10_PREFIX/bin/pdp10-js" --help
