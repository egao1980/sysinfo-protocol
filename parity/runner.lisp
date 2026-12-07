(in-package #:sysinfo-protocol/parity)

;;; psutil on the same machine, through uv (no Python environment to set up:
;;; uv fetches psutil into its cache).

(defvar *uv-command* '("uv" "run" "--quiet" "--no-project" "--with" "psutil"
                       "python" "-I")
  "Prefix that runs a Python script with psutil importable.")

(defun %script ()
  (namestring (asdf:system-relative-pathname "sysinfo-protocol"
                                             "parity/psutil-sample.py")))

(defun %process-backend ()
  (process-backend-uiop:make-uiop-process-backend))

(defun psutil-available-p ()
  "True when *UV-COMMAND* can import psutil."
  (handler-case
      (zerop (process-protocol:run (append *uv-command* '("-c" "import psutil"))
                                   :output nil :error-output nil :timeout 300
                                   :backend (%process-backend)))
    (process-protocol:process-error () nil)))

(defun psutil-sample (pid disk-path &optional child-pid)
  "Run psutil-sample.py → plist (see the script for keys)."
  (multiple-value-bind (code out err)
      (process-protocol:run (append *uv-command* (list (%script) (princ-to-string pid) disk-path)
                                    (and child-pid (list (princ-to-string child-pid))))
                            :output :string :error-output :string :timeout 300
                            :backend (%process-backend))
    (unless (zerop code)
      (error 'sysinfo-error :message (format nil "psutil-sample.py exited ~d: ~a" code err)))
    (with-standard-io-syntax
      (let ((*read-eval* nil)
            (*read-default-float-format* 'double-float)
            (*package* (find-package '#:sysinfo-protocol/parity)))
        (read-from-string out)))))

(defparameter *sleeping-child-command*
  (if (uiop:os-windows-p)
      '("ping" "-n" "120" "127.0.0.1")
      '("sleep" "120"))
  "A child that sleeps through the parity run (its status is compared).")

(defun call-with-sleeping-child (function)
  "Call FUNCTION with the pid of a *SLEEPING-CHILD-COMMAND* child (NIL when
it cannot be started); kill the child after."
  (let ((child (handler-case (process-protocol:launch *sleeping-child-command*
                                                     :backend (%process-backend))
                 (process-protocol:process-error () nil))))
    (unwind-protect (funcall function (and child (process-protocol:pid child)))
      (when child
        (process-protocol:kill child :force t)
        (process-protocol:wait child :timeout 10)))))
