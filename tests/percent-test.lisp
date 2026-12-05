(in-package #:sysinfo-protocol/tests)

(deftest cpu-times-arithmetic
  (let ((linux (make-cpu-times :user 10d0 :nice 1d0 :system 2d0 :idle 20d0
                               :iowait 3d0 :irq 1d0 :softirq 1d0 :steal 0d0
                               :guest 5d0 :guest-nice 1d0)))
    (ok (= 38d0 (cpu-times-total linux)) "guest is not counted twice")
    (ok (= 15d0 (cpu-times-busy linux)) "idle and iowait are not busy")))

(deftest cpu-times-percent-cases
  (let ((a (make-cpu-times :user 1d0 :system 0d0 :idle 3d0))
        (b (make-cpu-times :user 2d0 :system 1d0 :idle 5d0)))
    (ok (= 50d0 (cpu-times-percent a b)))
    (ok (= 0d0 (cpu-times-percent a a)) "no time passed")
    (ok (equal '(50d0 0d0) (cpu-times-percent (list a a) (list b a))) "per cpu")))

(deftest cpu-percent-sampling
  (with-fake
    (multiple-value-bind (p sample) (cpu-percent :interval 0)
      (ok (= 25d0 p))
      (ok (cpu-times-p sample))
      (ok (= 25d0 (cpu-percent :since sample)) "since does not sleep"))))

(deftest process-cpu-percent-bounds
  (with-fake
    (ok (= 0d0 (process-cpu-percent 42 :interval 0.01)) "fake times are constant")))
