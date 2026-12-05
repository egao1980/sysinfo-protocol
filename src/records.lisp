(in-package #:sysinfo-protocol)

;;; Plain read-only records, one per psutil namedtuple.
;;; Units: bytes (integers), seconds (double-float), percent 0–100
;;; (double-float, rounded to 0.1 like psutil), times since the Unix
;;; epoch (double-float). A NIL slot = the OS does not report it.

(deftype seconds () 'double-float)
(deftype bytes () '(integer 0))

(defstruct (cpu-times (:copier nil))
  "Cumulative CPU time in seconds. Fields the OS lacks are NIL.
macOS: user nice system idle. Linux: all. Windows: user system idle irq."
  (user 0d0 :type seconds :read-only t)
  (nice nil :type (or null seconds) :read-only t)
  (system 0d0 :type seconds :read-only t)
  (idle 0d0 :type seconds :read-only t)
  (iowait nil :type (or null seconds) :read-only t)
  (irq nil :type (or null seconds) :read-only t)
  (softirq nil :type (or null seconds) :read-only t)
  (steal nil :type (or null seconds) :read-only t)
  (guest nil :type (or null seconds) :read-only t)
  (guest-nice nil :type (or null seconds) :read-only t))

(defstruct (cpu-frequency (:copier nil))
  "MHz. MIN / MAX are 0d0 when unknown (psutil)."
  (current 0d0 :type double-float :read-only t)
  (min 0d0 :type double-float :read-only t)
  (max 0d0 :type double-float :read-only t))

(defstruct (virtual-memory (:copier nil))
  "Physical memory. AVAILABLE = what a new process can get without swapping.
PERCENT = (TOTAL - AVAILABLE) / TOTAL. USED / FREE follow the OS tools
\(free, vm_stat, Task Manager), so USED + FREE need not equal TOTAL."
  (total 0 :type bytes :read-only t)
  (available 0 :type bytes :read-only t)
  (used 0 :type bytes :read-only t)
  (free 0 :type bytes :read-only t)
  (percent 0d0 :type double-float :read-only t)
  (active nil :type (or null bytes) :read-only t)
  (inactive nil :type (or null bytes) :read-only t)
  (wired nil :type (or null bytes) :read-only t)
  (buffers nil :type (or null bytes) :read-only t)
  (cached nil :type (or null bytes) :read-only t)
  (shared nil :type (or null bytes) :read-only t)
  (slab nil :type (or null bytes) :read-only t))

(defstruct (swap-memory (:copier nil))
  "Swap. SIN / SOUT: bytes swapped in / out since boot (NIL when unknown)."
  (total 0 :type bytes :read-only t)
  (used 0 :type bytes :read-only t)
  (free 0 :type bytes :read-only t)
  (percent 0d0 :type double-float :read-only t)
  (sin nil :type (or null bytes) :read-only t)
  (sout nil :type (or null bytes) :read-only t))

(defstruct (disk-partition (:copier nil))
  "A mounted file system. OPTIONS: mount options as a list of strings
\(psutil's comma-separated opts, split)."
  (device "" :type string :read-only t)
  (mountpoint "" :type string :read-only t)
  (fstype "" :type string :read-only t)
  (options '() :type list :read-only t))

(defstruct (disk-usage (:copier nil))
  "PERCENT = USED / (USED + FREE): FREE is what an unprivileged user can
use, so root-reserved blocks are left out (psutil, df)."
  (total 0 :type bytes :read-only t)
  (used 0 :type bytes :read-only t)
  (free 0 :type bytes :read-only t)
  (percent 0d0 :type double-float :read-only t))

(defstruct (net-io-counters (:copier nil))
  "Counters for one interface since boot (NAME = interface name), or the
sum over all of them (NAME NIL)."
  (name nil :type (or null string) :read-only t)
  (bytes-sent 0 :type bytes :read-only t)
  (bytes-recv 0 :type bytes :read-only t)
  (packets-sent 0 :type bytes :read-only t)
  (packets-recv 0 :type bytes :read-only t)
  (errin 0 :type bytes :read-only t)
  (errout 0 :type bytes :read-only t)
  (dropin 0 :type bytes :read-only t)
  (dropout 0 :type bytes :read-only t))

(defstruct (process-info (:copier nil))
  "One process, read at once (psutil's oneshot). A NIL slot = the OS would
not tell (another user's process) or does not report it.
STATUS: :running :sleeping :disk-sleep :stopped :tracing-stop :zombie :dead
:idle :waking :parked :locked :waiting. CREATE-TIME: seconds since the Unix
epoch. CPU-USER / CPU-SYSTEM: seconds. RSS / VMS: bytes."
  (pid 0 :type (integer 0) :read-only t)
  (ppid nil :type (or null (integer 0)) :read-only t)
  (name nil :type (or null string) :read-only t)
  (exe nil :type (or null string) :read-only t)
  (status nil :type (or null keyword) :read-only t)
  (uid nil :type (or null integer) :read-only t)
  (username nil :type (or null string) :read-only t)
  (create-time nil :type (or null double-float) :read-only t)
  (num-threads nil :type (or null (integer 0)) :read-only t)
  (rss nil :type (or null bytes) :read-only t)
  (vms nil :type (or null bytes) :read-only t)
  (cpu-user nil :type (or null seconds) :read-only t)
  (cpu-system nil :type (or null seconds) :read-only t)
  (nice nil :type (or null integer) :read-only t))

(defun usage-percent (used total)
  "USED / TOTAL × 100 rounded to 0.1 (psutil usage_percent, round_=1).
0d0 when TOTAL is zero."
  (if (zerop total)
      0d0
      (/ (round (* 1000 used) total) 10d0)))
