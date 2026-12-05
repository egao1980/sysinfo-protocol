(in-package #:sysinfo-protocol/tests)

;;; A canned backend: some metrics, the rest left to the base class
;;; (UNSUPPORTED-METRIC).

(defclass fake-backend (sysinfo-backend)
  ((ticks :initform 0 :accessor fake-ticks)))

(defparameter +fake-metrics+
  '(:cpu-count :cpu-times :virtual-memory :disk-usage :boot-time :pids
    :process-info))

(defmethod backend-supports-p ((b fake-backend) metric)
  (and (member metric +fake-metrics+) t))

(defmethod backend-cpu-count ((b fake-backend) logical)
  (if logical 4 2))

(defmethod backend-cpu-times ((b fake-backend))
  ;; Each call: +1 s user, +3 s idle → 25 % busy between two samples.
  (let ((n (incf (fake-ticks b))))
    (make-cpu-times :user (float n 1d0) :nice 0d0 :system 0d0
                    :idle (float (* 3 n) 1d0))))

(defmethod backend-virtual-memory ((b fake-backend))
  (make-virtual-memory :total 1000 :available 250 :used 700 :free 100
                       :percent (usage-percent 750 1000)))

(defmethod backend-disk-usage ((b fake-backend) path)
  (if (search "no-such" path)
      (error 'sysinfo-error :message "missing" :cause path)
      (make-disk-usage :total 100 :used 30 :free 60 :percent (usage-percent 30 90))))

(defmethod backend-boot-time ((b fake-backend))
  (- (- (get-universal-time) 2208988800) 3600d0))

(defmethod backend-current-pid ((b fake-backend)) 42)

(defmethod backend-pids ((b fake-backend)) (list 1 42))

(defmethod backend-process-info ((b fake-backend) pid)
  (case pid
    (42 (make-process-info :pid 42 :ppid 1 :name "fake" :exe "/bin/fake"
                           :status :running :uid 501 :username "me"
                           :create-time (- (- (get-universal-time) 2208988800) 10d0)
                           :num-threads 1 :rss 100 :vms 200
                           :cpu-user 0.5d0 :cpu-system 0.25d0 :nice 0))
    (1 (error 'access-denied :pid 1))
    (t (error 'no-such-process :pid pid))))
