(in-package #:sysinfo-protocol/suite)

;;; Conformance checks for any sysinfo backend, on the live machine.
;;; Each check: (name metric thunk). THUNK returns a list of complaint
;;; strings (empty = pass). METRIC gates it: when BACKEND-SUPPORTS-P is NIL
;;; the check only verifies that the call signals UNSUPPORTED-METRIC.

(defvar *checks* '())

(defmacro defcheck (name metric &body body)
  "BODY runs with BACKEND bound; (complain fmt args…) records a failure."
  `(progn
     (setf *checks* (remove ',name *checks* :key #'first))
     (setf *checks*
           (append *checks*
                   (list (list ',name ,metric
                               (lambda (backend)
                                 (declare (ignorable backend))
                                 (let ((complaints '()))
                                   (flet ((complain (fmt &rest args)
                                            (push (apply #'format nil fmt args) complaints)))
                                     (declare (ignorable #'complain))
                                     ,@body)
                                   (nreverse complaints)))))))
     ',name))

(defun suite-check-names ()
  (mapcar #'first *checks*))

(defun %now-unix ()
  (- (get-universal-time) 2208988800))

(defun %nonneg-time-p (x) (or (null x) (and (typep x 'double-float) (>= x 0d0))))

(defun %cpu-times-complaints (times label)
  (let ((out '()))
    (unless (cpu-times-p times)
      (return-from %cpu-times-complaints (list (format nil "~a: not a cpu-times: ~s" label times))))
    (dolist (f (list #'cpu-times-user #'cpu-times-nice #'cpu-times-system #'cpu-times-idle
                     #'cpu-times-iowait #'cpu-times-irq #'cpu-times-softirq
                     #'cpu-times-steal #'cpu-times-guest #'cpu-times-guest-nice))
      (unless (%nonneg-time-p (funcall f times))
        (push (format nil "~a: ~a = ~s" label f (funcall f times)) out)))
    (unless (plusp (cpu-times-total times))
      (push (format nil "~a: zero total" label) out))
    out))

;;; CPU

(defcheck cpu-count :cpu-count
  (let ((logical (backend-cpu-count backend t))
        (physical (backend-cpu-count backend nil)))
    (unless (and (integerp logical) (plusp logical))
      (complain "logical count ~s" logical))
    (unless (or (null physical)
                (and (integerp physical) (plusp physical)
                     (integerp logical) (<= physical logical)))
      (complain "physical count ~s (logical ~s)" physical logical))))

(defcheck cpu-times :cpu-times
  (let ((a (backend-cpu-times backend)))
    (mapc #'complain (%cpu-times-complaints a "first sample"))
    (sleep 0.05)
    (let ((b (backend-cpu-times backend)))
      (mapc #'complain (%cpu-times-complaints b "second sample"))
      (when (and (cpu-times-p a) (cpu-times-p b)
                 (< (cpu-times-total b) (cpu-times-total a)))
        (complain "total went backwards: ~a → ~a" (cpu-times-total a) (cpu-times-total b)))
      (let ((p (cpu-times-percent a b)))
        (unless (<= 0d0 p 100d0) (complain "percent ~s" p))))))

(defcheck per-cpu-times :per-cpu-times
  (let ((all (backend-per-cpu-times backend)))
    (unless (and (consp all) (every #'cpu-times-p all))
      (complain "not a list of cpu-times: ~s" all))
    (when (and (supports-p :cpu-count :backend backend)
               (/= (length all) (backend-cpu-count backend t)))
      (complain "~d entries, ~d logical CPUs" (length all) (backend-cpu-count backend t)))
    (loop for times in all for i from 0
          do (mapc #'complain (%cpu-times-complaints times (format nil "cpu ~d" i))))))

(defcheck cpu-frequency :cpu-frequency
  (let ((f (backend-cpu-frequency backend)))
    (unless (and (cpu-frequency-p f) (plusp (cpu-frequency-current f)))
      (complain "frequency ~s" f))))

(defcheck load-average :load-average
  (let ((l (multiple-value-list (backend-load-average backend))))
    (unless (and (= 3 (length l))
                 (every (lambda (x) (and (typep x 'double-float) (>= x 0d0))) l))
      (complain "load average ~s" l))))

;;; Memory

(defcheck virtual-memory :virtual-memory
  (let ((m (backend-virtual-memory backend)))
    (if (not (virtual-memory-p m))
        (complain "not a virtual-memory: ~s" m)
        (let ((total (virtual-memory-total m)))
          (unless (plusp total) (complain "total ~d" total))
          (dolist (f (list #'virtual-memory-available #'virtual-memory-used
                           #'virtual-memory-free))
            (unless (<= 0 (funcall f m) total)
              (complain "~a = ~d, total ~d" f (funcall f m) total)))
          (unless (<= 0d0 (virtual-memory-percent m) 100d0)
            (complain "percent ~s" (virtual-memory-percent m)))
          (unless (= (virtual-memory-percent m)
                     (usage-percent (- total (virtual-memory-available m)) total))
            (complain "percent ~s ≠ (total - available) / total" (virtual-memory-percent m)))))))

(defcheck swap-memory :swap-memory
  (let ((s (backend-swap-memory backend)))
    (if (not (swap-memory-p s))
        (complain "not a swap-memory: ~s" s)
        (progn
          (unless (<= 0 (swap-memory-used s) (swap-memory-total s))
            (complain "used ~d total ~d" (swap-memory-used s) (swap-memory-total s)))
          (unless (<= 0 (swap-memory-free s) (swap-memory-total s))
            (complain "free ~d total ~d" (swap-memory-free s) (swap-memory-total s)))
          (unless (<= 0d0 (swap-memory-percent s) 100d0)
            (complain "percent ~s" (swap-memory-percent s)))))))

;;; Disks

(defcheck disk-partitions :disk-partitions
  (let ((parts (backend-disk-partitions backend nil))
        (all (backend-disk-partitions backend t)))
    (unless (and (consp parts) (every #'disk-partition-p parts))
      (complain "physical partitions ~s" parts))
    (unless (every #'disk-partition-p all)
      (complain "all partitions ~s" all))
    (unless (>= (length all) (length parts))
      (complain "all (~d) shorter than physical (~d)" (length all) (length parts)))
    (dolist (p parts)
      (when (zerop (length (disk-partition-mountpoint p)))
        (complain "empty mountpoint: ~s" p))
      (unless (every #'stringp (disk-partition-options p))
        (complain "options not strings: ~s" p)))))

(defcheck disk-usage :disk-usage
  (let ((root (namestring (user-homedir-pathname))))
    (let ((u (backend-disk-usage backend root)))
      (if (not (disk-usage-p u))
          (complain "not a disk-usage: ~s" u)
          (progn
            (unless (plusp (disk-usage-total u)) (complain "total ~d" (disk-usage-total u)))
            (unless (<= (disk-usage-used u) (disk-usage-total u))
              (complain "used ~d > total ~d" (disk-usage-used u) (disk-usage-total u)))
            (unless (<= (disk-usage-free u) (disk-usage-total u))
              (complain "free ~d > total ~d" (disk-usage-free u) (disk-usage-total u)))
            (unless (= (disk-usage-percent u)
                       (usage-percent (disk-usage-used u)
                                      (+ (disk-usage-used u) (disk-usage-free u))))
              (complain "percent ~s" (disk-usage-percent u))))))
    (handler-case
        (progn (backend-disk-usage backend (concatenate 'string root "no-such-dir-4b1f/x"))
               (complain "missing path did not signal"))
      (unsupported-metric (c) (complain "missing path: ~a" c))
      (sysinfo-error () nil))))

;;; Network

(defcheck net-io-counters :net-io-counters
  (let ((nics (backend-net-io-counters backend)))
    (unless (and (consp nics) (every #'net-io-counters-p nics))
      (complain "not a list of net-io-counters: ~s" nics))
    (unless (every #'net-io-counters-name nics)
      (complain "unnamed interface"))
    (let ((names (mapcar #'net-io-counters-name nics)))
      (unless (= (length names) (length (remove-duplicates names :test #'string=)))
        (complain "duplicate interface names ~s" names)))))

;;; Boot, pids, processes

(defcheck boot-time :boot-time
  (let ((b (backend-boot-time backend))
        (now (%now-unix)))
    (unless (and (typep b 'double-float)
                 (< (- now (* 3650 86400)) b (+ now 1)))
      (complain "boot time ~s (now ~d)" b now))))

(defcheck pids :pids
  (let ((pids (backend-pids backend))
        (me (backend-current-pid backend)))
    (unless (and (consp pids) (every (lambda (p) (typep p '(integer 0))) pids))
      (complain "pids ~s" (subseq pids 0 (min 10 (length pids)))))
    (unless (equal pids (sort (copy-list pids) #'<))
      (complain "pids not sorted"))
    (unless (member me pids)
      (complain "own pid ~d missing" me))
    (unless (backend-pid-exists-p backend me)
      (complain "pid-exists-p own pid"))
    (when (backend-pid-exists-p backend 99999999)
      (complain "pid-exists-p 99999999"))))

(defcheck process-info :process-info
  (let* ((me (backend-current-pid backend))
         (info (backend-process-info backend me))
         (now (%now-unix)))
    (if (not (process-info-p info))
        (complain "not a process-info: ~s" info)
        (progn
          (unless (= me (process-info-pid info)) (complain "pid ~s" (process-info-pid info)))
          (unless (and (integerp (process-info-ppid info))
                       (/= me (process-info-ppid info)))
            (complain "ppid ~s" (process-info-ppid info)))
          (unless (and (stringp (process-info-name info))
                       (plusp (length (process-info-name info))))
            (complain "name ~s" (process-info-name info)))
          (unless (member (process-info-status info) '(:running :sleeping :idle :waking))
            (complain "own status ~s" (process-info-status info)))
          (let ((ct (process-info-create-time info)))
            (unless (and ct
                         (or (not (supports-p :boot-time :backend backend))
                             (>= (+ ct 2) (backend-boot-time backend)))
                         (<= ct (+ now 1)))
              (complain "create-time ~s (now ~d)" ct now)))
          (unless (and (process-info-num-threads info) (plusp (process-info-num-threads info)))
            (complain "num-threads ~s" (process-info-num-threads info)))
          (unless (and (process-info-rss info) (plusp (process-info-rss info)))
            (complain "rss ~s" (process-info-rss info)))
          (unless (and (process-info-vms info)
                       (>= (process-info-vms info) (process-info-rss info)))
            (complain "vms ~s rss ~s" (process-info-vms info) (process-info-rss info)))
          (unless (and (process-info-cpu-user info) (process-info-cpu-system info))
            (complain "cpu times ~s ~s" (process-info-cpu-user info)
                      (process-info-cpu-system info)))
          (unless (and (process-info-exe info) (plusp (length (process-info-exe info))))
            (complain "exe ~s" (process-info-exe info)))
          (unless (and (process-info-username info) (plusp (length (process-info-username info))))
            (complain "username ~s" (process-info-username info)))))
    (handler-case (progn (backend-process-info backend 99999999)
                         (complain "pid 99999999 did not signal"))
      (no-such-process () nil))
    ;; Every live pid answers or signals a lookup error, nothing else.
    (let ((read 0))
      (dolist (pid (backend-pids backend))
        (handler-case (when (process-info-p (backend-process-info backend pid))
                        (incf read))
          (process-lookup-error () nil)
          (error (e) (complain "pid ~d: ~a" pid e))))
      (unless (plusp read) (complain "no process readable")))))

(defcheck process-cmdline :process-cmdline
  (let ((argv (backend-process-cmdline backend (backend-current-pid backend))))
    (unless (and (consp argv) (every #'stringp argv))
      (complain "own cmdline ~s" argv)))
  (handler-case (progn (backend-process-cmdline backend 99999999)
                       (complain "pid 99999999 did not signal"))
    (no-such-process () nil)))

;;; Runner

(defun %run-check (backend name metric thunk)
  "→ list of complaints, or :SKIPPED."
  (if (backend-supports-p backend metric)
      (handler-case (funcall thunk backend)
        (error (e) (list (format nil "~(~a~) signalled ~a: ~a" name (type-of e) e))))
      ;; Unsupported: the call must say so.
      (handler-case
          (progn (funcall thunk backend)
                 (list (format nil "~(~a~): supports-p ~s is NIL but the call worked"
                               name metric)))
        (unsupported-metric () :skipped)
        (error (e) (list (format nil "~(~a~): unsupported, signalled ~a" name e))))))

(defun run-sysinfo-suite (&key (backend *sysinfo-backend*) only)
  "Run every check (or those named in ONLY) against BACKEND.
→ (values failures passed skipped): FAILURES is a list of (name . complaints)."
  (let ((failures '()) (passed '()) (skipped '()))
    (loop for (name metric thunk) in *checks*
          when (or (null only) (member name only))
            do (let ((r (%run-check backend name metric thunk)))
                 (cond ((eq r :skipped) (push name skipped))
                       ((null r) (push name passed))
                       (t (push (cons name r) failures)))))
    (values (nreverse failures) (nreverse passed) (nreverse skipped))))
