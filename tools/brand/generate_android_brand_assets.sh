#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
app_root="$repo_root/unknown"
mark="$app_root/assets/brand/maneeo/exact/maneeo-mark-exact.svg"
mono="$app_root/assets/brand/maneeo/exact/maneeo-mark-monochrome-exact.svg"
res="$app_root/android/app/src/main/res"
ios_icons="$app_root/ios/Runner/Assets.xcassets/AppIcon.appiconset"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

ivory='#F7F3E9'

chrome="${CHROME_BIN:-$(command -v google-chrome || command -v chromium || true)}"
if [[ -z "$chrome" ]]; then
  echo "A Chromium-based browser is required to render the canonical SVG accurately." >&2
  exit 1
fi

# ImageMagick 6 flattens this SVG's objectBoundingBox gradient. Chromium is the
# standards-compliant rasterization boundary; all later resizing stays lossless
# with respect to the approved vector geometry and colours.
"$chrome" --headless --no-sandbox --disable-gpu --hide-scrollbars \
  --default-background-color=00000000 --window-size=1774,887 \
  --screenshot="$tmp_dir/exact-mark.png" "file://$mark" >/dev/null 2>&1
mark_raster="$tmp_dir/exact-mark.png"

render_trimmed() {
  local source="$1"
  local width="$2"
  local output="$3"
  convert -background none "$source" -trim +repage -resize "${width}x" "$output"
}

place_on_canvas() {
  local source="$1"
  local canvas="$2"
  local mark_width="$3"
  local background="$4"
  local output="$5"
  render_trimmed "$source" "$mark_width" "$tmp_dir/trimmed.png"
  convert -size "${canvas}x${canvas}" "xc:${background}" \
    "$tmp_dir/trimmed.png" -gravity center -composite "$output"
}

mkdir -p "$app_root/assets/brand/maneeo/android" "$app_root/assets/brand/maneeo/store"

# Every platform derivative is rendered from the approved exact SVG. Never use
# screenshots, concept PNGs, or hand-edited raster files as generation inputs.
place_on_canvas "$mark_raster" 1152 650 none "$app_root/assets/brand/maneeo/android/maneeo-splash.png"
place_on_canvas "$mark_raster" 512 350 "$ivory" "$app_root/assets/brand/maneeo/store/maneeo-play-store-512.png"

# A transparent adaptive foreground; Android supplies the warm ivory background.
place_on_canvas "$mark_raster" 432 280 none "$tmp_dir/adaptive-432.png"

densities=(mdpi hdpi xhdpi xxhdpi xxxhdpi)
legacy_sizes=(48 72 96 144 192)
adaptive_sizes=(108 162 216 324 432)
notification_sizes=(24 36 48 72 96)

for index in "${!densities[@]}"; do
  density="${densities[$index]}"
  legacy_size="${legacy_sizes[$index]}"
  adaptive_size="${adaptive_sizes[$index]}"
  notification_size="${notification_sizes[$index]}"
  mkdir -p "$res/mipmap-$density" "$res/drawable-$density"

  convert "$app_root/assets/brand/maneeo/store/maneeo-play-store-512.png" \
    -resize "${legacy_size}x${legacy_size}" "$res/mipmap-$density/ic_launcher.png"
  cp "$res/mipmap-$density/ic_launcher.png" "$res/mipmap-$density/ic_launcher_round.png"

  convert "$tmp_dir/adaptive-432.png" -resize "${adaptive_size}x${adaptive_size}" \
    "$res/mipmap-$density/ic_launcher_foreground.png"

  # Notification icons must be a single opaque white silhouette on transparency.
  render_trimmed "$mono" "$((notification_size * 3 / 4))" "$tmp_dir/notification.png"
  convert -size "${notification_size}x${notification_size}" xc:none \
    "$tmp_dir/notification.png" -gravity center -composite \
    -channel RGB -fill white -colorize 100 +channel \
    "$res/drawable-$density/ic_stat_maneeo.png"
done

# iOS AppIcon assets use the same mark and safe-area ratio as the store icon.
place_on_canvas "$mark_raster" 1024 700 "$ivory" "$tmp_dir/ios-app-icon-1024.png"
for icon in "$ios_icons"/*.png; do
  size="$(identify -format '%w' "$icon")"
  convert "$tmp_dir/ios-app-icon-1024.png" -resize "${size}x${size}" "$icon"
done

echo "Generated exact-derived Maneeo Android, iOS, splash, notification and store assets."
