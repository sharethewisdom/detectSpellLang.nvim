if vim.g.loaded_DetectSpellLang then
  return
end
vim.g.loaded_DetectSpellLang = 1

if vim.fn.has('nvim-0.10') == 0 then
  vim.notify('DetectSpellLang: Neovim 0.10 or newer is required!', vim.log.levels.ERROR)
  return
end

local dsl = require('detectspelllang')

local errmsg = dsl.init()
if errmsg then
  vim.notify(errmsg, vim.log.levels.ERROR)
  return
end

-- number of words below which a buffer's sample is considered too small for
-- a reliable guess, so that another detection attempt is scheduled
local MIN_WORDS = 10

local group = vim.api.nvim_create_augroup('DetectSpellLang', { clear = true })
local retry_group = vim.api.nvim_create_augroup('DetectSpellLangUpdateLang', { clear = false })

local function explicit()
  return vim.b.detectspelllang_explicit ~= nil
end

local function enough_words()
  return vim.fn.wordcount().words >= MIN_WORDS
end

-- v:option_new is a number, a string or a boolean, depending on the version
local function truthy(value)
  return value == true or value == 1 or value == '1'
end

-- clear only this buffer's retry hook: clearing the whole group would also
-- wipe the pending retry hook of every other armed buffer
local function disarm()
  vim.api.nvim_clear_autocmds({ group = retry_group, buffer = 0 })
end

local function arm()
  disarm()
  -- TextChanged/TextChangedI fire as soon as an edit (e.g. a paste)
  -- settles, so they usually catch it well before CursorHold(I) would
  -- (which waits out 'updatetime' of inactivity); TextChanged is
  -- documented to not trigger while there is pending typeahead, so
  -- CursorHold(I) is kept as a guaranteed fallback, and BufWritePre as a
  -- fallback for non-interactive edits
  vim.api.nvim_create_autocmd({ 'TextChanged', 'TextChangedI', 'CursorHold', 'CursorHoldI', 'BufWritePre' }, {
    group = retry_group,
    buffer = 0,
    callback = function()
      if vim.wo.spell and not explicit() and enough_words() then
        dsl.apply()
        -- one-shot: returning true deletes this autocmd
        return true
      end
    end,
  })
end

-- detect the language, then arm a one-shot retry for when the buffer did not
-- yet hold enough text for a reliable sample, or disarm a stale one
local function detect_and_arm()
  dsl.apply()
  if enough_words() then
    disarm()
  else
    arm()
  end
end

-- b:detectspelllang_lock is set while the plugin itself assigns 'spelllang';
-- :setglobal does not choose the language of this buffer
vim.api.nvim_create_autocmd('OptionSet', {
  group = group,
  pattern = 'spelllang',
  callback = function()
    if vim.b.detectspelllang_lock == nil and vim.v.option_command ~= 'setglobal' then
      vim.b.detectspelllang_explicit = 1
      vim.b.detectspelllang_new = vim.v.option_new
      vim.b.detectspelllang_old = vim.v.option_old
      vim.api.nvim_exec_autocmds('User', { pattern = 'DetectSpellLangUpdate', modeline = false })
    end
  end,
})

vim.api.nvim_create_autocmd('OptionSet', {
  group = group,
  pattern = 'spell',
  callback = function()
    if vim.b.detectspelllang_modelines_read ~= nil and not explicit() and truthy(vim.v.option_new) then
      detect_and_arm()
    end
  end,
})

-- covers 'spell' being turned on indirectly, e.g. by an ftplugin, when the
-- filetype is assigned after the buffer was already displayed (a dynamic
-- content-based filetype detector is a common source of this); OptionSet spell
-- does not reliably fire in that case because Neovim does not nest
-- autocommands triggered by other, non-nested autocommands
vim.api.nvim_create_autocmd('FileType', {
  group = group,
  callback = function()
    if vim.b.detectspelllang_modelines_read ~= nil and not explicit() and vim.wo.spell then
      detect_and_arm()
    end
  end,
})

vim.api.nvim_create_autocmd('BufWinEnter', {
  group = group,
  callback = function()
    vim.b.detectspelllang_modelines_read = 1
    if vim.wo.spell and not explicit() then
      detect_and_arm()
    end
  end,
})

if vim.fn.argc() > 1 then
  vim.api.nvim_exec_autocmds('BufWinEnter', { group = group })
end
