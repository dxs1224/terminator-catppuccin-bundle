"""Terminator plugin to enable dark GTK window chrome (titlebar, menus, dialogs)
exclusively for Terminator without affecting the rest of the desktop."""

from gi.repository import Gtk
import terminatorlib.plugin as plugin
from terminatorlib.window import Window

AVAILABLE = ['CatppuccinDarkUI']


def _attach_headerbar(window):
    """Attach a GTK HeaderBar so the window titlebar can be themed via CSS."""
    if window.get_realized() or not window.get_decorated():
        return
    if window.get_titlebar() is not None:
        return
    hb = Gtk.HeaderBar()
    hb.set_show_close_button(True)
    hb.set_decoration_layout(':minimize,maximize,close')
    title = window.get_title()
    if title:
        hb.set_title(title)
    window.set_titlebar(hb)
    hb.show()


class CatppuccinDarkUI(plugin.Plugin):
    capabilities = []

    def __init__(self):
        plugin.Plugin.__init__(self)
        settings = Gtk.Settings.get_default()
        if settings is not None:
            settings.set_property('gtk-application-prefer-dark-theme', True)

        self._orig_window_init = None
        if not getattr(Window, '_ctp_patched_init', False):
            orig = Window.__init__
            self._orig_window_init = orig
            Window._ctp_patched_init = True

            def _init_with_headerbar(win_self, *args, **kwargs):
                orig(win_self, *args, **kwargs)
                _attach_headerbar(win_self)

            Window.__init__ = _init_with_headerbar

    def unload(self):
        settings = Gtk.Settings.get_default()
        if settings is not None:
            settings.set_property('gtk-application-prefer-dark-theme', False)
        if self._orig_window_init is not None:
            Window.__init__ = self._orig_window_init
            Window._ctp_patched_init = False
            self._orig_window_init = None
