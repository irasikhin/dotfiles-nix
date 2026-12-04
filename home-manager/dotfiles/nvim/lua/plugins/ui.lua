-- IntelliJ-style single window: no tab bar. Buffers stay in the background,
-- they are just not drawn as tabs; switch with <leader>, (picker), <C-^> (last
-- file) or <S-h>/<S-l>.
return {
  {
    "akinsho/bufferline.nvim",
    -- bufferline resets `showtabline` on every render unless this is off, which
    -- would fight `vim.opt.showtabline = 0` from config/options.lua.
    opts = { options = { auto_toggle_bufferline = false } },
  },
}
