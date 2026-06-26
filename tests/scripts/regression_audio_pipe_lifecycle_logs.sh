#!/bin/bash
# regression_audio_pipe_lifecycle_logs.sh - guard AudioPipe constructor/destructor logging

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SRC="$ROOT_DIR/audio_pipe.cpp"

python3 - "$SRC" <<'PY'
import re
import sys
from pathlib import Path

src = Path(sys.argv[1]).read_text()
ctor = re.search(r"AudioPipe::AudioPipe\([^)]*\)\s*:.*?\{(?P<body>.*?)\n\}", src, re.S)
dtor = re.search(r"AudioPipe::~AudioPipe\(\) \{(?P<body>.*?)\n\}", src, re.S)

if not ctor:
    print("FAIL: AudioPipe constructor not found")
    sys.exit(1)
if not dtor:
    print("FAIL: AudioPipe destructor not found")
    sys.exit(1)

ctor_body = ctor.group("body")
dtor_body = dtor.group("body")

if "switch_log_printf" not in ctor_body or "AudioPipe::AudioPipe" not in ctor_body:
    print("FAIL: AudioPipe constructor must log lifecycle creation")
    sys.exit(1)

if "switch_log_printf" not in dtor_body or "AudioPipe::~AudioPipe" not in dtor_body:
    print("FAIL: AudioPipe destructor must log lifecycle destruction")
    sys.exit(1)

if "m_uuid.c_str()" not in ctor_body or "m_uuid.c_str()" not in dtor_body:
    print("FAIL: lifecycle logs must include uuid")
    sys.exit(1)

print("PASS: AudioPipe constructor/destructor lifecycle logs are present")
PY
