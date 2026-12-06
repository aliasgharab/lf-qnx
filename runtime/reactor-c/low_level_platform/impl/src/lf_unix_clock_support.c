#if defined(PLATFORM_Linux) || defined(PLATFORM_Darwin) || defined(PLATFORM_QNX)
#if defined(PLATFORM_QNX)
// Note: CLOCK_MONOTONIC counts from boot, so physical times on QNX don't share an
// epoch with other machines. Federated execution across hosts is not supported on QNX.
#define LF_PHYSICAL_CLOCK CLOCK_MONOTONIC // can't be set or jump
#else
#define LF_PHYSICAL_CLOCK CLOCK_REALTIME // upstream behaviour
#endif
#include <time.h>
#include <errno.h>

#include "low_level_platform.h"
#include "logging.h"
#include "platform/lf_unix_clock_support.h"

instant_t convert_timespec_to_ns(struct timespec tp) { return ((instant_t)tp.tv_sec) * BILLION + tp.tv_nsec; }

struct timespec convert_ns_to_timespec(instant_t t) {
  struct timespec tp;
  tp.tv_sec = t / BILLION;
  tp.tv_nsec = (t % BILLION);
  return tp;
}

void _lf_initialize_clock() {
  struct timespec res;
  int return_value = clock_getres(LF_PHYSICAL_CLOCK, (struct timespec*)&res);
  if (return_value < 0) {
    lf_print_error_and_exit("Could not obtain the physical clock's resolution");
  }

  lf_print_log("---- System clock resolution: %ld nsec", res.tv_nsec);
}

/**
 * Fetch the value of LF_PHYSICAL_CLOCK and store it in t.
 * @return 0 for success, or -1 for failure.
 */
int _lf_clock_gettime(instant_t* t) {
  if (t == NULL)
    return -1;
  struct timespec tp;
  if (clock_gettime(LF_PHYSICAL_CLOCK, (struct timespec*)&tp) != 0) {
    return -1;
  }
  *t = convert_timespec_to_ns(tp);
  return 0;
}
#endif