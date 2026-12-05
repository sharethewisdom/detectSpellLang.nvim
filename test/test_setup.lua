-- Set-up of the plug-in: the dictionary list and failing gracefully.
-- Run with the C locale, as test/run.sh does, and with $DSL_PROGRAM naming
-- aspell, hunspell or a stand-in in test/bin.
local dir = vim.fn.fnamemodify(debug.getinfo(1, 'S').source:sub(2), ':p:h')
local H = dofile(dir .. '/helpers.lua')

local program = vim.env.DSL_PROGRAM
local tests = {}

if program == 'none' then
  vim.g.detectspelllang_program = '/nonexistent/aspell'
  local messages = {}
  local notify = vim.notify
  vim.notify = function(msg, level)
    messages[#messages + 1] = { msg, level }
  end
  H.load_plugin()
  vim.notify = notify

  function tests.test_missing_program_is_reported()
    H.eq(1, #messages, 'number of messages')
    H.match('^DetectSpellLang: Please install', messages[1] and messages[1][1])
    H.eq(vim.log.levels.ERROR, messages[1] and messages[1][2], 'message level')
  end

  -- nothing may be hooked up if the set-up was aborted
  function tests.test_missing_program_installs_no_autocmds()
    H.eq(0, vim.fn.exists('#DetectSpellLang'))
  end
else
  vim.g.detectspelllang_program = program
  H.load_plugin()
  local checker = program:lower():find('aspell') and 'aspell' or 'hunspell'

  local function langs()
    return vim.g.detectspelllang_langs[checker]
  end

  function tests.test_dictionaries_are_clean()
    local list = langs()
    H.ok(#list >= 2, 'too few dictionaries: ' .. vim.inspect(list))
    local seen = {}
    for _, name in ipairs(list) do
      H.ok(name:match('^%a+$') or name:match('^%a+_%a+$'), 'malformed dictionary name ' .. name)
      H.no(seen[name], 'duplicate ' .. name)
      seen[name] = true
    end
  end

  -- the C locale has no language, so English has to come first
  function tests.test_english_first_without_system_language()
    local lang = vim.v.lang
    H.eq(nil, lang:match('^(%a%a)[_.@%-]') or lang:match('^(%a%a)$'), 'test needs the C locale')
    H.match('^en', langs()[1], vim.inspect(langs()))
  end

  function tests.test_default_options_are_set()
    H.eq(1000, vim.g.detectspelllang_lines)
    H.eq(20, vim.g.detectspelllang_threshold)
    H.eq({ '-t' }, vim.g.detectspelllang_ftoptions.hunspell.tex)
    H.eq({ '--mode=ccpp' }, vim.g.detectspelllang_ftoptions.aspell.c)
  end

  if program:find('[\\/]test[\\/]bin[\\/]') then
    function tests.test_stand_in_dictionaries()
      H.eq(checker == 'aspell' and { 'en', 'en_US', 'de_DE' } or { 'en_US', 'de_DE' }, langs())
    end

    -- the stand-ins report no misspellings, so the first language wins
    function tests.test_spelllang_from_dictionary_name()
      local saved = vim.g.detectspelllang_langs
      vim.cmd('enew!')
      vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'The quick brown fox jumps over the lazy dog.' })
      local cases = {
        { 'en_US', 'en_us' },
        { 'en_GB-ize', 'en_gb' },
        { 'de_DE_frami', 'de_de' },
        { 'ast_ES', 'ast_es' },
        { 'sr_Latn_RS', 'sr' },
        { 'nds', 'nds' },
        { 'english', 'en' },
      }
      local ok, err = pcall(function()
        for _, case in ipairs(cases) do
          local g = vim.g.detectspelllang_langs
          g[checker] = { case[1], 'fr_FR' }
          vim.g.detectspelllang_langs = g
          H.eq(case[2], require('detectspelllang').detect(), case[1])
        end
      end)
      vim.g.detectspelllang_langs = saved
      vim.cmd('enew!')
      if not ok then
        error(err, 0)
      end
    end
  end
end

H.run_tests('test_setup.lua', tests)
