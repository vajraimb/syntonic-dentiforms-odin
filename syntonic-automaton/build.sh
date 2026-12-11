#!/bin/sh
# Builds the film.  The sokol C libraries are already built in sokol/.
set -e
cd "$(dirname "$0")"

if [ ! -f sokol/gfx/sokol_gfx_macos_arm64_metal_release.a ]; then
    echo "compiling the C libraries of the sokol bindings, this takes a moment"
    if ! (cd sokol && sh build_clibs_macos.sh > /dev/null 2> ../build-clibs.log); then
        cat build-clibs.log >&2
        exit 1
    fi
    rm -f build-clibs.log
fi

case "${1:-release}" in
release)
    odin build . -o:speed -no-bounds-check -strict-style -out:syntonic-automaton
    ;;
debug)
    odin build . -debug -strict-style -out:syntonic-automaton-d
    ;;
*)
    echo "usage: $0 [release|debug]" >&2
    exit 1
    ;;
esac
