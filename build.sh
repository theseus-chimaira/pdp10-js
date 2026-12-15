#!/bin/sh
# Check and install the shared browser/Node emulator without compiling it.
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
: "${PDP10_PREFIX:?set PDP10_PREFIX}"
case "$PDP10_PREFIX" in /*) ;; *) PDP10_PREFIX="$PWD/$PDP10_PREFIX" ;; esac
export PDP10_PREFIX
: "${TMPDIR:=$HOME/tmp}"
export TMPDIR
. "$root/install-priv.sh"

cd "$root"
command -v node >/dev/null
for name in node.js pdp10.js fpp10.js io.js boot.js vt52.js diags/*.js; do
    node --check "$name"
done

set -f
mkdir -p "$TMPDIR"
work=$(mktemp -d "$TMPDIR/pdp10-js.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM
mkdir "$work/snapshot"
for name in node.js pdp10.js fpp10.js io.js boot.js vt52.js pdp10.html pdp10.svg boot.mac latrobe_ki10.jpg README.md TODO.md assets diags; do
    cp -R "$name" "$work/snapshot/"
done
git rev-parse HEAD > "$work/snapshot/SOURCE-COMMIT.txt"
# Do not identify an uncommitted source snapshot as a pristine commit.
if ! git diff --quiet HEAD --; then
    printf 'modified\n' >> "$work/snapshot/SOURCE-COMMIT.txt"
fi
cat > "$work/launcher" <<'EOF'
#!/bin/sh
set -eu
bin=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
if [ "${1:-}" = --batch ]; then
    [ "$#" -eq 2 ] || exit 2
    exec "$bin/p10run-js" pdp10-js "$2"
fi
exec node "$bin/../share/pdp10-js/node.js" "$@"
EOF
p10_install_snapshot "$work/snapshot" pdp10-js
p10_install_bin "$work/launcher" pdp10-js
"$PDP10_PREFIX/bin/pdp10-js" --help
