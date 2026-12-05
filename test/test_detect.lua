-- Detection in buffers with a real aspell or hunspell that has English and
-- German dictionaries, as named by $DSL_PROGRAM.
local dir = vim.fn.fnamemodify(debug.getinfo(1, 'S').source:sub(2), ':p:h')
local H = dofile(dir .. '/helpers.lua')

local english = {
  'The quick brown fox jumps over the lazy dog while the farmer',
  'watches from the window of his house and drinks a cup of coffee.',
}
local german = {
  'Der schnelle braune Fuchs springt über den faulen Hund, während',
  'der Bauer vom Fenster seines Hauses zuschaut und Kaffee trinkt.',
}

vim.g.detectspelllang_program = vim.env.DSL_PROGRAM
H.load_plugin()
local dsl = require('detectspelllang')

local function edit(name, lines)
  vim.cmd('edit ' .. vim.fn.fnameescape(H.write_text(name, lines)))
end

local function exec_autocmds(event)
  vim.api.nvim_exec_autocmds(event, { modeline = false })
end

local test_group = vim.api.nvim_create_augroup('DetectSpellLangTest', { clear = true })

local tests = {}

function tests.test_detects_english_and_german()
  edit('en.txt', english)
  H.match('^en', vim.bo.spelllang)
  edit('de.txt', german)
  H.match('^de', vim.bo.spelllang)
end

function tests.test_user_event_reports_old_and_new_language()
  local events = {}
  vim.api.nvim_create_autocmd('User', {
    group = test_group,
    pattern = 'DetectSpellLangUpdate',
    callback = function()
      events[#events + 1] = { vim.b.detectspelllang_old, vim.b.detectspelllang_new }
    end,
  })
  edit('event.txt', german)
  vim.api.nvim_clear_autocmds({ group = test_group })
  H.eq(1, #events)
  H.match('^de', events[#events] and events[#events][2])
end

function tests.test_explicit_spelllang_is_kept()
  edit('explicit.txt', german)
  vim.cmd('setlocal spelllang=fr')
  H.ok(vim.b.detectspelllang_explicit ~= nil)
  exec_autocmds('BufWinEnter')
  H.eq('fr', vim.bo.spelllang)
end

function tests.test_short_buffer_is_detected_once_it_grows()
  edit('short.txt', { 'Hallo' })
  H.eq(1, vim.fn.exists('#DetectSpellLangUpdateLang#TextChanged#<buffer>'), 'retry not armed')
  vim.api.nvim_buf_set_lines(0, 0, -1, false, german)
  exec_autocmds('TextChanged')
  H.match('^de', vim.bo.spelllang)
  H.eq(0, vim.fn.exists('#DetectSpellLangUpdateLang#TextChanged#<buffer>'), 'retry not disarmed')
end

function tests.test_spell_set_by_filetype_triggers_detection()
  vim.cmd('set nospell')
  edit('ft.txt', german)
  H.no(vim.wo.spell)
  vim.api.nvim_create_autocmd('FileType', {
    group = test_group,
    pattern = 'text',
    callback = function()
      vim.cmd('setlocal spell')
    end,
  })
  vim.cmd('setfiletype text')
  vim.api.nvim_clear_autocmds({ group = test_group })
  vim.cmd('set spell')
  H.match('^de', vim.bo.spelllang)
end

function tests.test_filetype_options_are_passed()
  -- LaTeX commands would count as English words without the TeX filter
  local lines = { '\\documentclass{article}\\usepackage{babel}\\begin{document}' }
  vim.list_extend(lines, german)
  table.insert(lines, '\\end{document}')
  edit('de.tex', lines)
  vim.cmd('setlocal filetype=tex spelllang=en')
  vim.b.detectspelllang_explicit = nil
  dsl.apply()
  H.match('^de', vim.bo.spelllang)
end

-- only a buffer-local spelllang is an explicit choice for the buffer
function tests.test_setglobal_spelllang_is_not_explicit()
  edit('global.txt', german)
  H.no(vim.b.detectspelllang_explicit ~= nil, 'before')
  vim.cmd('setglobal spelllang=fr')
  H.no(vim.b.detectspelllang_explicit ~= nil, 'setglobal')
  vim.cmd('setlocal spelllang=fr')
  H.ok(vim.b.detectspelllang_explicit ~= nil, 'setlocal')
  vim.cmd('setglobal spelllang&')
end

local function run()
  vim.cmd('set spell')
  H.run_tests('test_detect.lua', tests)
end

local entered = vim.v.vim_did_enter
if entered == 1 or entered == true then
  run()
else
  vim.api.nvim_create_autocmd('VimEnter', { group = test_group, nested = true, callback = run })
end
