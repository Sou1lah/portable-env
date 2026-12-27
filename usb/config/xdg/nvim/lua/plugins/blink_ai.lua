return {
  {
    "saghen/blink.cmp",
    optional = true,
    dependencies = {
      "fang2hou/blink-copilot",
    },
    opts = function(_, opts)
      if not opts.keymap then opts.keymap = {} end

      opts.keymap["<Tab>"] = { "select_and_accept", "snippet_forward", "fallback" }

      opts.keymap["<S-Tab>"] = { "snippet_backward", "fallback" }

      opts.sources = opts.sources or {}
      opts.sources.default = { "lsp", "path", "snippets", "buffer", "copilot" }
      opts.sources.providers = opts.sources.providers or {}
      opts.sources.providers.copilot = {
        name = "Copilot",
        module = "blink-copilot",
        score_offset = 100,
        async = true,
      }
    end,
  },
}
