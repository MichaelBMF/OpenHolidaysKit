#!/bin/sh
set -eu

cd "$(dirname "$0")/.."
destination=swift/Sources/OpenHolidaysKit/Resources/data
mkdir -p "$destination"
for file in "$destination"/*.json; do
    [ -f "$file" ] || continue
    [ -f "data/core/${file##*/}" ] || rm "$file"
done
for file in data/core/*.json; do
    [ -f "$file" ] || continue
    cp "$file" "$destination/"
done
