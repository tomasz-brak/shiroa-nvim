# shiroa-nvim

Live, unsaved-buffer (insert-mode) preview for [shiroa](https://github.com/Myriad-Dreamin/shiroa) in Neovim.

Buffer edits in Normal and Insert mode are streamed directly to `shiroa serve` over `POST /live-edit` without writing to disk, keeping your browser preview in sync with the exact finished book layout.

## Installation

### lazy.nvim

```lua
{
  "tomasz-brak/shiroa-nvim",
  ft = "typst",
  opts = {
    host = "127.0.0.1",
    port = 25520,
    debounce_ms = 100,
    auto_attach = true,
  },
}
```

## Usage

1. Start `shiroa serve` (recommended `--mode static-html` for flicker-free DOM morphing, or default `dyn-paged` for scroll-preserving reload):
   ```sh
   shiroa serve --mode static-html
   ```
   Or start it from Neovim with `:ShiroaServe --mode static-html`.
2. Open the book URL (e.g. `http://127.0.0.1:25520`) in your browser.
3. Edit any `.typ` file in your book project — `shiroa-nvim` auto-attaches when `book.typ` is detected in an ancestor directory and streams unsaved edits as you type.

## Commands

- `:ShiroaAttach` / `:ShiroaConnect` — attach the current buffer
- `:ShiroaDetach` / `:ShiroaDisconnect` — detach the current buffer and unmap its in-memory shadow
- `:ShiroaSync` — immediately push the current buffer contents
- `:ShiroaServe [args...]` — start `shiroa serve` from Neovim and attach
- `:ShiroaStop` — stop the `shiroa serve` process started by `:ShiroaServe`
