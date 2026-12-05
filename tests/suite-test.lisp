(in-package #:sysinfo-protocol/tests)

;;; The conformance suite itself, run against the fake backend.

(deftest suite-on-fake
  (multiple-value-bind (failures passed skipped)
      (sysinfo-protocol/suite:run-sysinfo-suite :backend (make-instance 'fake-backend))
    (ok (null failures) (format nil "fake passes: ~s" failures))
    (ok (subsetp '(sysinfo-protocol/suite::cpu-count sysinfo-protocol/suite::cpu-times
                   sysinfo-protocol/suite::virtual-memory sysinfo-protocol/suite::disk-usage
                   sysinfo-protocol/suite::boot-time sysinfo-protocol/suite::pids
                   sysinfo-protocol/suite::process-info)
                 passed))
    (ok (member 'sysinfo-protocol/suite::load-average skipped))
    (ok (member 'sysinfo-protocol/suite::net-io-counters skipped))))

(defclass liar-backend (fake-backend) ())

(defmethod backend-supports-p ((b liar-backend) metric)
  (or (eq metric :load-average) (call-next-method)))

(defmethod backend-virtual-memory ((b liar-backend))
  (make-virtual-memory :total 1000 :available 2000 :used 0 :free 0 :percent 0d0))

(deftest suite-catches-violations
  (let ((failures (sysinfo-protocol/suite:run-sysinfo-suite
                   :backend (make-instance 'liar-backend))))
    (ok (assoc 'sysinfo-protocol/suite::load-average failures)
        "claimed support but signalled unsupported")
    (ok (assoc 'sysinfo-protocol/suite::virtual-memory failures)
        "available > total")))
