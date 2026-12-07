set shell := ["bash", "-euo", "pipefail", "-c"]

# Lists the commands.
default:
    @just --list

# Fetches locked source dependencies without compilation or package hooks.
setup:
    cargo fetch --locked
    bun install --frozen-lockfile --ignore-scripts

# Checks source formatting, browser types and frozen dependency policy offline.
check: browser-check
    just --fmt --check
    cargo fmt -- --check
    cargo deny --frozen check licenses sources
    cargo shear --locked --deny-warnings

# Execution host or runner only, including generated JavaScript acceptance.
test:
    cargo clippy --locked --all-targets -- -D warnings
    cargo test --locked
    bun run check:generated
    just wasm-check
    just android-check

provider-check:
    cargo test --locked --test provider -- --ignored

browser-check:
    bun run check

wasm-check:
    cargo clippy --locked --lib --target wasm32-unknown-unknown -- -D warnings

android-check:
    #!/usr/bin/env bash
    set -euo pipefail
    ndk="${ANDROID_NDK_HOME:-${ANDROID_NDK_ROOT:-}}"
    if [ -z "$ndk" ]; then
      for base in "${ANDROID_HOME:-}" "${ANDROID_SDK_ROOT:-}" "$HOME/Android/Sdk"; do
        if [ -n "$base" ] && [ -d "$base/ndk" ]; then
          ndk="$(find "$base/ndk" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -n 1)"
          [ -n "$ndk" ] && break
        fi
      done
    fi
    if [ -z "$ndk" ] || [ ! -d "$ndk/toolchains/llvm/prebuilt" ]; then
      echo "Android NDK not found; set ANDROID_NDK_HOME or ANDROID_HOME." >&2
      exit 1
    fi
    host_bin="$(find "$ndk/toolchains/llvm/prebuilt" -mindepth 2 -maxdepth 2 -type d -name bin | head -n 1)"
    export CC_aarch64_linux_android="$host_bin/aarch64-linux-android24-clang"
    export AR_aarch64_linux_android="$host_bin/llvm-ar"
    export CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER="$host_bin/aarch64-linux-android24-clang"
    cargo clippy --locked --lib --target aarch64-linux-android -- -D warnings

# The checks the former CI library ran from .github/nddev-ci.toml; CI calls them through
# `just test` on a pull request and `just verify` on dev.
ci-extras:
    cargo audit --deny warnings
    just browser-check
    bun run check:generated

ci-policy:
    cargo deny --locked check licenses sources

ci-build:
    cargo build --locked --workspace --release

# Runs complete source, native, wasm and release verification.
verify:
    just check
    just test
    just ci-policy
    just ci-extras
    just ci-build
