*DetectSpellLang*
=========

# Introduction

This Neovim plug-in, written in Lua, autodetects the tongue (= `&spelllang`) of the text in a buffer (if it is spell checked, that is, `&spell` is set, and `&spelllang` has not been explicitly set, say by a modeline `:help modeline`).
If the buffer holds too little text for a reliable guess, say fewer than ten words, then the language is detected again as soon as it holds enough.

# Installation

This plug-in requires Neovim 0.10 or newer.
It uses either the spell checker `aspell` or `hunspell` (which are installed in many Linux distributions, in Mac OS, and [both](http://aspell.net/man-html/WIN32-Notes.html) [available](https://chocolatey.org/packages/hunspell.portable) for Microsoft Windows).

In Microsoft Windows the path to the executable must

- be either added to the `%PATH%` environment variable (say by [Rapidee](http://www.rapidee.com/)), or
- set by `g:detectspelllang_program`, say

```lua
    vim.g.detectspelllang_program = 'C:\\Program Files (x86)\\Aspell\\bin\\aspell.exe'
```

The Scoop package [aspell](https://github.com/ScoopInstaller/Main/blob/master/bucket/aspell.json) or the Chocolatey package [hunspell](https://chocolatey.org/packages/hunspell.portable) automatically add these to the `%PATH%`.

# Set-up

This plug-in only operates in buffers that are spell checked, that is, `&l:spell` is set.
To ensure that certain file types, such as `text`, `markdown` and `mail`, are spell checked, add either the line

```lua
    vim.api.nvim_create_autocmd('FileType', {
      pattern = { 'text', 'markdown', 'mail' },
      command = 'setlocal spell',
    })
```

or the line

```lua
    vim.opt_local.spell = true
```

to `text.lua`, `markdown.lua` and `mail.lua` in `~/.config/nvim/ftplugin` (on Microsoft Windows, in `%LOCALAPPDATA%\nvim\ftplugin`).

The executable of the spell checker is automatically detected and preference given to `aspell`.
You can override this automatic detection by adding to your `init.lua`, say,

```lua
    vim.g.detectspelllang_program = 'hunspell'
```

All options are global variables and must be set before the plug-in is loaded, that is, in your `init.lua` rather than in a lazily executed configuration.

The language is detected, depending on whether `aspell` respectively `hunspell`
is used, among those listed in `g:detectspelllang_langs.aspell` respectively
`g:detectspelllang_langs.hunspell`. By default these lists are autodetected
from the output of the commands `aspell dicts` respectively `hunspell -D`,
and the languages of the current locale as well as English are tried first.
To override the autodetection, set the lists yourself, for example,

```lua
    vim.g.detectspelllang_langs = {
      aspell   = { 'en_US', 'de_DE', 'es', 'it' },
      hunspell = { 'en_US', 'de_DE', 'es_ES', 'it_IT' },
    }
```

Please pay attention, as `hunspell` does, to the upper case of the suffix of the language code.
The detected dictionary sets `&spelllang` to its language code of two or three letters and its two-letter region, if any; for example, `en_GB-ize` gives `en_gb`, `ast_ES` gives `ast_es` and `sr_Latn_RS` gives `sr`.

# Configuration

- The value of `g:detectspelllang_lines` defines how many lines are tested for spelling mistakes by `aspell` or `hunspell` to derive the suitable spellcheck-language.
    By default

    ```lua
    vim.g.detectspelllang_lines = 1000
    ```

- The values in the dictionary 'g:detectspelllang_ftoptions' define filetype dependent options for `aspell` or `hunspell` (to specify the filter mode, for example).
    By default

    ```lua
    vim.g.detectspelllang_ftoptions = {
      aspell = {
        tex   = { '--mode=tex', '--dont-tex-check-comments' },
        html  = { '--mode=html' },
        nroff = { '--mode=nroff' },
        perl  = { '--mode=perl' },
        c     = { '--mode=ccpp' },
        cpp   = { '--mode=ccpp' },
        sgml  = { '--mode=sgml' },
        xml   = { '--mode=sgml' },
      },
      hunspell = {
        tex   = { '-t' },
        html  = { '-H' },
        nroff = { '-n' },
        odt   = { '-O' },
        xml   = { '-X' },
      },
    }
    ```

    Each list item is passed as one argument to the spell checker (without a shell), so list a flag and its value as `'--flag=value'` or as two items.
    If you set only one of the two entries, the other keeps its default.

- The value of `g:detectspelllang_threshold` defines the percentage of spelling mistakes among all words below which a spellcheck-language is recognized as correct.
    For example, with the default

    ```lua
    vim.g.detectspelllang_threshold = 20
    ```

    and `g:detectspelllang_langs.aspell = [ 'en_US', 'de_DE' ]`, if less than 20% of all words in the buffer are spelling mistakes for `'en_US'`, then `'DetectSpellLang'` does not verify if the percentage of spelling mistakes for `'de_DE'` is below that for `'en_US'`.

- The autocommand event

    ```vim
    User DetectSpellLangUpdate
    ```

    provides by the buffer-local variables `vim.b.detectspelllang_old` and `vim.b.detectspelllang_new` the previous and current value of `vim.bo.spelllang`, the spell-check language.
    This way, a user command, for example for adding and removing abbreviations specific to a language, can hook in:

    ```lua
    vim.api.nvim_create_autocmd('User', {
      pattern = 'DetectSpellLangUpdate',
      callback = function()
        print(vim.b.detectspelllang_old .. ' -> ' .. vim.b.detectspelllang_new)
      end,
    })
    ```

    The Lua API `require('detectspelllang').detect()` returns the `'spelllang'` value detected for the current buffer, and `require('detectspelllang').apply()` assigns it to the buffer.

# Tests

The headless tests in `test/` run in Neovim, against `aspell` and `hunspell` (if installed, with English and German dictionaries) and against stand-ins for both:

```sh
test/run.sh
```

# Credits

Lua rewrite of [Konfekt/vim-DetectSpellLang](https://github.com/Konfekt/vim-DetectSpellLang/) for neovim. That plug-in fleshed out a [gist](https://gist.github.com/arenevier/1142114) by Arno Renevier that turns out to be part of his plug-in [GuessLang.vim](https://github.com/arenevier/vimguesslang/blob/master/GuessLang.vim).

**rewritten by Claude Sonnet 5.5 in december 2026**
