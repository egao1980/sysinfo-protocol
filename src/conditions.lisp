(in-package #:sysinfo-protocol)

;;; psutil: Error / NoSuchProcess / ZombieProcess / AccessDenied.

(define-condition sysinfo-error (error)
  ((message :initarg :message :reader sysinfo-error-message :initform nil)
   (cause :initarg :cause :reader sysinfo-error-cause :initform nil
          :documentation "Underlying condition or OS error code (or NIL)."))
  (:report (lambda (c s)
             (format s "sysinfo error~@[: ~a~]~@[ (~a)~]"
                     (sysinfo-error-message c)
                     (sysinfo-error-cause c)))))

(define-condition unsupported-metric (sysinfo-error)
  ((metric :initarg :metric :reader unsupported-metric-metric
           :documentation "Keyword from +METRICS+."))
  (:documentation "The backend cannot report METRIC on this OS / implementation.
BACKEND-SUPPORTS-P is NIL for it.")
  (:report (lambda (c s)
             (format s "~s is not supported by this sysinfo backend~@[: ~a~]"
                     (unsupported-metric-metric c)
                     (sysinfo-error-message c)))))

(define-condition process-lookup-error (sysinfo-error)
  ((pid :initarg :pid :reader process-error-pid :initform nil)))

(define-condition no-such-process (process-lookup-error)
  ()
  (:documentation "PID does not exist (or exited while being read).")
  (:report (lambda (c s)
             (format s "no such process: pid ~a~@[ (~a)~]"
                     (process-error-pid c) (sysinfo-error-message c)))))

(define-condition zombie-process (no-such-process)
  ()
  (:documentation "PID exists but is a zombie: most of its data is gone.")
  (:report (lambda (c s)
             (format s "zombie process: pid ~a" (process-error-pid c)))))

(define-condition access-denied (process-lookup-error)
  ()
  (:documentation "The OS refused to tell anything about PID.")
  (:report (lambda (c s)
             (format s "access denied: pid ~a~@[ (~a)~]"
                     (process-error-pid c) (sysinfo-error-message c)))))
