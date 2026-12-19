#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TEMP_DIR=$(mktemp -d)
trap 'rm -rf "$TEMP_DIR"' EXIT

export HOME="$TEMP_DIR/home"
export XDG_DATA_HOME="$TEMP_DIR/data"
export A16_LOCAL_INSTALL_ARGS="$TEMP_DIR/installer-args"
mkdir -p "$HOME" "$XDG_DATA_HOME/a16een/source/scripts"

cat > "$XDG_DATA_HOME/a16een/source/scripts/install.sh" <<'FIXTURE'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$@" > "$A16_LOCAL_INSTALL_ARGS"
FIXTURE
chmod +x "$XDG_DATA_HOME/a16een/source/scripts/install.sh"

bash "$ROOT_DIR/scripts/a16een" -ul >/dev/null
expected=$'--non-interactive\n--deploy-only'
[[ "$(cat "$A16_LOCAL_INSTALL_ARGS")" == "$expected" ]]

bash "$ROOT_DIR/scripts/a16een" update local >/dev/null
[[ "$(cat "$A16_LOCAL_INSTALL_ARGS")" == "$expected" ]]

echo "A16EEN local update CLI tests passed."
