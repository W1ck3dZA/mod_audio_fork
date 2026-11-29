# Building mod_audio_fork

## Prerequisites

### 1. FreeSWITCH

You need a working FreeSWITCH installation with development headers.

**From packages (Debian/Ubuntu):**
```bash
sudo apt-get install -y freeswitch freeswitch-dev
```

**From source:**
```bash
git clone https://github.com/signalwire/freeswitch.git
cd freeswitch
./bootstrap.sh
./configure
make
sudo make install
```

### 2. Build Dependencies

```bash
sudo apt-get update
sudo apt-get install -y cmake build-essential libwebsockets-dev libboost-all-dev
```

## Building

### In Docker, for the media nodes

This builds against FreeSWITCH 1.11.4 built from source on Debian 13 (trixie), the release the media nodes run. The FreeSWITCH image comes from W1ck3dZA/mod_classify (`docker/freeswitch.Dockerfile`), so both modules build against the same headers.

```bash
# in mod_classify, once (about 15 minutes):
docker build -f docker/freeswitch.Dockerfile -t mod-classify-fs:1.11.4 docker
# here:
docker build -f docker/build.Dockerfile -t mod-audio-fork-build .
docker run --rm -v "$PWD/dist:/out" mod-audio-fork-build          # dist/mod_audio_fork-1.0.0-fs1.11.4-trixie-amd64.tar.gz
docker build -f test/smoke/Dockerfile -t mod-audio-fork-smoke .
docker network create fork-smoke && docker run --rm --network fork-smoke mod-audio-fork-smoke
```

The package holds the module, `RUNTIME-PACKAGES.txt` (the Debian packages it needs, such as `libwebsockets19t64`) and `INSTALL.txt`. It only loads into the FreeSWITCH release it was built for: for another, build that FreeSWITCH image and pass `--build-arg FS_IMAGE=mod-classify-fs:<version>`. The build uses AVX2 when the build host has it, so run the package only on CPUs with AVX2.

The smoke test places a real bridged SIP call through FreeSWITCH (both far ends play a 440 Hz tone), forks leg A in stereo at 16 kHz with JSON metadata to a websocket server, and checks the subprotocol, the metadata, the amount of audio (4 s forked must arrive as 4 s), the tone on both channels, and that FreeSWITCH survives the hangup.

Known behaviour, found with it: in `stereo` or `mixed` mode the module sends no audio while one direction of the call is silent (a leg that writes nothing gave 0 bytes; `mono` gave the full stream). On a bridged call with audio both ways it is exact.

### On a host

### Using build.sh (Recommended)

The `build.sh` script handles dependencies, building, and installation:

```bash
chmod +x build.sh

# Do everything: install deps, build, and install
sudo ./build.sh all

# Or run individual steps:
sudo ./build.sh deps      # Install build dependencies only
./build.sh build           # Configure and build only
sudo ./build.sh install    # Install the .so to FreeSWITCH modules dir only
./build.sh --help          # Show usage and options
```

#### Environment Variables

You can override default paths via environment variables:

| Variable | Default | Description |
|---|---|---|
| `FREESWITCH_INCLUDE_DIR` | `/usr/local/freeswitch/include/freeswitch` | Path to FreeSWITCH headers |
| `FREESWITCH_LIBRARY` | `/usr/local/freeswitch/lib/libfreeswitch.so` | Path to FreeSWITCH shared library |
| `FREESWITCH_MOD_DIR` | `/usr/local/freeswitch/mod` | Directory to install the module |
| `BUILD_TYPE` | `Release` | CMake build type (`Release` or `Debug`) |

Example with custom paths:
```bash
FREESWITCH_INCLUDE_DIR=/usr/include/freeswitch \
FREESWITCH_LIBRARY=/usr/lib/libfreeswitch.so \
FREESWITCH_MOD_DIR=/usr/lib/freeswitch/mod \
./build.sh all
```

### Manual Build

```bash
mkdir build
cd build

cmake .. \
  -DCMAKE_BUILD_TYPE=Release \
  -DFREESWITCH_INCLUDE_DIR="/usr/local/freeswitch/include/freeswitch" \
  -DFREESWITCH_LIBRARY="/usr/local/freeswitch/lib/libfreeswitch.so"

make -j$(nproc)
```

Then install:
```bash
sudo cp mod_audio_fork.so /usr/local/freeswitch/mod/
sudo chown freeswitch:freeswitch /usr/local/freeswitch/mod/mod_audio_fork.so
```

## Installation & Configuration

### 1. Load the Module

Add to your FreeSWITCH `modules.conf.xml`:
```xml
<load module="mod_audio_fork"/>
```

### 2. Restart FreeSWITCH

```bash
sudo systemctl restart freeswitch
```

Or reload from fs_cli:
```bash
fs_cli -x "reload mod_audio_fork"
```

### 3. Verify

```bash
fs_cli -x "module_exists mod_audio_fork"
```

## Troubleshooting

### Common Issues

| Problem | Solution |
|---|---|
| Module not found | Verify `mod_audio_fork.so` is in the FreeSWITCH modules directory |
| Permission denied | Ensure the file is owned by `freeswitch:freeswitch` |
| Missing dependencies | Run `ldd mod_audio_fork.so` to check for unresolved symbols |
| Build errors | Ensure FreeSWITCH headers and all dependencies are installed |

### Debug Logging

Check FreeSWITCH logs:
```bash
tail -f /var/log/freeswitch/freeswitch.log
```

Or set debug level in fs_cli:
```bash
fs_cli -x "console loglevel debug"
```

### Verify Library Dependencies

```bash
ldd /usr/local/freeswitch/mod/mod_audio_fork.so
```
