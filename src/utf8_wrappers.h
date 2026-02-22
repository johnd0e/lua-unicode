/**
 * Wrappers to provide Unicode (UTF-8) support on Windows.
 *
 * Supports standard Lua 5.x and LuaJIT. LuaJIT uses different source file
 * names (lib_io.c, lib_os.c, lib_package.c, lj_load.c) that define different
 * source identification macros (lib_io_c, lib_os_c, lib_package_c, lj_load_c).
 *
 * Copyright (c) 2018 Peter Wu <peter@lekensteyn.nl>
 * SPDX-License-Identifier: (GPL-2.0-or-later OR MIT)
 */

#ifdef _WIN32

/* fopen: io.open (liolib/lib_io), loadfile (lauxlib/lj_load),
 * package path search (loadlib/lib_package), luac bytecode output */
#if defined(loadlib_c) || defined(lauxlib_c) || defined(liolib_c) || \
    defined(luac_c) || defined(lib_package_c) || defined(lib_io_c) || \
    defined(lj_load_c)
#include <stdio.h>
FILE *fopen_utf8(const char *pathname, const char *mode);
#define fopen               fopen_utf8
#endif

/* freopen: standard Lua lauxlib.c stdin redirect (not needed by LuaJIT) */
#ifdef lauxlib_c
FILE *freopen_utf8(const char *pathname, const char *mode, FILE *stream);
#define freopen             freopen_utf8
#endif

/* _popen: io.popen */
#if defined(liolib_c) || defined(lib_io_c)
FILE *popen_utf8(const char *command, const char *mode);
#define _popen              popen_utf8
#endif

/* os.remove, os.rename, os.execute */
#if defined(loslib_c) || defined(lib_os_c)
int remove_utf8(const char *pathname);
int rename_utf8(const char *oldpath, const char *newpath);
int system_utf8(const char *command);
#define remove              remove_utf8
#define rename              rename_utf8
#define system              system_utf8
#endif

/* package.loadlib: GetModuleFileNameA (progdir), LoadLibraryExA (DLL load).
 * In LuaJIT, LoadLibraryExA is called via the LJ_WIN_LOADLIBA macro. */
#if defined(loadlib_c) || defined(lib_package_c)
DWORD GetModuleFileNameA_utf8(HMODULE hModule, LPSTR lpFilename, DWORD nSize);
HMODULE LoadLibraryExA_utf8(LPCSTR lpLibFileName, HANDLE hFile, DWORD dwFlags);
#define GetModuleFileNameA  GetModuleFileNameA_utf8
#define LoadLibraryExA      LoadLibraryExA_utf8
#endif
#endif

/* Rename main() so that utf8_wmain.c can provide wmain() entry point
 * with UTF-16 to UTF-8 argument conversion. */
#if defined(lua_c) || defined(luac_c) || defined(luajit_c)
int main_utf8(int argc, char *argv[]);
#define main                main_utf8
#endif
