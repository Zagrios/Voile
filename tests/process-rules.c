/* Exercise a real child and its parent. Only the matching path may get
 * the launcher override, even when both programs share a basename. */
#include <windows.h>
#include <shellapi.h>
#include <stdio.h>
#include <string.h>

static int check_backend(const char *backend)
{
    if (!LoadLibraryW(L"d3d11.dll")) return 1;
    int wine = GetModuleHandleW(L"wined3d.dll") != NULL;
    int dxmt = GetModuleHandleW(L"winemetal.dll") != NULL;
    return wine != !strcmp(backend, "wine") || dxmt != !strcmp(backend, "dxmt");
}

int main(int argc, char **argv)
{
    if (argc == 2 && !strcmp(argv[1], "user-handler"))
    {
        HKEY key;
        LSTATUS status = RegOpenKeyExW(HKEY_LOCAL_MACHINE, L"Software\\Classes\\com.epicgames.launcher",
                                      0, KEY_READ, &key);
        if (!status) RegCloseKey(key);
        return status != ERROR_FILE_NOT_FOUND;
    }
    if (argc == 3 && !strcmp(argv[1], "update"))
    {
        STARTUPINFOW startup = { .cb = sizeof(startup) };
        PROCESS_INFORMATION process;
        WCHAR command[] = L"Other\\Launcher.exe url same";
        if (!strcmp(argv[2], "other")) wcscpy(wcsstr(command, L"same"), L"diff");
        if (!CreateProcessW(NULL, command, NULL, NULL, FALSE, 0, NULL, NULL, &startup, &process))
            return 7;
        CloseHandle(process.hThread);
        CloseHandle(process.hProcess);
        return 0;
    }
    if (argc == 3 && !strcmp(argv[1], "url"))
    {
        Sleep(1700);
        const char *url = !strcmp(argv[2], "same")
            ? "com.epicgames.launcher://apps/TestTitle?action=launch"
            : "com.epicgames.launcher://apps/AnotherTitle?action=launch";
        return (INT_PTR)ShellExecuteA(NULL, "open", url, NULL, NULL, SW_HIDE) <= 32;
    }
    if (argc < 2 || check_backend(argv[1])) return 2;
    HMODULE core = GetModuleHandleW(L"D3D12Core.dll");
    if (argc == 3 && !strcmp(argv[2], "sdk"))
        return !core || !GetProcAddress(core, "fixture_marker");
    if (core) return 6;
    if (argc == 2) return 0;
    if (!strcmp(argv[2], "default"))
        return (argc != 4 && argc != 5) || strcmp(argv[argc - 1], "-driver=default");
    if (!strcmp(argv[2], "custom"))
        return argc != 4 || (strcmp(argv[3], "-DRIVER=other") && strcmp(argv[3], "-driver=two words"));
    if (!strcmp(argv[2], "--type=renderer")) return argc != 3;
    if (argc != 5 || strcmp(argv[2], "two words") ||
        strcmp(argv[3], "-existing") || strcmp(argv[4], "--added")) return 3;
    STARTUPINFOW startup = { .cb = sizeof(startup) };
    PROCESS_INFORMATION process;
    WCHAR command[] = L"Other\\Launcher.exe metal";
    DWORD status = 1;
    if (!CreateProcessW(NULL, command, NULL, NULL, FALSE, 0, NULL, NULL, &startup, &process))
        return 4;
    if (WaitForSingleObject(process.hProcess, 30000) == WAIT_OBJECT_0)
        GetExitCodeProcess(process.hProcess, &status);
    CloseHandle(process.hThread);
    CloseHandle(process.hProcess);
    return status ? 5 : 19;
}
