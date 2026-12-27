---@type LazySpec
return {
  {
    "nvim-neo-tree/neo-tree.nvim",
    opts = {
      filesystem = { hijack_netrw_behavior = "disabled" },
    },
  },
  {
    "ray-x/lsp_signature.nvim",
    event = "BufRead",
    config = function() require("lsp_signature").setup() end,
  },
  {
    "folke/snacks.nvim",
    priority = 1000,
    lazy = false,
    opts = {
      dashboard = {
        enabled = true,
        preset = {
          header = table.concat({
            "  ██████╗  ██████╗ ██████╗ ████████╗ █████╗ ██████╗ ██╗     ███████╗",
            "  ██╔══██╗██╔═══██╗██╔══██╗╚══██╔══╝██╔══██╗██╔══██╗██║     ██╔════╝",
            "  ██████╔╝██║   ██║██████╔╝   ██║   ███████║██████╔╝██║     █████╗  ",
            "  ██╔═══╝ ██║   ██║██╔══██╗   ██║   ██╔══██║██╔══██╗██║     ██╔══╝  ",
            "  ██║     ╚██████╔╝██║  ██║   ██║   ██║  ██║██║  ██║███████╗███████╗",
            "  ╚═╝      ╚═════╝ ╚═╝  ╚═╝   ╚═╝   ╚═╝  ╚═╝╚═╝  ╚═╝╚══════╝╚══════╝",
          }, "\n"),
          keys = {
            { icon = " ", key = "f", desc = "Find File", action = ":lua Snacks.dashboard.pick('files')" },
            { icon = " ", key = "n", desc = "New File", action = ":ene | startinsert" },
            { icon = "⟳ ", key = "o", desc = "Recent Files", action = ":lua Snacks.dashboard.pick('recent')" },
            { icon = " ", key = "g", desc = "Find Text", action = ":lua Snacks.dashboard.pick('live_grep')" },
            { icon = " ", key = "c", desc = "Config", action = ":lua Snacks.dashboard.pick('files', {cwd = vim.fn.stdpath('config')})" },
            { icon = " ", key = "q", desc = "Quit", action = ":qa" },
          },
        },
      },
    },
  },
  { "max397574/better-escape.nvim", enabled = false },
  {
    "L3MON4D3/LuaSnip",
    config = function(plugin, opts)
      local luasnip = require "luasnip"
      luasnip.filetype_extend("javascript", { "javascriptreact" })
      require "astronvim.plugins.configs.luasnip"(plugin, opts)
    end,
  },
  {
    "windwp/nvim-autopairs",
    config = function(plugin, opts)
      require "astronvim.plugins.configs.nvim-autopairs"(plugin, opts)
    end,
  },
  {
    "Sou1lah/Sticky-Notes-for-Nvim-",
    cmd = { "StickyNote", "StickyNotePicker", "StickyNoteDelete" },
    event = "VeryLazy",
    config = function() require("sticky-notes").setup { keymaps = true } end,
    keys = {
      { "<leader>mn", "<cmd>StickyNote<cr>", desc = "Open Sticky Note" },
      { "<leader>ms", "<cmd>StickyNotePicker<cr>", desc = "Browse Sticky Notes" },
      { "<leader>md", "<cmd>StickyNoteDelete<cr>", desc = "Delete Sticky Note" },
    },
  },
  { "nvzone/typr", cmd = "TyprStats", dependencies = "nvzone/volt", opts = {}, lazy = false },
  { "tpope/vim-dadbod", lazy = true },
  {
    "kristijanhusak/vim-dadbod-ui",
    dependencies = { "tpope/vim-dadbod" },
    cmd = { "DBUI", "DBUIToggle", "DBUIAddConnection" },
    init = function() vim.g.db_ui_use_nerd_fonts = 1 end,
  },
  {
    "kristijanhusak/vim-dadbod-completion",
    ft = { "sql", "mysql" },
    dependencies = { "tpope/vim-dadbod" },
  },
  { "kais-radwan/ascii-mermaid", ft = "markdown", opts = {} },
  { "nvzone/timerly", dependencies = "nvzone/volt", cmd = "TimerlyToggle", opts = {} },
}
