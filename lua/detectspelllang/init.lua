local M = {}

local ALPHA = '[A-Za-z]'

-- remembers, per checker, the language last successfully detected this
-- session, so that it is tried first for the next buffer
local lastlang = {}

-- lines that appear to be prose: two or more letters, a space and a letter
local prose = vim.regex([=[\v(^|[[:space:]])[[:lower:][:upper:]]{2,}[[:space:]][[:lower:][:upper:]]]=])

local default_ftoptions = {
  aspell = {
    tex = { '--mode=tex', '--dont-tex-check-comments' },
    html = { '--mode=html' },
    nroff = { '--mode=nroff' },
    perl = { '--mode=perl' },
    c = { '--mode=ccpp' },
    cpp = { '--mode=ccpp' },
    sgml = { '--mode=sgml' },
    xml = { '--mode=sgml' },
  },
  hunspell = {
    tex = { '-t' },
    html = { '-H' },
    nroff = { '-n' },
    odt = { '-O' },
    xml = { '-X' },
  },
}

-- the full path of the spell checker, if it can be resolved
local function program_path()
  local program = vim.g.detectspelllang_program or ''
  local path = vim.fn.exepath(program)
  return path ~= '' and path or program
end

-- runs {cmd} and returns its result table, or nil if it could not be started
local function run(cmd, opts)
  opts = vim.tbl_extend('force', { text = true }, opts or {})
  local ok, job = pcall(vim.system, cmd, opts)
  if not ok then
    return nil
  end
  local waited, res = pcall(job.wait, job)
  return waited and res or nil
end

local function count(str, pattern)
  local n = 0
  for _ in str:gmatch(pattern) do
    n = n + 1
  end
  return n
end

-- the kind of spell checker, whatever path g:detectspelllang_program holds
function M.checker()
  local program = (vim.g.detectspelllang_program or ''):lower()
  return program:find('%f[%w_]aspell%f[^%w_]') and 'aspell' or 'hunspell'
end

