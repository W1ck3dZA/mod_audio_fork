#!/bin/bash
# regression_connect_client_null_wsi.sh - guard AudioPipe cleanup when LWS cannot create a client wsi
#
# This is a source-level regression check so it can run on dev machines without
# FreeSWITCH/libwebsockets headers. It verifies that connect_client() handles the
# synchronous failure case from lws_client_connect_via_info(): no ERROR/CLOSED
# callback will arrive, so the LWS-side reference taken in connect() must be
# released immediately.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SRC="$ROOT_DIR/audio_pipe.cpp"

python3 - "$SRC" <<'PY'
import re
import sys
from pathlib import Path

src = Path(sys.argv[1]).read_text()
match = re.search(r"bool AudioPipe::connect_client\([^)]*\) \{(?P<body>.*?)\n\}", src, re.S)
if not match:
    print("FAIL: connect_client() not found")
    sys.exit(1)

body = match.group("body")
call = "m_wsi = lws_client_connect_via_info(&i);"
idx = body.find(call)
if idx < 0:
    print("FAIL: connect_client() does not call lws_client_connect_via_info(&i)")
    sys.exit(1)

after = body[idx + len(call):]
if not re.search(r"if\s*\([^)]*m_wsi[^)]*==\s*nullptr|if\s*\(\s*!\s*m_wsi\s*\)", after):
    print("FAIL: connect_client() does not explicitly handle null m_wsi")
    sys.exit(1)

if "LWS_CLIENT_FAILED" not in after:
    print("FAIL: null m_wsi path must mark m_state as LWS_CLIENT_FAILED")
    sys.exit(1)

if "removePendingConnect(this);" not in after:
    print("FAIL: null m_wsi path must remove this pipe from pendingConnects before release")
    sys.exit(1)

if "removePendingDisconnect(this);" not in after:
    print("FAIL: null m_wsi path must remove this pipe from pendingDisconnects before release")
    sys.exit(1)

if "removePendingWrite(this);" not in after:
    print("FAIL: null m_wsi path must remove this pipe from pendingWrites before release")
    sys.exit(1)

if "release();" not in after:
    print("FAIL: null m_wsi path must release the LWS-side reference")
    sys.exit(1)

if "return false;" not in after:
    print("FAIL: null m_wsi path must return false")
    sys.exit(1)

print("PASS: connect_client() releases LWS ref on null m_wsi")
PY
