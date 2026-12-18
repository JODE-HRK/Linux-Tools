#!/usr/bin/env bash
# Install Linux-Tools.
#   ./install.sh                  all tools into ~/.local/bin (or /usr/local/bin when run with sudo)
#   ./install.sh gpu bgrun        only some tools
#   ./install.sh --link           symlink instead of copy, so `git pull` updates them
#   ./install.sh --prefix DIR     install somewhere else
#   ./install.sh --uninstall      remove them again
# One line, without cloning:
#   curl -fsSL https://raw.githubusercontent.com/JODE-HRK/Linux-Tools/main/install.sh | bash
set -euo pipefail

REPO_TARBALL="https://github.com/JODE-HRK/Linux-Tools/archive/refs/heads/main.tar.gz"
if [ "$(id -u)" -eq 0 ]; then prefix=/usr/local/bin; else prefix="$HOME/.local/bin"; fi
mode=copy
uninstall=0
tools=()

while [ $# -gt 0 ]; do
  case "$1" in
    --prefix) prefix="$2"; shift 2 ;;
    --prefix=*) prefix="${1#*=}"; shift ;;
    --link) mode="link"; shift ;;
    --uninstall) uninstall=1; shift ;;
    -h|--help) sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) echo "unknown option: $1" >&2; exit 2 ;;
    *) tools+=("$1"); shift ;;
  esac
done

# Find the tools: next to this script, or download them (curl | bash).
src=""
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd || true)"
if [ -n "$here" ] && [ -d "$here/bin" ]; then
  src="$here/bin"
elif [ "$uninstall" -eq 0 ]; then
  [ "$mode" = link ] && { echo "--link needs a cloned repository" >&2; exit 2; }
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT
  echo "Downloading Linux-Tools…"
  if command -v curl >/dev/null; then curl -fsSL "$REPO_TARBALL" | tar -xz -C "$tmp"
  else wget -qO- "$REPO_TARBALL" | tar -xz -C "$tmp"; fi
  src="$(echo "$tmp"/*/bin)"
fi

if [ ${#tools[@]} -eq 0 ]; then
  if [ -n "$src" ]; then
    for f in "$src"/*; do tools+=("$(basename "$f")"); done
  else
    tools=(autorun bgrun cleanup diskuse dupes extract gpu mirror netcheck notify onchange portwho snapback sysinfo usermgr)
  fi
fi

if [ "$uninstall" -eq 1 ]; then
  for t in "${tools[@]}"; do
    if [ -e "$prefix/$t" ] || [ -L "$prefix/$t" ]; then rm -f "$prefix/$t"; echo "removed $prefix/$t"; fi
  done
  exit 0
fi

command -v python3 >/dev/null || { echo "python3 is required (3.8 or newer)" >&2; exit 1; }
python3 -c 'import sys; sys.exit(sys.version_info < (3, 8))' || { echo "python3 is too old: 3.8 or newer is required" >&2; exit 1; }

mkdir -p "$prefix"
for t in "${tools[@]}"; do
  [ -f "$src/$t" ] || { echo "no such tool: $t (available: $(ls "$src" | tr '\n' ' '))" >&2; exit 1; }
  if [ "$mode" = link ]; then ln -sf "$src/$t" "$prefix/$t"; else install -m 0755 "$src/$t" "$prefix/$t"; fi
done
echo "✓ installed ${#tools[@]} tool(s) into $prefix: ${tools[*]}"

case ":$PATH:" in
  *":$prefix:"*) ;;
  *) echo
     echo "Note: $prefix is not on your PATH yet. Add it with:"
     echo "  echo 'export PATH=\"$prefix:\$PATH\"' >> ~/.bashrc && source ~/.bashrc" ;;
esac
echo "Try:  sysinfo   ·   every tool has --help"
