#!/usr/bin/env bash
# Renders the Android and iOS launcher icons from the logo masters in
# docs/brand, once per channel: release keeps the coral, the others swap it
# for their own colour (docs/DEVELOPMENT.md, App icons). Needs rsvg-convert
# (librsvg) and ImageMagick. The iOS 26 Liquid Glass icon
# (ios/Runner/AppIcon.icon) is not rendered: Xcode builds it from its layers.
# Its channel copies (AppIcon-<Channel>.icon) are written from it here.
set -euo pipefail

client="$(cd "$(dirname "$0")/.." && pwd)"
brand="$client/../../docs/brand"
res="$client/android/app/src/main/res"
appiconset="$client/ios/Runner/Assets.xcassets/AppIcon.appiconset"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

CORAL=B84A38
CORAL_DARK=EF8C79
# name:colour:dark-mode colour. Beta and rc builds share the beta icon;
# local builds, without a channel, take Local.
channels=(Preview:6E4C9E:B49AE0 Dev:3D63A8:8FAEEA Beta:2F7D6D:7CC4B2 Local:5A5F66:A9AEB5)

# render <svg> <px> <out> [opaque <background>]
render() {
  if [[ ${4:-} == opaque ]]; then
    # App Store icons must not have an alpha channel.
    rsvg-convert -w "$2" -h "$2" "$1" | magick png:- -background "#$5" -alpha remove -alpha off "$3"
  else
    rsvg-convert -w "$2" -h "$2" "$1" -o "$3"
  fi
}

# Icon Composer's srgb:r,g,b,a for a hex colour.
srgb() {
  awk -v r=$((16#${1:0:2})) -v g=$((16#${1:2:2})) -v b=$((16#${1:4:2})) \
    'BEGIN { printf "srgb:%.5f,%.5f,%.5f,1.00000", r/255, g/255, b/255 }'
}

# iOS (release only): every size the asset catalog lists, named
# Icon-App-<pt>x<pt>@<scale>x.png.
for png in "$appiconset"/Icon-App-*.png; do
  name="$(basename "$png")"
  pt="${name#Icon-App-}"; pt="${pt%%x*}"
  scale="${name##*@}"; scale="${scale%x.png}"
  render "$brand/app-icon.svg" "$(awk "BEGIN { print $pt * $scale }")" "$png" opaque "$CORAL"
done

# android <suffix> <colour>: legacy icon (48 dp) and adaptive foreground
# (108 dp) per density. The themed (monochrome) layer is the same for all.
android() {
  sed "s/#$CORAL/#$2/g" "$brand/app-icon.svg" > "$tmp/icon.svg"
  sed "s/#$CORAL/#$2/g" "$brand/android-foreground.svg" > "$tmp/foreground.svg"
  for density in mdpi:1 hdpi:1.5 xhdpi:2 xxhdpi:3 xxxhdpi:4; do
    dir="$res/mipmap-${density%%:*}"
    factor="${density##*:}"
    render "$tmp/icon.svg" "$(awk "BEGIN { print 48 * $factor }")" "$dir/ic_launcher$1.png"
    render "$tmp/foreground.svg" "$(awk "BEGIN { print 108 * $factor }")" "$dir/ic_launcher_foreground$1.png"
    [[ -n $1 ]] || render "$brand/android-monochrome.svg" "$(awk "BEGIN { print 108 * $factor }")" "$dir/ic_launcher_monochrome.png"
  done
}

android "" "$CORAL"
for channel in "${channels[@]}"; do
  IFS=: read -r name colour dark <<< "$channel"
  lower="${name,,}"
  android "_$lower" "$colour"

  # The adaptive icon and its background colour; build.gradle.kts picks it.
  cat > "$res/mipmap-anydpi-v26/ic_launcher_$lower.xml" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background_$lower"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground_$lower"/>
    <monochrome android:drawable="@mipmap/ic_launcher_monochrome"/>
</adaptive-icon>
EOF
  cat > "$res/values/ic_launcher_background_$lower.xml" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background_$lower">#$colour</color>
</resources>
EOF

  # iOS: a copy of AppIcon.icon with the coral swapped, in the layer SVGs
  # and in icon.json's fills; fastlane and the Debug configuration pick it.
  icon="$client/ios/Runner/AppIcon-$name.icon"
  rm -rf "$icon"
  cp -R "$client/ios/Runner/AppIcon.icon" "$icon"
  sed -i "s/#$CORAL/#$colour/g" "$icon"/Assets/*.svg
  sed -i -e "s/$(srgb "$CORAL")/$(srgb "$colour")/g" -e "s/$(srgb "$CORAL_DARK")/$(srgb "$dark")/g" "$icon/icon.json"
done
