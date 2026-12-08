#!/usr/bin/env python3
import json
import os
import re
import signal
import subprocess
import sys
import time


class SystemMonitor:
    def __init__(self, disks=None):
        disks = disks if disks is not None else []
        self.prev_cpu_total = None
        self.prev_cpu_idle = 0
        self.monitored_disks = disks
        self.cpu_model = self._detect_cpu_model()
        self.gpu_info = self._detect_gpus()
        self.disk_types = self._detect_disk_types(disks)

    def _detect_cpu_model(self):
        try:
            with open("/proc/cpuinfo", "r") as f:
                for line in f:
                    if "model name" in line:
                        model = line.split(":", 1)[1].strip()
                        model = re.sub(
                            r" (?:CPU|FPU|APU|Processor|Dual-Core|Quad-Core|Six-Core|Eight-Core|Ten-Core|[0-9]+-Core)$",
                            "",
                            model,
                            flags=re.I,
                        )
                        model = re.sub(r" w/ Radeon.*$", "", model)
                        model = re.sub(r" with Radeon.*$", "", model)
                        model = re.sub(r" @.*$", "", model)
                        return " ".join(model.split())
        except Exception:
            pass
        for dt_path in ("/proc/device-tree/model", "/sys/firmware/devicetree/base/model"):
            try:
                with open(dt_path, "rb") as f:
                    model = f.read().rstrip(b"\x00").decode("utf-8", errors="replace").strip()
                    if model:
                        return model
            except OSError:
                pass
        return "Unknown CPU"

    def _detect_gpus(self):
        gpus = []
        nvidia_base = "/proc/driver/nvidia/gpus"
        if os.path.exists(nvidia_base):
            for entry in os.listdir(nvidia_base):
                path = os.path.join(nvidia_base, entry, "information")
                if os.path.exists(path):
                    gpu = {
                        "vendor": "nvidia",
                        "name": "NVIDIA GPU",
                        "pci_id": entry,
                        "power_path": "",
                    }
                    try:
                        with open(path, "r") as f:
                            for line in f:
                                if line.startswith("Model:"):
                                    gpu["name"] = line.split(":", 1)[1].strip()
                    except Exception:
                        pass
                    pci_path = f"/sys/bus/pci/devices/{entry}/power/runtime_status"
                    if os.path.exists(pci_path):
                        gpu["power_path"] = pci_path
                    gpus.append(gpu)

        drm_base = "/sys/class/drm"
        if os.path.exists(drm_base):
            for card in os.listdir(drm_base):
                if not card.startswith("card") or "-" in card:
                    continue

                vendor_path = f"{drm_base}/{card}/device/vendor"
                if not os.path.exists(vendor_path):
                    continue

                try:
                    with open(vendor_path, "r") as f:
                        vendor_id = f.read().strip().lower()

                    card_id = card.removeprefix("card")
                    if vendor_id == "0x1002":
                        gpus.append(
                            {
                                "vendor": "amd",
                                "name": f"AMD GPU {card_id}",
                                "card": card,
                            }
                        )
                    elif vendor_id == "0x8086":
                        gpus.append(
                            {
                                "vendor": "intel",
                                "name": f"Intel GPU {card_id}",
                                "card": card,
                            }
                        )
                except Exception:
                    pass
        return gpus

    @staticmethod
    def _mount_source_from_mountinfo(mount, lines):
        target = os.path.realpath(mount)
        best_len = -1
        best_source = None
        for line in lines:
            parts = line.split(" - ", 1)
            if len(parts) != 2:
                continue
            left = parts[0].split()
            right = parts[1].split()
            if len(left) < 5 or len(right) < 2:
                continue
            mp = left[4].replace("\\040", " ").replace("\\011", "\t").replace("\\012", "\n").replace("\\134", "\\")
            if target == mp or (mp == "/" or target.startswith(mp + "/")):
                if len(mp) > best_len:
                    best_len = len(mp)
                    best_source = right[1]
        return best_source

    @staticmethod
    def _sysfs_block_for_source(source):
        if not source or not source.startswith("/dev/"):
            return None
        try:
            st = os.stat(source)
            block = os.path.realpath(f"/sys/dev/block/{os.major(st.st_rdev)}:{os.minor(st.st_rdev)}")
            seen = set()
            while block not in seen:
                seen.add(block)
                if os.path.exists(os.path.join(block, "partition")):
                    block = os.path.dirname(block)
                slaves_dir = os.path.join(block, "slaves")
                if os.path.isdir(slaves_dir):
                    slaves = sorted(os.listdir(slaves_dir))
                    if slaves:
                        block = os.path.realpath(os.path.join(slaves_dir, slaves[0]))
                        continue
                break
            return block
        except OSError:
            return None

    def _detect_disk_types(self, disks):
        types = {}
        mountinfo_lines = []
        try:
            with open("/proc/self/mountinfo", "r") as f:
                mountinfo_lines = f.read().splitlines()
        except OSError:
            pass
        for mount in disks:
            types[mount] = "unknown"
            try:
                source = self._mount_source_from_mountinfo(mount, mountinfo_lines)
                block = self._sysfs_block_for_source(source)
                if not block:
                    device = os.stat(mount).st_dev
                    block = os.path.realpath(f"/sys/dev/block/{os.major(device)}:{os.minor(device)}")
                    if os.path.exists(os.path.join(block, "partition")):
                        block = os.path.dirname(block)
                with open(os.path.join(block, "queue", "rotational")) as file:
                    types[mount] = "hdd" if file.read().strip() == "1" else "ssd"
            except OSError:
                pass
        return types

    def get_cpu(self):
        try:
            with open("/proc/stat", "r") as f:
                line = f.readline()
                if not line.startswith("cpu "):
                    return 0.0
                values = [int(x) for x in line.split()[1:]]
                idle = values[3] + values[4]
                total = sum(values[:8])  # guest time is already included in user/nice.
                if self.prev_cpu_total is None:
                    self.prev_cpu_total, self.prev_cpu_idle = total, idle
                    return 0.0
                diff_idle = idle - self.prev_cpu_idle
                diff_total = total - self.prev_cpu_total
                self.prev_cpu_total = total
                self.prev_cpu_idle = idle
                if diff_total <= 0:
                    return 0.0
                return max(
                    0.0, min(100.0, ((diff_total - diff_idle) * 100.0) / diff_total)
                )
        except Exception:
            return 0.0

    def _find_cpu_temp_path(self):
        base = "/sys/class/hwmon"
        preferred = ("tctl", "package id 0", "tdie", "cpu")
        fallback = None
        if os.path.exists(base):
            for hwmon in sorted(os.listdir(base)):
                path = os.path.join(base, hwmon)
                try:
                    with open(os.path.join(path, "name"), "r", encoding="utf-8") as f:
                        name = f.read().strip()
                    if name not in (
                        "coretemp",
                        "k10temp",
                        "zenpower",
                        "cpu_thermal",
                        "x86_pkg_temp",
                    ):
                        continue
                    for item in sorted(os.listdir(path)):
                        if not (item.endswith("_input") and item.startswith("temp")):
                            continue
                        sensor = os.path.join(path, item)
                        label_path = os.path.join(path, item[:-6] + "_label")
                        label = ""
                        if os.path.exists(label_path):
                            try:
                                with open(label_path, "r", encoding="utf-8") as lf:
                                    label = lf.read().strip().lower()
                            except Exception:
                                pass
                        if any(p in label for p in preferred):
                            return sensor
                        if fallback is None:
                            fallback = sensor
                except Exception:
                    continue
        if fallback is not None:
            return fallback

        tz_base = "/sys/class/thermal"
        if os.path.exists(tz_base):
            for zone in sorted(os.listdir(tz_base)):
                if not zone.startswith("thermal_zone"):
                    continue
                zpath = os.path.join(tz_base, zone)
                temp_file = os.path.join(zpath, "temp")
                if not os.path.isfile(temp_file):
                    continue
                try:
                    with open(os.path.join(zpath, "type"), "r", encoding="utf-8") as f:
                        ztype = f.read().strip().lower()
                    if any(k in ztype for k in ("cpu", "cpuss", "x86_pkg", "soc", "tctl")):
                        return temp_file
                    if fallback is None:
                        fallback = temp_file
                except OSError:
                    continue
        return fallback

    def get_cpu_temp(self):
        if not hasattr(self, "_cpu_temp_path"):
            self._cpu_temp_path = self._find_cpu_temp_path()
        if not self._cpu_temp_path:
            return -1
        try:
            with open(self._cpu_temp_path, "r") as f:
                val = int(f.read().strip())
                if 10000 < val < 120000:
                    return val // 1000
        except Exception:
            self._cpu_temp_path = self._find_cpu_temp_path()
        return -1

    def get_mem(self):
        try:
            mem_total = 0
            mem_available = 0
            with open("/proc/meminfo", "r") as f:
                for line in f:
                    if line.startswith("MemTotal:"):
                        mem_total = int(line.split()[1])
                    elif line.startswith("MemAvailable:"):
                        mem_available = int(line.split()[1])
                    if mem_total > 0 and mem_available > 0:
                        break
            if mem_total == 0:
                return 0.0, 0, 0, 0
            mem_used = mem_total - mem_available
            return (mem_used * 100.0) / mem_total, mem_total, mem_used, mem_available
        except Exception:
            return 0.0, 0, 0, 0

    def get_disk_usage(self, disks):
        usage_map = {}
        for mount in disks:
            try:
                st = os.statvfs(mount)
                total = st.f_blocks * st.f_frsize
                if total > 0:
                    used = total - (st.f_bavail * st.f_frsize)
                    usage_map[mount] = (used / total) * 100.0
                else:
                    usage_map[mount] = 0.0
            except Exception:
                usage_map[mount] = 0.0
        return usage_map

    def get_gpu_stats(self):
        usages = []
        temps = []
        for gpu in self.gpu_info:
            u, t = 0.0, -1
            if gpu["vendor"] == "nvidia":
                is_active = True
                if gpu.get("power_path"):
                    try:
                        with open(gpu["power_path"], "r") as f:
                            is_active = f.read().strip() == "active"
                    except Exception:
                        pass

                if is_active:
                    try:
                        out = (
                            subprocess.check_output(
                                [
                                    "nvidia-smi",
                                    "-i",
                                    gpu["pci_id"],
                                    "--query-gpu=utilization.gpu,temperature.gpu",
                                    "--format=csv,noheader,nounits",
                                ],
                                timeout=2,
                                stderr=subprocess.DEVNULL
                            )
                            .decode("utf-8")
                            .strip()
                        )
                        parts = out.split(",")
                        if len(parts) >= 2:
                            u, t = float(parts[0]), int(parts[1])
                    except Exception:
                        pass
                else:
                    u, t = 0.0, -1
            elif gpu["vendor"] == "amd":
                card = gpu["card"]
                try:
                    with open(
                        f"/sys/class/drm/{card}/device/gpu_busy_percent", "r"
                    ) as f:
                        u = float(f.read().strip())
                except Exception:
                    pass
                try:
                    hwmon_base = f"/sys/class/drm/{card}/device/hwmon"
                    if os.path.exists(hwmon_base):
                        hwmon_dir = os.listdir(hwmon_base)[0]
                        with open(
                            os.path.join(hwmon_base, hwmon_dir, "temp1_input"), "r"
                        ) as f:
                            t = int(f.read().strip()) // 1000
                except Exception:
                    pass
            elif gpu["vendor"] == "intel":
                pass
            usages.append(u)
            temps.append(t)
        return usages, temps


