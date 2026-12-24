#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DEST="$REPO_DIR/app/src/main/assets/bundled_components"
RELEASE_URL="${COMPONENTS_URL:-https://github.com/jaredgei/wow-forever-android/releases/download/components-v1}"
FILES=(
    proton-11.0-90624-arm64ec.wcp
    dxvk-2.4.1-wow-aarch64-test.wcp
    turnip-wow-scheduler-test.zip
    turnip-V32-RP6sched.zip
    Turnip_Gen8_V38.zip
    dxvk-2.7.1-arm64x-dm.wcp
)

mkdir -p "$DEST"
for f in "${FILES[@]}"; do
    if [ -s "$DEST/$f" ]; then
        echo "have $f"
    elif [ -n "${1:-}" ] && [ -s "$1/$f" ]; then
        cp "$1/$f" "$DEST/$f"
        echo "copied $f"
    else
        case "$f" in
            turnip-V32-RP6sched.zip) url="https://raw.githubusercontent.com/arusiasotto/wow-forever-a840/main/driver/$f" ;;
            Turnip_Gen8_V38.zip) url="https://downloads.gamenative.app/drivers/$f" ;;
            dxvk-2.7.1-arm64x-dm.wcp) url="https://github.com/Dmage22/dxvk/releases/download/dxvk-2.7.1-standard-arm64x-4/$f" ;;
            *) url="$RELEASE_URL/$f" ;;
        esac
        curl -fL --retry 3 -o "$DEST/$f.part" "$url"
        mv "$DEST/$f.part" "$DEST/$f"
        echo "downloaded $f"
    fi
done

(cd "$DEST" && shasum -a 256 -c "$REPO_DIR/tools/components.sha256")
