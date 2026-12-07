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
