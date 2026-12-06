#!/usr/bin/env bash
set -euo pipefail

# すでに .generated.* のファイルは除外しつつ、PNG / JPG / JPEG を変換
find assets content/articles -type f \
	! -name "*.generated.*" \
	\( -iname "*.png" -o -iname "*.jpg" -o -iname "*.jpeg" \) | while read -r src; do
	base="${src%.*}"
	webp="${base}.generated.webp"
	avif="${base}.generated.avif"

	if [ ! -f "$webp" ] || [ "$src" -nt "$webp" ]; then
		cwebp -q 82 -quiet "$src" -o "$webp"
	fi

	if [ ! -f "$avif" ] || [ "$src" -nt "$avif" ]; then
		avifenc -q 65 -s 6 "$src" "$avif" >/dev/null
	fi
done
