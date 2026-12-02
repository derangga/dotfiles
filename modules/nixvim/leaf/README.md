# leaf in Neovim

Read documents inside Neovim with [leaf](https://github.com/DeepanshuMishraa/leaf). The view runs in a terminal
buffer. The `leaf` binary comes from `modules/llm-agents/leaf.nix`.

Views are read-only. CSV and TSV files open in leaf's cell grid, which can edit and save, so those views run leaf
with its own temporary config that unbinds the editing keys. Your `~/.config/leaf/config.toml` does not apply there.

## Usage

| Command | What it does |
|---|---|
| `<leader>fl` or `:Leaf` | Opens a picker with the documents in the working directory |
| `<leader>fL` | Reads the file in the current buffer, as last saved |
| `:Leaf <file>` | Opens one document. `:Leaf %` opens the current file |
| `:Leaf <folder>` | Opens the picker in that folder |
| `:Leaf <url>` | Opens an `http://` or `https://` link |

A new view always opens at the top. leaf itself resumes where you last stopped, so the plugin presses `g`, which
also resets that saved position. Images that load late, such as badges from the web, make leaf lay the page out
again and jump away from the top. Until you type in the view (10 seconds, 60 for links), the plugin presses `g`
again whenever that happens, so you may see a brief jump.

In the picker, choose a folder or `..` to browse. Inside a view, `q` closes it and returns to the previous buffer,
and `?` lists leaf's own keys. Opening a file that already has a view switches to it.

To leave terminal mode without closing the view, press `Ctrl-\` then `Ctrl-n`.

## Supported files

`pdf epub md rst html htm docx pptx xlsx xls ods csv tsv png jpg jpeg gif webp svg heic`

Anything else, including source code, `.txt`, `.json` and `.yaml`, shows a warning and does not open. leaf itself
would show those as highlighted code, so the plugin keeps this allowlist in `leaf.lua`.

## Limits

- Pictures, including images inside Markdown and image-only PDFs, need the terminal's help (see below). Elsewhere
  they look coarse, as leaf draws them with block characters.
- Without real pictures, Word and PowerPoint files would paint as coarse page images. The plugin waits for leaf's
  `o terminal font` hint (10 seconds, 60 for links) and presses `o`. In windows under about 40 columns the hint is
  cut off, so press `o` yourself. With real pictures it leaves them as leaf shows them.
- The picker reads `leaf open --list`, which leaf's help does not mention. Check it after bumping leaf. leaf leaves
  `.rst` files out of that list, so the plugin adds any supported file it missed.
- If leaf fails to open a file, the buffer stays so you can read the error. Delete it with `<leader>bd`.
- Tested on leaf 0.20.0 with Markdown, CSV, TSV, XLSX, DOCX, HTML, RST, PDF and PNG files and a Markdown URL.
  EPUB, PPTX, XLS and ODS are untested.

## Real pictures

Neovim's terminal cannot draw images. In kitty, Ghostty and Rex, the plugin runs leaf on a pty of its own instead,
sends leaf's images straight to your terminal, and fills the picture's area in the buffer with Kitty Unicode
placeholder cells, which the terminal draws the image into. This needs `termguicolors`.

```
                     ┌──────────────────────────────────────────┐
                     │ leaf (on its own pty)                    │
                     │ lays out the page, scales and crops the  │
                     │ pictures, sends Kitty graphics commands  │
                     └───────┬──────────────────────────▲───────┘
                             │ output                   │ keys, and answers:
                             ▼                          │ "images: OK",
                     ┌──────────────────────────────────┴───────┐ "cell = 16x33 px"
                     │ graphics.lua                             │
                     │ answers leaf's probes, follows leaf's    │
                     │ cursor, turns "place image 5, 32x13 at   │
                     │ the cursor" into 32x13 placeholder cells │
                     └───────┬──────────────────────────┬───────┘
          text, and placeholder cells                   │ image data and
          (U+10EEEE, row and column marks,              │ placements
          image id as the text colour)                  │ (nvim_ui_send)
                             ▼                          ▼
                     ┌────────────────┐        ┌────────────────────────┐
                     │ Neovim terminal│ screen │ Ghostty, kitty or Rex  │
                     │ buffer         ├───────▶│ draws the text, and    │
                     │ leaf://file    │        │ each placeholder cell  │
                     └────────────────┘        │ as its piece of image  │
                                               └────────────────────────┘
```

Neovim never draws the picture. It only shows the placeholder cells as text, so they move with the buffer when you
scroll, split or switch buffers, and the terminal draws the picture wherever they are.

The plugin picks this from `$TERM_PROGRAM` (or kitty's `$TERM`), because terminals cannot be asked whether they
support placeholders. Inside tmux, zellij, screen or herdr it keeps the block characters. Set
`vim.g.leaf_images = true` or `false` to override the choice.

Costs:

- A picture cut off at the top or bottom of the window is cropped and sent again by leaf on every scroll step,
  so scrolling past one is slower.
- `graphics.lua` reads leaf's output: its image commands, its cursor moves and its probes for terminal support.
  A leaf update that changes how it sends images can break it. Run the test after bumping leaf.
- Pictures of a view still open when Neovim quits stay in the terminal's memory until the terminal clears them.

## Files

| File | Contents |
|---|---|
| `default.nix` | Installs `leaf.lua` as `leaf-view` and `graphics.lua` as `leaf-view.graphics`, calls `setup()` |
| `leaf.lua` | The command, keymap, picker and terminal view |
| `graphics.lua` | Real pictures: the pty relay and Kitty placeholder cells |
| `leaf_test.lua` | Test against the real `leaf` binary |

## Test

```bash
nvim --clean -l modules/nixvim/leaf/leaf_test.lua
```

It prints `leaf: ok`. It uses a temporary `HOME`, so your leaf history is not touched. On macOS it also checks real
pictures headlessly: it turns them on, records what would go to the terminal, and checks the placeholder cells
while scrolling fast and after a resize. Whether the picture looks right can only be checked by eye.
