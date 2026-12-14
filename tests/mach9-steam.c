/* A Steam game loads Valve's library. Mach9 must load our bridge with it,
 * in both the x64 and the WoW64 process, without a running Steam client. */
#include <windows.h>
#include <stdio.h>

int main(void)
{
    char profile[MAX_PATH];
    const char *client = sizeof(void *) == 8 ? "steamclient64.dll" : "steamclient.dll";
    if (!GetEnvironmentVariableA("USERPROFILE", profile, sizeof(profile)) ||
        lstrcmpiA(profile, "C:\\users\\crossover")) return 1;
    HMODULE valve = LoadLibraryA(client);
    if (!valve || !GetProcAddress(valve, "CreateInterface")) return 2;
    HMODULE bridge = GetModuleHandleA("lsteamclient.dll");
    if (!bridge || !GetProcAddress(bridge, "CreateInterface")) return 3;
    /* steam.exe launches the child in its own console. Report from the
     * child itself, even when its stdout stays there. */
    FILE *result = fopen("C:\\mach9-bridge.ok", "w");
    if (!result) return 4;
    fputs(client, result);
    if (fclose(result)) return 5;
    printf("%s reached lsteamclient\n", client);
    return 0;
}
