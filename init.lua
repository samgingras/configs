-- Neovim 0.11.3+ | For Maven projects on JDK 21, run :JavaInstall once.
if vim.fn.has 'nvim-0.11.3' == 0 then
  vim.notify('This config requires Neovim 0.11.3 or newer. Starting with defaults.', vim.log.levels.WARN)
  return
end

vim.g.mapleader = ' '
vim.g.maplocalleader = ' '
vim.g.have_nerd_font = false
vim.o.number = true
vim.o.tabstop = 2
vim.o.shiftwidth = 2
vim.o.softtabstop = 2
vim.o.expandtab = true
vim.o.mouse = 'a'
vim.o.showmode = false
vim.schedule(function()
  vim.o.clipboard = 'unnamedplus'
end)
vim.o.breakindent = true
vim.o.undofile = true
vim.o.ignorecase = true
vim.o.smartcase = true
vim.o.signcolumn = 'yes'
vim.o.updatetime = 250
vim.o.timeoutlen = 300
vim.o.splitright = true
vim.o.splitbelow = true
vim.o.list = true
vim.opt.listchars = { tab = '» ', trail = '·', nbsp = '␣' }
vim.o.inccommand = 'split'
vim.o.cursorline = true
vim.o.scrolloff = 10
vim.o.confirm = true

vim.keymap.set('n', '<Esc>', '<cmd>nohlsearch<CR>')
-- Keep the original C++ shortcut and run the executable by absolute path.
vim.api.nvim_create_autocmd('FileType', {
  pattern = 'cpp',
  callback = function(event)
    vim.keymap.set('n', '<`>', function()
      vim.cmd.write()
      local source = vim.api.nvim_buf_get_name(event.buf)
      local output = vim.fn.tempname()
      local escape = function(path)
        return vim.fn.shellescape(path, 1)
      end
      vim.cmd(
        '!g++ -std=c++20 -O2 -Wall ' .. escape(source) .. ' -o ' .. escape(output) .. ' && ' .. escape(output)
      )
      vim.fn.delete(output)
    end, { buffer = event.buf, desc = 'Compile and run C++' })
  end,
})

vim.diagnostic.config({
  update_in_insert = false,
  severity_sort = true,
  float = { border = 'rounded', source = 'if_many' },
  underline = { severity = { min = vim.diagnostic.severity.WARN } },
  virtual_text = true,
  virtual_lines = false,
  jump = { float = true },
})
vim.keymap.set('n', '<leader>q', vim.diagnostic.setloclist, { desc = 'Open diagnostic location list' })
vim.keymap.set('t', '<Esc><Esc>', '<C-\\><C-n>', { desc = 'Exit terminal mode' })
vim.keymap.set('n', '<C-h>', '<C-w><C-h>', { desc = 'Move focus to the left window' })
vim.keymap.set('n', '<C-l>', '<C-w><C-l>', { desc = 'Move focus to the right window' })
vim.keymap.set('n', '<C-j>', '<C-w><C-j>', { desc = 'Move focus to the lower window' })
vim.keymap.set('n', '<C-k>', '<C-w><C-k>', { desc = 'Move focus to the upper window' })
vim.api.nvim_create_autocmd('TextYankPost', {
  desc = 'Highlight when yanking (copying) text',
  group = vim.api.nvim_create_augroup('highlight-yank', { clear = true }),
  callback = function()
    vim.hl.on_yank()
  end,
})

local lazypath = vim.fn.stdpath 'data' .. '/lazy/lazy.nvim'
if not vim.uv.fs_stat(lazypath .. '/lua/lazy/init.lua') then
  local out = vim.fn.system({
    'git',
    'clone',
    '--filter=blob:none',
    '--branch=stable',
    'https://github.com/folke/lazy.nvim.git',
    lazypath,
  })
  if vim.v.shell_error ~= 0 then
    vim.notify('Could not install lazy.nvim. Starting without plugins.\n' .. out, vim.log.levels.WARN)
    return
  end
end
vim.opt.rtp:prepend(lazypath)

