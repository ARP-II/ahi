#!/bin/bash
# Run in the AHI devcontainer (provides MUI). Keep the sources read-only and use separate build trees.
set -euo pipefail
src=$(realpath "${1:-ahisrc}")
out=${2:-$(mktemp -d)}
test -x "$src/configure"
mkdir -p "$out"
out=$(realpath "$out")
build=$(sh "$src/config.guess")
for target in m68k-amigaos ppc-morphos i686be-amithlon; do
    mkdir "$out/$target"
    cd "$out/$target"
    "$src/configure" --build="$build" --host="$target"
    make all
    for file in Device/ahi.device AHI/AHI_MUI AddAudioModes/AddAudioModes \
                Drivers/Device/device.audio Drivers/Filesave/filesave.audio \
                Docs/ahidev.readme Docs/ahiusr.readme; do
        test -s "$file"
    done
    for manual in ahidev ahiusr; do
        for format in guide dvi ps pdf html; do
            test -s "Docs/$manual.$format"
        done
    done
    for api in ahi ahi_sub; do
        for format in doc guide html; do
            test -s "Docs/$api.$format"
        done
    done
    if [[ $target == m68k-amigaos ]]; then
        test -s Drivers/EMU10kx/emu10kx.audio
        test -s Drivers/EMU10kx/CAMD/emu10kx
        make -C Drivers legacy
        for driver in Aura Paula Toccata Wavetools; do
            test -s "Drivers/$driver/${driver^^}"
            test -s "Drivers/$driver/${driver,,}.audio"
            if [[ $driver != Wavetools ]]; then
                test -s "Drivers/$driver/${driver,,}.audio.000"
            fi
        done
    fi
    if [[ $target != i686be-amithlon ]]; then test -s AHI-Handler/AHI-Handler; fi
done
echo "Verified AHI builds in $out"
