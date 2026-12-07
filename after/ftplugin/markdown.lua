require("config.indent").apply()

-- Prose, not code: soft-wrap long lines at word boundaries and keep wrapped
-- list items indented.
vim.opt_local.wrap = true
vim.opt_local.linebreak = true
vim.opt_local.breakindent = true
-- Spell-check prose only: the markdown treesitter queries mark code spans and
-- fenced blocks @nospell, so identifiers inside them are not flagged.
-- ]s / [s jump between misspellings, z= suggests, zg adds a word.
vim.opt_local.spell = true
vim.opt_local.spelllang = "en_us"

-- Move by screen line through wrapped paragraphs. With a count (5j) it stays a
-- real-line motion, so relative line numbers still mean what they say.
for _, key in ipairs({ "j", "k" }) do
  vim.keymap.set({ "n", "x" }, key, function()
    return vim.v.count == 0 and "g" .. key or key
  end, { buffer = true, expr = true, desc = "Move by screen line" })
end

vim.keymap.set("n", "<leader>lm", function()
  require("render-markdown").buf_toggle()
end, { buffer = true, desc = "Toggle markdown rendering" })
