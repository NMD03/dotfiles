-- Shared look of the desktop widgets ("Claude dark"), loaded by system.conf
-- and claude.conf. Each widget adds its own alignment and text.
return {
    out_to_wayland = true,
    out_to_x = false,
    gap_x = 24,
    gap_y = 24,
    minimum_width = 340,
    update_interval = 5,
    double_buffer = true,
    use_xft = true,
    font = 'UbuntuMono Nerd Font Mono:size=12',
    draw_shades = false,
    draw_outline = false,
    draw_borders = true,
    border_inner_margin = 12,
    border_width = 1,
    draw_graph_borders = false,
    default_color = 'F5F4EF',
    color1 = 'D97757',   -- Claude orange: accents, needs you
    color2 = 'F5F4EF',   -- text
    color3 = 'B1ADA1',   -- muted
    -- Wayland (conky 1.24): own_window = false gives a layer surface on the
    -- bottom layer: above the wallpaper, below windows, anchored at
    -- `alignment`, no reserved space. (own_window = true + 'normal' is an
    -- ordinary window, 'desktop' sits under the wallpaper, hints are ignored.)
    own_window = false,
    -- conky 8-digit colours are #AARRGGBB (opacity FIRST): E6 = 90 % opaque #262624
    own_window_colour = '#E6262624',
}
