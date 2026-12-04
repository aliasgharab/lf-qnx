/**
 * @file
 * @author Edward A. Lee
 * @author Soroush Bateni
 * @author Ali Asghar Bundookwalla (QNX port)
 *
 * @brief QNX API support for the C target of Lingua Franca.
 *
 * Based on lf_linux_support.h from reactor-c (BSD-2-Clause, see LICENSE.md).
 */

#ifndef LF_QNX_SUPPORT_H
#define LF_QNX_SUPPORT_H

#include <stdint.h> // For fixed-width integral types
#include <time.h>   // For CLOCK_MONOTONIC
#include <unistd.h> // _POSIX_TIMERS _POSIX_CLOCK_MONOTONIC

// Use 64-bit times and 32-bit unsigned microsteps
#include "lf_tag_64_32.h"

#if !defined LF_SINGLE_THREADED
#include "lf_POSIX_threads_support.h"
#endif

#if !defined(_POSIX_TIMERS) || _POSIX_TIMERS <= 0
#error QNX platform misses clock support
#endif

#endif // LF_QNX_SUPPORT_H
