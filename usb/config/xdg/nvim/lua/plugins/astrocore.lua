-- AstroCore provides a central place to modify mappings, vim options, autocommands, and more!
-- Configuration documentation can be found with `:h astrocore`
-- NOTE: We highly recommend setting up the Lua Language Server (`:LspInstall lua_ls`)
--       as this provides autocomplete and documentation while editing

local function move_selection(direction)
  return function()
    local anchor_line = vim.fn.line "v"
    local cursor_line = vim.api.nvim_win_get_cursor(0)[1]
    local first_line = math.min(anchor_line, cursor_line)
    local last_line = math.max(anchor_line, cursor_line)
    local line_count = vim.api.nvim_buf_line_count(0)

    if direction < 0 and first_line <= 1 or direction > 0 and last_line >= line_count then return end

    local destination = direction < 0 and first_line - 2 or last_line + 1
    vim.cmd(("%d,%dmove %d"):format(first_line, last_line, destination))
    vim.cmd.normal { args = { "gv" }, bang = true }
  end
end

---@type LazySpec
return {
  "AstroNvim/astrocore",
  ---@type AstroCoreOpts
  opts = {
    -- Configure core features of AstroNvim
    features = {
      large_buf = { size = 1024 * 256, lines = 10000 }, -- set global limits for large files for disabling features like treesitter
      autopairs = true, -- enable autopairs at start
      cmp = true, -- enable completion at start
      diagnostics = { virtual_text = true, virtual_lines = false }, -- diagnostic settings on startup
      highlighturl = true, -- highlight URLs at start
      notifications = true, -- enable notifications at start
    },
    -- Diagnostics configuration (for vim.diagnostics.config({...})) when diagnostics are on
    diagnostics = {
      virtual_text = true,
      underline = true,
    },
    autocmds = {
      neotree_start = false,
    },
    -- passed to `vim.filetype.add`
    filetypes = {
      -- see `:h vim.filetype.add` for usage
      extension = {
        foo = "fooscript",
      },
      filename = {
        [".foorc"] = "fooscript",
      },
      pattern = {
        [".*/etc/foo/.*"] = "fooscript",
      },
    },
    -- vim options can be configured here
    options = {
      opt = { -- vim.opt.<key>
        relativenumber = true, -- sets vim.opt.relativenumber
        number = true, -- sets vim.opt.number
        spell = false, -- sets vim.opt.spell
        signcolumn = "yes", -- sets vim.opt.signcolumn to yes
        wrap = false, -- sets vim.opt.wrap
      },
      g = { -- vim.g.<key>
        -- configure global vim variables (vim.g)
        -- NOTE: `mapleader` and `maplocalleader` must be set in the AstroNvim opts or before `lazy.setup`
        -- This can be found in the `lua/lazy_setup.lua` file
      },
    },
    -- Mappings can be configured through AstroCore as well.
    -- NOTE: keycodes follow the casing in the vimdocs. For example, `<Leader>` must be capitalized
    mappings = {
      -- first key is the mode
      n = {
        -- second key is the lefthand side of the map
        ["<C-z>"] = { "u", desc = "Undo" },
        ["<C-y>"] = { "<C-r>", desc = "Redo" },

        -- navigate buffer tabs
        ["]b"] = { function() require("astrocore.buffer").nav(vim.v.count1) end, desc = "Next buffer" },
        ["[b"] = { function() require("astrocore.buffer").nav(-vim.v.count1) end, desc = "Previous buffer" },

        -- mappings seen under group name "Buffer"
        ["<Leader>bd"] = {
          function()
            require("astroui.status.heirline").buffer_picker(
              function(bufnr) require("astrocore.buffer").close(bufnr) end
            )
          end,
          desc = "Close buffer from tabline",
        },

        -- tables with just a `desc` key will be registered with which-key if it's installed
        -- this is useful for naming menus
        -- ["<Leader>b"] = { desc = "Buffers" },

        -- setting a mapping to false will disable it
        -- ["<C-S>"] = false,
      },
      v = {
        ["<A-Up>"] = { move_selection(-1), desc = "Move selection up" },
        ["<A-Down>"] = { move_selection(1), desc = "Move selection down" },
        ["<C-S-Up>"] = { move_selection(-1), desc = "Move selection up" },
        ["<C-S-Down>"] = { move_selection(1), desc = "Move selection down" },
        ["<C-A-Up>"] = { move_selection(-1), desc = "Move selection up" },
        ["<C-A-Down>"] = { move_selection(1), desc = "Move selection down" },
        J = { move_selection(1), desc = "Move selection down" },
        K = { move_selection(-1), desc = "Move selection up" },
        ["<Tab>"] = { ">gv", desc = "Indent selection" },
        ["<S-Tab>"] = { "<gv", desc = "Unindent selection" },
        ["<C-z>"] = { "u", desc = "Undo" },
        ["<C-y>"] = { "<C-r>", desc = "Redo" },
      },
      i = {
        ["<C-z>"] = { "<C-o>u", desc = "Undo" },
        ["<C-y>"] = { "<C-o><C-r>", desc = "Redo" },
      },
    },
  },
}
