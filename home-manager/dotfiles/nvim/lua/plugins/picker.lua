-- snacks.nvim's file explorer (<leader>e) is a picker using the "sidebar"
-- preset, which is a fixed 40 columns wide. Deep trees — java packages sit
-- 8-10 levels down — spend two columns per level on the tree prefix, so the
-- file name ends up squeezed or cut. Give the sidebar a share of the window
-- instead, with a floor so it stays readable on a narrow terminal.
return {
  {
    "folke/snacks.nvim",
    opts = {
      picker = {
        sources = {
          explorer = {
            layout = {
              preset = "sidebar",
              layout = { width = 0.3, min_width = 50 },
            },
          },
        },
      },
    },
  },
}
