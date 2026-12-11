return {
  -- Mason: installs and manages LSP servers
  {
    "mason-org/mason.nvim",
    cmd = "Mason",
    build = ":MasonUpdate",
    opts = {
      ui = {
        border = "rounded",
        icons = { package_installed = "✓", package_pending = "➜", package_uninstalled = "✗" },
      },
    },
  },

  -- Completion engine (Rust fuzzy matcher; built-in snippets, cmdline, auto-brackets)
  {
    "saghen/blink.cmp",
    event = { "InsertEnter", "CmdlineEnter" },
    version = "1.*",
    dependencies = { "rafamadriz/friendly-snippets" },
    opts = {
      keymap = {
        -- 'enter' preset: <CR> accept, <C-space> show/toggle docs, <C-e> hide,
        -- <C-b>/<C-f> scroll docs
        preset = "enter",
        ["<Tab>"]   = { "select_next", "snippet_forward", "fallback" },
        ["<S-Tab>"] = { "select_prev", "snippet_backward", "fallback" },
        -- Dismiss the menu with <Esc> instead of the preset's <C-e>. "hide"
        -- only fires while the menu is open and swallows the key; with the
        -- menu closed it falls through, so <Esc> still leaves insert mode
        -- normally. To bail out of both at once, `jk` is mapped noremap to a
        -- literal <Esc> (lua/config/keymaps.lua), so it bypasses this mapping
        -- and leaves insert mode in one press even with the menu up.
        ["<Esc>"] = { "hide", "fallback" },
      },
      completion = {
        -- Don't preselect: <CR> only accepts after an explicit <Tab> selection
        list = { selection = { preselect = false, auto_insert = true } },
        menu = { border = "rounded" },
        documentation = { auto_show = true, window = { border = "rounded" } },
        -- Auto-insert () after accepting a function/method completion
        accept = { auto_brackets = { enabled = true } },
      },
      signature = { enabled = true, window = { border = "rounded" } },
      sources = {
        default = { "lazydev", "lsp", "path", "snippets", "buffer" },
        providers = {
          lazydev = {
            name = "LazyDev",
            module = "lazydev.integrations.blink",
            score_offset = 100,
          },
        },
      },
      fuzzy = { implementation = "prefer_rust_with_warning" },
    },
  },

  -- LSP: installation + native Neovim 0.11+ configuration.
  -- nvim-lspconfig is data-only here: it ships the lsp/<server>.lua base configs
  -- (cmd, filetypes, root markers) that vim.lsp.config/vim.lsp.enable build on.
  {
    "mason-org/mason-lspconfig.nvim",
    event = { "BufReadPre", "BufNewFile" },
    dependencies = {
      "mason-org/mason.nvim",
      "neovim/nvim-lspconfig",
      "saghen/blink.cmp",
      { "b0o/schemastore.nvim", lazy = true },
      { "folke/lazydev.nvim", ft = "lua", opts = {} },
    },
    config = function()
      -- Neovim ships gr-prefixed LSP defaults, and we rebind every one of them
      -- below (gr, <leader>rn, <leader>a, gI, gy). Leaving any in place makes
      -- every `gr` press wait out 'timeoutlen' to see whether a second key
      -- follows — half a second of dead air on the most-used LSP mapping there
      -- is.
      --
      -- grx is the trap: 0.11 shipped grr/grn/gra/gri/grt, and 0.12 added grx
      -- (vim.lsp.codelens.run) with the codeLens rewrite. Upgrading silently
      -- reintroduced the stall this loop exists to prevent. `gra` is also
      -- mapped in Visual mode, where <leader>a now covers the same ground.
      for _, lhs in ipairs({ "grr", "grn", "gra", "gri", "grt", "grx" }) do
        pcall(vim.keymap.del, "n", lhs)
      end
      pcall(vim.keymap.del, "x", "gra")

      -- Diagnostic appearance
      vim.diagnostic.config({
        virtual_text    = { prefix = "●" },
        signs           = {
          text = {
            [vim.diagnostic.severity.ERROR] = " ",
            [vim.diagnostic.severity.WARN]  = " ",
            [vim.diagnostic.severity.HINT]  = " ",
            [vim.diagnostic.severity.INFO]  = " ",
          },
        },
        update_in_insert = false,
        underline       = true,
        severity_sort   = true,
        float           = { border = "rounded", source = true },
      })

      -- Buffer-local LSP setup.
      --
      -- This is an LspAttach autocmd rather than an on_attach passed to
      -- vim.lsp.config("*") for a reason: nvim-lspconfig ships its own
      -- lsp/<server>.lua files, and several of them (clangd, pyright, ts_ls)
      -- define an on_attach of their own. Per-server config wins the merge, so
      -- a global on_attach is silently dropped for exactly those servers —
      -- which left C/C++, Python and TS/JS with none of the mappings below.
      -- LspAttach cannot be overridden by a server config.
      vim.api.nvim_create_autocmd("LspAttach", {
        group = vim.api.nvim_create_augroup("lsp_attach", { clear = true }),
        callback = function(ev)
          local client = assert(vim.lsp.get_client_by_id(ev.data.client_id))
          local bufnr = ev.buf
          local map = function(keys, func, desc, mode)
            vim.keymap.set(mode or "n", keys, func, { buffer = bufnr, desc = "LSP: " .. desc })
          end

          -- ruff and pyright both attach to Python buffers. ruff owns linting
          -- and quick fixes; silence its hover so K always comes from pyright.
          if client.name == "ruff" then
            client.server_capabilities.hoverProvider = false
          end

          -- Navigation
          map("gd", vim.lsp.buf.definition,    "Go to definition")
          map("gD", vim.lsp.buf.declaration,   "Go to declaration")
          map("gy", vim.lsp.buf.type_definition, "Go to type definition")
          -- gI, not gi: gi is Vim's "insert where you last stopped"
          map("gI", vim.lsp.buf.implementation, "Go to implementation")
          map("gr", function() require("telescope.builtin").lsp_references() end, "Find references")
          map("K",  vim.lsp.buf.hover,         "Hover documentation")

          -- Actions
          map("<leader>rn", vim.lsp.buf.rename, "Rename symbol")
          -- Visual mode as well as normal: a code action over a *range* is how
          -- clangd offers "extract function" and "extract variable", which are
          -- the two refactorings that only make sense on a selection. Without
          -- the visual binding they were unreachable except through the stock
          -- `gra` that the block above deletes.
          map("<leader>a", vim.lsp.buf.code_action, "Code actions", { "n", "x" })
          map("<leader>re", function()
            vim.lsp.buf.code_action({ context = { only = { "refactor" } } })
          end, "Refactor", { "n", "x" })
          -- Guarded like the type-hierarchy pair below: clangd has no CodeLens,
          -- so leaving this bound on a C++ buffer only offers a key that
          -- answers "not supported by any server".
          if client:supports_method("textDocument/codeLens") then
            map("<leader>lc", vim.lsp.codelens.run, "CodeLens action")
          end

          -- Call hierarchy: "who calls this?" / "what does this call?".
          -- gr answers it textually; these answer it structurally, which is
          -- the difference that matters in a C codebase where a name like
          -- `init` has 200 references and four of them are calls.
          map("<leader>lI", function() require("telescope.builtin").lsp_incoming_calls() end, "Incoming calls")
          map("<leader>lO", function() require("telescope.builtin").lsp_outgoing_calls() end, "Outgoing calls")

          -- Type hierarchy: the class-tree half of the same question. "What
          -- derives from this interface" is answered by neither gr (textual)
          -- nor the call hierarchy, and in C++ it is usually the one you want.
          if client:supports_method("textDocument/typeHierarchy") then
            map("<leader>lb", function() vim.lsp.buf.typehierarchy("supertypes") end, "Base types")
            map("<leader>lB", function() vim.lsp.buf.typehierarchy("subtypes") end, "Derived types")
          end
          -- <leader>lf (format) is global — see lua/config/keymaps.lua. conform
          -- formats plenty of filetypes that have no LSP server attached.

          -- Diagnostic keys are global (lua/config/keymaps.lua): linters report
          -- them in buffers with no language server.

          -- Inlay hints and CodeLens are the only two features here that talk to
          -- the server without being asked, so they are the two that can fail in
          -- the user's face. Both are gated on the buffer having a real file://
          -- URI: a :Gdiffsplit buffer is still filetype cpp, so clangd attaches
          -- to it, but the first inlayHint request against fugitive:// comes
          -- back "-32602: clangd only supports 'file' URI scheme for workspace
          -- files" — an error you did nothing to provoke and can do nothing
          -- about. Hover and go-to-definition stay mapped there; those only
          -- complain when you actually press them.
          local is_file = vim.uri_from_bufnr(bufnr):sub(1, 7) == "file://"

          -- Inlay hints (inline parameter names / inferred types), on by default
          if client:supports_method("textDocument/inlayHint") then
            if is_file then vim.lsp.inlay_hint.enable(true, { bufnr = bufnr }) end
            map("<leader>li", function()
              vim.lsp.inlay_hint.enable(
                not vim.lsp.inlay_hint.is_enabled({ bufnr = bufnr }),
                { bufnr = bufnr }
              )
            end, "Toggle inlay hints")
          end

          -- C/C++: jump between source and header (clangd extension)
          if client.name == "clangd" then
            map("<leader>lh", function()
              client:request("textDocument/switchSourceHeader",
                { uri = vim.uri_from_bufnr(bufnr) },
                function(err, result)
                  if err or not result then
                    vim.notify("No matching source/header file", vim.log.levels.WARN)
                    return
                  end
                  vim.cmd.edit(vim.uri_to_fname(result))
                end, bufnr)
            end, "Switch source/header")
          end

          -- CodeLens: managed capability on 0.12+ (refreshes itself on changes)
          if is_file and client:supports_method("textDocument/codeLens") then
            vim.lsp.codelens.enable(true, { bufnr = bufnr })
          end
        end,
      })

      -- Global defaults applied to every LSP server. Only 'capabilities' is
      -- safe to set here: it is a table, so it deep-merges with each server's
      -- own config instead of being replaced wholesale the way a function is.
      vim.lsp.config("*", {
        capabilities = require("blink.cmp").get_lsp_capabilities(),
      })

      -- Per-server overrides
      --
      -- Cross-compilation: clangd learns a toolchain's system header paths by
      -- *running* the compiler named in compile_commands.json, but only for
      -- drivers matched by --query-driver, which is empty by default. Point an
      -- ARM or vendor GCC build at clangd without it and every #include <...>
      -- reports "file not found" while the same tree compiles cleanly — the
      -- single most confusing clangd failure in embedded work. Set it per
      -- project from a .nvim.lua (sourced before the first buffer is read, so
      -- it is in place by the time this runs):
      --
      --   vim.g.clangd_query_driver = "/opt/toolchains/**/arm-none-eabi-*"
      --
      -- It is a comma-separated glob list, and it executes what it matches, so
      -- keep it as narrow as the toolchain actually needs.
      local clangd_cmd = {
        "clangd",
        "--background-index",
        -- Indexing every translation unit on all cores makes a large project
        -- unresponsive while it runs. Half the cores keeps the editor usable.
        "-j=" .. math.max(1, math.floor((vim.uv.available_parallelism() or 4) / 2)),
        "--background-index-priority=low",
        "--clang-tidy",
        "--header-insertion=iwyu",
        "--completion-style=detailed",
        "--function-arg-placeholders=true",
        -- clangd's default (info) writes a stderr line for every request, and
        -- Neovim records server stderr in lsp.log — gigabytes over a few months
        "--log=error",
        -- Complete symbols that aren't visible yet and add the #include for
        -- them — the main reason to prefer clangd over ctags in a big tree.
        "--all-scopes-completion",
        -- Preambles in RAM rather than /tmp: measurably faster completion,
        -- and avoids filling a small /tmp on the RHEL boxes.
        "--pch-storage=memory",
      }

      -- The default covers the native gcc drivers of both halves of the fleet.
      -- It matters on RHEL/Rocky even without cross-compiling: clangd's own
      -- GCC detection scans /opt/rh and picks the *newest* gcc-toolset's
      -- libstdc++, so a project built with the system gcc 8/11 (or an older
      -- toolset) is analysed against headers it never compiles with — C++20
      -- library features that "exist" in the editor and fail in the build, or
      -- the reverse. Querying the actual driver makes clangd see what the
      -- build sees. Only drivers named in compile_commands.json ever run.
      local default_query_driver = table.concat({
        "/usr/bin/gcc*", "/usr/bin/g++*", "/usr/bin/cc", "/usr/bin/c++",
        "/usr/local/bin/gcc*", "/usr/local/bin/g++*",
        "/opt/rh/gcc-toolset-*/root/usr/bin/gcc", "/opt/rh/gcc-toolset-*/root/usr/bin/g++",
        "/opt/rh/gcc-toolset-*/root/usr/bin/cc", "/opt/rh/gcc-toolset-*/root/usr/bin/c++",
        "/opt/homebrew/bin/gcc-*", "/opt/homebrew/bin/g++-*",
      }, ",")
      vim.lsp.config("clangd", {
        cmd = function(dispatchers, config)
          local query_driver = require("config.project").get("clangd_query_driver", config.root_dir)
          if query_driver == nil then query_driver = vim.env.CLANGD_QUERY_DRIVER or default_query_driver end
          -- Copy: clients in different projects must not share command mutations.
          local cmd = vim.deepcopy(clangd_cmd)
          if query_driver ~= "" then
            table.insert(cmd, "--query-driver=" .. query_driver)
          end
          return vim.lsp.rpc.start(cmd, dispatchers, {
            cwd = config.cmd_cwd, env = config.cmd_env, detached = config.detached,
          })
        end,
        -- Without a compile_commands.json, clangd has to guess how each file is
        -- compiled and reports every project header as missing. These flags are
        -- the guess it uses until :CompileCommands generates the real thing
        -- (lua/config/compiledb.lua).
        --
        -- No -std here, deliberately: fallbackFlags are passed to every file the
        -- server opens, C and C++ alike, and one clangd process serves both
        -- filetypes in a mixed project. A -std=c++20 in this list puts "Invalid
        -- argument '-std=c++20' not allowed with 'C'" on line 1 of every .c file
        -- that has no compile command. Raising the standard is per-language, so
        -- it belongs in a .clangd file — which is what :CompileCommands! writes.
        init_options = {
          fallbackFlags = { "-Wall", "-Wextra" },
        },
      })

      vim.lsp.config("pyright", {
        -- Resolve the project's virtualenv before the server starts. Without
        -- this, pyright type-checks against whatever python3 is on $PATH, so
        -- every dependency installed in a .venv reads as a missing import.
        before_init = function(_, config)
          local python = require("config.venv").python(config.root_dir)
          if python then
            config.settings.python.pythonPath = python
          end
        end,
        settings = {
          python = {
            analysis = {
              typeCheckingMode       = "basic",
              autoSearchPaths        = true,
              useLibraryCodeForTypes = true,
              inlayHints = {
                variableTypes        = true,
                functionReturnTypes  = true,
                callArgumentNames    = true,
              },
            },
          },
        },
      })

      -- MATLAB. lspconfig ships installPath = "", which makes the server spend
      -- its start-up failing to launch MATLAB and saying so in a popup on
      -- every .m file. Point it at the install, or — on a machine with none,
      -- such as a Mac used only for editing — tell it not to try: completion
      -- from the workspace index and syntax-level features still work.
      local matlab_root = require("config.matlab").install_path()
      vim.lsp.config("matlab_ls", {
        -- The server's MATLAB doubles as the run/debug session: these receive
        -- its output, prompts and debug-adapter traffic
        -- (lua/config/matlab_session.lua).
        handlers = require("config.matlab_session").handlers,
        settings = {
          MATLAB = {
            installPath            = matlab_root or "",
            matlabConnectionTiming = matlab_root and "onStart" or "never",
            indexWorkspace         = true,
            telemetry              = false,
          },
        },
      })

      -- JSON validation/completion from the SchemaStore catalog
      -- (package.json, tsconfig.json, GitHub Actions, etc.)
      vim.lsp.config("jsonls", {
        settings = {
          json = {
            schemas  = require("schemastore").json.schemas(),
            validate = { enable = true },
          },
        },
      })

      -- YAML: same catalog as jsonls. yamlls's built-in schemaStore fetch is
      -- switched off in favour of the copy bundled with schemastore.nvim, so
      -- the file-pattern → schema mapping works offline (fetching the schema
      -- bodies themselves still needs the network; offline, files simply get
      -- no schema validation). Formatting stays with prettier (conform), so
      -- there is one formatter per filetype; yamllint keeps style checks.
      vim.lsp.config("yamlls", {
        settings = {
          yaml = {
            schemaStore = { enable = false, url = "" },
            schemas     = require("schemastore").yaml.schemas(),
            validate    = true,
            completion  = true,
            hover       = true,
            format      = { enable = false },
            -- Key order carries no meaning in most YAML (k8s, compose, CI);
            -- the default "keys are not ordered" warning is pure noise.
            keyOrdering = false,
          },
          redhat = { telemetry = { enabled = false } },
        },
      })

      -- marksman is a self-contained .NET binary; without libicu (absent on
      -- minimal EL installs and containers) the .NET runtime aborts at
      -- startup. Invariant globalization drops the ICU dependency, which
      -- costs nothing for a Markdown server.
      vim.lsp.config("marksman", {
        cmd_env = { DOTNET_SYSTEM_GLOBALIZATION_INVARIANT = "1" },
      })

      vim.lsp.config("lua_ls", {
        settings = {
          Lua = {
            diagnostics = { globals = { "vim" } },
            workspace   = { checkThirdParty = false },
            telemetry   = { enable = false },
          },
        },
      })

      vim.lsp.config("eslint", {
        settings = {
          -- Monorepos run eslint from the nearest package dir, not the repo
          -- root, so relative plugin/config paths resolve the way the project's
          -- own `npx eslint` would.
          workingDirectories = { mode = "auto" },
        },
      })

      -- Emmet is an abbreviation expander, not a diagnostics source: it only
      -- ever contributes completion items, so it sits alongside html/cssls
      -- and ts_ls without either fighting it.
      vim.lsp.config("emmet_language_server", {
        filetypes = {
          "html", "css", "scss", "less",
          "javascript", "javascriptreact", "typescript", "typescriptreact",
        },
      })

      -- Last, after every vim.lsp.config() above: enabling a server while
      -- buffers are already open starts it for them immediately, and a server
      -- started before its override was registered would run with the stock
      -- config.
      --
      -- Install and enable servers (list: lua/config/servers.lua, which
      -- rpm/build-rpm.sh reads directly when baking the offline payload)
      local servers = require("config.servers")

      -- Servers Mason has no build of for this machine, mapped to the distro
      -- package that provides them instead. clangd is the only one today: its
      -- releases cover macOS and Linux x86_64, not Linux aarch64. Asking Mason
      -- anyway fails on every start-up, and since mason-lspconfig only enables
      -- what Mason installed, C/C++/CUDA would silently get no server at all.
      local uname = vim.uv.os_uname()
      local from_system = {}
      if uname.sysname == "Linux" and (uname.machine == "aarch64" or uname.machine == "arm64") then
        from_system.clangd = "clang-tools-extra"
      end
      local via_mason = vim.tbl_filter(function(s) return not from_system[s] end, servers)

      require("mason-lspconfig").setup({
        -- Nothing to fetch on the air-gapped boxes (the offline RPM sets
        -- NVIM_OFFLINE); a missing server there would otherwise retry a
        -- network install on every start.
        ensure_installed = vim.env.NVIM_OFFLINE and {} or via_mason,
        -- Enable exactly these, rather than the default "every installed Mason
        -- package whose name matches an lspconfig server". That default also
        -- catches formatters: `stylua` has a `stylua --lsp` entry in
        -- nvim-lspconfig, so installing it for conform silently started a
        -- second, redundant server on every Lua buffer.
        automatic_enable = via_mason,
      })

      -- The system-provided ones are enabled directly, from $PATH
      for server, package in pairs(from_system) do
        if vim.fn.executable(server) == 1 then
          vim.lsp.enable(server)
        else
          vim.notify(("%s: Mason has no %s build for this platform — install it with `dnf install %s`")
            :format(server, uname.machine, package), vim.log.levels.WARN)
        end
      end
    end,
  },
}
