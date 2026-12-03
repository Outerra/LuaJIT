@rem Script to build LuaJIT with MSVC.
@rem Copyright (C) 2005-2015 Mike Pall. See Copyright Notice in luajit.h
@rem
@rem Either open a "Visual Studio .NET Command Prompt"
@rem (Note that the Express Edition does not contain an x64 compiler)
@rem -or-
@rem Open a "Windows SDK Command Shell" and set the compiler environment:
@rem     setenv /release /x86
@rem   -or-
@rem     setenv /release /x64
@rem
@rem Then cd to this directory and run this script.

@if not defined INCLUDE goto :FAIL

@setlocal
@cd ..\src
@set LJCOMPILE=cl /nologo /c /O2 /W3 /D_CRT_SECURE_NO_DEPRECATE
@set LJLINK=link /nologo
@set LJMT=mt /nologo
@set LJLIB=lib /nologo /nodefaultlib
@set DASMDIR=..\dynasm
@set DASM=%DASMDIR%\dynasm.lua
@set COMMDIR=..\..
@set LJSTATICNAME=luajit_static.lib
@set LJDLLNAME=luajit.dll
@set LJLIBNAME=luajit.lib
@set LJPDBNAME=luajit.pdb
@set LJEXEPDBNAME=luajit_exe.pdb
@set ALL_LIB=lib_base.c lib_math.c lib_bit.c lib_string.c lib_table.c lib_io.c lib_os.c lib_package.c lib_debug.c lib_jit.c lib_ffi.c lib_buffer.c
@set LJBINDIR=..\bin
@set LJLIBDIR=..\lib
@set LJINCLUDEDIR=..\include\luaJIT
@set LJINCLUDEFILES=(lauxlib.h,lua.h,lua.hpp,luaconf.h,luajit.h,lualib.h,luaext.h)
@set LJDEBUG=0
@set LJSTATIC=0
@set LJAMALG=0
@set LJGC64=1
@set ADDITIONAL_INCLUDE=/I"%COMMDIR%"
@set ADDITIONAL_DEFINES=

@if "%1"=="debug" @set LJDEBUG=1 
@if "%1"=="static" @set LJSTATIC=1
@if "%1"=="amalg" @set LJAMALG=1
@if "%1"=="nogc64" @set LJGC64=0

@if "%2"=="debug" @set LJDEBUG=1 
@if "%2"=="static" @set LJSTATIC=1
@if "%2"=="amalg" @set LJAMALG=1
@if "%2"=="nogc64" @set LJGC64=0

@if "%3"=="debug" @set LJDEBUG=1 
@if "%3"=="static" @set LJSTATIC=1
@if "%3"=="amalg" @set LJAMALG=1
@if "%3"=="nogc64" @set LJGC64=0

%LJCOMPILE% host\minilua.c
@if errorlevel 1 goto :BAD
%LJLINK% /out:minilua.exe minilua.obj
@if errorlevel 1 goto :BAD
if exist minilua.exe.manifest^
  %LJMT% -manifest minilua.exe.manifest -outputresource:minilua.exe

@rem x64 builds use LJ_GC64 mode (vm_x64.dasc) unless "nogc64" is given.
@set DASC=vm_x64.dasc
@set DASMFLAGS=-D WIN -D JIT -D FFI -D ENDIAN_LE -D FPU -D P64
@set LJARCH=x64
@minilua
@if errorlevel 8 goto :X64
@set DASC=vm_x86.dasc
@set DASMFLAGS=-D WIN -D JIT -D FFI -D ENDIAN_LE -D FPU
@set LJARCH=x86
@set LJCOMPILE=%LJCOMPILE% /arch:SSE2
@goto :DA
:X64
@if %LJGC64%==1 goto :DA
@set DASC=vm_x86.dasc
@set LJCOMPILE=%LJCOMPILE% /DLUAJIT_DISABLE_GC64
:DA
minilua %DASM% -LN %DASMFLAGS% -o host\buildvm_arch.h %DASC%
@if errorlevel 1 goto :BAD

if exist ..\.git ( git show -s --format=%%ct >luajit_relver.txt ) else ( type ..\.relver >luajit_relver.txt )
minilua host\genversion.lua

@set LJBINDIR=%LJBINDIR%\%LJARCH%
@set LJLIBDIR=%LJLIBDIR%\%LJARCH%

%LJCOMPILE% /I "." /I %DASMDIR% host\buildvm*.c
@if errorlevel 1 goto :BAD
%LJLINK% /out:buildvm.exe buildvm*.obj
@if errorlevel 1 goto :BAD
if exist buildvm.exe.manifest^
  %LJMT% -manifest buildvm.exe.manifest -outputresource:buildvm.exe

