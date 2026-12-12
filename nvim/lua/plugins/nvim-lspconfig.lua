-- inlay_hint, 버퍼 열때 기본은 힌트 보이지 않기, lsp 구동후에 동작해야해서 on_attach() 내에서 설정
local function disable_inlay_hint(client, bufnr)
  -- LSP가 붙은 상태에서만 동작하도록 체크
  if vim.lsp.inlay_hint ~= nil then
    -- <leader> > u > h 로 힌트 토글
    vim.lsp.inlay_hint.enable(false, { bufnr = bufnr })
    local filename = vim.api.nvim_buf_get_name(bufnr)
    -- 파일 이름만 추출 (경로에서 파일명만)
    local basename = vim.fn.fnamemodify(filename, ":t")
    vim.notify(
      "[" .. client.name .. "] 현재 파일(" .. basename .. ")에 대해 inlay hint 비활성화합니다.",
      vim.log.levels.INFO
    )
    -- 확인시 :lua print(vim.lsp.inlay_hint.is_enabled())
  end
end

return {
  -- https://github.com/neovim/nvim-lspconfig/blob/master/doc/configs.md
  -- nvim-lspconfig는 LSP 서버를 설정만 해주고, 설치는 해주지 않는다(ensure_installed 기능이 없음)
  -- 최근 nvim-lspconfig 업데이트에서 :LspInfo 명령이 제거됐습니다.
  -- Neovim 0.11+ 기준 대체 명령:
  -- :checkhealth vim.lsp - LSP 클라이언트 상태/연결된 서버/로그 경로 등 확인
  -- <leader>cl - Lsp Config, 전체 lsp 설정 보기
  "neovim/nvim-lspconfig",
  opts = {
    servers = {
      ["*"] = {
        keys = {
          { "gd", "<cmd>lua vim.lsp.buf.definition()<CR>", has = "definition" },
          { "gr", "<cmd>Trouble lsp_references toggle focus=true<cr>", has = "references" },
        },
      },

      taplo = {
        enabled = true,
        settings = {
          evenBetterToml = {
            -- .air.toml 에서 diagnostics 에러가 발생해 비활성화
            schema = { enabled = false },
            formatter = {
              indentString = "  ",
            },
          },
        },
      },

      -- pyright 대체제 ty 를 사용한다.
      pyright = { enabled = false },
      ty = { enabled = true },
      -- https://github.com/neovim/nvim-lspconfig/blob/master/doc/configs.md#ruff_lsp
      ruff_lsp = {
        init_options = {
          settings = {
            -- 원하는 옵션 지정 가능
            args = { "--line-length=100" },
          },
        },
      },
      marksman = {},
      -- harper-ls: 영어 스펠/문법 검사 (markdown, gitcommit, 코드 주석). 한글은 건드리지 않는다.
      harper_ls = {
        enabled = false,
      },
      -- rumdl LSP: MD013(line-length) 규칙 자체를 비활성화한다.
      -- `rumdl server --config` CLI 플래그는 LSP 모드에서 무시되므로 반드시
      -- initializationOptions.settings 로 넘겨야 한다.
      -- 참고: settings.disable 는 LspRuleSettings 의 최상위 필드로,
      -- 여기서 비활성화한 규칙은 프로젝트 .rumdl.toml 의 enable 설정도 덮어쓴다.
      rumdl = {
        init_options = {
          settings = {
            -- MD013 = { lineLength = 150 },
            disable = { "MD013" },
          },
        },
      },
      clangd = {
        -- Use of undeclared identifier 등의 에러 발생시 다음 명령으로 compile_commands.json 생성
        -- cmake -DCMAKE_EXPORT_COMPILE_COMMANDS=ON .
        -- docker 빌드환경등으로 host 경로와 맞지 않는다면 다음 예시와 같이 compile_commands.json 내용중 경로를 수정하자.
        -- sed -i '' \
        -- -e "s#/myproject#$/Users/ysoftman/myproject#g" \
        -- -e "s#/myproject_lib#$/Users/ysoftman/myproject_lib#g" \
        -- compile_commands.json
        keys = {
          { "<leader>ch", "<cmd>ClangdSwitchSourceHeader<cr>", desc = "Switch Source/Header (C/C++)" },
        },
        -- c/c++ 프로젝트 root dir 파악
        root_dir = function(fname)
          -- 파일명이 아닌 버퍼번호 1 로 들어오는 경우
          -- fname이 숫자일 경우 bufname으로 변환
          if type(fname) == "number" then
            fname = vim.api.nvim_buf_get_name(fname)
          end
          -- print("fname:", fname)

          local util = require("lspconfig.util")
          local root = util.root_pattern(
            ".clangd",
            ".clang-tidy",
            ".clang-format",
            "compile_commands.json",
            "compile_flags.txt",
            "configure.ac",
            "Makefile",
            "configure.in",
            "config.h.in",
            "meson.build",
            "meson_options.txt",
            "build.ninja"
          )(fname)
          if root then
            return root
          end

          local git_dir = vim.fs.find(".git", { path = fname, upward = true })[1]
          if git_dir then
            -- print("✅ .git found at: " .. git_dir)
            return vim.fs.dirname(git_dir)
          else
            -- print("❌ .git not found")
          end

          return vim.fs.dirname(fname)
        end,
        capabilities = {
          offsetEncoding = { "utf-8", "utf-16" },
        },
        filetypes = { "c", "cpp", "objc", "objcpp", "cuda", "proto" },
        cmd = {
          "clangd",
          "--background-index",
          "--clang-tidy",
          "--header-insertion=iwyu",
          "--completion-style=detailed",
          "--function-arg-placeholders",
          "--fallback-style=llvm",
        },
        init_options = {
          -- compile_commands.json 설정이 없을때 다음을 사용
          -- .cpp 일때
          fallbackFlags = { "-std=c++23" }, -- optional fallback if compile_commands.json missing
          -- .c 일때
          -- fallbackFlags = { "-std=gnu11" }, -- optional fallback if compile_commands.json missing
          usePlaceholders = true,
          completeUnimported = true,
          clangdFileStatus = true,
        },
      },
      -- helm_ls 는 mason-lspconfig 에서 관리되는 패키지다.
      -- helm_ls 에서 yamlls 를 통합하고 있다.
      helm_ls = {
        settings = {
          ["helm-ls"] = {
            yamlls = {
              enabled = true,
              config = {
                yaml = {
                  format = { enable = false },
                  validate = true,
                  completion = true,
                },
              },
            },
          },
        },
        on_attach = function(client, bufnr)
          vim.bo[bufnr].tabstop = 2
          vim.bo[bufnr].shiftwidth = 2
          vim.bo[bufnr].expandtab = true
        end,
      },
      yamlls = {
        settings = {
          yaml = {
            format = {
              enable = false,
            },
            validate = true,
          },
        },
        on_attach = function(client, bufnr)
          local bufname = vim.api.nvim_buf_get_name(bufnr)
          -- helm template 등에서는 yaml 검증과 안 맞는 경우가 있어 비활성화
          -- *.yaml.tpl 파일에서 validate 비활성화
          -- */templates?/*.ya?ml 파일에서 validate 비활성화
          -- Lua에서 string.match, string.gmatch, string.gsub 등에서 사용하는 정규식은 우리가 흔히 말하는 일반 정규표현식(Perl-style regex)과 다릅니다.
          -- ex) 실제 . 문자 매칭lua:	%.	perl-style: \.
          -- :messages 로 print출력 확인
          -- print("[yamlls].............", "ysoftman debugging", bufname)
          if bufname:match("%.yaml%.tpl$") or bufname:match(".*/templates?/.*%.ya?ml.*") then
            client.stop()
            vim.notify("[yamlls] " .. bufname .. "\n파일에 대해 비활성화합니다.", vim.log.levels.INFO)
            return
          end
        end,
      },
      zls = {
        cmd = {
          "zls", -- zig language server
        },
        filetypes = { "zig" },
      },
      gopls = {
        handlers = {
          -- gopls 는 source 에 analyzer 이름(scannererr, modernize ...)만 넣어 trouble 에 그대로 표시된다.
          -- scannererr(gopls) 처럼 어느 도구인지 함께 보이도록 한다.
          ["textDocument/publishDiagnostics"] = function(err, result, ctx)
            for _, d in ipairs(result and result.diagnostics or {}) do
              d.source = d.source .. "(gopls)"
            end
            vim.lsp.diagnostic.on_publish_diagnostics(err, result, ctx)
          end,
        },
        settings = {
          gopls = {
            codelenses = {
              gc_details = false,
              generate = true,
              regenerate_cgo = true,
              run_govulncheck = true,
              test = true,
              tidy = true,
              upgrade_dependency = true,
              vendor = true,
            },
            hints = {
              assignVariableTypes = false, -- 변수 할당시 타입 표시 비활성화
              compositeLiteralFields = false, --  필드명이 힌트로 보이면 들여쓰기 된것처럼 보여서 비활성화
              compositeLiteralTypes = true,
              constantValues = true,
              functionTypeParameters = true,
              parameterNames = false, -- 파라메터 이름까지 표시되면 가독성이 떨어져 비활성화
              rangeVariableTypes = false, -- range 변수 타입 표시되면 가독성이 떨어져 비활성화
            },
            analyses = {
              fieldalignment = false, -- 효율적인 메모리 공간을 위해 struct 멤버 순서를 제안한다.
              nilness = true,
              unreachable = true,
              unusedvariable = true,
              unusedparams = true,
              unusedwrite = true,
              useany = true,
              -- gopls 0.18 부터 modernize 기능 추가
              -- https://github.com/golang/tools/releases/tag/gopls%2Fv0.18.0
              -- https://github.com/golang/tools/blob/739a5af40476496b626dc23e996357a7dff4e3e8/gopls/internal/analysis/modernize/doc.go
              -- 최신 버전 설치
              -- :MasonInstall gopls
              modernize = true,
              QF1008 = false, -- remove embedded field suggestion
            },
            gofumpt = true,
            usePlaceholders = true,
            completeUnimported = true,
            staticcheck = false, -- golangci-lint 에서 staticcheck 를 하고 있어 비활성화 (https://staticcheck.dev/docs/checks)
            directoryFilters = { "-.git", "-.vscode", "-.idea", "-.vscode-test", "-node_modules" },
            semanticTokens = true,
          },
        },
      },
      -- golangci-lint 는 nvim-lint(golangcilint) 가 돌린다. mason 에 golangci-lint-langserver 가 설치돼 있어
      -- automatic_enable 로 켜지면 같은 진단이 두 번 나오므로 명시적으로 끈다.
      golangci_lint_ls = { enabled = false },
      -- tsserver will be automatically installed with mason and loaded with lspconfig
      tsserver = {
        enabled = false,
      },
      ts_ls = {
        enabled = false,
      },
      -- ts/js 는 tsc(TypeScript 7 네이티브 LSP, 이전 이름 tsgo), vue 는 vtsls 로 나눠 쓴다.
      -- vtsls, ts_ls, tsc 중 tsc 를 선택한 이유는 성능이다. vtsls/ts_ls 는 JS 로 된 tsserver 를 감싸서 쓰는데
      -- tsc 는 Go 로 새로 작성된 네이티브 컴파일러가 LSP 를 직접 제공해 프로젝트 로딩·타입 체크가 가장 빠르다.
      -- vue language tools(v3.4.x)는 .vue 의 TS 기능을 tsserver 플러그인(@vue/typescript-plugin)으로 처리하는데
      -- TS 7.0 tsc 에는 플러그인 기능이 없어 아직 .vue 를 지원하지 않는다(TS 7.1 기반 v4 에서 지원 예정).
      -- https://github.com/vuejs/language-tools/issues/5381
      -- vim.g.lazyvim_ts_lsp = "tsc" 로 바꾸면 lang.vue extra 가 vtsls.filetypes(nil) 에 vue 를 넣다 에러가 나서
      -- LazyVim 기본값(vtsls)은 두고 여기서 tsc 를 켜고 vtsls 는 vue 전용으로 줄인다.
      -- tsgo 와 tsc 는 같은 서버다. 프리뷰(@typescript/native-preview) 시절 이름이 tsgo 였고
      -- TS 7 정식 출시 후 typescript 패키지의 tsc 가 됐다. lspconfig/mason 의 tsgo 는 deprecated 로 남아 있어
      -- mason 에 tsgo 가 설치돼 있으면 automatic_enable 로 같은 서버가 하나 더 뜨므로 끄고 tsc 만 쓴다.
      tsgo = { enabled = false },
      tsc = {
        enabled = true,
        -- installbun.sh 가 bun install -g typescript(7.x)로 설치한 PATH 의 tsc 를 쓴다(프로젝트 node_modules 의 7.x 우선).
        -- mason 으로 관리하면 typescript 가 중복 설치되고 설치가 끝나기 전까지 서버가 enable 되지 않는다.
        mason = false,
        filetypes = {
          "javascript",
          "javascriptreact",
          "javascript.jsx",
          "typescript",
          "typescriptreact",
          "typescript.tsx",
        },
        settings = {
          ["js/ts"] = {
            inlayHints = {
              enumMemberValues = { enabled = true },
              functionLikeReturnTypes = { enabled = true },
              parameterNames = { enabled = "literals" },
              parameterTypes = { enabled = true },
              propertyDeclarationTypes = { enabled = true },
              variableTypes = { enabled = false },
            },
          },
        },
        keys = {
          {
            "<leader>co",
            LazyVim.lsp.action["source.organizeImports"],
            desc = "Organize Imports",
          },
          {
            "<leader>cu",
            LazyVim.lsp.action["source.removeUnusedImports"],
            desc = "Remove unused imports",
          },
          {
            "<leader>cD",
            LazyVim.lsp.action["source.fixAll"],
            desc = "Fix all diagnostics",
          },
        },
        on_attach = disable_inlay_hint,
      },
      -- vtsls(Visualstudio TypeScript Language Server): vue 전용, vue_ls 가 .vue 의 TS 요청을 vtsls 로 넘긴다.
      vtsls = {
        filetypes = { "vue" },
        settings = {
          complete_function_calls = true,
          vtsls = {
            enableMoveToFileCodeAction = true,
            autoUseWorkspaceTsdk = true,
            experimental = {
              maxInlayHintLength = 30,
              completion = {
                enableServerSideFuzzyMatch = true,
              },
            },
          },
          typescript = {
            updateImportsOnFileMove = { enabled = "always" },
            suggest = {
              completeFunctionCalls = true,
            },
            inlayHints = {
              enumMemberValues = { enabled = true },
              functionLikeReturnTypes = { enabled = true },
              parameterNames = { enabled = "literals" },
              parameterTypes = { enabled = true },
              propertyDeclarationTypes = { enabled = true },
              variableTypes = { enabled = false },
            },
          },
        },
        keys = {
          {
            "gD",
            function()
              local win = vim.api.nvim_get_current_win()
              local params = vim.lsp.util.make_position_params(win, "utf-16")
              LazyVim.lsp.execute({
                command = "typescript.goToSourceDefinition",
                arguments = { params.textDocument.uri, params.position },
                open = true,
              })
            end,
            desc = "Goto Source Definition",
          },
          {
            "gR",
            function()
              LazyVim.lsp.execute({
                command = "typescript.findAllFileReferences",
                arguments = { vim.uri_from_bufnr(0) },
                open = true,
              })
            end,
            desc = "File References",
          },
          {
            "<leader>co",
            LazyVim.lsp.action["source.organizeImports"],
            desc = "Organize Imports",
          },
          {
            "<leader>cM",
            LazyVim.lsp.action["source.addMissingImports.ts"],
            desc = "Add missing imports",
          },
          {
            "<leader>cu",
            LazyVim.lsp.action["source.removeUnused.ts"],
            desc = "Remove unused imports",
          },
          {
            "<leader>cD",
            LazyVim.lsp.action["source.fixAll.ts"],
            desc = "Fix all diagnostics",
          },
        },
        on_attach = disable_inlay_hint,
      },
    },
    -- you can do any additional lsp server setup here
    -- return true if you don't want this server to be setup with lspconfig
    setup = {
      -- Specify * to use this function as a fallback for any server
      -- ["*"] = function(server, opts) end,
      taplo = function() end,

      gopls = function(_, opts)
        -- workaround for gopls not supporting semanticTokensProvider
        -- https://github.com/golang/go/issues/54531#issuecomment-1464982242
        Snacks.util.lsp.on({ name = "gopls" }, function(buffer, client)
          if not client.server_capabilities.semanticTokensProvider then
            local semantic = client.config.capabilities.textDocument.semanticTokens
            if semantic == nil then
              return
            end
            client.server_capabilities.semanticTokensProvider = {
              full = true,
              legend = {
                tokenTypes = semantic.tokenTypes,
                tokenModifiers = semantic.tokenModifiers,
              },
              range = true,
            }
          end
          -- Create an autocommand group for organizing imports
          vim.api.nvim_create_augroup("GoImports", { clear = true })
          -- 저장시 auto import
          vim.api.nvim_create_autocmd("BufWritePre", {
            group = "GoImports",
            pattern = "*.go",
            callback = function()
              vim.lsp.buf.code_action({
                context = { diagnostics = vim.diagnostic.get(0), only = { "source.organizeImports" } },
                apply = true,
              })
            end,
          })
        end)
        -- end workaround
      end,
    },
  },
}
