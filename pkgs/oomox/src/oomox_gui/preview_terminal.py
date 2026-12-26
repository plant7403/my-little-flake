from typing import TYPE_CHECKING

from gi.repository import Gtk

from .color import convert_theme_color_to_gdk
from .i18n import translate
from .terminal import generate_xrdb_theme_from_oomox

if TYPE_CHECKING:
    from typing import Final

    from .theme_file import ThemeT


WIDGET_SPACING: "Final" = 10


class TerminalThemePreview(Gtk.Box):
    LEFT_MARGIN: "Final" = 18
    COLOR_ROWS: "Final" = (
        (translate("black"), 0, 8),
        (translate("red"), 1, 9),
        (translate("green"), 2, 10),
        (translate("yellow"), 3, 11),
        (translate("blue"), 4, 12),
        (translate("purple"), 5, 13),
        (translate("cyan"), 6, 14),
        (translate("white"), 7, 15),
    )

    terminal_widgets: dict[str, Gtk.Label]

    def __init__(self) -> None:
        super().__init__()
        self.set_margin_start(WIDGET_SPACING)
        self.set_margin_end(WIDGET_SPACING)

        self.background = Gtk.Grid(row_spacing=6, column_spacing=6)
        self.background.set_halign(Gtk.Align.CENTER)
        self.background.set_margin_top(WIDGET_SPACING // 2)
        self.background.set_margin_bottom(WIDGET_SPACING)
        self.background.set_margin_end(WIDGET_SPACING * 2)

        self.terminal_widgets = {}
        self._color_providers: dict[tuple[int, str], Gtk.CssProvider] = {}
        twi = self.terminal_widgets

        twi["normal"] = Gtk.Label()
        twi["normal"].set_markup(f"<tt>{translate('terminal colors:')}</tt>")
        self.background.attach(twi["normal"], 1, 1, 2, 1)
        previous_row = twi["normal"]
        previous_row.set_margin_start(self.LEFT_MARGIN)
        for color_row in self.COLOR_ROWS:
            color_name, normal_id, highlight_id = color_row
            key1 = f"color{normal_id}"
            key2 = f"color{highlight_id}"
            twi[key1] = Gtk.Label()
            twi[key2] = Gtk.Label()
            twi[key1].set_markup(f"<tt>{color_name}</tt>")
            twi[key2].set_markup(f"<tt>{color_name}</tt>")
            self.background.attach_next_to(
                twi[key1],
                previous_row,
                Gtk.PositionType.BOTTOM,
                1,
                1,
            )
            self.background.attach_next_to(
                twi[key2],
                twi[key1],
                Gtk.PositionType.RIGHT,
                1,
                1,
            )
            previous_row = twi[key1]
            previous_row.set_margin_start(self.LEFT_MARGIN)
        self.set_center_widget(self.background)

    def _apply_color(self, widget: Gtk.Widget, prop: str, color: object) -> None:
        key = (id(widget), prop)
        provider = self._color_providers.get(key)
        if provider is None:
            provider = Gtk.CssProvider()
            self._color_providers[key] = provider
        provider.load_from_data(f"* {{ {prop}: {color.to_string()}; }}".encode("ascii"))  # type: ignore[attr-defined]
        Gtk.StyleContext.add_provider(
            widget.get_style_context(),
            provider,
            Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION,
        )

    def update_preview(self, colorscheme: "ThemeT") -> None:
        term_colorscheme = generate_xrdb_theme_from_oomox(colorscheme)
        converted = {key: convert_theme_color_to_gdk(theme_value) for key, theme_value in term_colorscheme.items()}
        term_bg = converted["background"]
        self._apply_color(self.terminal_widgets["normal"], "color", converted["foreground"])
        self._apply_color(self, "background-color", term_bg)
        for color_row in self.COLOR_ROWS:
            _color_name, normal_id, highlight_id = color_row
            key1 = f"color{normal_id}"
            key2 = f"color{highlight_id}"
            self._apply_color(self.terminal_widgets[key1], "color", converted[key1])
            self._apply_color(self.terminal_widgets[key2], "color", term_bg)
            self._apply_color(self.terminal_widgets[key2], "background-color", converted[key2])
