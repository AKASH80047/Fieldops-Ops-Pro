#!/bin/sh
set -eu

web_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
project_dir=$(dirname -- "$web_dir")

cd "$project_dir"
flutter build web --release --no-wasm-dry-run --output "$web_dir/dist" "$@"
