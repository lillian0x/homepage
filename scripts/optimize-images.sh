#!/usr/bin/env bash
set -euo pipefail

find assets content/articles -type f \
	! -name "*.generated.*" \
	! -name "favicon.png" \
	\( -iname "*.png" -o -iname "*.jpg" -o -iname "*.jpeg" \) | while read -r src; do
	webp="${src}.generated.webp"
	avif="${src}.generated.avif"

	if [ ! -f "$webp" ] || [ "$src" -nt "$webp" ]; then
		cwebp -q 82 -quiet "$src" -o "$webp"
	fi

	if [ ! -f "$avif" ] || [ "$src" -nt "$avif" ]; then
		avifenc -q 65 -s 6 "$src" "$avif" >/dev/null
	fi
done
