"""A minimal websocket server for the mod_audio_fork smoke test, standard library only.

Accepts connections one at a time, answers the handshake with the requested subprotocol, and records
every text frame and the binary audio it receives. When a connection closes it appends a summary to
the report file (one JSON object per line).

    python3 ws_server.py 127.0.0.1 8080 /tmp/ws-report.jsonl
"""
import array
import base64
import hashlib
import json
import socket
import struct
import sys

GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"


def read_exact(conn, n):
    data = b""
    while len(data) < n:
        chunk = conn.recv(n - len(data))
        if not chunk:
            raise ConnectionError("closed")
        data += chunk
    return data


def handshake(conn):
    request = b""
    while b"\r\n\r\n" not in request:
        chunk = conn.recv(4096)
        if not chunk:
            raise ConnectionError("closed during handshake")
        request += chunk
    head = request.split(b"\r\n\r\n", 1)[0].decode("latin-1").split("\r\n")
    headers = {line.split(":", 1)[0].strip().lower(): line.split(":", 1)[1].strip() for line in head[1:] if ":" in line}
    accept = base64.b64encode(hashlib.sha1((headers["sec-websocket-key"] + GUID).encode()).digest()).decode()
    protocol = headers.get("sec-websocket-protocol", "")
    reply = ["HTTP/1.1 101 Switching Protocols", "Upgrade: websocket", "Connection: Upgrade",
             f"Sec-WebSocket-Accept: {accept}"]
    if protocol:
        reply.append(f"Sec-WebSocket-Protocol: {protocol.split(',')[0].strip()}")
    conn.sendall(("\r\n".join(reply) + "\r\n\r\n").encode())
    return head[0], protocol


def send_frame(conn, opcode, payload=b""):
    conn.sendall(bytes([0x80 | opcode, len(payload)]) + payload)


def serve(conn):
    request_line, protocol = handshake(conn)
    texts, audio, last_opcode = [], bytearray(), 0
    try:
        while True:
            b1, b2 = read_exact(conn, 2)
            opcode, masked, length = b1 & 0x0F, b2 & 0x80, b2 & 0x7F
            if length == 126:
                length = struct.unpack(">H", read_exact(conn, 2))[0]
            elif length == 127:
                length = struct.unpack(">Q", read_exact(conn, 8))[0]
            mask = read_exact(conn, 4) if masked else b"\0\0\0\0"
            payload = bytes(c ^ mask[i % 4] for i, c in enumerate(read_exact(conn, length)))
            if opcode == 0:
                opcode = last_opcode
            last_opcode = opcode
            if opcode == 1:
                texts.append(payload.decode("utf-8", "replace"))
            elif opcode == 2:
                audio += payload
            elif opcode == 8:
                send_frame(conn, 8, payload[:2])
                break
            elif opcode == 9:
                send_frame(conn, 10, payload)
    except ConnectionError:
        pass
    samples = array.array("h", bytes(audio[: len(audio) // 2 * 2]))
    left, right = samples[0::2], samples[1::2]
    return {
        "request": request_line,
        "protocol": protocol,
        "texts": texts,
        "audio_bytes": len(audio),
        "peak_left": max((abs(s) for s in left), default=0),
        "peak_right": max((abs(s) for s in right), default=0),
    }


def main():
    host, port, report = sys.argv[1], int(sys.argv[2]), sys.argv[3]
    server = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    server.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    server.bind((host, port))
    server.listen(4)
    while True:
        conn, _ = server.accept()
        with conn:
            try:
                summary = serve(conn)
            except Exception as error:  # report the failure and keep serving
                summary = {"error": repr(error)}
        with open(report, "a") as out:
            out.write(json.dumps(summary) + "\n")


if __name__ == "__main__":
    main()
