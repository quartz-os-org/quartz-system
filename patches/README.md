# quartz integration patches

This directory is the source of truth for the patch series shipped in official
images. Each component with quartz changes gets its own subdirectory, such as
`gnome-shell/`, `mutter/`, `gdm/`, or `gnome-session/`. Add the following
files together when the first patch for that component is ready.

- `upstream` records the original repository URL and the full upstream commit
  used for the build.
- `series` lists the patch filenames in application order, one per line.
- Numbered `.patch` files contain the actual changes, generated with
  `git format-patch`. Their commit messages explain the upstream dependency
  being replaced.

Keep the tracking branch in each fork synchronized with its original upstream.
Build the quartz integration branch from the recorded upstream commit and the
matching patch series. Review the patches here alongside the image changes.
When updating, reapply the series to the candidate upstream revision, update
the patch files and pin together, then run the reference VM checks before
using the new revision in an official image.

There are currently no GNOME init integration patches in this directory.
Add the real patches as the corresponding integration is implemented.
