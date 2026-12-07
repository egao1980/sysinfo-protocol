(in-package #:sysinfo-protocol)

;;; psutil / OSHI / OperatingSystemMXBean — CLOS protocol only.
;;; One backend per OS: sysinfo-backend-darwin, -linux, -windows. Loading the
;;; backend on its own OS sets *SYSINFO-BACKEND* (when NIL). Portable
;;; consumers depend on all three with (:feature …) in :depends-on.

(defclass sysinfo-backend () ()
  (:documentation "Base class. Every BACKEND-* generic has a method here that
signals UNSUPPORTED-METRIC, so a backend implements only what its OS has."))

(defvar *sysinfo-backend* nil
  "The backend the public functions use. Set by loading the backend for the
running OS.")

(defparameter +metrics+
  '(:cpu-count :cpu-times :per-cpu-times :cpu-frequency :load-average
    :virtual-memory :swap-memory :disk-partitions :disk-usage
    :net-io-counters :boot-time :pids :process-info :process-cmdline)
  "Capabilities BACKEND-SUPPORTS-P answers for.")

(defun %ensure-backend (&optional (backend *sysinfo-backend*))
  (or backend
      (error 'sysinfo-error
             :message "*sysinfo-backend* is nil — load sysinfo-backend-darwin, -linux or -windows")))

(defun %unsupported (metric)
  (error 'unsupported-metric :metric metric))

;;; Backend generics

(defgeneric backend-supports-p (backend metric)
  (:documentation "True when BACKEND reports METRIC (a keyword from +METRICS+) on
this OS. Unknown metrics are NIL.")
  (:method ((backend sysinfo-backend) metric)
    (declare (ignore metric))
    nil))

(defmacro %define-backend-generic (name metric lambda-list doc)
  `(defgeneric ,name (backend ,@lambda-list)
     (:documentation ,doc)
     (:method ((backend sysinfo-backend) ,@lambda-list)
       (declare (ignore ,@(remove-if (lambda (s) (member s lambda-list-keywords))
                                     (mapcar (lambda (p) (if (consp p) (car p) p))
                                             lambda-list))))
       (%unsupported ,metric))))

(%define-backend-generic backend-cpu-count :cpu-count (logical)
  "LOGICAL T: logical CPUs (hardware threads). NIL: physical cores, or NIL
when undeterminable.")

(%define-backend-generic backend-cpu-times :cpu-times ()
  "→ CPU-TIMES, system-wide.")

(%define-backend-generic backend-per-cpu-times :per-cpu-times ()
  "→ list of CPU-TIMES, one per logical CPU.")

(%define-backend-generic backend-cpu-frequency :cpu-frequency ()
  "→ CPU-FREQUENCY (MHz).")

(%define-backend-generic backend-load-average :load-average ()
  "→ (values 1min 5min 15min) as double-floats.")

(%define-backend-generic backend-virtual-memory :virtual-memory ()
  "→ VIRTUAL-MEMORY.")

(%define-backend-generic backend-swap-memory :swap-memory ()
  "→ SWAP-MEMORY.")

(%define-backend-generic backend-disk-partitions :disk-partitions (all)
  "→ list of DISK-PARTITION. ALL NIL: physical devices only (psutil all=False).")

(%define-backend-generic backend-disk-usage :disk-usage (path)
  "PATH: a namestring. → DISK-USAGE of the file system holding PATH.
A missing path signals SYSINFO-ERROR.")

(%define-backend-generic backend-net-io-counters :net-io-counters ()
  "→ list of NET-IO-COUNTERS, one per interface.")

(%define-backend-generic backend-boot-time :boot-time ()
  "→ boot time, seconds since the Unix epoch (double-float).")

(%define-backend-generic backend-current-pid :pids ()
  "→ this process's pid.")

(%define-backend-generic backend-pids :pids ()
  "→ sorted list of every pid.")

(%define-backend-generic backend-process-info :process-info (pid)
  "→ PROCESS-INFO. NO-SUCH-PROCESS when PID is gone; ZOMBIE-PROCESS when most
of it is; ACCESS-DENIED only when nothing at all can be read (otherwise the
fields the OS refused are NIL).")

(%define-backend-generic backend-process-cmdline :process-cmdline (pid)
  "→ list of strings (argv). NO-SUCH-PROCESS / ZOMBIE-PROCESS / ACCESS-DENIED.")

(defgeneric backend-pid-exists-p (backend pid)
  (:documentation "True when PID exists (also when it is not ours to read).")
  (:method ((backend sysinfo-backend) pid)
    (handler-case (progn (backend-process-info backend pid) t)
      (zombie-process () t)
      (no-such-process () nil)
      (access-denied () t))))

(defun %read-value ()
  (format *query-io* "~&Value (evaluated): ")
  (force-output *query-io*)
  (list (eval (read *query-io*))))

(defmacro %with-use-value ((what &optional pid &key values-list) &body body)
  "BODY with a USE-VALUE restart: return a value for WHAT (of PID) instead
of the error (unsupported metric, refused or gone pid, no backend).
VALUES-LIST: the value is a list returned as multiple values."
  `(restart-case (progn ,@body)
     (use-value (value)
       :report (lambda (s)
                 (format s "Return a value for ~(~a~)~@[ of pid ~a~] instead." ,what ,pid))
       :interactive %read-value
       ,(if values-list '(values-list value) 'value))))

;;; Public API — psutil names. Each takes :BACKEND (default *SYSINFO-BACKEND*).

(defun supports-p (metric &key (backend *sysinfo-backend*))
  (backend-supports-p (%ensure-backend backend) metric))

(defun cpu-count (&key (logical t) (backend *sysinfo-backend*))
  (%with-use-value ('cpu-count)
    (backend-cpu-count (%ensure-backend backend) logical)))

(defun cpu-times (&key (backend *sysinfo-backend*))
  (%with-use-value ('cpu-times)
    (backend-cpu-times (%ensure-backend backend))))

(defun per-cpu-times (&key (backend *sysinfo-backend*))
  (%with-use-value ('per-cpu-times)
    (backend-per-cpu-times (%ensure-backend backend))))

(defun cpu-frequency (&key (backend *sysinfo-backend*))
  (%with-use-value ('cpu-frequency)
    (backend-cpu-frequency (%ensure-backend backend))))

(defun load-average (&key (backend *sysinfo-backend*))
  "→ (values 1min 5min 15min). Windows signals UNSUPPORTED-METRIC."
  (%with-use-value ('load-average nil :values-list t)
    (backend-load-average (%ensure-backend backend))))

(defun virtual-memory (&key (backend *sysinfo-backend*))
  (%with-use-value ('virtual-memory)
    (backend-virtual-memory (%ensure-backend backend))))

(defun swap-memory (&key (backend *sysinfo-backend*))
  (%with-use-value ('swap-memory)
    (backend-swap-memory (%ensure-backend backend))))

(defun disk-partitions (&key all (backend *sysinfo-backend*))
  (%with-use-value ('disk-partitions)
    (backend-disk-partitions (%ensure-backend backend) all)))

(defun disk-usage (path &key (backend *sysinfo-backend*))
  "PATH: pathname or namestring."
  (%with-use-value ('disk-usage)
    (backend-disk-usage (%ensure-backend backend)
                        (if (pathnamep path) (namestring path) path))))

(defun net-io-counters (&key (pernic t) (backend *sysinfo-backend*))
  "PERNIC T (default): list, one per interface. NIL: one record, summed."
  (%with-use-value ('net-io-counters)
    (let ((nics (backend-net-io-counters (%ensure-backend backend))))
      (if pernic nics (net-io-counters-total nics)))))

(defun net-io-counters-total (nics)
  "Sum of the NET-IO-COUNTERS in NICS (NAME NIL)."
  (flet ((sum (key) (reduce #'+ nics :key key)))
    (make-net-io-counters
     :bytes-sent (sum #'net-io-counters-bytes-sent)
     :bytes-recv (sum #'net-io-counters-bytes-recv)
     :packets-sent (sum #'net-io-counters-packets-sent)
     :packets-recv (sum #'net-io-counters-packets-recv)
     :errin (sum #'net-io-counters-errin)
     :errout (sum #'net-io-counters-errout)
     :dropin (sum #'net-io-counters-dropin)
     :dropout (sum #'net-io-counters-dropout))))

(defun boot-time (&key (backend *sysinfo-backend*))
  "Seconds since the Unix epoch (double-float)."
  (%with-use-value ('boot-time)
    (backend-boot-time (%ensure-backend backend))))

(defun current-pid (&key (backend *sysinfo-backend*))
  (%with-use-value ('current-pid)
    (backend-current-pid (%ensure-backend backend))))

(defun pids (&key (backend *sysinfo-backend*))
  (%with-use-value ('pids)
    (backend-pids (%ensure-backend backend))))

(defun pid-exists-p (pid &key (backend *sysinfo-backend*))
  (check-type pid (integer 0))
  (%with-use-value ('pid-exists-p pid)
    (backend-pid-exists-p (%ensure-backend backend) pid)))

(defun process-info (pid &key (backend *sysinfo-backend*))
  "PID NIL = this process."
  (%with-use-value ('process-info pid)
    (let ((backend (%ensure-backend backend)))
      (backend-process-info backend (or pid (backend-current-pid backend))))))

(defun process-cmdline (pid &key (backend *sysinfo-backend*))
  "PID NIL = this process."
  (%with-use-value ('process-cmdline pid)
    (let ((backend (%ensure-backend backend)))
      (backend-process-cmdline backend (or pid (backend-current-pid backend))))))

(defun process-iterate (function &key (backend *sysinfo-backend*))
  "Call FUNCTION with the PROCESS-INFO of every pid, skipping processes that
exit meanwhile or refuse every field (psutil process_iter). → NIL.
Before a skip it signals SKIPPING-PROCESS (not an error) with restarts
CONTINUE (skip the pid) and USE-VALUE (call FUNCTION with this info
instead); a handler may pick one or unwind. Unhandled → skipped."
  (let ((backend (%ensure-backend backend)))
    (dolist (pid (backend-pids backend))
      (let ((info
              (restart-case
                  (handler-case (backend-process-info backend pid)
                    (process-lookup-error (e)
                      (signal 'skipping-process :pid pid :cause e)
                      nil))
                (continue ()
                  :report (lambda (s) (format s "Skip pid ~a." pid))
                  nil)
                (use-value (info)
                  :report (lambda (s) (format s "Use another process-info for pid ~a." pid))
                  :interactive %read-value
                  info))))
        (when info (funcall function info))))))

(defconstant +unix-epoch-universal-time+ 2208988800
  "(encode-universal-time 0 0 0 1 1 1970 0)")

(defun unix-time-to-universal-time (unix-seconds)
  "Seconds since the Unix epoch → CL universal time (integer, rounded)."
  (+ (round unix-seconds) +unix-epoch-universal-time+))
