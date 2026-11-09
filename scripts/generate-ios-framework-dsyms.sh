#!/bin/sh

if [ "${PLATFORM_NAME:-}" != "iphoneos" ]; then
  exit 0
fi

DSYM_DESTINATION="${ARCHIVE_DSYMS_PATH:-${DWARF_DSYM_FOLDER_PATH:-}}"
FRAMEWORKS_DIR="${TARGET_BUILD_DIR}/${FRAMEWORKS_FOLDER_PATH}"

if [ -z "${DSYM_DESTINATION}" ]; then
  echo "warning: dSYM destination is not set; skipping embedded framework dSYM generation."
  exit 0
fi

if [ ! -d "${FRAMEWORKS_DIR}" ]; then
  echo "warning: embedded frameworks directory not found at ${FRAMEWORKS_DIR}; skipping dSYM generation."
  exit 0
fi

mkdir -p "${DSYM_DESTINATION}"

for FRAMEWORK_PATH in "${FRAMEWORKS_DIR}"/*.framework; do
  [ -d "${FRAMEWORK_PATH}" ] || continue

  FRAMEWORK_NAME=$(basename "${FRAMEWORK_PATH}" .framework)
  FRAMEWORK_BINARY="${FRAMEWORK_PATH}/${FRAMEWORK_NAME}"

  if [ ! -f "${FRAMEWORK_BINARY}" ] && [ -f "${FRAMEWORK_PATH}/Info.plist" ]; then
    EXECUTABLE_NAME=$(/usr/libexec/PlistBuddy -c "Print :CFBundleExecutable" "${FRAMEWORK_PATH}/Info.plist" 2>/dev/null || true)
    if [ -n "${EXECUTABLE_NAME}" ]; then
      FRAMEWORK_BINARY="${FRAMEWORK_PATH}/${EXECUTABLE_NAME}"
    fi
  fi

  if [ ! -f "${FRAMEWORK_BINARY}" ]; then
    echo "warning: binary not found for ${FRAMEWORK_NAME}.framework; skipping dSYM generation."
    continue
  fi

  # Prebuilt SDK binaries ship stripped; the UUID-only dSYM still satisfies upload checks, so drop that warning.
  /usr/bin/xcrun dsymutil "${FRAMEWORK_BINARY}" -o "${DSYM_DESTINATION}/${FRAMEWORK_NAME}.framework.dSYM" 2>&1 \
    | grep -v "no debug symbols in executable" || true
done
