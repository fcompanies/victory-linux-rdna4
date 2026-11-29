wineserver for VIctory (linux/run-victory.sh, VICTORY_WINESERVER=1)

Optional. Valve's wine at the commit your Proton Experimental release was built
from (for example ValveSoftware/wine 4c5e47d4 for experimental-11.0-20261123b),
plus views-tree.patch (CachyOS/wine-cachyos#50, Wine bug 60868): mapped views
kept in a tree, not walked as a list at every map and unmap. The server's
protocol must match that Proton's (931 for the release above), so build it
with tools/make_requests, make_specfiles and make_vulkan run as Proton's build
does.

Install it as $VICTORY_WINESERVER_DIR/bin/wineserver (default
$VICTORY_HOME/wineserver-views), and copy Proton's "version" file to
$VICTORY_WINESERVER_DIR/built-for-proton-version.

The launcher starts it for the prefix before the title only while Proton's
version file equals built-for-proton-version; after a Proton update it falls
back to Proton's own server. No binaries are shipped here.
