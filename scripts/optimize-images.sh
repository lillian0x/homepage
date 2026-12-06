#!/usr/bin/env bash
set -euo pipefail

find assets content/articles -type f \
	! -name "*.generated.*" \
	! -name "favicon.png" \
	\( -iname "*.png" -o -iname "*.jpg" -o -iname "*.jpeg" \) | while read -r src; do
	webp="${src}.generated.webp"
	avif="${src}.generated.avif"

	if [ ! -f "$webp" ] || [ "$src" -nt "$webp" ]; then
		magick "$src" -quality 82 "$webp"
	fi

	if [ ! -f "$avif" ] || [ "$src" -nt "$avif" ]; then
		magick "$src" -quality 65 "$avif"
	fi
done
