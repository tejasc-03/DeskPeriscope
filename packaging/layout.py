"""Write Finder layout directly, including on a headless macOS runner."""
from pathlib import Path
import sys
from ds_store import DSStore
from mac_alias import Alias, Bookmark

root = Path(sys.argv[1]).resolve()
image = Alias.for_file(str(root / ".background.tiff"))
image.volume.posix_path = "/Volumes/DeskPeriscope"
image.target.folder_name = "DeskPeriscope"
with DSStore.open(str(root / ".DS_Store"), "w+") as store:
    store["."]["vSrn"] = ("long", 1)
    store["."]["icvl"] = ("type", b"icnv")
    store["."]["bwsp"] = {
        "ShowStatusBar": False, "ShowToolbar": False, "ShowSidebar": False,
        "ShowTabView": False, "ShowPathbar": False, "ContainerShowSidebar": False,
        "WindowBounds": "{{190, 140}, {660, 408}}",
    }
    store["."]["icvp"] = {
        "viewOptionsVersion": 1, "backgroundType": 2,
        "backgroundColorRed": 1.0, "backgroundColorGreen": 1.0, "backgroundColorBlue": 1.0,
        "backgroundImageAlias": image.to_bytes(),
        "gridOffsetX": 0.0, "gridOffsetY": 0.0, "gridSpacing": 100.0,
        "iconSize": 112.0, "textSize": 13.0, "arrangeBy": "none",
        "showIconPreview": True, "showItemInfo": False, "labelOnBottom": True,
        "scrollPositionX": 0.0, "scrollPositionY": 0.0,
    }
    store["."]["pBBk"] = Bookmark.for_file(str(root / ".background.tiff"))
    store["DeskPeriscope.app"]["Iloc"] = (170, 201)
    store["Applications"]["Iloc"] = (490, 201)
