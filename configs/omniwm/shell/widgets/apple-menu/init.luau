-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

local button = require("../lib/menu-button")

function render(ctx: Context)
    if not ctx.select("bar", "style", "hidesMenuBar") then
        return ui.box{ w = 0, h = 0 }
    end
    local menu = button.render(ctx, { symbol = "applelogo", action = "menu apple", help = "Apple Menu" })
    -- Optically center the glyph within the native-sized click target.
    menu[1].dy = -1
    return menu
end
