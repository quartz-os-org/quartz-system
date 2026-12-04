#include <quartz.h>
#include "files-icon.h"

#include <glib.h>
#include <glib/gstdio.h>
#include <errno.h>
#include <poll.h>
#include <stdbool.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

struct catalog {
    GHashTable *entries;
    const char *wrapper;
};

static const char entry_prefix[] = "quartz-gem-";

static void collect(const quartz_gem_registration *registration, void *data)
{
    struct catalog *catalog = data;
    const char *id = registration->id;
    if (!*id || strspn(id, "abcdefghijklmnopqrstuvwxyz0123456789._-") != strlen(id))
        return;
    g_autofree char *file = g_strdup_printf("%s%s.desktop", entry_prefix, id);
    g_autofree char *quoted = g_shell_quote(catalog->wrapper);
    g_autofree char *command = g_strdup_printf("%s --id %s", quoted, id);
    g_autofree char *icon = g_strdup_printf("/usr/share/quartz/gem-icons/%s.svg", id);
    gboolean has_icon = g_file_test(icon, G_FILE_TEST_IS_REGULAR);
    quartz_gnome_files_icon(registration->bundle_path, has_icon ? icon : NULL);

    GKeyFile *entry = g_key_file_new();
    const char *section = G_KEY_FILE_DESKTOP_GROUP;
    g_key_file_set_string(entry, section, "Type", "Application");
    g_key_file_set_string(entry, section, "Name", registration->name);
    g_key_file_set_string(entry, section, "Exec", command);
    g_key_file_set_string(entry, section, "TryExec", catalog->wrapper);
    g_key_file_set_string(entry, section, "Icon", has_icon ? icon : "application-x-executable");
    g_key_file_set_string(entry, section, "Categories", "Utility;");
    g_key_file_set_string(entry, section, "OnlyShowIn", "GNOME;");
    g_key_file_set_string(entry, section, "X-Quartz-Gem-ID", id);
    g_hash_table_insert(catalog->entries, g_steal_pointer(&file),
                        g_key_file_to_data(entry, NULL, NULL));
    g_key_file_unref(entry);
}

static bool render(const char *directory, const char *wrapper)
{
    struct catalog catalog = {
        g_hash_table_new_full(g_str_hash, g_str_equal, g_free, g_free), wrapper
    };
    bool ok = quartz_gem_foreach(collect, &catalog) == QUARTZ_OK;
    if (!ok) {
        fputs("quartz GNOME adapter: could not read the gem registry\n", stderr);
        goto done;
    }

    GHashTableIter iterator;
    gpointer name, content;
    g_hash_table_iter_init(&iterator, catalog.entries);
    while (g_hash_table_iter_next(&iterator, &name, &content)) {
        g_autofree char *path = g_build_filename(directory, name, NULL);
        g_autofree char *previous = NULL;
        if (g_file_get_contents(path, &previous, NULL, NULL) && !strcmp(previous, content))
            continue;
        if (!g_file_set_contents(path, content, -1, NULL)) {
            perror(path);
            ok = false;
        }
    }
    /* Keep the last complete view if publishing any new entry failed. */
    if (!ok)
        goto done;

    GDir *dir = g_dir_open(directory, 0, NULL);
    if (!dir) {
        perror(directory);
        ok = false;
        goto done;
    }
    const char *entry;
    while ((entry = g_dir_read_name(dir))) {
        if (!g_str_has_prefix(entry, entry_prefix) || !g_str_has_suffix(entry, ".desktop") ||
            g_hash_table_contains(catalog.entries, entry))
            continue;
        g_autofree char *path = g_build_filename(directory, entry, NULL);
        GKeyFile *existing = g_key_file_new();
        bool managed = g_key_file_load_from_file(existing, path, G_KEY_FILE_NONE, NULL) &&
                       g_key_file_has_key(existing, G_KEY_FILE_DESKTOP_GROUP,
                                          "X-Quartz-Gem-ID", NULL);
        g_key_file_unref(existing);
        if (managed && g_unlink(path) < 0 && errno != ENOENT) {
            perror(path);
            ok = false;
        }
    }
    g_dir_close(dir);

done:
    g_hash_table_unref(catalog.entries);
    return ok;
}

int main(int argc, char **argv)
{
    bool watch = argc == 2 && !strcmp(argv[1], "--watch");
    if (argc != 1 && !watch)
        return 2;

    g_autofree char *self = g_file_read_link("/proc/self/exe", NULL);
    if (!self)
        return 1;
    g_autofree char *bin = g_path_get_dirname(self);
    g_autofree char *wrapper = g_build_filename(bin, "quartz-gnome-gem-open", NULL);
    g_autofree char *desktop = g_build_filename(g_get_user_data_dir(), "applications", NULL);
    if (!g_file_test(wrapper, G_FILE_TEST_IS_EXECUTABLE) ||
        g_mkdir_with_parents(desktop, 0755) < 0)
        return 1;
    int fd = -1;
    if (watch && quartz_gem_watch_open(&fd) != QUARTZ_OK)
        return 1;

    int result = 0;
    for (;;) {
        if (!render(desktop, wrapper)) {
            result = 1;
            break;
        }
        if (!watch)
            break;
        struct pollfd event = {fd, POLLIN, 0};
        while (poll(&event, 1, -1) < 0) {
            if (errno != EINTR) {
                close(fd);
                return 1;
            }
        }
        if (!(event.revents & POLLIN)) {
            result = 1;
            break;
        }
        /* The signal says the snapshot may have changed. Re-read through the API. */
        char pending[8192];
        if (read(fd, pending, sizeof pending) < 0 && errno != EINTR && errno != EAGAIN) {
            result = 1;
            break;
        }
    }
    if (fd >= 0)
        close(fd);
    return result;
}