local can_build = vim.fn.executable 'tree-sitter' == 1
  and vim.fn.executable 'cc' == 1
  and vim.fn.executable 'tar' == 1
  and vim.fn.executable 'curl' == 1

local function setup_java()
  -- JDT LS 1.64 requires Java 25. Keep the Java 21 build outside Mason's upgrade path.
  local version = '1.63.0'
  local install = vim.fn.stdpath 'data' .. '/java-server/' .. version
  local launcher = install .. '/bin/jdtls'
  local url = 'https://download.eclipse.org/jdtls/milestones/'
    .. version
    .. '/jdt-language-server-'
    .. version
    .. '-202610191322.tar.gz'

  local installing = false
  vim.api.nvim_create_user_command('JavaInstall', function()
    if installing then
      return
    end
    if vim.fn.executable(launcher) == 1 then
      vim.notify('JDT LS ' .. version .. ' is already installed.')
      return
    end
    for _, tool in ipairs({ 'curl', 'tar', 'python3', 'java' }) do
      if vim.fn.executable(tool) == 0 then
        vim.notify('JavaInstall needs ' .. tool, vim.log.levels.ERROR)
        return
      end
    end

    vim.fn.mkdir(vim.fs.dirname(install), 'p')
    local stage = assert(vim.uv.fs_mkdtemp(install .. '-XXXXXX'))
    local archive = stage .. '/server.tar.gz'
    installing = true
    vim.notify('Downloading Eclipse JDT LS ' .. version .. ' for Java 21...')
    vim.system(
      { 'curl', '-fsSL', '--max-time', '180', '-o', archive, url },
      {},
      vim.schedule_wrap(function(result)
        installing = false
        if result.code == 0 then
          result = vim.system({ 'tar', '-xzf', archive, '-C', stage }):wait()
        end
        vim.fn.delete(archive)
        if result.code ~= 0 or vim.fn.executable(stage .. '/bin/jdtls') == 0 then
          vim.fn.delete(stage, 'rf')
          vim.notify(
            'JDT LS install failed. ' .. (result.stderr or '') .. ' Check ' .. url,
            vim.log.levels.ERROR
          )
          return
        end
        local ok, err = vim.uv.fs_rename(stage, install)
        if not ok then
          vim.fn.delete(stage, 'rf')
          vim.notify(err, vim.log.levels.ERROR)
          return
        end
        vim.notify 'JDT LS installed. Reopen Neovim in the Maven project.'
      end)
    )
  end, { desc = 'Install Eclipse JDT LS for JDK 21' })

  -- Use one server per Maven build, even when opening files from different modules.
  local function project_root(dir)
    local root
    while dir do
      if vim.uv.fs_stat(dir .. '/pom.xml') then
        root = dir
        if vim.uv.fs_stat(dir .. '/mvnw') or vim.uv.fs_stat(dir .. '/.mvn') then
          break
        end
      end
      if vim.uv.fs_stat(dir .. '/.git') then
        break
      end
      local parent = vim.fs.dirname(dir)
      if parent == dir then
        break
      end
      dir = parent
    end
    return root
  end

  local function start(dir, buf)
    if not dir or dir == '' then
      return
    end
    local root = project_root(vim.uv.fs_realpath(dir))
    if not root then
      return
    end
    local server = vim.env.JDTLS_BIN or launcher
    if vim.fn.executable(server) == 0 then
      if buf then
        vim.notify_once(
          'Run :JavaInstall for JDK 21 or set JDTLS_BIN to a compatible launcher.',
          vim.log.levels.WARN
        )
      end
      return
    end

    local workspace = vim.fn.stdpath 'data' .. '/jdtls/' .. vim.fn.sha256(root)
    local cmd = { server, '-data', workspace }
    local args = vim.env.JDTLS_JVM_ARGS or ''
    if not args:find('-Xmx', 1, true) then
      table.insert(cmd, '--jvm-arg=-Xmx4g')
    end
    for arg in args:gmatch '%S+' do
      table.insert(cmd, '--jvm-arg=' .. arg)
    end

    local java_home = vim.env.JDTLS_JAVA_HOME
    local settings = {
      java = {
        import = { maven = { enabled = true }, gradle = { enabled = false } },
        maven = { downloadSources = false },
      },
    }
    vim.lsp.start({
      name = 'jdtls',
      cmd = cmd,
      cmd_env = java_home and { JAVA_HOME = java_home } or nil,
      root_dir = root,
      settings = settings,
      init_options = { settings = settings },
    }, {
      bufnr = buf,
      attach = buf ~= nil,
      reuse_client = function(client)
        return client.name == 'jdtls' and client.root_dir == root and not client:is_stopped()
      end,
    })
  end

  local group = vim.api.nvim_create_augroup('java-maven', { clear = true })
  vim.api.nvim_create_autocmd('FileType', {
    group = group,
    pattern = 'java',
    callback = function(event)
      if vim.bo[event.buf].buftype == '' then
        start(vim.fs.dirname(vim.api.nvim_buf_get_name(event.buf)), event.buf)
      end
    end,
  })

  -- Begin importing while the user is choosing a file in a Maven project.
  vim.api.nvim_create_autocmd('VimEnter', {
    group = group,
    once = true,
    callback = function()
      local dir = vim.fn.argc() == 0 and vim.fn.getcwd() or vim.fn.argv(0)
      if vim.fn.isdirectory(dir) == 1 and vim.uv.fs_stat(dir .. '/pom.xml') then
        start(dir)
      end
    end,
  })
