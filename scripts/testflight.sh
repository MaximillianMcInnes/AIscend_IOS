#!/bin/zsh
# Archive Release, upload to TestFlight. Usage: scripts/testflight.sh
# Uses the Apple account signed into Xcode. Quit Xcode first so it doesn't fight over packages.
set -euo pipefail
cd "${0:A:h}/.."

PBX=AIscend.xcodeproj/project.pbxproj
WORK=${TESTFLIGHT_WORK:-$HOME/Library/Developer/Xcode/TestFlightBuilds}
TEAM=XG4ZNJKHN3
mkdir -p "$WORK"

# Build number is set at upload time (manageAppVersionAndBuildNumber) to App Store Connect's latest + 1.
VERSION=$(grep -m1 -o 'MARKETING_VERSION = [0-9.]*' "$PBX" | grep -o '[0-9.]*$')
STAMP=$(date +%Y%m%d-%H%M)
echo "Building $VERSION"

df -h /System/Volumes/Data | tail -1
FREE_GB=$(df -g /System/Volumes/Data | awk 'NR==2{print $4}')
(( FREE_GB >= 12 )) || { echo "Only ${FREE_GB} GB free; need ~12 GB. Free space first."; exit 1; }

# Reuse packages already downloaded on the cache drive (Google's binary downloads often time out).
PKG_ARGS=()
# Falls back to the repo's local copy when the external drive has dropped off.
PKGS=(/Volumes/XcodeCache/DerivedData/AIscend-*/SourcePackages/artifacts/grpc-binary(N) $PWD/.derivedData/SourcePackages/artifacts/grpc-binary(N))
if (( ${#PKGS} )); then
  PKG_ARGS=(-clonedSourcePackagesDirPath "${PKGS[1]:h:h}" -disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile)
fi

ARCHIVE="$WORK/AIscend-$VERSION-$STAMP.xcarchive"
xcodebuild archive -project AIscend.xcodeproj -scheme AIscend -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$ARCHIVE" -derivedDataPath "$WORK/dd" \
  "${PKG_ARGS[@]}" -jobs 3 -allowProvisioningUpdates > "$WORK/archive.log" 2>&1 \
  || { grep -E 'error:' "$WORK/archive.log" | head -20; echo "Archive failed; log: $WORK/archive.log"; exit 1; }

cat > "$WORK/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>app-store-connect</string>
<key>destination</key><string>upload</string>
<key>teamID</key><string>$TEAM</string>
<key>signingStyle</key><string>automatic</string>
<key>manageAppVersionAndBuildNumber</key><true/>
</dict></plist>
EOF

xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportOptionsPlist "$WORK/ExportOptions.plist" \
  -exportPath "$WORK/export" -allowProvisioningUpdates > "$WORK/upload.log" 2>&1 \
  || { grep -E 'error' "$WORK/upload.log" | head -20; echo "Upload failed; log: $WORK/upload.log"; exit 1; }

rm -rf "$WORK/dd/Build" "$WORK/export"  # keep the archive, drop ~GBs of intermediates
echo "Uploaded $VERSION to TestFlight. Apple processing takes 5-30 min."
