import json
import socket
import struct
import subprocess
import sys
import tempfile
import threading
import unittest
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parents[1] / "scripts"


class KlangTelemetryTest(unittest.TestCase):
    def test_streams_binary_meters_and_fft_over_unix_socket(self):
        with tempfile.TemporaryDirectory(prefix="pangu-klang-tel-") as tmpdir:
            sock_path = Path(tmpdir) / "telemetry.sock"
            received_sub = {}
            ready = threading.Event()

            def server():
                with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as srv:
                    srv.bind(str(sock_path))
                    srv.listen(1)
                    ready.set()
                    conn, _ = srv.accept()
                    with conn:
                        sub = conn.recv(8)
                        magic, version, fps, fft_node = struct.unpack("<HBBI", sub)
                        received_sub.update(
                            magic=magic, version=version, fps=fps, fft_node=fft_node
                        )
                        hdr = struct.pack("<HBBIHH", 0x4B4C, 1, 1, 7, 1, 3)
                        meter = struct.pack("<Ifffff", 42, -6.0, -12.0, -9.0, -15.0, -2.5)
                        fft = struct.pack("<3f", -72.0, -36.0, 0.0)
                        conn.sendall(hdr + meter + fft)

            t = threading.Thread(target=server, daemon=True)
            t.start()
            ready.wait(timeout=3)

            res = subprocess.run(
                [
                    sys.executable,
                    str(SCRIPTS / "klang_telemetry.py"),
                    "--socket",
                    str(sock_path),
                    "--fps",
                    "30",
                    "--fft-node-id",
                    "42",
                ],
                capture_output=True,
                text=True,
                timeout=5,
            )
            t.join(timeout=3)
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertEqual(received_sub, {"magic": 0x4B4C, "version": 1, "fps": 30, "fft_node": 42})
            lines = [line for line in res.stdout.splitlines() if line.strip()]
            self.assertEqual(len(lines), 1)
            frame = json.loads(lines[0])
            self.assertEqual(frame["seq"], 7)
            self.assertIn("42", frame["meters"])
            m = frame["meters"]["42"]
            self.assertAlmostEqual(m["peakL"], -6.0, places=2)
            self.assertAlmostEqual(m["grDb"], -2.5, places=2)
            self.assertAlmostEqual(m["level"], 0.9, places=3)
            self.assertEqual(len(frame["fft"]), 3)
            self.assertAlmostEqual(frame["fft"][0], 0.0, places=3)
            self.assertAlmostEqual(frame["fft"][1], 0.5, places=3)
            self.assertAlmostEqual(frame["fft"][2], 1.0, places=3)


if __name__ == "__main__":
    unittest.main()
