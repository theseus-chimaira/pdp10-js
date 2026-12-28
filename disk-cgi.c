/* Positioned disk writes for OpenBSD httpd/slowcgi.
 * A separately acquired session lock must contain the supplied token.
 */
#define _POSIX_C_SOURCE 200809L
#include <sys/types.h>
#include <sys/stat.h>
#include <fcntl.h>
#include <unistd.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>

/* Media root inside the web server chroot. */
#ifndef DISK_ROOT
#define DISK_ROOT "/htdocs/ki10"
#endif

static int reply(int status, const char *message)
{
    printf("Status: %d %s\r\nCache-Control: no-store\r\n"
           "Content-Type: text/plain\r\n\r\n%s\n", status, message, message);
    return 0;
}

static int number(const char *s, unsigned long long *value)
{
    char *end;
    if (!s || *s < '0' || *s > '9') return 0;
    errno = 0;
    *value = strtoull(s, &end, 10);
    return !errno && !*end;
}

/* Serialize CGI session transitions and writes using an advisory lock.
 * The persistent per-image markers also exclude the native runtime.
 */
static int session(const char *token, int acquire)
{
    char image[128], lock[160], owner[128];
    int drive, fd, count = 0, released = 0, created[8] = {0};
    struct stat st;
    ssize_t n;
    for (drive = 0; drive < 8; drive++) {
        snprintf(image, sizeof image, DISK_ROOT "/dpa%d.dsk", drive);
        if (lstat(image, &st)) {
            if (errno == ENOENT) continue;
            goto fail;
        }
        if (!S_ISREG(st.st_mode) || st.st_nlink != 1) goto fail;
        snprintf(lock, sizeof lock, "%s.pdp10-js-write-lock", image);
        if (acquire) {
            fd = open(lock, O_WRONLY | O_CREAT | O_EXCL, 0600);
            if (fd < 0) goto fail;
            created[drive] = 1;
            n = write(fd, token, 64);
            if (close(fd) || n != 64) goto fail;
        } else {
            fd = open(lock, O_RDONLY | O_NOFOLLOW);
            if (fd < 0) continue;
            n = read(fd, owner, sizeof owner);
            close(fd);
            if (n == 64 && !memcmp(owner, token, 64)) {
                if (unlink(lock)) goto fail;
                released++;
            }
        }
        count++;
    }
    if (!acquire && !released) return reply(403, "Invalid Session");
    return reply(count ? 200 : 404, count ? "OK" : "No Images");
fail:
    for (drive = 0; drive < 8; drive++) {
        if (!created[drive]) continue;
        snprintf(lock, sizeof lock,
                 DISK_ROOT "/dpa%d.dsk.pdp10-js-write-lock", drive);
        unlink(lock);
    }
    return reply(409, "Media Conflict");
}

int main(void)
{
    const char *method = getenv("REQUEST_METHOD");
    const char *token = getenv("HTTP_X_PDP10_SESSION");
    const char *query = getenv("QUERY_STRING");
    const char *origin = getenv("HTTP_ORIGIN");
    unsigned long long offset, length;
    char image[128], lock[160], owner[128];
    unsigned char *data;
    struct stat st;
    int fd, lfd;
    ssize_t n;
    size_t done, chunk;
    if (!method || strcmp(method, "POST") || !token || !origin ||
        (strcmp(origin, "http://localhost") && strcmp(origin, "http://127.0.0.1")))
        return reply(403, "Forbidden");
    if (strlen(token) != 64 ||
        strspn(token, "0123456789abcdef") != 64)
        return reply(403, "Invalid Session");
    /* POSIX record lock is released automatically when CGI exits. */
    {
        struct flock guard;
        int guardfd = open(DISK_ROOT "/.session-guard",
                           O_RDWR | O_CREAT | O_NOFOLLOW, 0600);
        if (guardfd < 0) return reply(500, "Lock Failed");
        memset(&guard, 0, sizeof guard);
        guard.l_type = F_WRLCK;
        guard.l_whence = SEEK_SET;
        if (fcntl(guardfd, F_SETLKW, &guard) < 0)
            return reply(500, "Lock Failed");
    }
    if (query && !strcmp(query, "acquire")) return session(token, 1);
    if (query && !strcmp(query, "release")) return session(token, 0);
    if (!query || strlen(query) < 3 || query[0] < '0' || query[0] > '7' ||
        query[1] != ':' || !number(query + 2, &offset) ||
        !number(getenv("CONTENT_LENGTH"), &length) || !length || length > 1048576)
        return reply(400, "Bad Request");
    snprintf(image, sizeof image, DISK_ROOT "/dpa%c.dsk", query[0]);
    snprintf(lock, sizeof lock, "%s.pdp10-js-write-lock", image);
    lfd = open(lock, O_RDONLY | O_NOFOLLOW);
    if (lfd < 0) return reply(403, "No Session");
    n = read(lfd, owner, sizeof owner - 1);
    close(lfd);
    if (n <= 0) return reply(403, "No Session");
    owner[n] = 0;
    owner[strcspn(owner, "\n")] = 0;
    if (strlen(token) != 64 || strcmp(owner, token))
        return reply(403, "Invalid Session");
    fd = open(image, O_WRONLY | O_NOFOLLOW);
    if (fd < 0) return reply(500, "Open Failed");
    if (fstat(fd, &st) || !S_ISREG(st.st_mode) || st.st_nlink != 1 ||
        offset > (unsigned long long)st.st_size ||
        length > (unsigned long long)st.st_size - offset) {
        close(fd);
        return reply(416, "Range Not Satisfiable");
    }
    /* Receive the entire request before modifying media. */
    chunk = (size_t)length;
    data = malloc(chunk);
    if (!data) { close(fd); return reply(500, "Allocation Failed"); }
    if (fread(data, 1, chunk, stdin) != chunk) {
        free(data);
        close(fd);
        return reply(400, "Short Body");
    }
    {
        for (done = 0; done < chunk; done += (size_t)n) {
            n = pwrite(fd, data + done, chunk - done, (off_t)(offset + done));
            if (n < 0 && errno == EINTR) { n = 0; continue; }
            if (n <= 0) { free(data); close(fd); return reply(500, "Write Failed"); }
        }
    }
    free(data);
    if (fsync(fd)) { close(fd); return reply(500, "Sync Failed"); }
    if (close(fd)) return reply(500, "Close Failed");
    return reply(200, "OK");
}
