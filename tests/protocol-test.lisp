(in-package #:sysinfo-protocol/tests)

(defmacro with-fake (&body body)
  `(let ((*sysinfo-backend* (make-instance 'fake-backend)))
     ,@body))

(deftest no-backend
  (let ((*sysinfo-backend* nil))
    (ok (signals (cpu-count) 'sysinfo-error))))

(deftest unsupported-signals
  (with-fake
    (ok (signals (load-average) 'unsupported-metric))
    (ok (signals (swap-memory) 'unsupported-metric))
    (ok (signals (disk-partitions) 'unsupported-metric))
    (ok (eq :load-average
            (handler-case (load-average)
              (unsupported-metric (c) (unsupported-metric-metric c)))))
    (ok (not (supports-p :load-average)))
    (ok (supports-p :cpu-count))
    (ok (not (supports-p :no-such-metric)))))

(deftest public-api
  (with-fake
    (ok (= 4 (cpu-count)))
    (ok (= 2 (cpu-count :logical nil)))
    (ok (= 75d0 (virtual-memory-percent (virtual-memory))))
    (ok (= 42 (current-pid)))
    (ok (string= "fake" (process-info-name (process-info nil))))
    (ok (= 42 (process-info-pid (process-info 42))))
    (ok (disk-usage-p (disk-usage #p"/tmp/")))))

(deftest process-lookup
  (with-fake
    (ok (signals (process-info 7) 'no-such-process))
    (ok (signals (process-info 1) 'access-denied))
    (ok (pid-exists-p 42))
    (ok (pid-exists-p 1) "access denied still exists")
    (ok (not (pid-exists-p 7)))
    (let ((seen '()))
      (process-iterate (lambda (i) (push (process-info-pid i) seen)))
      (ok (equal '(42) seen) "denied pid skipped"))))

(deftest conditions-report
  (ok (search "pid 7" (princ-to-string (make-condition 'no-such-process :pid 7))))
  (ok (search ":SWAP-MEMORY" (princ-to-string
                              (make-condition 'unsupported-metric :metric :swap-memory))))
  (ok (typep (make-condition 'zombie-process :pid 3) 'no-such-process)))

(deftest usage-percent-rounding
  (ok (= 0d0 (usage-percent 0 0)))
  (ok (= 33.3d0 (usage-percent 1 3)))
  (ok (= 66.7d0 (usage-percent 2 3)))
  (ok (= 100d0 (usage-percent 5 5))))

(deftest net-total
  (let ((nics (list (make-net-io-counters :name "a" :bytes-sent 1 :bytes-recv 2 :dropin 1)
                    (make-net-io-counters :name "b" :bytes-sent 10 :bytes-recv 20))))
    (let ((s (net-io-counters-total nics)))
      (ok (null (net-io-counters-name s)))
      (ok (= 11 (net-io-counters-bytes-sent s)))
      (ok (= 22 (net-io-counters-bytes-recv s)))
      (ok (= 1 (net-io-counters-dropin s))))))

(deftest unix-time
  (ok (= (encode-universal-time 0 0 0 1 1 2000 0)
         (unix-time-to-universal-time 946684800d0))))
