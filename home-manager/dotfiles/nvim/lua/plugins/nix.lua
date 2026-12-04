-- NixOS: LSP servers, formatters and linters are installed by Nix
-- (home-manager/modules/packages.nix), so Mason's runtime downloads are off and
-- every server is looked up on $PATH instead.
return {
  { "mason.nvim", enabled = false },
  { "mason-org/mason.nvim", enabled = false },
  { "mason-lspconfig.nvim", enabled = false },
  { "mason-org/mason-lspconfig.nvim", enabled = false },
  { "mason-nvim-dap.nvim", enabled = false },

  -- Java: google-java-format on save; jdtls' own formatter stays off.
  {
    "stevearc/conform.nvim",
    opts = {
      formatters_by_ft = { java = { "google-java-format" } },
    },
  },
  {
    "mfussenegger/nvim-jdtls",
    optional = true,
    opts = function(_, opts)
      opts.settings = vim.tbl_deep_extend("force", opts.settings or {}, {
        java = { format = { enabled = false } },
      })

      -- The main-class scan runs on every java buffer attach and searches the
      -- whole workspace, which is very slow on a multi-module project.
      opts.dap_main = false

      -- Lombok has to be a javaagent on the jdtls JVM. LazyVim's java extra only
      -- wires it up when Mason is enabled, so add it here from Nix. The heap cap
      -- beats the 1/4-of-RAM default when a big workspace gets indexed.
      local paths = require("config.nix-paths")
      local jvm_args = {
        "--jvm-arg=-javaagent:" .. paths.lombok_jar,
        "--jvm-arg=-Xmx3G",
      }
      for i, arg in ipairs(jvm_args) do
        if not vim.tbl_contains(opts.cmd, arg) then
          -- after the jdtls executable, before LazyVim's -configuration/-data
          table.insert(opts.cmd, i + 1, arg)
        end
      end
      return opts
    end,
  },
}
