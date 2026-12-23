#!/bin/zsh
# Builds the Rust library, then runs a SwiftPM command, e.g. `scripts/swiftpm.sh test`, with or without Xcode installed.
set -euo pipefail
cd "${0:A:h}/.."

target=${$(uname -m)/arm64/aarch64}-apple-darwin
cargo=(cargo build --release --quiet --locked --target $target)
cargo+=(--manifest-path Sources/CSensors/Cargo.toml --target-dir .build/cargo)
if (( $+commands[cargo] )); then
    $cargo
elif (( $+commands[nix-shell] )); then
    revision=$(plutil -extract nodes.nixpkgs.locked.rev raw flake.lock)
    nix-shell -I nixpkgs=https://github.com/NixOS/nixpkgs/archive/$revision.tar.gz -p cargo rustc --run "$cargo"
else
    echo "Tidemark needs Cargo: see https://rustup.rs" >&2
    exit 1
fi
# SwiftPM does not notice when the library changes, so remove whatever was linked with an older one.
find .build -type f \( -name Tidemark -o -name TidemarkPackageTests -o -name TidemarkCoreTests \) \
    ! -newer .build/cargo/$target/release/libcsensors.a -exec rm -f {} +

command=$1
shift
developer=$(xcode-select -p)
flags=()
if [[ $developer == */CommandLineTools ]]; then
    # SwiftPM's default build system and its lookup of Swift Testing both need Xcode.
    flags+=(--build-system native)
    if [[ $command == test ]]; then
        library=$developer/Library/Developer
        flags+=(-Xswiftc -F$library/Frameworks -Xlinker -F$library/Frameworks)
        flags+=(-Xlinker -rpath -Xlinker $library/Frameworks -Xlinker -rpath -Xlinker $library/usr/lib)
        # The extra flags would otherwise invalidate the ordinary build's cache.
        flags+=(--scratch-path .build/tests)
    fi
fi
exec swift $command $flags $@
