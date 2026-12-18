/* A parent for games started by the authenticated Epic client. Forward the
 * checked program and the original command line, including its quoting.
 * Some updaters exit and request a fresh launch through Epic's URL scheme. */
#include <windows.h>
#include <shellapi.h>
#include <tlhelp32.h>
#include <stdlib.h>
#include <wchar.h>

static const WCHAR scheme[] = L"Software\\Classes\\com.epicgames.launcher";
static const WCHAR event_name[] = L"Local\\Obelisk.Epic.Relaunch";

/* A URL can only notify a live parent of this same title. Never interpret
 * its contents as a command, a path or extra arguments for the game. */
static int request_relaunch(const WCHAR *app)
{
    WCHAR expected[256];
    int count, result = ERROR_INVALID_PARAMETER;
    WCHAR **args = CommandLineToArgvW(GetCommandLineW(), &count);
    if (!args) return result;
    if (!app || count != 3 || wcscmp(args[1], L"--relaunch")) goto done;
    int length = swprintf(expected, ARRAYSIZE(expected),
                          L"com.epicgames.launcher://apps/%ls?action=launch", app);
    if (length > 0 && (size_t)length < ARRAYSIZE(expected) && !wcscmp(args[2], expected))
    {
        HANDLE event = OpenEventW(EVENT_MODIFY_STATE, FALSE, event_name);
        if (event)
        {
            if (SetEvent(event)) result = 0;
            CloseHandle(event);
        }
    }
done:
    LocalFree(args);
    return result;
}

/* Per-prefix and volatile. Leave an existing handler alone. */
static HANDLE listen_for_relaunch(void)
{
    WCHAR path[1024], command[1100];
    DWORD disposition, length = GetModuleFileNameW(NULL, path, ARRAYSIZE(path));
    HKEY key, handler;
    HANDLE event = NULL;
    if (!length || length >= ARRAYSIZE(path)) return NULL;
    /* A per-user registration can exist without a machine-wide key. */
    LSTATUS status = RegOpenKeyExW(HKEY_CURRENT_USER, scheme, 0, KEY_READ, &key);
    if (!status) RegCloseKey(key);
    if (status != ERROR_FILE_NOT_FOUND) return NULL;
    if (RegCreateKeyExW(HKEY_LOCAL_MACHINE, scheme, 0, NULL, REG_OPTION_VOLATILE,
                        KEY_WRITE, NULL, &key, &disposition)) return NULL;
    if (disposition == REG_CREATED_NEW_KEY)
    {
        swprintf(command, ARRAYSIZE(command), L"\"%ls\" --relaunch \"%%1\"", path);
        if (!RegSetValueExW(key, L"URL Protocol", 0, REG_SZ, (BYTE *)L"", sizeof(WCHAR)) &&
            !RegCreateKeyExW(key, L"shell\\open\\command", 0, NULL, REG_OPTION_VOLATILE,
                             KEY_WRITE, NULL, &handler, NULL))
        {
            if (!RegSetValueExW(handler, NULL, 0, REG_SZ, (BYTE *)command,
                                (wcslen(command) + 1) * sizeof(WCHAR)))
                event = CreateEventW(NULL, TRUE, FALSE, event_name);
            RegCloseKey(handler);
        }
        if (!event) RegDeleteTreeW(HKEY_LOCAL_MACHINE, scheme);
    }
    RegCloseKey(key);
    return event;
}

/* Only wait for the profiled updater in this prefix, never a service or
 * another vendor's executable with the same basename. */
static HANDLE updater(const WCHAR *suffix)
{
    HANDLE snapshot = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0), found = NULL;
    PROCESSENTRY32W entry = { .dwSize = sizeof(entry) };
    const WCHAR *name = wcsrchr(suffix, L'\\');
    size_t size = wcslen(suffix);
    if (snapshot == INVALID_HANDLE_VALUE) return NULL;
    if (name && *suffix == L'\\' && Process32FirstW(snapshot, &entry))
    {
        do
        {
            WCHAR path[1024];
            DWORD length = ARRAYSIZE(path);
            HANDLE process;
            if (_wcsicmp(entry.szExeFile, name + 1)) continue;
            process = OpenProcess(SYNCHRONIZE | PROCESS_QUERY_LIMITED_INFORMATION,
                                  FALSE, entry.th32ProcessID);
            if (!process) continue;
            if (QueryFullProcessImageNameW(process, 0, path, &length) && length >= size &&
                !_wcsicmp(path + length - size, suffix))
            {
                found = process;
                break;
            }
            CloseHandle(process);
        } while (Process32NextW(snapshot, &entry));
    }
    CloseHandle(snapshot);
    return found;
}

static void finish_relaunch(HANDLE event, const WCHAR *suffix, const WCHAR *signal)
{
    /* Allow the updated launcher to take over, then let it shut down before
     * returning control to Obelisk. No credential ever goes into the file. */
    WaitForSingleObject(event, 1000);
    HANDLE process = updater(suffix);
    if (process)
    {
        WaitForSingleObject(process, 60000);
        CloseHandle(process);
    }
    /* ShellExecute may return before the URL handler starts. */
    if (WaitForSingleObject(event, process ? 2000 : 0) == WAIT_OBJECT_0)
    {
        HANDLE file = CreateFileW(signal, GENERIC_WRITE, 0, NULL, CREATE_NEW, FILE_ATTRIBUTE_NORMAL, NULL);
        if (file != INVALID_HANDLE_VALUE) CloseHandle(file);
    }
    RegDeleteTreeW(HKEY_LOCAL_MACHINE, scheme);
    CloseHandle(event);
}

int WINAPI wWinMain(HINSTANCE instance, HINSTANCE previous, PWSTR command, int show)
{
    STARTUPINFOW startup = { .cb = sizeof(startup) };
    PROCESS_INFORMATION process;
    DWORD status = ERROR_PROCESS_ABORTED;
    WCHAR *start = command, *end, *image;
    const WCHAR *app = _wgetenv(L"WINE_OBELISK_EPIC_APP");
    const WCHAR *signal = _wgetenv(L"WINE_OBELISK_EPIC_SIGNAL");
    const WCHAR *suffix = _wgetenv(L"WINE_OBELISK_EPIC_UPDATER");
    HANDLE event = NULL;
    size_t length;

    if (!wcsncmp(command, L"--relaunch ", 11)) return request_relaunch(app);
    if (*start == L'"') end = wcschr(++start, L'"');
    else end = start + wcscspn(start, L" \t");
    if (!end || end == start) return ERROR_INVALID_PARAMETER;
    length = end - start;
    image = calloc(length + 1, sizeof(*image));
    if (!image) return ERROR_OUTOFMEMORY;
    memcpy(image, start, length * sizeof(*image));
    if (app && signal && suffix) event = listen_for_relaunch();
    if (_wcsnicmp(image, L"Z:\\", 3)) status = ERROR_INVALID_NAME;
    else if (!CreateProcessW(image, command, NULL, NULL, FALSE, 0, NULL, NULL, &startup, &process))
        status = GetLastError();
    else
    {
        CloseHandle(process.hThread);
        if (WaitForSingleObject(process.hProcess, INFINITE) == WAIT_OBJECT_0)
            GetExitCodeProcess(process.hProcess, &status);
        CloseHandle(process.hProcess);
    }
    if (event) finish_relaunch(event, suffix, signal);
    free(image);
    return status;
}
