# GNOME Settings

This series targets GNOME Settings 51.2.1. The Apps panel reads the gem
registration API to confirm entries published by the GNOME adapter.
Native app discovery and malcontent filtering follow the same code paths
as upstream. The recipe builds with malcontent enabled. The Fedora GNOME
preview installs the Parental Controls UI as part of its package set.

Use the normal patchctl prepare, verify, and build commands in a GNOME
SDK with libquartz and malcontent available. The patch applies before
compilation. The patched 51.2.1 executable was built in the Fedora SDK and
run in the GNOME preview with the staged adapter and Fedora's Parental
Controls packages. Console appeared in Apps alongside native applications.
The preview used temporary overlays for the updated packages and executable.
