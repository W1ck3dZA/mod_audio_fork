# Builds mod_audio_fork against the exact FreeSWITCH the media nodes run: 1.11.4, built from source on
# Debian 13 (trixie). The FreeSWITCH image comes from W1ck3dZA/mod_classify's docker/freeswitch.Dockerfile:
#   docker build -f docker/freeswitch.Dockerfile -t mod-classify-fs:1.11.4 docker      # in mod_classify
# Then, from this repo's root:
#   docker build -f docker/build.Dockerfile -t mod-audio-fork-build .
#   docker run --rm -v "$PWD/dist:/out" mod-audio-fork-build
# writes dist/mod_audio_fork-<version>-fs<FreeSWITCH version>-trixie-amd64.tar.gz.
# For another FreeSWITCH release, build that image and pass --build-arg FS_IMAGE=mod-classify-fs:<version>.
ARG FS_IMAGE=mod-classify-fs:1.11.4
FROM ${FS_IMAGE}
RUN apt-get update && apt-get install -y --no-install-recommends \
      libwebsockets-dev libspeex-dev libspeexdsp-dev libboost-dev libboost-system-dev libboost-thread-dev git \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /src
COPY CMakeLists.txt ./
COPY *.c *.h *.cpp *.hpp ./
COPY docker/package.sh ./docker/package.sh
RUN cmake -S . -B build -DCMAKE_BUILD_TYPE=Release \
      -DFREESWITCH_INCLUDE_DIR=/usr/local/freeswitch/include/freeswitch \
      -DFREESWITCH_LIBRARY=/usr/local/freeswitch/lib/libfreeswitch.so \
    && cmake --build build -j"$(nproc)" \
    && ! (ldd build/mod_audio_fork.so | grep 'not found' | grep -v libfreeswitch)  # libfreeswitch is already loaded by FreeSWITCH
CMD ["sh", "/src/docker/package.sh"]
