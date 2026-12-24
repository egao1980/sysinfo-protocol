(defsystem "sysinfo-protocol"
  :version "0.1.3"
  :description "CLOS system information protocol for cl-stack (CPU, memory, disks, network, processes; psutil parity)"
  :author "Nikolai Matiushev"
  :license "MIT"
  :depends-on ()
  :serial t
  :pathname "src"
  :components ((:file "package")
               (:file "conditions")
               (:file "records")
               (:file "protocol")
               (:file "percent"))
  :in-order-to ((test-op (test-op "sysinfo-protocol/tests"))))

;;; Conformance suite every backend runs against *SYSINFO-BACKEND*.
(defsystem "sysinfo-protocol/suite"
  :depends-on ("sysinfo-protocol" (:version "rove" "0.15.1"))
  :pathname "suite"
  :serial t
  :components ((:file "package")
               (:file "suite")))

;;; Same-machine comparison with Python psutil (run through uv).
;;; Tests skip when uv is not on PATH.
(defsystem "sysinfo-protocol/parity"
  :depends-on ("sysinfo-protocol" (:version "rove" "0.15.1")
               "process-protocol" "process-backend-uiop")
  :pathname "parity"
  :serial t
  :components ((:file "package")
               (:static-file "psutil-sample.py")
               (:file "runner")
               (:file "parity")))

(defsystem "sysinfo-protocol/tests"
  :depends-on ("sysinfo-protocol" "sysinfo-protocol/suite" "sysinfo-protocol/parity"
               (:version "rove" "0.15.1") (:version "rove-fixtures" "0.1.2"))
  :pathname "tests"
  :serial t
  :components ((:file "package")
               (:file "fake-backend")
               (:file "protocol-test")
               (:file "percent-test")
               (:file "suite-test")
               (:file "parity-check-test")
               (:file "restarts-test"))
  :perform (test-op (o c)
             (unless (symbol-call :rove :run c)
               (error "tests failed for ~A" (component-name c)))))
