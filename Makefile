# Native JavaScript snapshot build and installation.
SNAPSHOT_NAME = pdp10-js
LAUNCHER_NAME = pdp10-js
SNAPSHOT_FILES = browser-storage.js disk-cgi.c node.js pdp10.js fpp10.js io.js boot.js vt52.js pdp10.html pdp10.svg boot.mac latrobe_ki10.jpg README.md TODO.md assets diags

define LAUNCHER
#!/bin/sh
set -eu
bin=$$(CDPATH= cd -- "$$(dirname -- "$$0")" && pwd -P)
if [ "$${1:-}" = --batch ]; then
    [ "$$#" -eq 2 ] || exit 2
    exec "$$bin/p10run-js" pdp10-js "$$2"
fi
exec node "$$bin/../share/pdp10-js/node.js" "$$@"
endef
export LAUNCHER

# Both targets validate an isolated snapshot; only install publishes it.
.PHONY: all check install
all: check

PYTHON ?= python3
NODE ?= node
TMPDIR ?= $(HOME)/tmp
PDP10_INSTALL_PRIV ?= auto
DOAS ?= doas
SUDO ?= sudo
export TMPDIR PDP10_PREFIX PDP10_INSTALL_PRIV DOAS SUDO
export SNAPSHOT_FILES SNAPSHOT_NAME LAUNCHER_NAME NODE

# Publication is the only operation eligible for privilege escalation.
define PUBLISH
import os, shutil, sys, tempfile
from pathlib import Path
src, launcher, prefix = map(Path, sys.argv[1:4])
name, command = sys.argv[4:6]
share, bin_dir = prefix / "share", prefix / "bin"
alias = share / name
if alias.exists() and not alias.is_symlink():
    raise SystemExit("refusing to replace non-symlink " + str(alias))
share.mkdir(parents=True, exist_ok=True)
bin_dir.mkdir(parents=True, exist_ok=True)
dest = Path(tempfile.mkdtemp(prefix=name + ".", dir=share))
try:
    shutil.copytree(src, dest, dirs_exist_ok=True, symlinks=True)
    dest.chmod(0o755)
    with tempfile.TemporaryDirectory(prefix=".install.", dir=bin_dir) as tmp:
        binary = Path(tmp) / command
        shutil.copyfile(launcher, binary)
        binary.chmod(0o755)
        with tempfile.TemporaryDirectory(prefix=".snapshot-alias.", dir=share) as links:
            link = Path(links) / "link"
            link.symlink_to(dest.name)
            os.replace(binary, bin_dir / command)
            os.replace(link, alias)
except BaseException:
    if not alias.is_symlink() or os.readlink(alias) != dest.name:
        shutil.rmtree(dest)
    raise
print("Installed source snapshot:", dest)
endef
export PUBLISH

define BUILD
import os, shlex, shutil, subprocess, sys, tempfile
from pathlib import Path
env = os.environ
root = Path.cwd()
tmp = Path(env["TMPDIR"])
tmp.mkdir(parents=True, exist_ok=True)
install = sys.argv[1] == "install"
prefix = Path(env.get("PDP10_PREFIX", "")).absolute()
if install and not env.get("PDP10_PREFIX"):
    raise SystemExit("set PDP10_PREFIX")
mode = env["PDP10_INSTALL_PRIV"]
if mode not in ("auto", "always", "never"):
    raise SystemExit("PDP10_INSTALL_PRIV must be auto, always or never")

def writable(path):
    while not path.exists() and not path.is_symlink():
        path = path.parent
    if path.is_symlink():
        path = path.parent
    if path.is_dir():
        return os.access(path, os.W_OK | os.X_OK)
    return os.access(path, os.W_OK) and os.access(path.parent, os.W_OK | os.X_OK)

def privilege():
    paths = (prefix / "share", prefix / "bin", prefix / "bin" / env["LAUNCHER_NAME"])
    need = not all(map(writable, paths))
    if mode == "never" and need:
        raise SystemExit("installation destination is not writable")
    if os.geteuid() == 0 or mode == "never" or (mode == "auto" and not need):
        return []
    providers = [shlex.split(env[key]) for key in ("DOAS", "SUDO")]
    providers = [p for p in providers if p and shutil.which(p[0])]
    for options in (["-n"], []):
        for provider in providers:
            cmd = provider + options
            kw = {"stderr": subprocess.DEVNULL} if options else {}
            if subprocess.run(cmd + ["true"], **kw).returncode == 0:
                return cmd
    raise SystemExit("installation requires authorized doas or sudo")

with tempfile.TemporaryDirectory(prefix=env["SNAPSHOT_NAME"] + ".", dir=tmp) as directory:
    work = Path(directory)
    snapshot = work / "snapshot"
    snapshot.mkdir()
    for name in env["SNAPSHOT_FILES"].split():
        src, dst = root / name, snapshot / name
        dst.parent.mkdir(parents=True, exist_ok=True)
        if src.is_dir():
            shutil.copytree(src, dst, symlinks=True)
        else:
            shutil.copy2(src, dst)
    if (root / ".git").exists():
        marker = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True)
        if subprocess.run(["git", "diff", "--quiet", "HEAD", "--"]).returncode:
            marker += "modified\n"
    else:
        marker = (root / "SOURCE-COMMIT.txt").read_text()
    (snapshot / "SOURCE-COMMIT.txt").write_text(marker)
    for path in sorted(snapshot.rglob("*.js")):
        subprocess.run([env["NODE"], "--check", str(path)], check=True)
    if install:
        launcher = work / "launcher"
        launcher.write_text(env["LAUNCHER"] + "\n")
        subprocess.run(privilege() + [sys.executable, "-c", env["PUBLISH"],
            str(snapshot), str(launcher), str(prefix),
            env["SNAPSHOT_NAME"], env["LAUNCHER_NAME"]], check=True)
        subprocess.run([str(prefix / "bin" / env["LAUNCHER_NAME"]), "--help"], check=True)
endef
export BUILD

check install:
	@$(PYTHON) -c "$$BUILD" "$@"
