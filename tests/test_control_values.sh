#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT_DIR/scripts/a16een-control"
TEMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TEMP_DIR"' EXIT

mkdir -p "$TEMP_DIR/bin" "$TEMP_DIR/home" "$TEMP_DIR/state"
export HOME="$TEMP_DIR/home"
export XDG_STATE_HOME="$TEMP_DIR/state"
export CONTROL_MARKER="$TEMP_DIR/control-actions.log"
export PATH="$TEMP_DIR/bin:$PATH"

cat > "$TEMP_DIR/bin/wpctl" <<'STUB'
#!/usr/bin/env bash
case "${1:-}" in
    get-volume) printf 'Volume: 0.55\n' ;;
    inspect) printf 'node.description = "Test Speakers"\n' ;;
    set-volume|set-mute) printf '%s\n' "$*" >> "$CONTROL_MARKER" ;;
    *) exit 2 ;;
esac
STUB
chmod +x "$TEMP_DIR/bin/wpctl"

cat > "$TEMP_DIR/bin/brightnessctl" <<'STUB'
#!/usr/bin/env bash
case "${1:-}" in
    get) printf '42\n' ;;
    max) printf '100\n' ;;
    set) printf '%s\n' "$*" >> "$CONTROL_MARKER" ;;
    *) exit 2 ;;
esac
STUB
chmod +x "$TEMP_DIR/bin/brightnessctl"

audio_status="$(bash "$SCRIPT" audio status)"
[[ "$audio_status" == "55 0" ]] || {
    echo "Expected audio status '55 0', got: $audio_status" >&2
    exit 1
}

brightness_status="$(bash "$SCRIPT" brightness status)"
[[ "$brightness_status" == "42" ]] || {
    echo "Expected brightness status '42', got: $brightness_status" >&2
    exit 1
}

bash "$SCRIPT" audio set 75
bash "$SCRIPT" brightness set 30
grep -qx 'set-volume @DEFAULT_AUDIO_SINK@ 75%' "$CONTROL_MARKER"
grep -qx 'set 30%' "$CONTROL_MARKER"

snapshot="$(bash "$SCRIPT" snapshot)"
grep -qx 'audio=55' <<< "$snapshot"
grep -qx 'audio_muted=0' <<< "$snapshot"
grep -qx 'brightness=42' <<< "$snapshot"

echo "A16EEN system control value tests passed."
