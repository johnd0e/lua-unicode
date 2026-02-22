# Prepares a patched LuaJIT source tree for Unicode (UTF-8) support on Windows.
#
# Usage:
#   cmake [-DOUTPUT_DIR=<dir>] -P prepare-sources-luajit.cmake
#
# If LuaJIT-${LUAJIT_VERSION}/ already exists in OUTPUT_DIR (e.g. from a
# previous run or a manual git clone), the download step is skipped and only
# the patching/copy steps are performed.
#
# LuaJIT differences from standard Lua relevant to these patches:
#
#   Source file macros are renamed in LuaJIT:
#     lib_io_c      (lib_io.c)      -- uses fopen, _popen
#     lib_os_c      (lib_os.c)      -- uses remove, rename, system
#     lib_package_c (lib_package.c) -- uses GetModuleFileNameA, LoadLibraryExA
#     lj_load_c     (lj_load.c)     -- implements luaL_loadfile via fopen
#     luajit_c      (luajit.c)      -- main executable (ALREADY defined there)
#
#   LuaJIT's luajit.c already contains "#define luajit_c" before including
#   lua.h, so the utf8_wrappers.h macro guards work without patching luajit.c.
#
#   LJ_WIN_LOADLIBA in lj_arch.h expands to LoadLibraryExA(...) on non-UWP,
#   so our LoadLibraryExA wrapper is picked up automatically.

cmake_minimum_required(VERSION 3.5)
set(LUAJIT_VERSION 2.1.0-beta3)

