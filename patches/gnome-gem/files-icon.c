#include "files-icon.h"

#include <gio/gio.h>

void quartz_gnome_files_icon(const char *bundle, const char *icon)
{
    if (icon == NULL)
        return;

    /* Files reads custom icons from GVfs metadata for local files. */
    g_autoptr(GFile) file = g_file_new_for_path(bundle);
    g_autoptr(GFileInfo) info = g_file_query_info(file, "metadata::custom-icon",
                                                G_FILE_QUERY_INFO_NONE, NULL, NULL);
    if (info == NULL || g_file_info_has_attribute(info, "metadata::custom-icon"))
        return;

    g_autofree char *uri = g_filename_to_uri(icon, NULL, NULL);
    if (uri != NULL)
        g_file_set_attribute_string(file, "metadata::custom-icon", uri,
                                    G_FILE_QUERY_INFO_NONE, NULL, NULL);
}
