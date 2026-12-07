(in-package #:sysinfo-protocol/tests)

;;; Restarts around the conditions (CLHS 9): use-value on the public calls,
;;; skipping-process (continue / use-value) in process-iterate.

(defun %restart-names (thunk type)
  "Restart names visible when THUNK signals TYPE."
  (block nil
    (handler-bind ((condition (lambda (c)
                                (when (typep c type)
                                  (return (mapcar #'restart-name (compute-restarts c)))))))
      (funcall thunk))))

(defmacro with-handler ((type restart &rest args) &body body)
  `(handler-bind ((,type (lambda (c) (,restart ,@args c))))
     ,@body))

(deftest use-value-on-public-calls
  (with-fake
    (ok (member 'use-value (%restart-names (lambda () (process-info 1)) 'access-denied)))
    (ok (eq :denied (with-handler (access-denied use-value :denied) (process-info 1))))
    (ok (eq :gone (with-handler (no-such-process use-value :gone) (process-info 7))))
    (ok (equal '("?") (with-handler (sysinfo-error use-value '("?")) (process-cmdline 7))))
    (ok (equal '(1d0 2d0 3d0)
               (multiple-value-list (with-handler (unsupported-metric use-value '(1d0 2d0 3d0)) (load-average)))))
    (ok (eq :none (with-handler (unsupported-metric use-value :none) (swap-memory))))
    (ok (eq :none (with-handler (sysinfo-error use-value :none) (disk-usage "/no-such"))))))

(deftest use-value-without-backend
  (let ((*sysinfo-backend* nil))
    (ok (member 'use-value (%restart-names #'cpu-count 'sysinfo-error)))
    (ok (= 8 (with-handler (sysinfo-error use-value 8) (cpu-count))))))

(deftest process-iterate-default-skips
  (with-fake
    (let ((seen '()))
      (process-iterate (lambda (i) (push (process-info-pid i) seen)))
      (ok (equal '(42) seen) "unhandled refusal is skipped"))
    (let ((seen '()))
      (ignore-errors
       (process-iterate (lambda (i) (push (process-info-pid i) seen))))
      (ok (equal '(42) seen) "an outer error handler does not stop the walk"))))

(deftest process-iterate-caller-sees-refusals
  (with-fake
    (let ((refused '()) (seen '()))
      (handler-bind ((skipping-process
                       (lambda (c)
                         (ok (typep (skipping-process-cause c) 'access-denied))
                         (push (process-error-pid c) refused)
                         (ok (find-restart 'continue c))
                         (continue c))))
        (process-iterate (lambda (i) (push (process-info-pid i) seen))))
      (ok (equal '(1) refused))
      (ok (equal '(42) seen)))))

(deftest process-iterate-use-value
  (with-fake
    (let ((seen '()))
      (with-handler (skipping-process use-value (make-process-info :pid 1 :name "?"))
        (process-iterate (lambda (i) (push (process-info-pid i) seen))))
      (ok (equal '(42 1) seen)))))

(deftest process-iterate-caller-may-unwind
  (with-fake
    (ok (eq :stopped
            (block stop
              (handler-bind ((skipping-process (lambda (c) (declare (ignore c))
                                              (return-from stop :stopped))))
                (process-iterate (lambda (i) (declare (ignore i))))))))))
