#define _POSIX_C_SOURCE 200809L

#include <quartz.h>

#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

int main(int argc, char **argv)
{
    const char *mode = "--session";
    char address[64];

    if (argc == 2 && strcmp(argv[1], "--system") == 0) {
        if (getuid() != 0)
            return 2;
        if (mkdir("/run/dbus", 0755) < 0 && errno != EEXIST)
            return 1;
        mode = "--system";
        snprintf(address, sizeof address, "--address=unix:path=/run/dbus/system_bus_socket");
    } else if (argc == 1) {
        const char *runtime = getenv("XDG_RUNTIME_DIR");
        char expected[32];
        snprintf(expected, sizeof expected, "/run/user/%u", (unsigned)getuid());
        if (!runtime || strcmp(runtime, expected) != 0)
            return 2;
        snprintf(address, sizeof address, "--address=unix:path=%s/bus", expected);
    } else {
        return 2;
    }

    int channel[2];
    if (pipe(channel) < 0)
        return 1;
    pid_t child = fork();
    if (child == 0) {
        close(channel[0]);
        if (dup2(channel[1], STDOUT_FILENO) < 0)
            _exit(126);
        close(channel[1]);
        execl("/usr/bin/dbus-daemon", "dbus-daemon", mode, "--nofork", "--nopidfile",
              address, "--print-address=1", (char *)NULL);
        _exit(127);
    }
    close(channel[1]);
    if (child < 0) {
        close(channel[0]);
        return 1;
    }

    /* The daemon prints its address after it has a listening socket. */
    char line[256];
    size_t used = 0;
    while (used < sizeof line && read(channel[0], &line[used], 1) == 1) {
        if (line[used++] == '\n')
            break;
    }
    close(channel[0]);
    if (!used || line[used - 1] != '\n' || quartz_service_ready() != QUARTZ_OK)
        return 1;

    int status;
    pid_t reaped;
    do {
        reaped = waitpid(child, &status, 0);
    } while (reaped < 0 && errno == EINTR);
    return reaped == child && WIFEXITED(status) ? WEXITSTATUS(status) : 1;
}
