#!/bin/bash
set -euo pipefail
app='Dossier Local.app/Contents'
mkdir -p "$app/MacOS" "$app/Resources" Dossier.iconset
cat > "$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Dossier Local</string>
<key>CFBundleName</key><string>Dossier Local</string>
<key>CFBundleDisplayName</key><string>Dossier Local</string>
<key>CFBundleIdentifier</key><string>local.mac.dossier.launcher</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>2</string>
<key>CFBundleShortVersionString</key><string>1.16.0</string>
<key>CFBundleIconFile</key><string>Dossier.icns</string>
<key>NSHighResolutionCapable</key><true/>
<key>LSMultipleInstancesProhibited</key><true/>
</dict></plist>
PLIST
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" dossier/desktop/assets/icon.png --out "Dossier.iconset/icon_${size}x${size}.png" >/dev/null
  if [ "$size" -le 512 ]; then sips -z "$((2*size))" "$((2*size))" dossier/desktop/assets/icon.png --out "Dossier.iconset/icon_${size}x${size}@2x.png" >/dev/null; fi
done
iconutil -c icns Dossier.iconset -o "$app/Resources/Dossier.icns"
swiftc -O "$1/Dossier.swift" -o "$app/MacOS/Dossier Local"
codesign --force --sign - 'Dossier Local.app'
codesign --verify --strict --verbose 'Dossier Local.app'
