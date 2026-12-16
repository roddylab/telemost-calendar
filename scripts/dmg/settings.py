# Оформление окна DMG для dmgbuild (https://dmgbuild.readthedocs.io).
# dmgbuild записывает .DS_Store сам и не управляет Finder через AppleScript,
# поэтому работает и на раннерах GitHub, и на macOS 27, где create-dmg падает.
# Запускает scripts/build-dmg.sh: dmgbuild -s scripts/dmg/settings.py -D app=<путь к .app> ...
import os.path

# dmgbuild передаёт -D key=value в словарь defines; __file__ здесь не определён.
here = defines.get("assets", "scripts/dmg")  # noqa: F821
application = defines["app"]  # noqa: F821
app_name = os.path.basename(application)

format = "UDZO"
filesystem = "HFS+"
files = [application]
symlinks = {"Applications": "/Applications"}
icon = os.path.join(here, "VolumeIcon.icns")
background = os.path.join(here, "background.tiff")

window_rect = ((200, 120), (660, 400))
default_view = "icon-view"
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
icon_size = 128
text_size = 13
icon_locations = {
    app_name: (170, 200),
    "Applications": (490, 200),
}
# hide_extensions не нужен: Finder и так показывает имя приложения без .app. А флаг, который он
# ставит на папку .app, строгая проверка подписи (codesign --strict) считает мусором в бандле.
