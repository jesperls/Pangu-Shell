#!/usr/bin/env python3
import argparse
import json
import math
import os
import socket
import struct
import sys

MAGIC = 0x4B4C
VERSION = 1
FRAME_HDR_FMT = "<HBBIHH"
METER_FMT = "<Ifffff"


def recv_exact(sock, size):
    buf = bytearray()
    while len(buf) < size:
        chunk = sock.recv(size - len(buf))
        if not chunk:
            return None
        buf.extend(chunk)
    return bytes(buf)


def db_to_norm(db, floor=-60.0):
    if not math.isfinite(db) or db <= floor:
        return 0.0
    if db >= 0.0:
        return 1.0
    return (db - floor) / (-floor)


def parse_frame(hdr_bytes, body_bytes):
    magic, version, flags, seq, node_count, fft_bins = struct.unpack(FRAME_HDR_FMT, hdr_bytes)
    if magic != MAGIC or version != VERSION:
        raise ValueError(f"invalid telemetry header: magic={magic:#x} version={version}")
    meters = {}
    offset = 0
    for _ in range(node_count):
        node_id, peak_l, peak_r, rms_l, rms_r, gr_db = struct.unpack_from(METER_FMT, body_bytes, offset)
        offset += struct.calcsize(METER_FMT)
        peak = max(peak_l, peak_r)
        meters[str(node_id)] = {
            "peakL": round(peak_l, 2) if math.isfinite(peak_l) else -120.0,
            "peakR": round(peak_r, 2) if math.isfinite(peak_r) else -120.0,
            "rmsL": round(rms_l, 2) if math.isfinite(rms_l) else -120.0,
            "rmsR": round(rms_r, 2) if math.isfinite(rms_r) else -120.0,
            "grDb": round(gr_db, 2) if math.isfinite(gr_db) else 0.0,
            "level": round(db_to_norm(peak), 4),
        }
    fft = []
    if (flags & 1) and fft_bins > 0:
        raw_bins = struct.unpack_from(f"<{fft_bins}f", body_bytes, offset)
        fft = [round(db_to_norm(v, -72.0), 4) for v in raw_bins]
    return {"seq": seq, "meters": meters, "fft": fft}


def default_socket_path():
    env_path = os.environ.get("KLANG_TELEMETRY_SOCKET", "").strip()
    if env_path:
        return env_path
    runtime = os.environ.get("XDG_RUNTIME_DIR", "").strip()
    if runtime:
        return os.path.join(runtime, "klang", "telemetry.sock")
    user = os.environ.get("USER") or os.environ.get("LOGNAME") or "user"
    return f"/tmp/klang-{user}/telemetry.sock"


def stream_telemetry(sock_path, fps, fft_node_id):
    sub_hdr = struct.pack("<HBBI", MAGIC, VERSION, max(1, min(120, fps)), max(0, fft_node_id))
    hdr_size = struct.calcsize(FRAME_HDR_FMT)
    meter_size = struct.calcsize(METER_FMT)

    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as sock:
        sock.connect(sock_path)
        sock.sendall(sub_hdr)
        while True:
            hdr_bytes = recv_exact(sock, hdr_size)
            if hdr_bytes is None:
                return 0
            magic, version, flags, _seq, node_count, fft_bins = struct.unpack(FRAME_HDR_FMT, hdr_bytes)
            if magic != MAGIC or version != VERSION:
                return 1
            body_len = node_count * meter_size + ((fft_bins * 4) if (flags & 1) else 0)
            body_bytes = recv_exact(sock, body_len) if body_len > 0 else b""
            if body_bytes is None:
                return 0
            frame = parse_frame(hdr_bytes, body_bytes)
            sys.stdout.write(json.dumps(frame, separators=(",", ":")) + "\n")
            sys.stdout.flush()


def main():
    parser = argparse.ArgumentParser(description="Stream klangd binary telemetry as NDJSON")
    parser.add_argument("--socket", default=default_socket_path())
    parser.add_argument("--fps", type=int, default=30)
    parser.add_argument("--fft-node-id", type=int, default=0)
    args = parser.parse_args()
    try:
        sys.exit(stream_telemetry(args.socket, args.fps, args.fft_node_id))
    except (OSError, BrokenPipeError, KeyboardInterrupt):
        sys.exit(0)


if __name__ == "__main__":
    main()
