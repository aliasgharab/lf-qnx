/**
 * Print the QNX system tick (the clock-interrupt period) with ClockPeriod().
 *
 * QNX 8.0 only lets programs read the tick: ClockPeriod() returns ENOTSUP when asked
 * to set a new one. The tick sets the floor for timer lateness (sleeps wake on a tick).
 */
#include <stdio.h>
#include <sys/neutrino.h>

int main(void) {
  struct _clockperiod period;
  if (ClockPeriod(CLOCK_REALTIME, NULL, &period, 0) == -1) {
    perror("ClockPeriod");
    return 1;
  }
  printf("tick: %u ns\n", period.nsec);
  return 0;
}