set(URL https://github.com/LuaJIT/LuaJIT/archive/refs/tags/v${LUAJIT_VERSION}.tar.gz)
# To obtain the correct hash: download the tarball and run:
#   cmake -E sha256sum LuaJIT-${LUAJIT_VERSION}.tar.gz
# Then uncomment and update the following line:
# set(SHA256 <hash>)

# Directory to store the source tarball and create the source directory.
if(NOT OUTPUT_DIR)
  set(OUTPUT_DIR .)
endif()
get_filename_component(OUTPUT_DIR "${OUTPUT_DIR}" ABSOLUTE)

set(OUTPUT_NAME LuaJIT-${LUAJIT_VERSION})
set(LUAJIT_SRCDIR ${OUTPUT_DIR}/${OUTPUT_NAME})

if(NOT EXISTS ${LUAJIT_SRCDIR})
  # Retrieve tarball if missing.
  get_filename_component(TARBALL ${OUTPUT_DIR}/${OUTPUT_NAME}.tar.gz ABSOLUTE)
  if(NOT EXISTS ${TARBALL})
    message(STATUS "Downloading ${URL}")
    if(DEFINED SHA256)
      file(DOWNLOAD ${URL} ${TARBALL} EXPECTED_HASH SHA256=${SHA256} SHOW_PROGRESS)
    else()
      message(WARNING "No SHA256 hash configured -- downloading without verification")
      file(DOWNLOAD ${URL} ${TARBALL} SHOW_PROGRESS)
      file(SHA256 ${TARBALL} _downloaded_hash)
      message(STATUS "Downloaded hash (add to script for future verification): SHA256=${_downloaded_hash}")
    endif()
  else()
    if(DEFINED SHA256)
      file(SHA256 ${TARBALL} _hash)
      if(NOT _hash STREQUAL SHA256)
        message(FATAL_ERROR "Hash mismatch for ${TARBALL}
      Expected hash: ${SHA256}
        Actual hash: ${_hash}")
      endif()
    endif()
  endif()

  # Unpack sources.
  execute_process(COMMAND "${CMAKE_COMMAND}" -E tar xzf "${TARBALL}"
    WORKING_DIRECTORY "${OUTPUT_DIR}"
    RESULT_VARIABLE unpack_result)
  if(NOT unpack_result EQUAL 0)
    message(FATAL_ERROR "Failed to unpack ${TARBALL}")
  endif()
endif()

# Verify the source directory now exists.
if(NOT EXISTS "${LUAJIT_SRCDIR}/src/luaconf.h")
  message(FATAL_ERROR "LuaJIT source not found at ${LUAJIT_SRCDIR}.
Expected directory layout: ${LUAJIT_SRCDIR}/src/luaconf.h
If you cloned LuaJIT manually, rename or symlink the clone to ${LUAJIT_SRCDIR}")
endif()

# ---- Patch luaconf.h --------------------------------------------------------
# Insert an include guard for utf8_wrappers.h just before the final #endif
# (the header guard closing). LuaJIT's luaconf.h does not have a
# "Local configuration" section like standard Lua, so we use the end of file.
set(code
"#if defined(luajit_c) || defined(lib_io_c) || defined(lib_os_c) || \\
    defined(lib_package_c) || defined(lj_load_c)
#include \"utf8_wrappers.h\"
#endif
")

file(READ "${LUAJIT_SRCDIR}/src/luaconf.h" luaconf_h)
if(NOT luaconf_h MATCHES "utf8_wrappers\\.h")
  # Insert before the final #endif (the header guard).
  string(FIND "${luaconf_h}" "#endif" last_endif REVERSE)
  if(last_endif EQUAL -1)
    message(FATAL_ERROR "Failed to find #endif in luaconf.h")
  endif()
  string(SUBSTRING "${luaconf_h}" 0 ${last_endif} before_endif)
  string(SUBSTRING "${luaconf_h}" ${last_endif} -1 endif_and_rest)
  file(WRITE "${LUAJIT_SRCDIR}/src/luaconf.h"
    "${before_endif}${code}${endif_and_rest}")
  message(STATUS "Patched luaconf.h")
endif()

# ---- Patch msvcbuild.bat ----------------------------------------------------
# Compile utf8_wmain.c alongside luajit.c and link utf8_wmain.obj into
# luajit.exe. This provides a wmain() entry point that converts UTF-16
# command-line arguments to UTF-8 before passing them to main_utf8().
file(READ "${LUAJIT_SRCDIR}/src/msvcbuild.bat" msvcbuild)
if(NOT msvcbuild MATCHES "utf8_wmain")
  # Compile utf8_wmain.c together with luajit.c in the same LJCOMPILE step.
  string(REPLACE
    "%LJCOMPILE% luajit.c"
    "%LJCOMPILE% luajit.c utf8_wmain.c"
    msvcbuild "${msvcbuild}")
  # Add utf8_wmain.obj to the linker inputs for luajit.exe.
  string(REPLACE
    "/OUT:luajit.exe luajit.obj %LJLIBNAME%"
    "/OUT:luajit.exe luajit.obj utf8_wmain.obj %LJLIBNAME%"
    msvcbuild "${msvcbuild}")
  file(WRITE "${LUAJIT_SRCDIR}/src/msvcbuild.bat" "${msvcbuild}")
  message(STATUS "Patched msvcbuild.bat")
endif()

# ---- Patch src/Makefile (for MinGW / GCC builds) ----------------------------
# Add a compilation rule for utf8_wmain.o and link it into luajit(.exe).
file(READ "${LUAJIT_SRCDIR}/src/Makefile" lj_makefile)
if(NOT lj_makefile MATCHES "utf8_wmain")
  # Introduce a new make variable UTF8_WMAIN_O and reference it.
  string(REPLACE
    "LUAJIT_O= luajit.o"
    "LUAJIT_O= luajit.o\nUTF8_WMAIN_O= utf8_wmain.o"
    lj_makefile "${lj_makefile}")
  # Append utf8_wmain.o to the luajit executable link prerequisites.
  string(REPLACE
    "$(LUAJIT_T): $(TARGET_O) $(LUAJIT_O) $(TARGET_DEP)"
    "$(UTF8_WMAIN_O): utf8_wmain.c\n\t$(E) \"CC        $@\"\n\t$(Q)$(TARGET_STCC) $(TARGET_ACFLAGS) -c -o $@ $<\n\n$(LUAJIT_T): $(TARGET_O) $(LUAJIT_O) $(UTF8_WMAIN_O) $(TARGET_DEP)"
    lj_makefile "${lj_makefile}")
  # Add utf8_wmain.o to the link command.
  string(REPLACE
    "-o $@ $(LUAJIT_O) $(TARGET_O) $(TARGET_ALIBS)"
    "-o $@ $(LUAJIT_O) $(UTF8_WMAIN_O) $(TARGET_O) $(TARGET_ALIBS)"
    lj_makefile "${lj_makefile}")
  file(WRITE "${LUAJIT_SRCDIR}/src/Makefile" "${lj_makefile}")
  message(STATUS "Patched src/Makefile")
endif()

# ---- Copy UTF-8 wrapper sources ---------------------------------------------
file(COPY
  src/utf8_wrappers.h
  src/utf8_wrappers.c
  src/utf8_wmain.c
  DESTINATION "${LUAJIT_SRCDIR}/src")

# Copy build scripts and documentation for reference.
file(COPY
  prepare-sources-luajit.cmake
  README.md
  DESTINATION "${LUAJIT_SRCDIR}")

message(STATUS "LuaJIT source tree is ready at ${LUAJIT_SRCDIR}")
