#!/usr/bin/env bash
# Runs every check of the repository, one package at a time (kind to laptops
# with little memory). Same checks as .github/workflows/ci.yml.
#   tool/check.sh            everything
#   tool/check.sh server web only those packages
set -euo pipefail
cd "$(dirname "$0")/.."

check_app() { flutter analyze && flutter test -j 4; }
check_node() { (cd "$1" && { [[ -d node_modules ]] || npm ci; } && npm run typecheck && npm test); }

packages=("$@")
[[ ${#packages[@]} -gt 0 ]] || packages=(app server web relay frontdoor)
for package in "${packages[@]}"; do
  echo "== $package"
  case "$package" in
    app) check_app ;;
    server | web | relay | frontdoor) check_node "$package" ;;
    *) echo "Unknown package: $package" >&2; exit 1 ;;
  esac
done
echo "All checks passed."
