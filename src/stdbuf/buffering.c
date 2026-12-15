// exec replaces the wrapper's FILE objects. Configure the new libc streams
// before main, without bringing a second language runtime into the command.
#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int configure(FILE *stream, const char *name) {
    const char *mode = getenv(name);
    if (!mode || !*mode)
        return 0;
    if (strcmp(mode, "0") == 0)
        return setvbuf(stream, NULL, _IONBF, 0);
    if (strcmp(mode, "L") == 0)
        return setvbuf(stream, NULL, _IOLBF, 0);

    char *end;
    errno = 0;
    unsigned long long size = strtoull(mode, &end, 10);
    if (errno || *end || size == 0 || size > SIZE_MAX)
        return -1;
    // libc may ignore the requested size if it allocates the buffer itself.
    // This buffer must remain live until the stream closes at program exit.
    char *buf = malloc((size_t)size);
    return buf ? setvbuf(stream, buf, _IOFBF, (size_t)size) : -1;
}

__attribute__((constructor))
static void configure_stdio(void) {
    if (configure(stdin, "_VSTDBUF_I") || configure(stdout, "_VSTDBUF_O") ||
        configure(stderr, "_VSTDBUF_E")) {
        fputs("stdbuf: failed to configure stream buffering\n", stderr);
        _Exit(125);
    }
}