buildvm -m peobj -o lj_vm.obj
@if errorlevel 1 goto :BAD
buildvm -m bcdef -o lj_bcdef.h %ALL_LIB%
@if errorlevel 1 goto :BAD
buildvm -m ffdef -o lj_ffdef.h %ALL_LIB%
@if errorlevel 1 goto :BAD
buildvm -m libdef -o lj_libdef.h %ALL_LIB%
@if errorlevel 1 goto :BAD
buildvm -m recdef -o lj_recdef.h %ALL_LIB%
@if errorlevel 1 goto :BAD
buildvm -m vmdef -o jit\vmdef.lua %ALL_LIB%
@if errorlevel 1 goto :BAD
buildvm -m folddef -o lj_folddef.h lj_opt_fold.c
@if errorlevel 1 goto :BAD

@if %LJDEBUG%==1 (
	@set LJCOMPILE=%LJCOMPILE% /Z7 /MTd /std:c++20 /Zc:__cplusplus
	@set LJLINK=%LJLINK% /debug
	@set LJBINDIR=%LJBINDIR%\Debug
	@set LJLIBDIR=%LJLIBDIR%\Debug
) else (
	
	@set LJBINDIR=%LJBINDIR%\Release
	@set LJLIBDIR=%LJLIBDIR%\Release
	@set LJCOMPILE=%LJCOMPILE% /MT /std:c++20 /Zc:__cplusplus 
)

mkdir %LJBINDIR%
mkdir %LJINCLUDEDIR%

@if %LJAMALG%==1 goto :AMALGDLL
@if %LJSTATIC%==1 goto :STATIC

:DLL
@set LJLIBDIR=%LJBINDIR%
%LJCOMPILE% %ADDITIONAL_INCLUDE% /Fd"%LJLIBDIR%\%LJPDBNAME%" /EHsc /DLUA_BUILD_AS_DLL lj_*.c lib_*.c
%LJCOMPILE% %ADDITIONAL_INCLUDE% /Fd"%LJLIBDIR%\%LJPDBNAME%" /EHsc /DLUA_BUILD_AS_DLL lib_ext.cpp
@if errorlevel 1 goto :BAD
%LJLINK% /DLL /OUT:%LJBINDIR%\%LJDLLNAME% /PDB:%LJBINDIR%\%LJPDBNAME% lj_*.obj lib_*.obj
@if errorlevel 1 goto :BAD
@goto :MTDLL

:STATIC
@set LJLIBNAME=%LJSTATICNAME%
mkdir %LJLIBDIR%
%LJCOMPILE% %ADDITIONAL_INCLUDE% /Fd"%LJLIBDIR%\%LJPDBNAME%" /EHsc /DLUA_BUILD_AS_LIB lj_*.c lib_*.c
%LJCOMPILE% %ADDITIONAL_INCLUDE% /Fd"%LJLIBDIR%\%LJPDBNAME%" /EHsc /DLUA_BUILD_AS_LIB lib_ext.cpp
@if errorlevel 1 goto :BAD
%LJLIB% /OUT:%LJLIBDIR%\%LJSTATICNAME% lj_*.obj lib_*.obj
@if errorlevel 1 goto :BAD
@goto :MTDLL

:AMALGDLL
%LJCOMPILE% MD /DLUA_BUILD_AS_DLL ljamalg.c
@if errorlevel 1 goto :BAD
%LJLINK% /DLL /out:%LJBINDIR%\%LJDLLNAME% ljamalg.obj lj_vm.obj
@if errorlevel 1 goto :BAD

:MTDLL
if exist %LJDLLNAME%.manifest^
  %LJMT% -manifest %LJDLLNAME%.manifest -outputresource:%LJDLLNAME%;2

@if %LJSTATIC%==1 (
		%LJCOMPILE% /D "LUA_BUILD_AS_LIB" luajit.c
)else (
	%LJCOMPILE% luajit.c
) 
@if errorlevel 1 goto :BAD

%LJLINK% /out:%LJBINDIR%\luajit.exe /PDB:%LJBINDIR%\%LJEXEPDBNAME% luajit.obj %LJLIBDIR%\%LJLIBNAME%
@if errorlevel 1 goto :BAD
if exist luajit.exe.manifest^
  %LJMT% -manifest luajit.exe.manifest -outputresource:luajit.exe

@for %%f in %LJINCLUDEFILES% do @copy %%f %LJINCLUDEDIR%
  
@del *.obj *.manifest minilua.exe buildvm.exe
@del host\buildvm_arch.h
@del lj_bcdef.h lj_ffdef.h lj_libdef.h lj_recdef.h lj_folddef.h luajit_relver.txt
@echo.
@echo === Successfully built LuaJIT for Windows/%LJARCH% ===

@goto :END
:BAD
@echo.
@echo *******************************************************
@echo *** Build FAILED -- Please check the error messages ***
@echo *******************************************************
@goto :END
:FAIL
@echo You must open a "Visual Studio .NET Command Prompt" to run this script
:END
@endlocal