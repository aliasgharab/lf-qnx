/**
 * @file
 * @author Edward A. Lee
 * @author Soroush Bateni
 * @author Marten Lohstroh
 * @author Erling Jellum
 * @author Ali Asghar Bundookwalla (QNX port)
 *
 * @brief Platform support for the QNX Real-Time Operating System.
 *
 * Based on lf_linux_support.c from reactor-c (BSD-2-Clause, see LICENSE.md).
 */

#ifdef PLATFORM_QNX
/* QNX API support for the C target of Lingua Franca. */

#include "platform/lf_qnx_support.h"
#include "platform/lf_platform_util.h"
#include "low_level_platform.h"

#include "platform/lf_unix_clock_support.h"
#include <sys/neutrino.h>
#include <stdint.h>
#include <errno.h>

#if defined LF_SINGLE_THREADED
#include "lf_os_single_threaded_support.c"
#else
#include "lf_POSIX_threads_support.c"

#define QNX_RUNMASK_BITS 64 // ThreadCtl's _NTO_TCTL_RUNMASK takes a uint64_t
// LF thread priorities on QNX map into [QNX_MIN_LF_PRIORITY, QNX_MAX_LF_PRIORITY].
// Measured on the QNX 8.0 QEMU image: drivers such as io-sock and disk run at 21, so LF
// threads stay below them; normal programs run at 10, so real-time LF threads stay above.
// Override from CMake (e.g. -DQNX_MAX_LF_PRIORITY=14) on boards with other driver priorities.
#ifndef QNX_MAX_LF_PRIORITY
#define QNX_MAX_LF_PRIORITY 20
#endif
#ifndef QNX_MIN_LF_PRIORITY
#define QNX_MIN_LF_PRIORITY 11
#endif
// Priority for LF_SCHED_FAIR (SCHED_OTHER): QNX has no priority 0 outside the idle thread,
// so use the normal-program default.
#define QNX_FAIR_PRIORITY 10

static int qnx_clamp_priority(int p) {
  if (p > QNX_MAX_LF_PRIORITY) {
    return QNX_MAX_LF_PRIORITY;
  }
  if (p < QNX_MIN_LF_PRIORITY) {
    return QNX_MIN_LF_PRIORITY;
  }
  return p;
}

int lf_thread_set_cpu(lf_thread_t thread, size_t cpu_number) {
  // Make sure CPU exists and max should be 64
  if (cpu_number >= lf_available_cores() || cpu_number >= QNX_RUNMASK_BITS)
  {
    return EINVAL;
  }
  if (!pthread_equal(thread, pthread_self()))
  {
    return ENOTSUP; //Make sure we are on the calling thread
  }
  uint64_t runmask = 1ULL << cpu_number;
  if (ThreadCtl(_NTO_TCTL_RUNMASK, (void*)(uintptr_t)runmask) == -1)
  {
    return errno;
  }

  return 0;
}

int lf_thread_set_priority(lf_thread_t thread, int priority) {
  int posix_policy, min_pri, max_pri, final_priority, res;
  struct sched_param schedparam;

  if (priority > LF_SCHED_MAX_PRIORITY || priority < LF_SCHED_MIN_PRIORITY) {
    return -1;
  }

  // Get the current scheduling policy
  res = pthread_getschedparam(thread, &posix_policy, &schedparam);
  if (res != 0) {
    return res;
  }

  min_pri = sched_get_priority_min(posix_policy);
  max_pri = sched_get_priority_max(posix_policy);
  if (min_pri == -1 || max_pri == -1) {
    return -1;
  }
  min_pri = qnx_clamp_priority(min_pri);
  max_pri = qnx_clamp_priority(max_pri);

  final_priority = map_priorities(priority, min_pri, max_pri);
  if (final_priority < 0) {
    return -1;
  }

  return pthread_setschedprio(thread, final_priority);
}

int lf_thread_set_scheduling_policy(lf_thread_t thread, lf_scheduling_policy_t* policy) {
  int posix_policy, res;
  bool set_priority;
  struct sched_param schedparam;

  // Get the current scheduling policy
  res = pthread_getschedparam(thread, &posix_policy, &schedparam);
  if (res != 0) {
    return res;
  }

  // Update the policy, and initially set the priority to max.
  // The priority value is later updated. Initializing it
  // is just to avoid code duplication.
  switch (policy->policy) {
  case LF_SCHED_FAIR:
    posix_policy = SCHED_OTHER;
    schedparam.sched_priority = QNX_FAIR_PRIORITY;
    set_priority = false;
    break;
  case LF_SCHED_TIMESLICE:
    posix_policy = SCHED_RR;
    schedparam.sched_priority = qnx_clamp_priority(sched_get_priority_max(SCHED_RR));
    set_priority = true;
    break;
  case LF_SCHED_PRIORITY:
    posix_policy = SCHED_FIFO;
    schedparam.sched_priority = qnx_clamp_priority(sched_get_priority_max(SCHED_FIFO));
    set_priority = true;
    break;
  default:
    return -1;
    break;
  }

  // Write it back
  res = pthread_setschedparam(thread, posix_policy, &schedparam);
  if (res != 0) {
    return res;
  }

  // Set the priority of we chose a RT scheduler
  if (set_priority) {
    res = lf_thread_set_priority(thread, policy->priority);
    if (res != 0) {
      return res;
    }
  }

  return 0;
}
#endif

int lf_sleep(interval_t sleep_duration) {
  const struct timespec tp = convert_ns_to_timespec(sleep_duration);
  struct timespec remaining;
  return nanosleep((const struct timespec*)&tp, (struct timespec*)&remaining);
}

// Known limitation (as on Linux/macOS): nothing wakes this sleep early in the single-threaded runtime.
int _lf_interruptable_sleep_until_locked(environment_t* env, instant_t wakeup_time) {
  (void)env;
  struct timespec wakeup = convert_ns_to_timespec(wakeup_time);
  int result = clock_nanosleep(LF_PHYSICAL_CLOCK, TIMER_ABSTIME, &wakeup, NULL);

  // Only EINTR means interrupted; other errors return 0 so the caller doesn't retry forever.
  return result == EINTR ? -1 : 0;
}

int lf_nanosleep(interval_t sleep_duration) { return lf_sleep(sleep_duration); }
#endif
