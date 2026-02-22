# Lua Unicode for Windows
Patched Lua and LuaJIT libraries to add UTF-8 support on Windows.

[Lua](https://www.lua.org/) is portable due to limiting itself to ANSI C APIs.
Lua does not care about character encoding, its strings are essentially binary
buffers. It is up to applications to interpret it.

Systems like Linux and macOS typically use UTF-8 which has the advantage of
being compatible with 7-bit ASCII. This encoding is also used for filesystem
paths and shell commands.

Windows on the other hand interprets these paths and commands according to a
system-dependent code page (which is typically not UTF-8). For (embedded)
applications that provide UTF-8 encoded strings, this means that some form of
conversion is necessary, like
[winapi.short_path](https://stevedonovan.github.io/winapi/api.html#short_path).
This however complicates Lua code which must now detect Windows and convert
paths before using `dofile`, `io.open` and so on. Additionally it is still not
able to support filenames outside the current code page.

We take a different approach and patch the Lua core to transparently accept
UTF-8 and call appropriate Windows-specific Unicode routines. That way,
applications can always assume UTF-8 support for the following:

- loadfile, dofile and friends.
- io.open
- io.popen, os.execute (note: a cmd.exe window could still pop up in GUI
  applications, fixing that is probably out of scope for this project.)
- os.remove
- os.rename
- package.loadlib (as well as the search path for Lua libraries).

It deliberately does not add newer API interfaces (which would be better suited
for an external library) nor change data types. The resulting binaries are ABI
compatible with those distributed by the LuaBinaries project.

Prebuilt binaries and source zips are available in the releases section of
https://github.com/Lekensteyn/lua-unicode (issues can also be reported here).

## Changes
This project modifies the Lua core in a minimal way and is ABI compatible with
the standard Lua library.

The source tree is created using `cmake -P prepare-sources.cmake` which:

1. Downloads the source tarball and verifies its integrity.
2. Unpacks the source tree.
3. Add `src/utf8_wrappers.h` and  `src/utf8_wrappers.c`.
4. Add `src/utf8_wmain.c` (affects executables only, not the DLL).
5. Patch `src/luaconf.h` to add the following in the *Local configuration* part:

       #if defined(lua_c) || defined(luac_c) || (defined(LUA_LIB) && \
           (defined(lauxlib_c) || defined(liolib_c) || \
            defined(loadlib_c) || defined(loslib_c)))
       #include "utf8_wrappers.h"
       #endif

6. Add extra build scripts (CMakeLists.txt) and documentation.

Run `build-all.ps1` in the resulting source tree to create zip archives for both
32-bit and 64-bit binaries consisting of:

- Lua DLL (linked with VCRUNTIME140.dll or whatever compiler you use).
- Header files (in the include directory).
- Lua executables (lua and luac).
- PDB for the Lua DLL (for debugging).
- Build scripts, additional source code and documentation (for reproducibility).

These zip archives will have a subdirectory containing all files (unlike the
LuaBinaries project which puts all files in the top-level directory).

## LuaJIT support

The same UTF-8 wrappers work with [LuaJIT](https://luajit.org/) 2.1.x.
LuaJIT renames several library source files compared to standard Lua, and the
wrappers handle both naming conventions:

| Feature | Standard Lua | LuaJIT |
|---------|-------------|--------|
| I/O library | `liolib_c` | `lib_io_c` |
| OS library | `loslib_c` | `lib_os_c` |
| Package loader | `loadlib_c` | `lib_package_c` |
| File loading | `lauxlib_c` | `lj_load_c` |
| Executable | `lua_c` / `luac_c` | `luajit_c` (already defined) |

LuaJIT's `luajit.c` already defines `#define luajit_c` before including
`lua.h`, so no additional source patching is required.

LuaJIT's package loader uses the `LJ_WIN_LOADLIBA` macro (defined in
`lj_arch.h` as `LoadLibraryExA(...)`), so the `LoadLibraryExA` wrapper is
picked up automatically.

### Building LuaJIT with UTF-8 support

Prepare the LuaJIT source tree (downloads LuaJIT 2.1.0-beta3 from GitHub if
not already present):

    cmake -P prepare-sources-luajit.cmake

This patches `src/luaconf.h`, `src/msvcbuild.bat`, and `src/Makefile`, then
copies the wrapper files into `LuaJIT-2.1.0-beta3/src/`.

**MSVC build (x64):**

    cd LuaJIT-2.1.0-beta3\src
    # Open a "VS x64 Native Tools Command Prompt" first
    msvcbuild.bat

**MinGW / GCC build:**

    cd LuaJIT-2.1.0-beta3/src
    make

## Compiler compatibility

The patches and build scripts do not depend on a specific compiler version.
They have been tested with:

- **MSVC** (Visual Studio 2015 / vc14 and later, via VCRUNTIME140.dll)
- **MinGW-w64** (GCC on Windows via MSYS2)

The `CMakeLists.txt` uses `MSVC_TOOLSET_VERSION` (requires CMake 3.12) to
embed the toolset version in the zip package name, but will fall back gracefully
on older CMake versions.

## License
Lua is Copyright © 1994–2018 Lua.org, PUC-Rio. See the sources for details on
the MIT license.

LuaJIT is Copyright © 2005-2023 Mike Pall. See the LuaJIT sources for details.

The extra changes from this project (additional sources, build scripts and
documentation files) are

    Copyright (c) 2018 Peter Wu <peter@lekensteyn.nl>
    SPDX-License-Identifier: (GPL-2.0-or-later OR MIT)

