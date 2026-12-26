#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIST_DIR="${DIST_DIR:-$ROOT/dist}"
BIN_PATH="${BIN_PATH:-$(cd "$ROOT" && swift build -c release --show-bin-path)/axiligence}"
ARCH="${ARCH:-$(uname -m)}"
OUT_NAME="${OUT_NAME:-axiligence-macos-${ARCH}}"

mkdir -p "$DIST_DIR"
cp "$BIN_PATH" "$DIST_DIR/$OUT_NAME"
chmod +x "$DIST_DIR/$OUT_NAME"
ln -sf "$OUT_NAME" "$DIST_DIR/seldon-macos-$ARCH"

echo "$DIST_DIR/$OUT_NAME"
