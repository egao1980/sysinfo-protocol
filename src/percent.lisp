(in-package #:sysinfo-protocol)

;;; CPU percent from two samples, computed here once for every backend.
;;; No hidden "last call" state: pass :SINCE a previous sample, or let
;;; CPU-PERCENT sample twice INTERVAL seconds apart.

(defun cpu-times-total (times)
  "Sum of every field of TIMES, seconds. Linux GUEST / GUEST-NICE are left
out: the kernel already counts them in USER / NICE (psutil _cpu_tot_time)."
  (+ (cpu-times-user times)
     (or (cpu-times-nice times) 0d0)
     (cpu-times-system times)
     (cpu-times-idle times)
     (or (cpu-times-iowait times) 0d0)
     (or (cpu-times-irq times) 0d0)
     (or (cpu-times-softirq times) 0d0)
     (or (cpu-times-steal times) 0d0)))

(defun cpu-times-busy (times)
  "Total minus IDLE and IOWAIT, seconds."
  (- (cpu-times-total times)
     (cpu-times-idle times)
     (or (cpu-times-iowait times) 0d0)))

(defun %percent (part whole)
  (if (<= whole 0)
      0d0
      (/ (round (* 1000 (max 0d0 (min part whole))) whole) 10d0)))

(defun cpu-times-percent (before after)
  "Busy share between two CPU-TIMES samples, 0–100 rounded to 0.1.
BEFORE / AFTER may also be equal-length lists (per CPU) → list."
  (if (listp before)
      (mapcar #'cpu-times-percent before after)
      (%percent (- (cpu-times-busy after) (cpu-times-busy before))
                (- (cpu-times-total after) (cpu-times-total before)))))

(defun cpu-percent (&key (interval 0.1) percpu since (backend *sysinfo-backend*))
  "System-wide CPU use in percent (PERCPU T → list, one per CPU).
SINCE: a sample from CPU-TIMES (or PER-CPU-TIMES with PERCPU) taken earlier;
the result covers SINCE → now and does not sleep. Otherwise samples, sleeps
INTERVAL seconds, samples again.
→ (values percent sample); pass SAMPLE as SINCE next time."
  (let* ((backend (%ensure-backend backend))
         (take (lambda () (if percpu
                              (backend-per-cpu-times backend)
                              (backend-cpu-times backend))))
         (before (or since
                     (prog1 (funcall take) (sleep interval))))
         (after (funcall take)))
    (values (cpu-times-percent before after) after)))

(defun process-cpu-percent (pid &key (interval 0.1) (backend *sysinfo-backend*))
  "CPU use of PID over INTERVAL seconds, percent of one CPU: a process busy
on two CPUs reads 200 (psutil Process.cpu_percent)."
  (let ((backend (%ensure-backend backend)))
    (flet ((sample ()
             (let ((info (backend-process-info backend pid)))
               (cons (+ (or (process-info-cpu-user info) 0d0)
                        (or (process-info-cpu-system info) 0d0))
                     (get-internal-real-time)))))
      (let ((a (sample)))
        (sleep interval)
        (let* ((b (sample))
               (wall (/ (- (cdr b) (cdr a))
                        (float internal-time-units-per-second 1d0))))
          (if (<= wall 0)
              0d0
              (/ (round (* 1000 (max 0d0 (- (car b) (car a)))) wall) 10d0)))))))
