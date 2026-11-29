#!/bin/sh
# Package the build for a media node: the module, the Debian packages it needs at runtime, and install notes.
set -eu
version=${MOD_VERSION:-1.0.0}
fs=$(freeswitch -version | sed -n 's/^FreeSWITCH version: \([0-9.]*\).*/\1/p')
. /etc/os-release
name="mod_audio_fork-$version-fs$fs-$VERSION_CODENAME-amd64"
stage="/tmp/$name"
mkdir -p "$stage/mod"
cp /src/build/mod_audio_fork.so "$stage/mod/"
# The Debian packages that provide the libraries the module links, other than FreeSWITCH itself.
ldd /src/build/mod_audio_fork.so | awk '/=> \//{print $3}' | grep -v freeswitch \
  | xargs -r -n1 readlink -f | xargs -r dpkg -S 2>/dev/null | cut -d: -f1 | sort -u > "$stage/RUNTIME-PACKAGES.txt"
cat > "$stage/INSTALL.txt" <<TXT
mod_audio_fork $version for FreeSWITCH $fs (built from source, Debian $VERSION_ID $VERSION_CODENAME, x86-64).
Only load it into exactly this FreeSWITCH release: rebuild it for any other.
Built with -mavx2 when the build host supports it: run it only on CPUs with AVX2.

1. apt-get install the packages in RUNTIME-PACKAGES.txt.
2. Copy mod/mod_audio_fork.so into the FreeSWITCH module directory (/usr/lib/freeswitch/mod/).
3. Add <load module="mod_audio_fork"/> to modules.conf.xml, or fs_cli -x "load mod_audio_fork".
4. Check: fs_cli -x "module_exists mod_audio_fork" prints true.
TXT
mkdir -p /out
tar -C /tmp -czf "/out/$name.tar.gz" "$name"
ls -la "/out/$name.tar.gz"
cat "$stage/RUNTIME-PACKAGES.txt"
