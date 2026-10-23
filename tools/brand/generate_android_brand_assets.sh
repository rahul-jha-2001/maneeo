#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
app_root="$repo_root/unknown"
mark_raster="$app_root/assets/brand/maneeo/maneeo-symbol-reference-v1.png"
mono="$app_root/assets/brand/maneeo/maneeo-mark-monochrome.svg"
res="$app_root/android/app/src/main/res"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

ivory='#F7F3E9'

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

# Source masters used by splash generation, store listing and visual review.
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

# Small-size review strip: 24, 48, 96 and 192 px, enlarged with nearest-neighbour
# so silhouette failures remain visible rather than being hidden by interpolation.
for size in 24 48 96 192; do
  place_on_canvas "$mark_raster" "$size" "$((size * 7 / 10))" "$ivory" "$tmp_dir/check-$size.png"
  convert "$tmp_dir/check-$size.png" -filter point -resize 384x384 \
    -gravity south -background white -splice 0x44 \
    -fill '#242722' -pointsize 28 -annotate +0+8 "${size}px" \
    "$tmp_dir/check-${size}-large.png"
done

convert "$tmp_dir/check-24-large.png" "$tmp_dir/check-48-large.png" \
  "$tmp_dir/check-96-large.png" "$tmp_dir/check-192-large.png" +append \
  "$app_root/assets/brand/maneeo/maneeo-small-size-check.png"

echo "Generated Maneeo Android, splash, notification and Play Store assets."
