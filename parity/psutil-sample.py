"""Print a psutil sample as one Lisp form (read with *read-eval* NIL).

Usage: python psutil-sample.py PID DISK-PATH [CHILD-PID]
Run by sysinfo-protocol/parity through `uv run --with psutil`.
"""

import sys

import psutil


class Plist(dict):
    """Printed as a property list with keyword keys."""


def lisp(x):
    if isinstance(x, Plist):
        return "(" + " ".join(":" + k + " " + lisp(v) for k, v in x.items()) + ")"
    if x is None or x is False:
        return "NIL"
    if x is True:
        return "T"
    if isinstance(x, int):
        return str(int(x))  # IntEnum (nice on Windows) prints as a name before 3.11
    if isinstance(x, float):
        s = repr(x)
        return s.replace("e", "d") if "e" in s else s + "d0"
    if isinstance(x, str):
        return '"' + x.replace("\\", "\\\\").replace('"', '\\"') + '"'
    if hasattr(x, "_fields"):
        return "(" + " ".join(
            ":" + f.replace("_", "-") + " " + lisp(getattr(x, f)) for f in x._fields
        ) + ")"
    if isinstance(x, dict):
        return "(" + " ".join("(" + lisp(k) + " " + lisp(v) + ")" for k, v in x.items()) + ")"
    if isinstance(x, (list, tuple, set)):
        return "(" + " ".join(lisp(i) for i in x) + ")"
    raise TypeError(type(x))


def attempt(f):
    try:
        return f()
    except (psutil.Error, OSError, NotImplementedError, AttributeError):
        return None


PROC_ATTRS = ["pid", "ppid", "name", "exe", "status", "username", "create_time",
              "num_threads", "nice", "cmdline"]


def process(pid):
    try:
        p = psutil.Process(pid)
    except psutil.NoSuchProcess:
        return None
    d = p.as_dict(attrs=PROC_ATTRS, ad_value=None)
    mem = attempt(p.memory_info)
    cpu = attempt(p.cpu_times)
    d["rss"] = mem and mem.rss
    d["vms"] = mem and mem.vms
    d["cpu_user"] = cpu and cpu.user
    d["cpu_system"] = cpu and cpu.system
    d["uid"] = attempt(lambda: p.uids().real) if hasattr(p, "uids") else None
    return Plist((k.replace("_", "-"), v) for k, v in d.items())


def main():
    pid = int(sys.argv[1])
    disk = sys.argv[2]
    child = int(sys.argv[3]) if len(sys.argv) > 3 else None
    out = [
        ("cpu-count-logical", psutil.cpu_count()),
        ("cpu-count-physical", psutil.cpu_count(logical=False)),
        ("boot-time", psutil.boot_time()),
        ("cpu-times", psutil.cpu_times()),
        ("per-cpu-times", psutil.cpu_times(percpu=True)),
        ("load-average", attempt(psutil.getloadavg)),
        ("virtual-memory", psutil.virtual_memory()),
        ("swap-memory", attempt(psutil.swap_memory)),
        ("disk-partitions", psutil.disk_partitions(all=False)),
        ("disk-partitions-all", psutil.disk_partitions(all=True)),
        ("disk-usage", attempt(lambda: psutil.disk_usage(disk))),
        ("net-io-counters", attempt(lambda: psutil.net_io_counters(pernic=True))),
        ("pids", psutil.pids()),
        ("process", process(pid)),
        ("process-1", process(1)),
        ("process-child", child and process(child)),
    ]
    sys.stdout.write("(" + " ".join(":" + k + " " + lisp(v) for k, v in out) + ")\n")


main()
