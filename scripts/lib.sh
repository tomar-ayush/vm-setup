#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
[[ $EUID -eq 0 ]] || { echo "Run this script with sudo." >&2; exit 1; }
[[ -f "$ROOT/setup.conf" ]] || { echo "Copy setup.conf.example to setup.conf and fill it in." >&2; exit 1; }
source "$ROOT/setup.conf"
export DEBIAN_FRONTEND=noninteractive

step() { printf '\n==> %s\n' "$*"; }
fail() { echo "$*" >&2; exit 1; }
need() {
  local name
  for name in "$@"; do
    [[ -n "${!name:-}" ]] || fail "Set $name in setup.conf."
  done
}
install_packages() {
  apt-get update -q
  apt-get install -y -q "$@"
}
