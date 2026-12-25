# Fenêtre « glisse MyNotch dans Applications ». Lu par dmgbuild (voir faire-dmg.sh).
app = defines["app"]
format = "UDZO"
filesystem = "HFS+"
files = [(app, "MyNotch.app")]
symlinks = {"Applications": "/Applications"}
icon = app + "/Contents/Resources/AppIcon.icns"
background = defines["fond"]
window_rect = ((300, 300), (560, 340))
default_view = "icon-view"
show_toolbar = show_status_bar = show_tab_view = show_pathbar = show_sidebar = False
icon_size = 112
text_size = 13
icon_locations = {"MyNotch.app": (150, 145), "Applications": (410, 145)}
