"""Regenerate the Finder layout with uv run --with ds-store==1.3.3 python scripts/update_dmg_layout.py."""

from pathlib import Path

from ds_store import DSStore

layout = Path(__file__).resolve().parents[1] / "Resources" / "Installer.ds_store"

with DSStore.open(str(layout), "w+") as store:
    store["."]["vSrn"] = ("long", 1)
    store["."]["icvl"] = ("type", b"icnv")
    store["."]["bwsp"] = {
        "WindowBounds": "{{160, 120}, {480, 236}}",
        "ContainerShowSidebar": False,
        "ShowSidebar": False,
        "ShowStatusBar": False,
        "ShowToolbar": False,
        "ShowPathbar": False,
        "ShowTabView": False,
        "PreviewPaneVisibility": False,
        "SidebarWidth": 0.0,
    }
    store["."]["icvp"] = {
        "viewOptionsVersion": 1,
        "backgroundType": 0,
        "gridOffsetX": 0.0,
        "gridOffsetY": 0.0,
        "gridSpacing": 100.0,
        "arrangeBy": "none",
        "showIconPreview": False,
        "showItemInfo": False,
        "labelOnBottom": True,
        "textSize": 13.0,
        "iconSize": 88.0,
        "scrollPositionX": 0.0,
        "scrollPositionY": 0.0,
    }
    store["Milix.app"]["Iloc"] = (132, 108)
    store["Applications"]["Iloc"] = (348, 108)
