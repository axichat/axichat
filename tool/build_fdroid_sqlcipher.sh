#!/usr/bin/env bash
set -euo pipefail

# Run in the F-Droid build checkout. Reuse Delta's locked sources and build
# OpenSSL for the same ABI before Flutter runs its native asset hooks.
export PATH="${1:?Pass the NDK LLVM bin directory}:$PATH"
export CC_aarch64_linux_android=aarch64-linux-android24-clang
export AR_aarch64_linux_android=llvm-ar
manifest=packages/delta_ffi/rust/Cargo.toml
target=aarch64-linux-android
export SOURCE_DATE_EPOCH="$(git log -1 --format=%ct)"
test -n "$SOURCE_DATE_EPOCH"
cargo build --locked --manifest-path "$manifest" --release --target "$target" -p openssl-sys
source_dir="$(cargo metadata --locked --manifest-path "$manifest" --format-version 1 \
  --filter-platform "$target" | python3 -c '
import json, pathlib, sys
package, = [p for p in json.load(sys.stdin)["packages"]
            if p["name"] == "sqlcipher-src" and p["source"] and p["version"].startswith("421.0.0+")]
print(pathlib.Path(package["manifest_path"]).parent / "sqlcipher")
')"
openssl=("${CARGO_TARGET_DIR:?}/$target/release/build"/openssl-sys-*/out/openssl-build/install/usr/local)
if [[ ${#openssl[@]} != 1 || ! -f "${openssl[0]}/lib/libcrypto.a" ]]; then
  echo "Expected one locked Android OpenSSL build in $CARGO_TARGET_DIR" >&2
  exit 1
fi

output=android/app/src/production/jniLibs/arm64-v8a
mkdir -p "$output"
aarch64-linux-android24-clang -shared -fPIC -O2 -Wl,-z,defs,-z,max-page-size=16384 \
  -Wl,-soname,libsqlcipher.so,--exclude-libs,ALL -ffile-prefix-map="$source_dir"=. \
  -DSQLITE_HAS_CODEC -DSQLITE_TEMP_STORE=2 -DSQLITE_THREADSAFE=1 \
  -DSQLITE_EXTRA_INIT=sqlcipher_extra_init -DSQLITE_EXTRA_INIT_MUTEXED=sqlcipher_extra_init \
  -DSQLITE_EXTRA_SHUTDOWN=sqlcipher_extra_shutdown -DSQLITE_ENABLE_FTS5 \
  -DSQLITE_ENABLE_RTREE -DSQLITE_ENABLE_MATH_FUNCTIONS -DSQLITE_ENABLE_DBSTAT_VTAB \
  -DSQLITE_ENABLE_SESSION -DSQLITE_ENABLE_PREUPDATE_HOOK -DSQLITE_ENABLE_COLUMN_METADATA \
  -I"${openssl[0]}/include" "$source_dir/sqlcipher.c" "${openssl[0]}/lib/libcrypto.a" \
  -lm -ldl -llog -o "$output/libsqlcipher.so"
