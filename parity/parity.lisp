(in-package #:sysinfo-protocol/parity)

;;; Same-machine comparison with psutil. Order: psutil BEFORE, ours, psutil
;;; AFTER. Fixed facts must be equal; moving counters must lie between
;;; BEFORE and AFTER ("bracket"); levels (memory in use, load) get a
;;; tolerance. A metric our backend does not support is skipped.

(defvar *checks* '())

(defmacro defparity (name (&rest keys) &body body)
  "BODY sees OURS (our value for KEY, the first of KEYS), BEFORE / AFTER
\(whole psutil samples) and COMPLAIN. Skipped when OURS is :UNSUPPORTED."
  (let ((key (first keys)))
    `(progn
       (setf *checks* (remove ',name *checks* :key #'first))
       (setf *checks*
             (append *checks*
                     (list (list ',name ,key
                                 (lambda (ours before after)
                                   (declare (ignorable ours before after))
                                   (let ((complaints '()))
                                     (flet ((complain (fmt &rest args)
                                              (push (apply #'format nil fmt args) complaints)))
                                       (declare (ignorable #'complain))
                                       ,@body)
                                     (nreverse complaints)))))))
       ',name)))

(defun parity-check-names () (mapcar #'first *checks*))

(defun %get (plist &rest path)
  "Walk PATH (keywords → GETF, strings → ASSOC by name)."
  (let ((x plist))
    (dolist (k path x)
      (setf x (if (stringp k)
                  (second (assoc k x :test #'equal))
                  (getf x k))))))

(defun %bracket-p (lo x hi &key (slack 0))
  (and (numberp x) (numberp lo) (numberp hi)
       (<= (- (min lo hi) slack) x (+ (max lo hi) slack))))

(defun %near-p (a b tolerance)
  (and (numberp a) (numberp b) (<= (abs (- a b)) tolerance)))

(defmacro bracket (label ours before after &key (slack 0))
  `(let ((o ,ours) (b ,before) (a ,after))
     (unless (%bracket-p b o a :slack ,slack)
       (complain "~a: ours ~s outside psutil [~s, ~s]" ,label o b a))))

(defmacro same (label ours theirs &key (test '#'equal))
  `(let ((o ,ours) (p ,theirs))
     (unless (funcall ,test o p)
       (complain "~a: ours ~s, psutil ~s" ,label o p))))

;;; Our side, in psutil's shape.

(defun %ours (key backend me disk-path child)
  (flet ((call (metric thunk)
           (if (backend-supports-p backend metric) (funcall thunk) :unsupported)))
    (ecase key
      (:cpu-count (call :cpu-count (lambda () (list (backend-cpu-count backend t)
                                                    (backend-cpu-count backend nil)))))
      (:boot-time (call :boot-time (lambda () (backend-boot-time backend))))
      (:cpu-times (call :cpu-times (lambda () (backend-cpu-times backend))))
      (:per-cpu-times (call :per-cpu-times (lambda () (backend-per-cpu-times backend))))
      (:load-average (call :load-average
                           (lambda () (multiple-value-list (backend-load-average backend)))))
      (:virtual-memory (call :virtual-memory (lambda () (backend-virtual-memory backend))))
      (:swap-memory (call :swap-memory (lambda () (backend-swap-memory backend))))
      (:disk-partitions (call :disk-partitions (lambda () (backend-disk-partitions backend nil))))
      (:disk-partitions-all (call :disk-partitions (lambda () (backend-disk-partitions backend t))))
      (:disk-usage (call :disk-usage (lambda () (backend-disk-usage backend disk-path))))
      (:net-io-counters (call :net-io-counters (lambda () (backend-net-io-counters backend))))
      (:pids (call :pids (lambda () (backend-pids backend))))
      (:process (call :process-info
                      (lambda ()
                        (list (backend-process-info backend me)
                              (and (backend-supports-p backend :process-cmdline)
                                   (backend-process-cmdline backend me))))))
      (:process-1 (call :process-info
                        (lambda ()
                          (handler-case (backend-process-info backend 1)
                            (process-lookup-error () nil)))))
      (:process-child (call :process-info
                            (lambda ()
                              (and child
                                   (handler-case (backend-process-info backend child)
                                     (process-lookup-error () nil)))))))))

;;; Checks

(defparity cpu-count (:cpu-count)
  (same "logical" (first ours) (%get before :cpu-count-logical))
  (same "physical" (second ours) (%get before :cpu-count-physical)))

(defparity boot-time (:boot-time)
  (unless (%near-p ours (%get before :boot-time) 1d0)
    (complain "ours ~s, psutil ~s" ours (%get before :boot-time))))

(defun %cpu-fields (times)
  (remove-if-not (lambda (f) (getf times f))
                 '(:user :nice :system :idle :iowait :irq :softirq :steal :guest :guest-nice)))

(defun %our-cpu-field (times field)
  (funcall (ecase field
             (:user #'cpu-times-user) (:nice #'cpu-times-nice)
             (:system #'cpu-times-system) (:idle #'cpu-times-idle)
             (:iowait #'cpu-times-iowait) (:irq #'cpu-times-irq)
             (:softirq #'cpu-times-softirq) (:steal #'cpu-times-steal)
             (:guest #'cpu-times-guest) (:guest-nice #'cpu-times-guest-nice))
           times))

(defparity cpu-times (:cpu-times)
  (let ((b (%get before :cpu-times)) (a (%get after :cpu-times)))
    (dolist (f (%cpu-fields b))
      (bracket f (%our-cpu-field ours f) (getf b f) (getf a f) :slack 0.02d0))))

(defparity per-cpu-times (:per-cpu-times)
  (let ((b (%get before :per-cpu-times)) (a (%get after :per-cpu-times)))
    (same "cpu count" (length ours) (length b))
    (loop for o in ours for bi in b for ai in a for i from 0
          do (dolist (f (%cpu-fields bi))
               (bracket (format nil "cpu ~d ~(~a~)" i f)
                        (%our-cpu-field o f) (getf bi f) (getf ai f) :slack 0.02d0)))))

(defparity load-average (:load-average)
  (let ((p (%get before :load-average)))
    (when p
      (loop for o in ours for x in p for label in '("1m" "5m" "15m")
            unless (%near-p o x 1d0) do (complain "~a: ours ~s, psutil ~s" label o x)))))

(defparity virtual-memory (:virtual-memory)
  (let* ((b (%get before :virtual-memory))
         (total (getf b :total))
         (tol (* total 0.03d0)))
    (same "total" (virtual-memory-total ours) total)
    (loop for (label reader key) in `(("available" ,#'virtual-memory-available :available)
                                      ("used" ,#'virtual-memory-used :used)
                                      ("free" ,#'virtual-memory-free :free)
                                      ("active" ,#'virtual-memory-active :active)
                                      ("inactive" ,#'virtual-memory-inactive :inactive)
                                      ("wired" ,#'virtual-memory-wired :wired)
                                      ("buffers" ,#'virtual-memory-buffers :buffers)
                                      ("cached" ,#'virtual-memory-cached :cached)
                                      ("shared" ,#'virtual-memory-shared :shared)
                                      ("slab" ,#'virtual-memory-slab :slab))
          for theirs = (getf b key)
          when theirs
            do (unless (%near-p (funcall reader ours) theirs tol)
                 (complain "~a: ours ~s, psutil ~s" label (funcall reader ours) theirs)))))

(defparity swap-memory (:swap-memory)
  (let ((b (%get before :swap-memory)) (a (%get after :swap-memory)))
    (when b
      (same "total" (swap-memory-total ours) (getf b :total))
      (unless (%near-p (swap-memory-used ours) (getf b :used) (* 64 1024 1024))
        (complain "used: ours ~s, psutil ~s" (swap-memory-used ours) (getf b :used)))
      ;; Windows: psutil prints 0, the backend has no figure (NIL).
      (when (and (getf b :sin) (swap-memory-sin ours))
        (bracket "sin" (swap-memory-sin ours) (getf b :sin) (getf a :sin))
        (bracket "sout" (swap-memory-sout ours) (getf b :sout) (getf a :sout))))))

(defun %split-options (opts)
  (loop with start = 0
        for comma = (position #\, opts :start start)
        collect (subseq opts start comma)
        while comma do (setf start (1+ comma))))

(defun %partition-key (device mountpoint fstype options)
  (list device mountpoint fstype (sort (copy-list options) #'string<)))

(defun %compare-partitions (ours theirs complain)
  (let ((o (mapcar (lambda (p) (%partition-key (disk-partition-device p)
                                               (disk-partition-mountpoint p)
                                               (disk-partition-fstype p)
                                               (disk-partition-options p)))
                   ours))
        (p (mapcar (lambda (p) (%partition-key (getf p :device) (getf p :mountpoint)
                                               (getf p :fstype)
                                               (%split-options (getf p :opts))))
                   theirs)))
    (dolist (x (set-difference o p :test #'equal))
      (funcall complain "only ours: ~s" x))
    (dolist (x (set-difference p o :test #'equal))
      (funcall complain "only psutil: ~s" x))))

(defparity disk-partitions (:disk-partitions)
  (%compare-partitions ours (%get before :disk-partitions) #'complain))

(defparity disk-partitions-all (:disk-partitions-all)
  (%compare-partitions ours (%get before :disk-partitions-all) #'complain))

(defparity disk-usage (:disk-usage)
  (let ((b (%get before :disk-usage)) (tol (* 512 1024 1024)))
    (same "total" (disk-usage-total ours) (getf b :total))
    (unless (%near-p (disk-usage-used ours) (getf b :used) tol)
      (complain "used: ours ~s, psutil ~s" (disk-usage-used ours) (getf b :used)))
    (unless (%near-p (disk-usage-free ours) (getf b :free) tol)
      (complain "free: ours ~s, psutil ~s" (disk-usage-free ours) (getf b :free)))))

(defparity net-io-counters (:net-io-counters)
  (let ((b (%get before :net-io-counters)) (a (%get after :net-io-counters)))
    (let ((ours-names (mapcar #'net-io-counters-name ours))
          (their-names (mapcar #'first b)))
      (same "interfaces" (sort (copy-list ours-names) #'string<)
            (sort (copy-list their-names) #'string<))
      (dolist (nic ours)
        (let* ((name (net-io-counters-name nic))
               (bn (%get b name)) (an (%get a name)))
          (when (and bn an)
            (loop for (key reader) in `((:bytes-sent ,#'net-io-counters-bytes-sent)
                                        (:bytes-recv ,#'net-io-counters-bytes-recv)
                                        (:packets-sent ,#'net-io-counters-packets-sent)
                                        (:packets-recv ,#'net-io-counters-packets-recv)
                                        (:errin ,#'net-io-counters-errin)
                                        (:errout ,#'net-io-counters-errout)
                                        (:dropin ,#'net-io-counters-dropin)
                                        (:dropout ,#'net-io-counters-dropout))
                  do (bracket (format nil "~a ~(~a~)" name key)
                              (funcall reader nic) (getf bn key) (getf an key)))))))))

(defparity pids (:pids)
  ;; A pid alive in both psutil samples was alive when we listed.
  (let ((stable (intersection (%get before :pids) (%get after :pids))))
    (dolist (pid (set-difference stable ours))
      (complain "pid ~d in both psutil samples, missing from ours" pid))))

(defun %compare-process (ours b a complain &key cmdline own status)
  (flet ((same* (label o p)
           (unless (or (null p) (equal o p))
             (funcall complain "~a: ours ~s, psutil ~s" label o p))))
    (same* "pid" (process-info-pid ours) (getf b :pid))
    (same* "ppid" (process-info-ppid ours) (getf b :ppid))
    (same* "name" (process-info-name ours) (getf b :name))
    (same* "exe" (process-info-exe ours) (getf b :exe))
    (same* "username" (process-info-username ours) (getf b :username))
    (same* "uid" (process-info-uid ours) (getf b :uid))
    (same* "nice" (process-info-nice ours) (getf b :nice))
    ;; Own process moves between running and sleeping: STATUS only for others.
    (when status
      (same* "status" (and (process-info-status ours)
                           (string-downcase (process-info-status ours)))
             (getf b :status)))
    (when (getf b :create-time)
      (unless (%near-p (process-info-create-time ours) (getf b :create-time) 0.01d0)
        (funcall complain "create-time: ours ~s, psutil ~s"
                 (process-info-create-time ours) (getf b :create-time))))
    (when (and own (getf b :cpu-user))
      (unless (%bracket-p (getf b :cpu-user) (process-info-cpu-user ours) (getf a :cpu-user)
                          :slack 0.02d0)
        (funcall complain "cpu-user: ours ~s outside [~s, ~s]"
                 (process-info-cpu-user ours) (getf b :cpu-user) (getf a :cpu-user)))
      (unless (%bracket-p (getf b :cpu-system) (process-info-cpu-system ours)
                          (getf a :cpu-system) :slack 0.02d0)
        (funcall complain "cpu-system: ours ~s outside [~s, ~s]"
                 (process-info-cpu-system ours) (getf b :cpu-system) (getf a :cpu-system))))
    (when (and own (getf b :rss))
      (unless (%near-p (process-info-rss ours) (getf b :rss) (* 0.2d0 (getf b :rss)))
        (funcall complain "rss: ours ~s, psutil ~s" (process-info-rss ours) (getf b :rss))))
    (when (and own (getf b :num-threads))
      (unless (%near-p (process-info-num-threads ours) (getf b :num-threads) 2)
        (funcall complain "num-threads: ours ~s, psutil ~s"
                 (process-info-num-threads ours) (getf b :num-threads))))
    (when cmdline
      (same* "cmdline" cmdline (getf b :cmdline)))))

(defparity own-process (:process)
  (%compare-process (first ours) (%get before :process) (%get after :process)
                    #'complain :cmdline (second ours) :own t))

(defparity process-1 (:process-1)
  (when (and ours (%get before :process-1))
    (%compare-process ours (%get before :process-1) (%get after :process-1) #'complain
                      :status t)))

(defparity process-child (:process-child)
  ;; A child sleeping through the run: sleeping on Linux, running on macOS
  ;; (psutil reads flags) and Windows.
  (when (and ours (%get before :process-child))
    (%compare-process ours (%get before :process-child) (%get after :process-child)
                      #'complain :status t)))

;;; Runner

(defun run-psutil-parity (&key (backend *sysinfo-backend*) only
                            (disk-path (namestring (user-homedir-pathname))))
  "Compare BACKEND with psutil on this machine.
→ (values failures passed skipped), as RUN-SYSINFO-SUITE."
  (call-with-sleeping-child
   (lambda (child)
     (let* ((me (backend-current-pid backend))
            (checks (remove-if-not (lambda (c) (or (null only) (member (first c) only)))
                                   *checks*))
            (before (psutil-sample me disk-path child))
            (ours (loop for (nil key) in checks
                        unless (assoc key ours-acc)
                          collect (cons key (%ours key backend me disk-path child)) into ours-acc
                        finally (return ours-acc)))
            (after (psutil-sample me disk-path child))
            (failures '()) (passed '()) (skipped '()))
       (loop for (name key thunk) in checks
             for o = (cdr (assoc key ours))
             do (if (eq o :unsupported)
                    (push name skipped)
                    (let ((r (funcall thunk o before after)))
                      (if r (push (cons name r) failures) (push name passed)))))
       (values (nreverse failures) (nreverse passed) (nreverse skipped))))))