-- Lists the dictionaries that the spell checker of kind {checker} reports, with
-- the system language and English first, as they are likelier and faster matches.
local function dictionaries(checker)
  local program = program_path()
  local names = {}

  if checker == 'aspell' then
    local res = run({ program, 'dicts' })
    for line in ((res and res.stdout) or ''):gmatch('[^\r\n]+') do
      -- strip variants such as en_GB-ize or de-neu
      names[#names + 1] = (line:gsub('%-.*', ''))
    end
  else
    -- hunspell -D lists the dictionaries on stderr; keep only their paths and
    -- reduce them to the dictionary names
    local env = vim.fn.has('win32') == 1 and { LANG = 'en' } or { LC_ALL = 'C' }
    local res = run({ program, '-D' }, { env = env })
    local output = res and ((res.stdout or '') .. (res.stderr or '')) or ''
    for line in output:gmatch('[^\r\n]+') do
      if line:match('^[A-Za-z]:[\\/]') or line:sub(1, 1) == '/' then
        local name = line:gsub('^.*[\\/]', '')
        name = name:gsub('%.aff$', '')
        name = name:gsub('%.dic$', '')
        names[#names + 1] = name
      end
    end
  end

  local seen, dicts = {}, {}
  for _, name in ipairs(names) do
    if name ~= '' and not seen[name] then
      seen[name] = true
      dicts[#dicts + 1] = name
    end
  end
  table.sort(dicts)

  -- v:lang is, for example, C or POSIX if no locale is set
  local lang = vim.v.lang or ''
  local system_lang = (lang:match('^(' .. ALPHA .. ALPHA .. ')[_.@%-]')
    or lang:match('^(' .. ALPHA .. ALPHA .. ')$')
    or ''):lower()

  local first, english, others = {}, {}, {}
  for _, dict in ipairs(dicts) do
    if system_lang ~= '' and dict:sub(1, #system_lang) == system_lang then
      first[#first + 1] = dict
    elseif dict:sub(1, 2) == 'en' then
      english[#english + 1] = dict
    else
      others[#others + 1] = dict
    end
  end
  return vim.list_extend(vim.list_extend(first, english), others)
end

-- Sets up g:detectspelllang_program, g:detectspelllang_langs and the other
-- options, unless set by the user, and returns an error message if that fails.
function M.init()
  if vim.g.detectspelllang_program == nil then
    vim.g.detectspelllang_program = vim.fn.executable('aspell') == 1 and 'aspell'
      or vim.fn.executable('hunspell') == 1 and 'hunspell'
      or ''
  end
  if vim.fn.executable(vim.g.detectspelllang_program) == 0 then
    return 'DetectSpellLang: Please install aspell or hunspell!'
  end

  if vim.g.detectspelllang_langs == nil then
    local checker = M.checker()
    local dicts = dictionaries(checker)
    vim.g.detectspelllang_langs = { [checker] = dicts }
    if #dicts < 2 then
      local msg = 'DetectSpellLang: Could not autodetect more than one language for '
        .. vim.g.detectspelllang_program
        .. '. Please list at least two different languages in g:detectspelllang_langs.'
        .. checker
        .. '! '
      if not (vim.v.lang or ''):lower():match('^en') then
        msg = msg .. 'Check if the ' .. vim.v.lang .. ' dictionary is installed; '
      end
      return msg .. 'Use ' .. (checker == 'aspell' and 'aspell dicts' or 'hunspell -D') .. ' to list available dictionaries!'
    end
  end

  if vim.g.detectspelllang_lines == nil then
    vim.g.detectspelllang_lines = 1000
  end
  if vim.g.detectspelllang_threshold == nil then
    vim.g.detectspelllang_threshold = 20
  end
  local ftoptions = vim.g.detectspelllang_ftoptions or {}
  if ftoptions.aspell == nil then
    ftoptions.aspell = default_ftoptions.aspell
  end
  if ftoptions.hunspell == nil then
    ftoptions.hunspell = default_ftoptions.hunspell
  end
  vim.g.detectspelllang_ftoptions = ftoptions
end

-- The 'spelllang' value for a dictionary name: the two- or three-letter
-- language code and a two-letter region, if any, so en_US-ize -> en_us,
-- de_DE_frami -> de_de, ast_ES -> ast_es and sr_Latn_RS -> sr.
local function spelllang(dict)
  local function is_boundary(char)
    return char == '' or not char:match(ALPHA)
  end

  local code, rest
  for n = 3, 2, -1 do
    local candidate = dict:sub(1, n)
    if #candidate == n and candidate:match('^' .. ALPHA .. '+$') and is_boundary(dict:sub(n + 1, n + 1)) then
      code, rest = candidate, dict:sub(n + 1)
      break
    end
  end
  if not code then
    local two = dict:sub(1, 2)
    return two:match('^' .. ALPHA .. ALPHA .. '$') and two:lower() or ''
  end

  local region = rest:sub(1, 3)
  if region:match('^_' .. ALPHA .. ALPHA .. '$') and is_boundary(rest:sub(4, 4)) then
    code = code .. region
  end
  return code:lower()
end

-- Detects the spell language of the current buffer and returns its
-- 'spelllang' value, or '' if there is no candidate language.
function M.detect()
  local checker = M.checker()
  local langs = (vim.g.detectspelllang_langs or {})[checker] or {}
  if #langs == 0 then
    return ''
  end

  -- try the language last detected this session first: it is both the
  -- likeliest match and avoids spawning a process for less likely ones
  local cached = lastlang[checker]
  if cached and vim.tbl_contains(langs, cached) then
    local reordered = { cached }
    for _, l in ipairs(langs) do
      if l ~= cached then
        reordered[#reordered + 1] = l
      end
    end
    langs = reordered
  end

  -- take lines around middle
  local last = vim.api.nvim_buf_line_count(0)
  local middle = math.floor((1 + last) / 2)
  local half = math.floor(math.min(vim.g.detectspelllang_lines or 1000, last) / 2)
  local lines = vim.api.nvim_buf_get_lines(0, math.max(1, middle - half) - 1, math.min(last, middle + half), false)

  local opts = ((vim.g.detectspelllang_ftoptions or {})[checker] or {})[vim.bo.filetype] or {}

  -- filter out whatever appears not to be prose
  if #opts == 0 then
    lines = vim.tbl_filter(function(line)
      return prose:match_str(line) ~= nil
    end, lines)
  end

  -- default to first (=system) language
  local lang = langs[1]

  if #lines > 0 and #langs >= 2 then
    local words = count(table.concat(lines, ' '), '[^ \t]+')

    -- For each language, get number of misspelled words according to aspell or hunspell.
    -- The language with the least misspelled words is the spell language.
    if words > 0 then
      lang = ''
      local mistmin
      local program = program_path()
      local input = table.concat(lines, '\n') .. '\n'
      local threshold = vim.g.detectspelllang_threshold or 20
      for _, guess in ipairs(langs) do
        local cmd
        if checker == 'aspell' then
          cmd = { program, '--lang=' .. guess }
          vim.list_extend(cmd, opts)
          vim.list_extend(cmd, { 'list' })
        else
          cmd = { program, '-d', guess }
          vim.list_extend(cmd, opts)
          vim.list_extend(cmd, { '-l', '-' })
        end
        local res = run(cmd, { stdin = input })
        -- a failing dictionary must not win with zero misspellings
        if res and res.code == 0 then
          local mist = count(res.stdout or '', '[^ \t\r\n]+')
          -- already correct lang if less threshold many % wrong
          if math.floor(mist * 100 / words) < threshold then
            lang = guess
            break
          elseif lang == '' or mist < mistmin then
            mistmin = mist
            lang = guess
          end
        end
      end
      -- all checks failed; keep the default language
      if lang == '' then
        lang = langs[1]
      else
        lastlang[checker] = lang
      end
    end
  end

  return spelllang(lang)
end

-- Detect the spell language and assign it to the buffer-local 'spelllang',
-- guarding the OptionSet autocmd against the plugin's own assignment.
function M.apply()
  local new = M.detect()
  if new == '' then
    return
  end
  vim.b.detectspelllang_old = vim.bo.spelllang
  vim.b.detectspelllang_new = new
  vim.b.detectspelllang_lock = 1
  -- 'new' only holds letters and underscores, so it is safe to splice in
  local ok, err = pcall(vim.cmd, 'silent setlocal spelllang=' .. new)
  vim.b.detectspelllang_lock = nil
  if not ok then
    error(err, 0)
  end
  vim.api.nvim_exec_autocmds('User', { pattern = 'DetectSpellLangUpdate', modeline = false })
end

return M
