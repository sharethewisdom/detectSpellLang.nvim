-- Shared set-up for the tests: puts the plug-in on 'runtimepath', provides
-- assertions that record failures, and writes the results to the log file
-- $DSL_TEST_LOG.
local H = {}

vim.o.more = false
vim.o.hidden = true

local here = debug.getinfo(1, 'S').source:sub(2)
H.root = vim.fn.fnamemodify(vim.fn.resolve(vim.fn.fnamemodify(here, ':p')), ':h:h')
vim.opt.runtimepath:prepend(H.root)

local errors = {}

function H.load_plugin()
  vim.cmd('runtime plugin/detectspelllang.lua')
end

function H.write_text(name, lines)
  local file = vim.fn.tempname() .. '-' .. name
  vim.fn.writefile(lines, file)
  return file
end

local function fail(msg, detail)
  errors[#errors + 1] = (msg and (msg .. ': ') or '') .. detail
end

function H.eq(expected, actual, msg)
  if not vim.deep_equal(expected, actual) then
    fail(msg, 'expected ' .. vim.inspect(expected) .. ', got ' .. vim.inspect(actual))
  end
end

function H.ok(value, msg)
  if not value then
    fail(msg, 'expected a truthy value, got ' .. vim.inspect(value))
  end
end

function H.no(value, msg)
  if value then
    fail(msg, 'expected a falsy value, got ' .. vim.inspect(value))
  end
end

-- Lua pattern match
function H.match(pattern, str, msg)
  if type(str) ~= 'string' or not str:match(pattern) then
    fail(msg, vim.inspect(str) .. ' does not match ' .. vim.inspect(pattern))
  end
end

-- Runs every function in {tests} in name order and quits, with a non-zero
-- exit code if any assertion failed.
function H.run_tests(name, tests)
  errors = {}
  local names = vim.tbl_keys(tests)
  table.sort(names)
  for _, test in ipairs(names) do
    local ok, err = xpcall(tests[test], debug.traceback)
    if not ok then
      errors[#errors + 1] = test .. ': ' .. tostring(err)
    end
  end
  if #names == 0 then
    errors[#errors + 1] = 'no tests ran'
  end
  local header = name .. ' [' .. (vim.env.DSL_PROGRAM or '') .. ']'
  local out
  if #errors == 0 then
    out = { 'ok   ' .. header .. ': ' .. table.concat(names, ' ') }
  else
    out = { 'FAIL ' .. header }
    for _, e in ipairs(errors) do
      out[#out + 1] = '  ' .. e
    end
  end
  vim.fn.writefile(out, vim.env.DSL_TEST_LOG, 'a')
  if #errors == 0 then
    vim.cmd('qall!')
  else
    vim.cmd('cquit!')
  end
end

return H
