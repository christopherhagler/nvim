return {
  -- Render markdown in the buffer itself: headings, tables, code blocks,
  -- checkboxes, callouts and links drawn with extmarks over the source. The
  -- line under the cursor (and in insert mode, the whole buffer) shows the raw
  -- text, so the same buffer is both the editor and the preview — and it works
  -- over SSH and on the air-gapped boxes, where a browser preview cannot.
  -- Toggle per buffer with <leader>lm (after/ftplugin/markdown.lua).
  {
    "MeanderingProgrammer/render-markdown.nvim",
    ft = { "markdown" },
    dependencies = { "nvim-treesitter/nvim-treesitter", "nvim-tree/nvim-web-devicons" },
    opts = {
      file_types = { "markdown" },
      -- No latex parser or converter is bundled; leaving it on only adds a
      -- :checkhealth warning.
      latex = { enabled = false },
      code = {
        -- Keep the language name and a full-width background, but no
        -- padding column that shifts code sideways when the cursor enters.
        sign = false,
        width = "block",
        min_width = 60,
        right_pad = 1,
      },
      heading = { sign = false },
    },
  },
}
