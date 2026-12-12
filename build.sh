#!/bin/sh
# Build the host component and install into the selected PDP-10 prefix.
# PDP10_INSTALL_PRIV=auto|always|never controls installation privileges.
set -efu
root=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
PDP10_PREFIX=${PDP10_PREFIX:-/usr/local}
SUDO=${SUDO-sudo}
case "$PDP10_PREFIX" in /*) ;; *) PDP10_PREFIX="$PWD/$PDP10_PREFIX" ;; esac
export PDP10_PREFIX
: "${TMPDIR:=$HOME/tmp}"
export TMPDIR

p10_path_writable()
{
    p10_path=$1
    # A missing destination inherits the access of its nearest parent.
    while [ ! -e "$p10_path" ] && [ ! -L "$p10_path" ]; do
        p10_parent=$(dirname "$p10_path")
        [ "$p10_parent" != "$p10_path" ] || return 1
        p10_path=$p10_parent
    done
    if [ -d "$p10_path" ]; then
        [ -w "$p10_path" ] && [ -x "$p10_path" ]
    elif [ -L "$p10_path" ]; then
        [ -w "$(dirname "$p10_path")" ] && [ -x "$(dirname "$p10_path")" ]
    else
        [ -w "$p10_path" ] && [ -w "$(dirname "$p10_path")" ] &&
            [ -x "$(dirname "$p10_path")" ]
    fi
}

p10_install_select()
{
    p10_elevate=
    p10_need=no
    case "${PDP10_INSTALL_PRIV:-auto}" in
        auto)
            for p10_dest do
                if ! p10_path_writable "$p10_dest"; then
                    p10_need=yes
                    break
                fi
            done ;;
        always) p10_need=yes ;;
        never)
            for p10_dest do
                if ! p10_path_writable "$p10_dest"; then
                    printf 'Installation destination is not writable: %s\n' "$p10_dest" >&2
                    return 1
                fi
            done ;;
        *) echo "PDP10_INSTALL_PRIV must be auto, always or never" >&2
           return 2 ;;
    esac
    [ "$p10_need" = yes ] && [ "$(id -u)" != 0 ] || return 0
    # Allow fixed options such as -S. Globbing is disabled above.
    set -- $SUDO
    if [ "$#" -eq 0 ] || ! command -v "$1" >/dev/null 2>&1; then
        echo "Installation requires a valid SUDO command" >&2
        return 1
    fi
    p10_elevate=$SUDO
}

p10_install_run()
{
    if [ -n "${p10_elevate:-}" ]; then
        $p10_elevate "$@"
    else
        "$@"
    fi
}

p10_install_bin()
{
    p10_bin_dir=$PDP10_PREFIX/bin
    p10_install_select "$p10_bin_dir" "$p10_bin_dir/$2"
    # Replace atomically rather than changing a hardlinked prior binary.
    p10_install_run sh -eu -c '
        mkdir -p "$1"
        tmp=$(mktemp "$1/.$3-v1.XXXXXXXX")
        trap '\''rm -f "$tmp"'\'' EXIT HUP INT TERM
        install -m 755 "$2" "$tmp"
        mv -f "$tmp" "$1/$3"
    ' sh "$p10_bin_dir" "$1" "$2"
}

# Publish a fully prepared, unprivileged snapshot; the alias is switched
# atomically after copying. Python is already needed by snapshot callers.
p10_install_snapshot()
{
    p10_share=$PDP10_PREFIX/share
    # Snapshot aliases are replaced, so only their parent needs writing.
    p10_install_select "$p10_share"
    # Leave stdin available to sudo -S.
    p10_install_run python3 -c '
import os, shutil, sys, tempfile
from pathlib import Path
src, share = map(Path, sys.argv[1:3])
alias = share / sys.argv[3]
share.mkdir(parents=True, exist_ok=True)
if alias.exists() and not alias.is_symlink():
    raise SystemExit("refusing to replace non-symlink " + str(alias))
dest = Path(tempfile.mkdtemp(prefix=sys.argv[3] + "-v1.", dir=share))
try:
    shutil.copytree(src, dest, dirs_exist_ok=True, symlinks=True)
    dest.chmod(0o755)
    with tempfile.TemporaryDirectory(prefix=".snapshot-alias-v1.", dir=share) as tmp:
        link = Path(tmp) / "link"
        link.symlink_to(dest.name)
        os.replace(link, alias)
except BaseException:
    shutil.rmtree(dest)
    raise
print("Installed source snapshot:", dest)
    ' "$1" "$p10_share" "$2"
}

mkdir -p "$TMPDIR"
: "${JOBS:=2}"
case "$JOBS" in ''|*[!0-9]*|0) echo "invalid JOBS" >&2; exit 2;; esac
command -v node >/dev/null
cd "$root"
for name in node.js pdp10.js fpp10.js io.js boot.js vt52.js; do
    node --check "$name"
done
dest=$(mktemp -d "$TMPDIR/pdp10-js-v1.XXXXXXXX")
# Retain the native and browser cores and bundled diagnostics.
for name in node.js pdp10.js fpp10.js io.js boot.js vt52.js pdp10.html pdp10.svg boot.mac latrobe_ki10.jpg README.md TODO.md assets diags; do
    cp -R "$name" "$dest/"
done
git rev-parse HEAD > "$dest/UPSTREAM-COMMIT-v1.txt"
p10_install_snapshot "$dest" pdp10-js
rm -rf "$dest"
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

p10_install_bin "$launcher" pdp10-js
rm -f "$launcher"
"$PDP10_PREFIX/bin/pdp10-js" --help
