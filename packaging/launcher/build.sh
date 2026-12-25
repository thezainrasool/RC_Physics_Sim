#!/bin/sh
# Cross-compile the Windows launcher (needs gcc-mingw-w64-x86-64).
set -e
cd "$(dirname "$0")"
cp ../icon/app.ico app.ico
x86_64-w64-mingw32-windres launcher.rc -O coff -o res.o
x86_64-w64-mingw32-gcc -municode -mwindows -O2 -s -Wall launcher.c res.o -o "RC Flight Simulator.exe"
rm -f res.o app.ico
