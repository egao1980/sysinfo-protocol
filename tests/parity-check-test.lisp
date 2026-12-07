(in-package #:sysinfo-protocol/tests)

;;; Parity checks on canned samples (no psutil run).

(defun %run-check (name ours before after)
  (funcall (third (find name sysinfo-protocol/parity::*checks* :key #'first))
           ours before after))

(deftest swap-parity-skips-sin-sout-ours-lacks
  (let ((ours (make-swap-memory :total 100 :used 10 :free 90 :percent 10d0))
        (psutil '(:swap-memory (:total 100 :used 10 :free 90 :percent 10.0d0 :sin 0 :sout 0))))
    (ok (null (%run-check 'sysinfo-protocol/parity::swap-memory ours psutil psutil))
        "Windows: psutil sin/sout 0, ours NIL")))

(deftest swap-parity-brackets-sin-sout
  (let ((ours (make-swap-memory :total 100 :used 10 :free 90 :percent 10d0 :sin 5 :sout 9))
        (before '(:swap-memory (:total 100 :used 10 :sin 1 :sout 2)))
        (after '(:swap-memory (:total 100 :used 10 :sin 3 :sout 4))))
    (ok (= 2 (length (%run-check 'sysinfo-protocol/parity::swap-memory ours before after))))))

;;; Status: pid 1 and a sleeping child (own process moves between running
;;; and sleeping, so it is not compared).

(defun %proc (&rest keys)
  (apply #'make-process-info :ppid 0 :name "x" :uid 0 :username "root" :nice 0 keys))

(deftest status-parity-process-1
  (let ((ours (%proc :pid 1 :status :running))
        (psutil '(:process-1 (:pid 1 :status "sleeping"))))
    (ok (= 1 (length (%run-check 'sysinfo-protocol/parity::process-1 ours psutil psutil)))
        "running vs sleeping is a failure"))
  (let ((ours (%proc :pid 1 :status :sleeping))
        (psutil '(:process-1 (:pid 1 :status "sleeping"))))
    (ok (null (%run-check 'sysinfo-protocol/parity::process-1 ours psutil psutil)))))

(deftest status-parity-child
  (ok (member 'sysinfo-protocol/parity::process-child
              (sysinfo-protocol/parity:parity-check-names)))
  (let ((psutil '(:process-child (:pid 9 :status "disk-sleep"))))
    (ok (null (%run-check 'sysinfo-protocol/parity::process-child
                          (%proc :pid 9 :status :disk-sleep) psutil psutil)))
    (ok (= 1 (length (%run-check 'sysinfo-protocol/parity::process-child
                                 (%proc :pid 9 :status :running) psutil psutil))))))