if __name__ == "__main__":
    interval_ms = 2000
    disks = ["/"]

    if len(sys.argv) > 1:
        try:
            interval_ms = int(sys.argv[1])
            if interval_ms < 100:
                interval_ms = 2000
            disks = sys.argv[2:] if len(sys.argv) > 2 else ["/"]
        except ValueError:
            print(json.dumps({"error": "invalid interval"}), flush=True)
            sys.exit(1)

    monitor = SystemMonitor(disks)
    interval_sec = max(0.1, interval_ms / 1000.0)

    print(
        json.dumps(
            {
                "static": {
                    "cpu_model": monitor.cpu_model,
                    "gpu_names": [g["name"] for g in monitor.gpu_info],
                    "gpu_vendors": [g["vendor"] for g in monitor.gpu_info],
                    "disk_types": monitor.disk_types,
                    "gpu_count": len(monitor.gpu_info),
                }
            }
        ),
        flush=True,
    )

    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))

    try:
        while True:
            cpu_usage = monitor.get_cpu()
            cpu_temp = monitor.get_cpu_temp()
            ram_usage, ram_total, ram_used, ram_avail = monitor.get_mem()
            disk_usage = monitor.get_disk_usage(disks)
            gpu_usages, gpu_temps = monitor.get_gpu_stats()

            print(
                json.dumps(
                    {
                        "cpu": {"usage": cpu_usage, "temp": cpu_temp},
                        "ram": {
                            "usage": ram_usage,
                            "total": ram_total,
                            "used": ram_used,
                            "available": ram_avail,
                        },
                        "disk": {"usage": disk_usage},
                        "gpu": {
                            "detected": len(monitor.gpu_info) > 0,
                            "count": len(monitor.gpu_info),
                            "usages": gpu_usages,
                            "temps": gpu_temps,
                        },
                    }
                ),
                flush=True,
            )
            time.sleep(interval_sec)
    except (KeyboardInterrupt, BrokenPipeError):
        sys.exit(0)
