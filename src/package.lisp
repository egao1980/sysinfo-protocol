(defpackage #:sysinfo-protocol
  (:use #:cl)
  (:nicknames #:stack-sysinfo)
  (:export
   ;; Conditions
   #:sysinfo-error
   #:sysinfo-error-message
   #:sysinfo-error-cause
   #:unsupported-metric
   #:unsupported-metric-metric
   #:no-such-process
   #:zombie-process
   #:process-lookup-error
   #:access-denied
   #:skipping-process
   #:skipping-process-cause
   #:process-error-pid

   ;; Records
   #:cpu-times #:make-cpu-times #:cpu-times-p
   #:cpu-times-user #:cpu-times-nice #:cpu-times-system #:cpu-times-idle
   #:cpu-times-iowait #:cpu-times-irq #:cpu-times-softirq #:cpu-times-steal
   #:cpu-times-guest #:cpu-times-guest-nice
   #:cpu-frequency #:make-cpu-frequency #:cpu-frequency-p
   #:cpu-frequency-current #:cpu-frequency-min #:cpu-frequency-max
   #:virtual-memory #:make-virtual-memory #:virtual-memory-p
   #:virtual-memory-total #:virtual-memory-available #:virtual-memory-used
   #:virtual-memory-free #:virtual-memory-percent #:virtual-memory-active
   #:virtual-memory-inactive #:virtual-memory-wired #:virtual-memory-buffers
   #:virtual-memory-cached #:virtual-memory-shared #:virtual-memory-slab
   #:swap-memory #:make-swap-memory #:swap-memory-p
   #:swap-memory-total #:swap-memory-used #:swap-memory-free
   #:swap-memory-percent #:swap-memory-sin #:swap-memory-sout
   #:disk-partition #:make-disk-partition #:disk-partition-p
   #:disk-partition-device #:disk-partition-mountpoint
   #:disk-partition-fstype #:disk-partition-options
   #:disk-usage #:make-disk-usage #:disk-usage-p
   #:disk-usage-total #:disk-usage-used #:disk-usage-free #:disk-usage-percent
   #:net-io-counters #:make-net-io-counters #:net-io-counters-p
   #:net-io-counters-name #:net-io-counters-bytes-sent
   #:net-io-counters-bytes-recv #:net-io-counters-packets-sent
   #:net-io-counters-packets-recv #:net-io-counters-errin
   #:net-io-counters-errout #:net-io-counters-dropin #:net-io-counters-dropout
   #:process-info #:make-process-info #:process-info-p
   #:process-info-pid #:process-info-ppid #:process-info-name
   #:process-info-exe #:process-info-status #:process-info-uid
   #:process-info-username #:process-info-create-time
   #:process-info-num-threads #:process-info-rss #:process-info-vms
   #:process-info-cpu-user #:process-info-cpu-system #:process-info-nice
   #:usage-percent

   ;; Backend protocol
   #:sysinfo-backend
   #:*sysinfo-backend*
   #:+metrics+
   #:backend-supports-p
   #:backend-cpu-count
   #:backend-cpu-times
   #:backend-per-cpu-times
   #:backend-cpu-frequency
   #:backend-load-average
   #:backend-virtual-memory
   #:backend-swap-memory
   #:backend-disk-partitions
   #:backend-disk-usage
   #:backend-net-io-counters
   #:backend-boot-time
   #:backend-current-pid
   #:backend-pids
   #:backend-pid-exists-p
   #:backend-process-info
   #:backend-process-cmdline

   ;; Public API
   #:supports-p
   #:cpu-count
   #:cpu-times-total
   #:cpu-times-busy
   #:per-cpu-times
   #:cpu-percent
   #:cpu-times-percent
   #:load-average
   #:disk-partitions
   #:net-io-counters-total
   #:boot-time
   #:current-pid
   #:pids
   #:pid-exists-p
   #:process-cmdline
   #:process-cpu-percent
   #:process-iterate
   #:unix-time-to-universal-time))

(in-package #:sysinfo-protocol)