end

require('lazy').setup({
  -- Ui
  { 'NMAC427/guess-indent.nvim', opts = {} },
  {
    'nvim-tree/nvim-tree.lua',
    cmd = { 'NvimTreeToggle', 'NvimTreeFindFile', 'NvimTreeOpen' },
    dependencies = { { 'nvim-tree/nvim-web-devicons', enabled = vim.g.have_nerd_font } },
    opts = {
      -- Refresh on entry to avoid exhausting file watchers in large workspaces.
      filesystem_watchers = { enable = false },
      reload_on_bufenter = true,
      view = { width = 30 },
      renderer = {
        group_empty = true,
        icons = { show = { file = vim.g.have_nerd_font, folder = vim.g.have_nerd_font } },
      },
      filters = { dotfiles = false },
    },
    keys = {
      { '<leader>e', '<cmd>NvimTreeToggle<cr>', desc = 'Toggle file [E]xplorer' },
      { '<leader>E', '<cmd>NvimTreeFindFile<cr>', desc = 'Reveal file in [E]xplorer' },
    },
  },
  { 'junegunn/vim-easy-align' },
  {
    'lewis6991/gitsigns.nvim',
    opts = {
      signs = {
        add = { text = '+' },
        change = { text = '~' },
        delete = { text = '_' },
        topdelete = { text = '‾' },
        changedelete = { text = '~' },
      },
    },
  },
  {
    'folke/which-key.nvim',
    event = 'VimEnter',
    opts = {
      delay = 0,
      icons = { mappings = vim.g.have_nerd_font },
      spec = {
        { '<leader>s', group = '[S]earch', mode = { 'n', 'v' } },
        { '<leader>t', group = '[T]oggle' },
        { '<leader>h', group = 'Git [H]unk', mode = { 'n', 'v' } },
        { 'gr', group = 'LSP Actions', mode = { 'n' } },
      },
    },
  },
  {
    'folke/tokyonight.nvim',
    priority = 1000,
    config = function()
      require('tokyonight').setup({
        styles = {
          comments = { italic = false },
        },
      })
      vim.cmd.colorscheme 'tokyonight-night'
    end,
  },
  {
    'folke/todo-comments.nvim',
    event = 'VimEnter',
    dependencies = { 'nvim-lua/plenary.nvim' },
    opts = { signs = false },
  },
  {
    'nvim-mini/mini.nvim',
    config = function()
      require('mini.ai').setup({ n_lines = 500 })
      require('mini.surround').setup()
      local statusline = require 'mini.statusline'
      statusline.setup({ use_icons = vim.g.have_nerd_font })
      statusline.section_location = function()
        return '%2l:%-2v'
      end
    end,
  },

  -- Search
  {
    'nvim-telescope/telescope.nvim',
    event = 'VimEnter',
    dependencies = {
      'nvim-lua/plenary.nvim',
      {
        'nvim-telescope/telescope-fzf-native.nvim',
        build = 'make',
        cond = function()
          return vim.fn.executable 'make' == 1
        end,
      },
      { 'nvim-telescope/telescope-ui-select.nvim' },
      { 'nvim-tree/nvim-web-devicons', enabled = vim.g.have_nerd_font },
    },
    config = function()
      require('telescope').setup({
        extensions = {
          ['ui-select'] = { require('telescope.themes').get_dropdown() },
        },
      })
      pcall(require('telescope').load_extension, 'fzf')
      pcall(require('telescope').load_extension, 'ui-select')
      local builtin = require 'telescope.builtin'
      vim.keymap.set('n', '<leader>sh', builtin.help_tags, { desc = '[S]earch [H]elp' })
      vim.keymap.set('n', '<leader>sk', builtin.keymaps, { desc = '[S]earch [K]eymaps' })
      vim.keymap.set('n', '<leader>sf', builtin.find_files, { desc = '[S]earch [F]iles' })
      vim.keymap.set('n', '<leader>ss', builtin.builtin, { desc = '[S]earch [S]elect Telescope' })
      vim.keymap.set({ 'n', 'v' }, '<leader>sw', builtin.grep_string, { desc = '[S]earch current [W]ord' })
      vim.keymap.set('n', '<leader>sg', builtin.live_grep, { desc = '[S]earch by [G]rep' })
      vim.keymap.set('n', '<leader>sd', builtin.diagnostics, { desc = '[S]earch [D]iagnostics' })
      vim.keymap.set('n', '<leader>sr', builtin.resume, { desc = '[S]earch [R]esume' })
      vim.keymap.set('n', '<leader>s.', builtin.oldfiles, { desc = '[S]earch Recent Files ("." for repeat)' })
      vim.keymap.set('n', '<leader>sc', builtin.commands, { desc = '[S]earch [C]ommands' })
      vim.keymap.set('n', '<leader><leader>', builtin.buffers, { desc = '[ ] Find existing buffers' })
      vim.keymap.set('n', '<leader>/', function()
        builtin.current_buffer_fuzzy_find(require('telescope.themes').get_dropdown({
          winblend = 10,
          previewer = false,
        }))
      end, { desc = '[/] Fuzzily search in current buffer' })
      vim.keymap.set('n', '<leader>s/', function()
        builtin.live_grep({
          grep_open_files = true,
          prompt_title = 'Live Grep in Open Files',
        })
      end, { desc = '[S]earch [/] in Open Files' })
      vim.keymap.set('n', '<leader>sn', function()
        builtin.find_files({ cwd = vim.fn.stdpath 'config' })
      end, { desc = '[S]earch [N]eovim files' })
    end,
  },

  -- Completion
  {
    'saghen/blink.cmp',
    event = 'VimEnter',
    version = '1.*',
    dependencies = {
      {
        'L3MON4D3/LuaSnip',
        version = '2.*',
        build = (function()
          if vim.fn.has 'win32' == 1 or vim.fn.executable 'make' == 0 then
            return
          end
          return 'make install_jsregexp'
        end)(),
        opts = {},
      },
    },
    opts = {
      keymap = {
        preset = 'default',
      },
      appearance = {
        nerd_font_variant = 'mono',
      },
      completion = {
        documentation = { auto_show = false, auto_show_delay_ms = 500 },
      },
      sources = {
        default = { 'lsp', 'path', 'snippets' },
      },
      snippets = { preset = 'luasnip' },
      fuzzy = { implementation = 'lua' },
      signature = { enabled = true },
    },
  },

  -- Format
  {
    'mfussenegger/nvim-lint',
    event = { 'BufReadPre', 'BufNewFile' },
    config = function()
      local lint = require 'lint'
      vim.api.nvim_create_autocmd({ 'BufWritePost', 'BufReadPost' }, {
        callback = function(event)
          local ft = vim.bo[event.buf].filetype
          if (ft == 'cpp' or ft == 'c') and vim.fn.executable 'cppcheck' == 1 then
            lint.try_lint 'cppcheck'
          elseif ft == 'elixir' and vim.fn.executable 'mix' == 1 then
            local root = vim.fs.root(event.buf, 'mix.exs')
            if root then
              lint.try_lint('credo', { cwd = root })
            end
          end
        end,
      })
    end,
  },
  {
    'stevearc/conform.nvim',
    event = { 'BufWritePre' },
    cmd = { 'ConformInfo' },
    keys = {
      {
        '<leader>f',
        function()
          require('conform').format({ async = true, lsp_format = 'fallback' })
        end,
        mode = '',
        desc = '[F]ormat buffer',
      },
    },
    opts = {
      notify_on_error = false,
      format_on_save = function(bufnr)
        local disable_filetypes = { c = true, cpp = true }
        if disable_filetypes[vim.bo[bufnr].filetype] then
          return nil
        else
          return {
            timeout_ms = 500,
            lsp_format = 'fallback',
          }
        end
      end,
      formatters_by_ft = {
        lua = { 'stylua' },
        rust = { 'rustfmt' },
        javascript = { 'prettierd', 'prettier', stop_after_first = true },
        typescript = { 'prettierd', 'prettier', stop_after_first = true },
        typescriptreact = { 'prettierd', 'prettier', stop_after_first = true },
        javascriptreact = { 'prettierd', 'prettier', stop_after_first = true },
      },
    },
  },

  -- Treesitter
  {
    'nvim-treesitter/nvim-treesitter',
    lazy = false,
    build = can_build and ':TSUpdate' or nil,
    -- Keep the tested revision on 0.11. Upstream targets 0.12+.
    pin = vim.fn.has 'nvim-0.12' == 0,
    branch = 'main',
    config = function()
      local parsers = {
        'bash',
        'c',
        'cpp',
        'diff',
        'html',
        'lua',
        'luadoc',
        'markdown',
        'markdown_inline',
        'query',
        'vim',
        'vimdoc',
        'elixir',
        'python',
        'javascript',
        'typescript',
        'tsx',
        'rust',
      }

      if can_build then
        require('nvim-treesitter').install(parsers)
        -- Keep Java syntax highlighting independent of Maven import progress.
        vim.api.nvim_create_autocmd('FileType', {
          pattern = 'java',
          once = true,
          callback = function()
            require('nvim-treesitter').install({ 'java' })
          end,
        })
      end

      vim.api.nvim_create_autocmd('FileType', {
        callback = function(event)
          local lang = vim.treesitter.language.get_lang(event.match)
          if not lang or not pcall(vim.treesitter.start, event.buf, lang) then
            return
          end
          if #vim.api.nvim_get_runtime_file('queries/' .. lang .. '/indents.scm', false) > 0 then
            vim.bo[event.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
          end
        end,
      })
    end,
  },

  -- Lsp
  {
    'neovim/nvim-lspconfig',
    dependencies = {
      {
        'mason-org/mason.nvim',
        opts = {},
      },
      'mason-org/mason-lspconfig.nvim',
      'WhoIsSethDaniel/mason-tool-installer.nvim',
      { 'j-hui/fidget.nvim', opts = {} },
    },
    config = function()
      vim.api.nvim_create_autocmd('LspAttach', {
        group = vim.api.nvim_create_augroup('lsp-attach', { clear = true }),
        callback = function(event)
          local map = function(keys, func, desc, mode)
            mode = mode or 'n'
            vim.keymap.set(mode, keys, func, { buffer = event.buf, desc = 'LSP: ' .. desc })
          end
          map('grn', vim.lsp.buf.rename, '[R]e[n]ame')
          map('gra', vim.lsp.buf.code_action, '[G]oto Code [A]ction', { 'n', 'x' })
          map('grD', vim.lsp.buf.declaration, '[G]oto [D]eclaration')
          map('grr', function()
            require('telescope.builtin').lsp_references()
          end, '[G]oto [R]eferences')
          map('gri', function()
            require('telescope.builtin').lsp_implementations()
          end, '[G]oto [I]mplementation')
          map('grd', function()
            require('telescope.builtin').lsp_definitions()
          end, '[G]oto [D]efinition')
          map('gO', function()
            require('telescope.builtin').lsp_document_symbols()
          end, 'Open Document Symbols')
          map('gW', function()
            require('telescope.builtin').lsp_dynamic_workspace_symbols()
          end, 'Open Workspace Symbols')
          map('grt', function()
            require('telescope.builtin').lsp_type_definitions()
          end, '[G]oto [T]ype Definition')
          local client = vim.lsp.get_client_by_id(event.data.client_id)
          if client and client:supports_method('textDocument/documentHighlight', event.buf) then
            local highlight_augroup = vim.api.nvim_create_augroup('lsp-highlight', { clear = false })
            vim.api.nvim_clear_autocmds({ group = highlight_augroup, buffer = event.buf })
            vim.api.nvim_create_autocmd({ 'CursorHold', 'CursorHoldI' }, {
              buffer = event.buf,
              group = highlight_augroup,
              callback = vim.lsp.buf.document_highlight,
            })
            vim.api.nvim_create_autocmd({ 'CursorMoved', 'CursorMovedI' }, {
              buffer = event.buf,
              group = highlight_augroup,
              callback = vim.lsp.buf.clear_references,
            })
            vim.api.nvim_create_autocmd('LspDetach', {
              group = highlight_augroup,
              buffer = event.buf,
              callback = function(detach)
                for _, other in
                  ipairs(
                    vim.lsp.get_clients({ bufnr = detach.buf, method = 'textDocument/documentHighlight' })
                  )
                do
                  if other.id ~= detach.data.client_id then
                    return
                  end
                end
                vim.api.nvim_buf_call(detach.buf, vim.lsp.buf.clear_references)
                vim.api.nvim_clear_autocmds({ group = highlight_augroup, buffer = detach.buf })
              end,
            })
          end
          if client and client:supports_method('textDocument/inlayHint', event.buf) then
            map('<leader>th', function()
              vim.lsp.inlay_hint.enable(
                not vim.lsp.inlay_hint.is_enabled({ bufnr = event.buf }),
                { bufnr = event.buf }
              )
            end, '[T]oggle Inlay [H]ints')
          end
        end,
      })
      setup_java()

      local servers = { 'clangd', 'rust_analyzer', 'ts_ls', 'elixirls', 'lua_ls' }
      vim.lsp.config('lua_ls', {
        on_init = function(client)
          local root = client.root_dir
          if root and (vim.uv.fs_stat(root .. '/.luarc.json') or vim.uv.fs_stat(root .. '/.luarc.jsonc')) then
            return
          end
          client.config.settings.Lua = {
            runtime = { version = 'LuaJIT', path = { 'lua/?.lua', 'lua/?/init.lua' } },
            workspace = {
              checkThirdParty = false,
              library = { vim.env.VIMRUNTIME, '${3rd}/luv/library', '${3rd}/busted/library' },
            },
          }
        end,
        settings = { Lua = {} },
      })

      -- Use tools already on PATH while Mason installs missing servers.
      local function enable_servers()
        local missing = vim.fn.executable 'stylua' == 0
        for _, name in ipairs(servers) do
          local cmd = vim.lsp.config[name].cmd
          if type(cmd) == 'function' or vim.fn.executable(cmd[1]) == 1 then
            vim.lsp.enable(name)
          else
            missing = true
          end
        end
        return missing
      end
      vim.api.nvim_create_autocmd('User', {
        pattern = 'MasonToolsUpdateCompleted',
        callback = function()
          enable_servers()
        end,
      })
      local missing = enable_servers()
      local tools = vim.list_extend(vim.deepcopy(servers), { 'stylua' })
      require('mason-tool-installer').setup({ ensure_installed = tools, run_on_start = missing })
    end,
  },
}, {
  ui = {
    icons = vim.g.have_nerd_font and {} or {
      cmd = '⌘',
      config = '🛠',
      event = '📅',
      ft = '📂',
      init = '⚙',
      keys = '🗝',
      plugin = '🔌',
      runtime = '💻',
      require = '🌙',
      source = '📄',
      start = '🚀',
      task = '📌',
      lazy = '💤 ',
    },
  },
})
