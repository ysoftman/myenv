return {
  -- https://github.com/ibhagwan/fzf-lua
  "ibhagwan/fzf-lua",
  -- optional for icon support
  dependencies = { "nvim-tree/nvim-web-devicons", { "junegunn/fzf", build = "./install --bin" } },
  -- LazyVim fzf extra 의 디폴트 키들, 어느 픽커인지 알수 있게 desc 앞에 FzfLua 를 붙인다
  keys = function(_, keys)
    for _, k in ipairs(keys) do
      if type(k) == "table" and type(k.desc) == "string" and not k.desc:match("^FzfLua ") then
        k.desc = "FzfLua " .. k.desc
      end
    end
    -- ctrl, alt 조합 단축키들은 fzf-lua 로 사용
    -- https://github.com/ibhagwan/fzf-lua?tab=readme-ov-file#commands
    vim.list_extend(keys, {
      { "<a-r>", "<cmd>FzfLua registers<cr>", desc = "FzfLua Registers" },
      {
        "<a-t>",
        function()
          require("fzf-lua").files({ cwd = LazyVim.root() })
        end,
        desc = "FzfLua Files (Root Dir)",
      },
      { "<a-f>", "<cmd>FzfLua grep_cword<cr>", desc = "FzfLua Grep Word" }, -- search word under cursor
      -- live grep, 입력마다 rg 재실행하여 정확한 line:col 점프 유지
      { "<c-f>", "<cmd>FzfLua live_grep<cr>", desc = "FzfLua Live Grep" },
      { "<c-l>", "<cmd>FzfLua buffers<cr>", desc = "FzfLua Buffers" },
    })
    return keys
  end,
  config = function()
    -- calling `setup` is optional for customization
    local actions = require("fzf-lua.actions")
    -- live_grep 은 명령이 opts._cmd 에만 있어 기본 헤더 라벨이 토글 상태를 반영하지 못한다
    local function toggle_header(flag, on, off)
      return function(o)
        return (o.cmd or o._cmd or ""):match(vim.pesc(flag)) and on or off
      end
    end
    local ignore_header = toggle_header("--no-ignore", "toggle gitignore [OFF]", "toggle gitignore [ON]")
    local hidden_header = toggle_header("--hidden", "toggle hidden [ON]", "toggle hidden [OFF]")
    local fd_opts = "--color=never --type f --hidden --follow"
    local rg_opts = "--color=never --files --hidden --follow"
    local fd_exclude_git, rg_exclude_git = " --exclude .git", [[ -g "!.git"]]
    -- .git 제외 옵션은 --no-ignore 로 풀리지 않아 gitignore 토글 때 같이 뺀다
    local function toggle_ignore_files(_, opts)
      local no_ignore = not opts.no_ignore
      opts.__call_opts = vim.tbl_extend("force", opts.__call_opts or {}, {
        fd_opts = no_ignore and fd_opts or fd_opts .. fd_exclude_git,
        rg_opts = no_ignore and rg_opts or rg_opts .. rg_exclude_git,
      })
      actions.toggle_ignore(_, opts)
    end
    require("fzf-lua").setup({
      winopts = {
        preview = {
          -- default     = 'bat',           -- override the default previewer?
          -- default uses the 'builtin' previewer
          border = "border", -- border|noborder, applies only to
          -- native fzf previewers (bat/cat/git/etc)
          wrap = false, -- true|false
          hidden = false, -- true|false
          vertical = "down:45%", -- up|down:size
          horizontal = "right:60%", -- right|left:size
          layout = "vertical", -- horizontal|vertical|flex
          flip_columns = 100, -- #cols to switch to horizontal on flex
          -- Only used with the builtin previewer:
          title = true, -- preview border title (file/buf)?
          title_pos = "center", -- left|center|right, title alignment
          scrollbar = "float", -- `false` or string:'float|border'
          -- float:  in-window floating border
          -- border: in-border chars (see below)
          scrolloff = -2, -- float scrollbar offset from right
          -- applies only when scrollbar = 'float'
          scrollchars = { "█", "" }, -- scrollbar chars ({ <full>, <empty> }
          -- applies only when scrollbar = 'border'
          delay = 20, -- delay(ms) displaying the preview
          -- prevents lag on fast scrolling
          winopts = { -- builtin previewer window options
            number = true,
            relativenumber = false,
            cursorline = true,
            cursorlineopt = "both",
            cursorcolumn = false,
            signcolumn = "no",
            list = false,
            foldenable = false,
            foldmethod = "manual",
            scrolloff = 0,
            winblend = 0,
          },
        },
      },
      previewers = {
        builtin = {
          syntax_limit_b = 1024 * 100, -- 100KB 초과 파일은 하이라이트 생략
        },
      },
      actions = {
        -- Below are the default actions, setting any value in these tables will override
        -- the defaults, to inherit from the defaults change [1] from `false` to `true`
        files = {
          true, -- do not inherit from defaults
          -- Pickers inheriting these actions:
          --   files, git_files, git_status, grep, lsp, oldfiles, quickfix, loclist,
          --   tags, btags, args, buffers, tabs, lines, blines
          -- 단일 선택은 열고, 다중 선택은 Trouble 로 (fzf/fzf_files 모드 자동 분기)
          ["enter"] = function(selected, opts)
            if #selected > 1 then
              require("trouble.sources.fzf").open(selected, opts)
            else
              actions.file_edit(selected, opts)
            end
          end,
          ["ctrl-s"] = actions.file_split,
          ["ctrl-v"] = actions.file_vsplit,
          ["ctrl-t"] = actions.file_tabedit,
          ["alt-q"] = function(selected, opts)
            require("trouble.sources.fzf").add(selected, opts)
          end,
          ["alt-Q"] = actions.file_sel_to_ll,
          ["alt-i"] = { fn = actions.toggle_ignore, header = ignore_header },
          -- ["alt-h"] = { actions.toggle_hidden }, -- zellij 키와 겹칩
          ["alt-d"] = { fn = actions.toggle_hidden, header = hidden_header },
        },
      },
      fzf_opts = {
        -- options are sent as `<left>=<right>`
        -- set to `false` to remove a flag
        -- set to `true` for a no-value flag
        -- for raw args use `fzf_args` instead
        ["--ansi"] = true,
        ["--info"] = "inline-right", -- fzf < v0.42 = "inline"
        ["--height"] = "100%",
        ["--layout"] = "reverse",
        ["--border"] = "none",
        ["--highlight-line"] = true, -- fzf >= v0.53
      },
      files = {
        -- previewer      = "bat",          -- uncomment to override previewer
        -- (name from 'previewers' table)
        -- set to 'false' to disable
        prompt = "Files❯ ",
        multiprocess = true, -- run command in a separate process
        git_icons = false, -- git status 실행해 대조하느라 느려서 끔
        file_icons = true, -- show file icons (true|"devicons"|"mini")?
        color_icons = true, -- colorize file|git icons
        -- path_shorten   = 1,              -- 'true' or number, shorten path?
        -- Uncomment for custom vscode-like formatter where the filename is first:
        -- e.g. "fzf-lua/previewer/fzf.lua" => "fzf.lua previewer/fzf-lua"
        -- formatter      = "path.filename_first",
        -- executed command priority is 'cmd' (if exists)
        -- otherwise auto-detect prioritizes `fd`:`rg`:`find`
        -- default options are controlled by 'fd|rg|find|_opts'
        -- fzf 내부적으로 rg -> grep 순으로 명령을 찾아 실행한다.
        -- NOTE: 'find -printf' requires GNU find
        -- cmd            = "find . -type f -printf '%P\n'",
        find_opts = [[-type f -not -path '*/\.git/*' -printf '%P\n']],
        rg_opts = rg_opts .. rg_exclude_git,
        fd_opts = fd_opts .. fd_exclude_git,
        -- by default, cwd appears in the header only if {opts} contain a cwd
        -- parameter to a different folder than the current working directory
        -- uncomment if you wish to force display of the cwd as part of the
        -- query prompt string (fzf.vim style), header line or both
        -- cwd_header = true,
        cwd_prompt = true,
        cwd_prompt_shorten_len = 32, -- shorten prompt beyond this length
        cwd_prompt_shorten_val = 1, -- shortened path parts length
        toggle_ignore_flag = "--no-ignore", -- flag toggled in `actions.toggle_ignore`
        toggle_hidden_flag = "--hidden", -- flag toggled in `actions.toggle_hidden`
        actions = {
          -- inherits from 'actions.files', here we can override
          -- or set bind to 'false' to disable a default action
          -- action to toggle `--no-ignore`, requires fd or rg installed
          ["ctrl-g"] = { fn = toggle_ignore_files, header = ignore_header },
          ["alt-i"] = { fn = toggle_ignore_files, header = ignore_header },
          -- uncomment to override `actions.file_edit_or_qf`
          --   ["enter"]     = actions.file_edit,
          -- custom actions are available too
          --   ["ctrl-y"]    = function(selected) print(selected[1]) end,
        },
      },
      grep = {
        prompt = "Rg❯ ",
        input_prompt = "Grep For❯ ",
        multiprocess = true, -- run command in a separate process
        git_icons = false, -- git status 실행해 대조하느라 느려서 끔
        file_icons = true, -- show file icons (true|"devicons"|"mini")?
        color_icons = true, -- colorize file|git icons
        -- executed command priority is 'cmd' (if exists)
        -- otherwise auto-detect prioritizes `rg` over `grep`
        -- default options are controlled by 'rg|grep_opts'
        -- fzf 내부적으로 rg -> grep 순으로 명령을 찾아 실행한다.
        -- cmd            = "rg --vimgrep",
        grep_opts = "--binary-files=without-match --line-number --recursive --color=auto --perl-regexp -e",
        -- installbrew.sh 처럼 한줄이 경우 검색되기 위해서 max-columns 값을 명시한지 않는다(디폴트 제한 없음)
        rg_opts = "--column --line-number --no-heading --color=always --smart-case -e",
        -- Uncomment to use the rg config file `$RIPGREP_CONFIG_PATH`
        -- RIPGREP_CONFIG_PATH = vim.env.RIPGREP_CONFIG_PATH
        --
        -- Set to 'true' to always parse globs in both 'grep' and 'live_grep'
        -- search strings will be split using the 'glob_separator' and translated
        -- to '--iglob=' arguments, requires 'rg'
        -- can still be used when 'false' by calling 'live_grep_glob' directly
        rg_glob = false, -- default to glob parsing?
        glob_flag = "--iglob", -- for case sensitive globs use '--glob'
        glob_separator = "%s%-%-", -- query separator pattern (lua): ' --'
        -- advanced usage: for custom argument parsing define
        -- 'rg_glob_fn' to return a pair:
        --   first returned argument is the new search query
        --   second returned argument are additional rg flags
        -- rg_glob_fn = function(query, opts)
        --   ...
        --   return new_query, flags
        -- end,
        --
        -- Enable with narrow term width, split results to multiple lines
        -- NOTE: multiline requires fzf >= v0.53 and is ignored otherwise
        -- multiline      = 1,      -- Display as: PATH:LINE:COL\nTEXT
        -- multiline      = 2,      -- Display as: PATH:LINE:COL\nTEXT\n
        actions = {
          -- actions inherit from 'actions.files' and merge
          -- this action toggles between 'grep' and 'live_grep'
          ["ctrl-g"] = { actions.grep_lgrep },
          -- uncomment to enable '.gitignore' toggle for grep
          ["ctrl-r"] = { fn = actions.toggle_ignore, header = ignore_header },
        },
        no_header = false, -- hide grep|cwd header?
        no_header_i = false, -- hide interactive header?
      },
    })
  end,
}
