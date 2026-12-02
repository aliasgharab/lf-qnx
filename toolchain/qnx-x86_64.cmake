# CMake toolchain file: cross-compile for QNX 8.0 x86_64 with qcc.
#
# Needs the SDP environment first:  source ~/qnx800/qnxsdp-env.sh
# Use:  cmake -DCMAKE_TOOLCHAIN_FILE=<repo>/toolchain/qnx-x86_64.cmake ...
# With lfc, pass it through the generated build (see scripts/build.sh).

set(CMAKE_SYSTEM_NAME QNX)
set(CMAKE_SYSTEM_VERSION 8.0.0)
set(CMAKE_SYSTEM_PROCESSOR x86_64)

if(NOT DEFINED ENV{QNX_HOST} OR NOT DEFINED ENV{QNX_TARGET})
  message(FATAL_ERROR "QNX_HOST/QNX_TARGET not set: source ~/qnx800/qnxsdp-env.sh first")
endif()
set(QNX_HOST   "$ENV{QNX_HOST}")
set(QNX_TARGET "$ENV{QNX_TARGET}")

# qcc picks the backend from the target string (same as qcc -Vgcc_ntox86_64).
set(CMAKE_C_COMPILER          "${QNX_HOST}/usr/bin/qcc")
set(CMAKE_C_COMPILER_TARGET   gcc_ntox86_64)
set(CMAKE_CXX_COMPILER        "${QNX_HOST}/usr/bin/q++")
set(CMAKE_CXX_COMPILER_TARGET gcc_ntox86_64_cxx)
set(CMAKE_AR                  "${QNX_HOST}/usr/bin/ntox86_64-ar" CACHE FILEPATH "")
set(CMAKE_RANLIB              "${QNX_HOST}/usr/bin/ntox86_64-ranlib" CACHE FILEPATH "")

set(CMAKE_SYSROOT "${QNX_TARGET}")

# Headers and libraries come from the QNX target tree only; programs from the host.
set(CMAKE_FIND_ROOT_PATH "${QNX_TARGET}" "${QNX_TARGET}/x86_64")
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
