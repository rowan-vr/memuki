#!/usr/bin/env bash
# Renders the Android and iOS launcher icons from the logo masters in
# docs/brand. Needs rsvg-convert (librsvg) and ImageMagick. The iOS 26 Liquid
# Glass icon (ios/Runner/AppIcon.icon) is not rendered: Xcode builds it from
# its layers.
set -euo pipefail

client="$(cd "$(dirname "$0")/.." && pwd)"
brand="$client/../../docs/brand"
res="$client/android/app/src/main/res"
appiconset="$client/ios/Runner/Assets.xcassets/AppIcon.appiconset"

# render <svg> <px> <out> [opaque]
render() {
  if [[ ${4:-} == opaque ]]; then
    # App Store icons must not have an alpha channel.
    rsvg-convert -w "$2" -h "$2" "$1" | magick png:- -background '#B84A38' -alpha remove -alpha off "$3"
  else
    rsvg-convert -w "$2" -h "$2" "$1" -o "$3"
  fi
}

# iOS: every size the asset catalog lists, named Icon-App-<pt>x<pt>@<scale>x.png.
for png in "$appiconset"/Icon-App-*.png; do
  name="$(basename "$png")"
  pt="${name#Icon-App-}"; pt="${pt%%x*}"
  scale="${name##*@}"; scale="${scale%x.png}"
  render "$brand/app-icon.svg" "$(awk "BEGIN { print $pt * $scale }")" "$png" opaque
done

# Android: legacy icon (48 dp) and adaptive layers (108 dp) per density.
for density in mdpi:1 hdpi:1.5 xhdpi:2 xxhdpi:3 xxxhdpi:4; do
  dir="$res/mipmap-${density%%:*}"
  factor="${density##*:}"
  render "$brand/app-icon.svg" "$(awk "BEGIN { print 48 * $factor }")" "$dir/ic_launcher.png"
  render "$brand/android-foreground.svg" "$(awk "BEGIN { print 108 * $factor }")" "$dir/ic_launcher_foreground.png"
  render "$brand/android-monochrome.svg" "$(awk "BEGIN { print 108 * $factor }")" "$dir/ic_launcher_monochrome.png"
done
