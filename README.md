# sysinfo-protocol

System information for cl-stack: CPU, memory, disks, network, processes.
The CLOS protocol only. Python's [psutil](https://github.com/giampaolo/psutil)
is the reference: same metrics, same definitions, checked against psutil on
the same machine.

| OS | Backend |
|----|---------|
| macOS | [sysinfo-backend-darwin](https://github.com/egao1980/sysinfo-backend-darwin) |
| Linux | [sysinfo-backend-linux](https://github.com/egao1980/sysinfo-backend-linux) |
| Windows | [sysinfo-backend-windows](https://github.com/egao1980/sysinfo-backend-windows) |

Loading the backend for the running OS sets `*sysinfo-backend*`. Portable
code depends on all three; each one loads anywhere and supports nothing off
its OS:

```lisp
:depends-on ("sysinfo-protocol"
             (:feature :darwin "sysinfo-backend-darwin")
             (:feature :linux "sysinfo-backend-linux")
             (:feature :windows "sysinfo-backend-windows"))
```

## Use

```lisp
(sysinfo-protocol:cpu-count)                    ; → 10
(sysinfo-protocol:cpu-percent :interval 0.5)    ; → 12.3d0, sample
(sysinfo-protocol:virtual-memory)               ; → #S(VIRTUAL-MEMORY :TOTAL … :PERCENT 65.7d0 …)
(sysinfo-protocol:disk-usage "/")
(sysinfo-protocol:net-io-counters :pernic nil)
(sysinfo-protocol:process-info nil)             ; this process
(sysinfo-protocol:process-iterate #'print)      ; every readable process
```

| psutil | here |
|--------|------|
| `cpu_count(logical)` | `cpu-count &key logical` |
| `cpu_times(percpu)` | `cpu-times`, `per-cpu-times` |
| `cpu_percent(interval, percpu)` | `cpu-percent &key interval percpu since` → `(values percent sample)` |
| `cpu_freq()` | `cpu-frequency` |
| `getloadavg()` | `load-average` → 3 values |
| `virtual_memory()`, `swap_memory()` | `virtual-memory`, `swap-memory` |
| `disk_partitions(all)`, `disk_usage(path)` | `disk-partitions &key all`, `disk-usage` |
| `net_io_counters(pernic)` | `net-io-counters &key pernic` |
| `boot_time()` | `boot-time` (Unix seconds) |
| `pids()`, `pid_exists(pid)` | `pids`, `pid-exists-p` |
| `Process(pid).oneshot()` | `process-info pid` → `process-info` record |
| `Process(pid).cmdline()` | `process-cmdline pid` |
| `Process(pid).cpu_percent(interval)` | `process-cpu-percent pid &key interval` |
| `process_iter()` | `process-iterate function` |

Records are read-only structs. Units: bytes, seconds (double-float),
percent 0–100 rounded to 0.1, times since the Unix epoch. A NIL slot means
the OS does not report that field (or refused, for another user's process).

`cpu-percent` keeps no hidden state: pass the sample it returns as `:since`
next time, or let it sleep `:interval` between two samples.

## Conditions

- `sysinfo-error` (`message`, `cause`)
  - `unsupported-metric` (`metric`): the backend cannot report it here; `supports-p` is NIL for it.
  - `process-lookup-error` (`pid`)
    - `no-such-process` → `zombie-process`
    - `access-denied`: nothing about the pid is readable.
- `skipping-process` (`pid`, `cause`): not an error. `process-iterate`
  signals it before it skips a pid that refused or exited.

Restarts:

- Every public call (`cpu-count`, `load-average`, `process-info`,
  `process-cmdline`, …) offers `use-value`: return this value instead of the
  error. `load-average` takes a list of three and returns them as values.
- `process-iterate`: `continue` skips the pid (also the default when no
  handler acts), `use-value` passes another `process-info` to the function.

```lisp
(handler-bind ((sysinfo-protocol:access-denied (lambda (c) (use-value nil c))))
  (sysinfo-protocol:process-info 1))                ; → NIL for another user's pid

(handler-bind ((sysinfo-protocol:skipping-process
                 (lambda (c) (format t "skip ~a~%" (sysinfo-protocol:process-error-pid c)))))
  (sysinfo-protocol:process-iterate #'print))       ; prints each skipped pid
```

## Writing a backend

Subclass `sysinfo-backend`, specialize the `backend-*` generics your OS has
and `backend-supports-p`. The rest signal `unsupported-metric`.

Two test helpers ship with the protocol:

- `sysinfo-protocol/suite`: `run-sysinfo-suite :backend b` checks invariants
  on the live machine → `(values failures passed skipped)`.
- `sysinfo-protocol/parity`: `run-psutil-parity :backend b` compares with
  psutil run through `uv run --with psutil` (skip when `psutil-available-p`
  is NIL). Moving counters must fall between a psutil sample taken before
  ours and one taken after. Status is compared for pid 1 and a sleeping
  child it starts (`sleep`, `ping` on Windows). In CI, give the reusable test workflow
  `with: { uv: "true" }` so uv is on PATH.

## Test

```sh
cl-repo test sysinfo-protocol
```

MIT.
