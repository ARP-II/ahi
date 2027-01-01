#!/bin/bash
set -euo pipefail

staging=$(mktemp -d)
trap 'rm -rf "$staging"' EXIT
cd "$staging"

# Stage third-party inputs before gg-install-sdk runs gg-fix-includes.
lhasa xq /sdk/mui38dev.lha 'MUI/Developer/C/Include/*' MUI/Developer/FD/muimaster_lib.fd
cp -R MUI/Developer/C/Include/. /opt/gg/os-include/3rd/
cp MUI/Developer/FD/muimaster_lib.fd /opt/gg/os-lib/fd/3rd/

include=/opt/gg/os-include/3rd-amigaos
lhasa xq /sdk/camd40.lha camd40/src/include/libcore/compiler.h
install -Dm644 camd40/src/include/libcore/compiler.h "$include/libcore/compiler.h"
install -Dm644 /sdk/camddevices.h "$include/midi/camddevices.h"

install -Dm644 /sdk/toccata/toccata.h "$include/libraries/toccata.h"
install -Dm644 /sdk/toccata/toccata_protos.h "$include/clib/toccata_protos.h"
install -m644 /sdk/toccata/toccata_lib.fd /opt/gg/os-lib/fd/3rd-amigaos/

# The MorphOS SDK includes the 68k-compatible OpenPCI 1.4 interface.
lhasa pq /sdk/morphos-sdk.lha morphossdk/sdk.pack |
    tar -xJf - --strip-components=3 \
        Development/GG/os-include/{clib/openpci_protos.h,fd/openpci_lib.fd,hardware/byteswap.h,libraries/openpci.h}
cp -R clib hardware libraries "$include/"
cp fd/openpci_lib.fd /opt/gg/os-lib/fd/3rd-amigaos/

gg-install-sdk /sdk/NDK3.2.lha /sdk/morphos-sdk.lha
