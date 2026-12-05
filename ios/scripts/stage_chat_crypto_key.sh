set -eu

key="${SESMALITE_GLOBAL_KEY_BASE64:-}"

if [ -z "$key" ]; then
  source_file="${SRCROOT}/../../app/src/main/java/extras/CryptoUtils.kt"
  if [ ! -f "$source_file" ]; then
    echo "Sesmalite chat crypto source was not found ($source_file) and SESMALITE_GLOBAL_KEY_BASE64 is not set." >&2
    exit 1
  fi

  key="$(sed -nE 's/^[[:space:]]*private const val GLOBAL_KEY_BASE64 = "([^"]+)".*/\1/p' "$source_file")"
fi

if [ -z "$key" ]; then
  echo "Sesmalite chat crypto key could not be read." >&2
  exit 1
fi

resource_dir="${TARGET_BUILD_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
resource_file="${resource_dir}/ChatCryptoKey.plist"
mkdir -p "$resource_dir"
rm -f "$resource_file"
/usr/libexec/PlistBuddy -c "Add :GlobalKey string ${key}" "$resource_file"
