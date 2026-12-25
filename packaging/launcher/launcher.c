/* RC Flight Simulator.exe - starts the bundled runtime without a console.
 * Runs runtime\python\pythonw.exe run_sim.py [args] from the folder the exe
 * is in, waits, and shows the end of logs\last-run.log if startup fails.
 * Build: x86_64-w64-mingw32-gcc -municode -mwindows -O2 launcher.c res.o -o "RC Flight Simulator.exe"
 */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdio.h>
#include <wchar.h>

#define TITLE L"RC Flight Simulator"

static void fail(const wchar_t *msg) {
    MessageBoxW(NULL, msg, TITLE, MB_OK | MB_ICONERROR);
}

static int exists(const wchar_t *path) {
    DWORD a = GetFileAttributesW(path);
    return a != INVALID_FILE_ATTRIBUTES && !(a & FILE_ATTRIBUTE_DIRECTORY);
}

/* Arguments after the program name, preserving the user's quoting. */
static const wchar_t *passthrough(void) {
    const wchar_t *p = GetCommandLineW();
    if (*p == L'"') { p++; while (*p && *p != L'"') p++; if (*p) p++; }
    else { while (*p && *p != L' ' && *p != L'\t') p++; }
    while (*p == L' ' || *p == L'\t') p++;
    return p;
}

static void show_log(const wchar_t *dir, DWORD code) {
    wchar_t path[MAX_PATH * 2], msg[4096];
    char raw[3000] = {0};
    swprintf(path, MAX_PATH * 2, L"%ls\\app\\logs\\last-run.log", dir);
    FILE *f = _wfopen(path, L"rb");
    if (f) {
        fseek(f, 0, SEEK_END);
        long n = ftell(f), start = n > 2500 ? n - 2500 : 0;
        fseek(f, start, SEEK_SET);
        size_t got = fread(raw, 1, sizeof raw - 1, f);
        raw[got] = 0;
        fclose(f);
    }
    wchar_t tail[3000];
    MultiByteToWideChar(CP_UTF8, 0, raw, -1, tail, 3000);
    swprintf(msg, 4096,
             L"The simulator stopped with code %lu.\n\nLast lines of app\\logs\\last-run.log:\n\n%ls",
             code, tail[0] ? tail : L"(no log written)");
    fail(msg);
}

int WINAPI wWinMain(HINSTANCE h, HINSTANCE prev, PWSTR cmd, int show) {
    (void)h; (void)prev; (void)cmd; (void)show;
    HANDLE once = CreateMutexW(NULL, TRUE, L"Local\\RCFlightSimulator.Instance");
    if (once && GetLastError() == ERROR_ALREADY_EXISTS) {
        fail(L"RC Flight Simulator is already running.\nClose the other window first.");
        return 1;
    }
    wchar_t dir[MAX_PATH], python[MAX_PATH * 2], script[MAX_PATH * 2];
    DWORD n = GetModuleFileNameW(NULL, dir, MAX_PATH);
    if (!n || n >= MAX_PATH) { fail(L"Cannot locate the program folder."); return 1; }
    wchar_t *slash = wcsrchr(dir, L'\\');
    if (slash) *slash = 0;
    wchar_t app[MAX_PATH * 2];
    swprintf(app, MAX_PATH * 2, L"%ls\\app", dir);
    swprintf(python, MAX_PATH * 2, L"%ls\\runtime\\python\\pythonw.exe", app);
    swprintf(script, MAX_PATH * 2, L"%ls\\run_sim.py", app);
    if (!exists(python) || !exists(script)) {
        fail(L"Files are missing next to RC Flight Simulator.exe.\n\n"
             L"Extract the WHOLE zip to a normal folder (for example Documents) "
             L"and start the exe from there, not from inside the zip.");
        return 1;
    }
    size_t len = wcslen(python) + wcslen(script) + wcslen(passthrough()) + 24;
    wchar_t *line = (wchar_t *)HeapAlloc(GetProcessHeap(), 0, len * sizeof(wchar_t));
    swprintf(line, len, L"\"%ls\" -E -s \"%ls\" %ls", python, script, passthrough());
    SetEnvironmentVariableW(L"PYTHONNOUSERSITE", L"1");
    SetEnvironmentVariableW(L"PYTHONIOENCODING", L"utf-8");
    STARTUPINFOW si = {0};
    PROCESS_INFORMATION pi = {0};
    si.cb = sizeof si;
    if (!CreateProcessW(python, line, NULL, NULL, FALSE, CREATE_NO_WINDOW, NULL, app, &si, &pi)) {
        fail(L"Could not start the bundled Python runtime.");
        return 1;
    }
    WaitForSingleObject(pi.hProcess, INFINITE);
    DWORD code = 0;
    GetExitCodeProcess(pi.hProcess, &code);
    CloseHandle(pi.hThread);
    CloseHandle(pi.hProcess);
    if (code != 0 && code != 130) show_log(dir, code);
    return (int)code;
}
