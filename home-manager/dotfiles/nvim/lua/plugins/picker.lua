-- snacks.nvim's file explorer (<leader>e) is a picker in the "sidebar" preset,
-- which is a fixed 40 columns. Deep trees — java packages sit 8-10 levels down
-- — spend two columns per level on the tree prefix, so file names end up
-- squeezed or cut. Widen it to 30% of the window, never below the preset's own
-- 40 so a narrow split does not get worse.
--
-- The width has to go on `layout.layout` (the box spec) rather than on the
-- layout config itself, and through `config` rather than a plain `width`: a
-- `min_width` on a box is only honoured for real windows, not for the sidebar.
return {
  {
    "folke/snacks.nvim",
    opts = {
      picker = {
        sources = {
          explorer = {
            layout = {
              preset = "sidebar",
              config = function(layout)
                layout.layout = layout.layout or {}
                layout.layout.width = math.max(40, math.floor(vim.o.columns * 0.3))
                return layout
              end,
            },
          },
        },
      },
    },
  },
}
