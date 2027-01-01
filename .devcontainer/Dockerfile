# syntax=docker/dockerfile:1

ARG GG_IMAGE=divinesoftware/gg-cross:latest
FROM scratch AS sdk
ADD --checksum=sha256:96cabd4ad683dced632e147bf86dee0f50dcb1254386216c25c362916a6409bb \
    https://aminet.net/dev/misc/NDK3.2.lha /NDK3.2.lha
ADD --checksum=sha256:2bd91ee2d7a9d7a474dc938a005db4e9c8b8cf6ff384f1b937bcd2042fd13137 \
    https://www.morphos-team.net/files/sdk-20130129.lha /morphos-sdk.lha
ADD --checksum=sha256:8d28b0262fa6f43a9a8e114da368a9309256bbc2f99fa1c23d8e4c105d565722 \
    https://aminet.net/dev/mui/mui38dev.lha /mui38dev.lha
ADD --checksum=sha256:31ff9811075a6f93aed67c577645720a19a4188de55dd0e1539f9a1be4da0081 \
    https://aminet.net/mus/midi/camd40.lha /camd40.lha
ADD --checksum=sha256:8b6937b77027701dccf85980005e03889c641ed3b2c1a21af623bd9208b88a93 \
    https://raw.githubusercontent.com/aros-development-team/AROS/fd09f0c81764b3d7b340a40246ece64d89afc209/compiler/include/midi/camddevices.h /camddevices.h
COPY sdk/toccata/ /toccata/

FROM debian:bookworm-slim AS asm-tools
RUN apt-get update && apt-get install -y --no-install-recommends \
      gcc libc6-dev make \
    && rm -rf /var/lib/apt/lists/*
ADD --checksum=sha256:8b310c6fd5a874d0fb9d843bdb3f16c9aa7495f2348b75345d4c14191c8189a6 \
    https://codeload.github.com/AmigaPorts/vasm/tar.gz/de93f7dd067001532cff663730133601edb274cb /tmp/vasm.tar.gz
RUN mkdir /vasm /tools \
    && tar -xzf /tmp/vasm.tar.gz -C /vasm --strip-components=1 \
    && make -C /vasm -j4 CPU=m68k SYNTAX=mot \
    && install -m755 /vasm/vasmm68k_mot /tools/
ADD --checksum=sha256:bb179700d434b33ba1ecb7c9ebd2e2d17e4ecbf9ba0ec423b17ae953596d37cd \
    https://codeload.github.com/AmigaPorts/vlink/tar.gz/ce46ccfda0e30eda5b12b9a5d0259d8eaefdefe9 /tmp/vlink.tar.gz
RUN mkdir /vlink \
    && tar -xzf /tmp/vlink.tar.gz -C /vlink --strip-components=1 \
    && make -C /vlink -j4 \
    && install -m755 /vlink/vlink /tools/

FROM debian:bookworm-slim AS lha-build
RUN apt-get update && apt-get install -y --no-install-recommends \
      automake gcc libc6-dev make
ADD https://github.com/jca02266/lha.git#a1df017f297c4092dfab1deaf76340d014b765c7 /src/lha
WORKDIR /src/lha
RUN autoreconf -fi && ./configure --enable-multibyte-filename=utf8
# Match the Aminet releases: level-1 headers and Latin-1 names. LHa's iconv
# support handles conversion to and from the UTF-8 working tree.
RUN sed -i 's/^int optional_archive_kanji_code = NONE;/int optional_archive_kanji_code = CODE_LATIN1;/' src/header.c \
    && sed -i 's/header_level    = 2;.*level 2.*$/header_level    = 1;/' src/lharc.c \
    && make -C src

FROM ${GG_IMAGE}
RUN --mount=from=sdk,target=/sdk \
    --mount=source=.devcontainer/install-sdk.sh,target=/tmp/install-sdk.sh \
    bash /tmp/install-sdk.sh && gg-smoke --release

RUN apt-get update && apt-get install -y --no-install-recommends \
      curl fish gh less nano openssh-client procps ripgrep unzip zip \
    && rm -rf /var/lib/apt/lists/*

COPY .devcontainer/shell-defaults.bash /tmp/ahi-shell-defaults.bash
COPY .devcontainer/shell-defaults.fish /etc/fish/conf.d/ahi-shell-defaults.fish
RUN cat /tmp/ahi-shell-defaults.bash >> /etc/bash.bashrc \
    && rm /tmp/ahi-shell-defaults.bash

# GG includes lhasa for extraction. Packaging needs a writable LHa.
COPY --from=lha-build /src/lha/src/lha /usr/local/bin/lha
RUN set -eu; work=$(mktemp -d); cd "$work"; \
    mkdir español; echo test > español/ahi.catalog; \
    lha -ao5 test.lha español; \
    test "$(od -An -tu1 -j20 -N1 test.lha | tr -d ' ')" = 1; \
    lhasa xq test.lha; \
    cmp español/ahi.catalog "$(printf 'espa\361ol')/ahi.catalog"; \
    cd /; rm -rf "$work"

ENV TEXI2DVI=/usr/bin/texi2dvi \
    TEXI2PDF=/usr/bin/texi2pdf

# Motorola-syntax tools for the legacy drivers, separate from GG's GNU tools.
COPY --from=asm-tools /tools/ /usr/local/bin/
