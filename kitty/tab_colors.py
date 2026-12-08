# kitty watcher: give every new tab its own color and paint the window
# borders of the focused tab with the same color.
# Loaded from kitty.conf via `watcher tab_colors.py`.

PALETTE = (
    0x5e81ac,  # blue
    0xa3be8c,  # green
    0xd08770,  # orange
    0xb48ead,  # purple
    0x88c0d0,  # cyan
    0xebcb8b,  # yellow
    0xbf616a,  # red
    0x8fbcbb,  # teal
    0xd8a0c8,  # pink
    0x81a1c1,  # steel
)
INACTIVE_MIX = 0.45  # how much of the tab color an inactive tab/border keeps
BG = 0x000000  # what inactive colors fade towards (kitty default background)

_last_border = None


def _blend(c, base, a):
    out = 0
    for shift in (16, 8, 0):
        x = (c >> shift) & 0xff
        y = (base >> shift) & 0xff
        out |= int(x * a + y * (1 - a)) << shift
    return out


def _fg_for(c):
    r, g, b = (c >> 16) & 0xff, (c >> 8) & 0xff, c & 0xff
    return 0x000000 if 0.299 * r + 0.587 * g + 0.114 * b > 140 else 0xffffff


def _color_tab(tab):
    if getattr(tab, '_tab_colors_set', False):
        return
    c = PALETTE[(tab.id - 1) % len(PALETTE)]
    dim = _blend(c, BG, INACTIVE_MIX)
    tab.active_bg, tab.active_fg = c, _fg_for(c)
    tab.inactive_bg, tab.inactive_fg = dim, _fg_for(dim)
    tab._tab_colors_set = True
    tab.mark_tab_bar_dirty()


def on_focus_change(boss, window, data):
    global _last_border
    if not data.get('focused'):
        return
    tab = boss.tab_for_window(window)
    if tab is None:
        return
    # also color tabs that were created without ever being focused
    # (e.g. from a session file)
    for t in boss.all_tabs:
        _color_tab(t)
    border = (tab.active_bg, tab.inactive_bg)
    if border != _last_border:
        _last_border = border
        boss.patch_colors({
            'active_border_color': tab.active_bg,
            'inactive_border_color': tab.inactive_bg,
        })
