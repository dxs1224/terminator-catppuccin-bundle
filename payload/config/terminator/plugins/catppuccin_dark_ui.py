"""Terminator plugin to enable dark GTK window chrome (titlebar, menus, dialogs)
exclusively for Terminator without affecting the rest of the desktop."""

from gi.repository import Gtk
import terminatorlib.plugin as plugin

AVAILABLE = ['CatppuccinDarkUI']


class CatppuccinDarkUI(plugin.Plugin):
    capabilities = []

    def __init__(self):
        plugin.Plugin.__init__(self)
        settings = Gtk.Settings.get_default()
        if settings is not None:
            settings.set_property('gtk-application-prefer-dark-theme', True)

    def unload(self):
        settings = Gtk.Settings.get_default()
        if settings is not None:
            settings.set_property('gtk-application-prefer-dark-theme', False)
