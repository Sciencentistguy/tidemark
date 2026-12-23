#!/bin/zsh
# Runs a SwiftPM command, e.g. `scripts/swiftpm.sh test`, with or without Xcode installed.
set -euo pipefail
cd "${0:A:h}/.."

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
