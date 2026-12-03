# Using this setup on another machine

This repo is both the Neovim config (lives at `~/.config/nvim`) and the tmux
config (`.tmux.conf`, symlinked to `~/.tmux.conf`). `install.sh` reproduces the
whole thing on **macOS, Linux, and WSL2**.

## Quick start (macOS / Linux / WSL)

```sh
git clone git@github.com:smarty24/nvim.git ~/.config/nvim
~/.config/nvim/install.sh
```

Re-running is safe. The script:

- installs deps — on macOS from the **`Brewfile`** (`brew bundle`), on Linux/WSL
  the equivalents via apt/dnf/pacman (plus lazygit/yq binaries where apt lacks them);
- on apt systems, installs the **latest** Neovim release (apt's is too old for LazyVim);
- symlinks `~/.tmux.conf` → this repo and installs TPM + catppuccin + tmux plugins;
- fetches `copilot.vim` into `pack/` (gitignored, so not cloned with the repo);
- installs Neovim plugins, pinned to `lazy-lock.json` when present.

Then open a new shell and run `tmux` and `nvim`.

## Windows

Native Windows **can't run tmux** — it's Unix-only. Use **WSL2**:

```powershell
wsl --install -d Ubuntu          # in an admin PowerShell, then reboot
```

Inside the Ubuntu shell, follow the Quick start above. Your Neovim + tmux run
in WSL; only the **Nerd Font** is set on the Windows side — pick one (e.g.
JetBrainsMono Nerd Font) in Windows Terminal → your Ubuntu profile → Appearance.

> Neovim alone *does* run natively on Windows (`winget install Neovim.Neovim`)
> and this config works there, but you lose the tmux half — so WSL is the way to
> get the *same* setup.

## Reproducibility ("exact same")

Two files are now tracked on purpose so other machines match this one:

- **`lazy-lock.json`** — pins every Neovim plugin to an exact commit.
- **`lazyvim.json`** — records which LazyVim extras are enabled.

Keep them committed. After you update plugins here (`:Lazy sync`), commit the
new `lazy-lock.json`; on other machines run `:Lazy restore` (or re-run
`install.sh`) to match.

## Homebrew packages (macOS)

The `Brewfile` is the source of truth for the Mac toolset — a **focused** set
(editor/tmux/git/search/fonts), not a full machine dump. Keep it in sync:

```sh
brew bundle --file=~/.config/nvim/Brewfile      # install anything missing
```

When you add a tool to the setup, add a line to the `Brewfile` and commit it.
On Linux/WSL the same tools come from the distro package manager; GUI casks
(fonts aside) are macOS-only and intentionally not mirrored there.

## Clipboard

tmux copy-on-yank/drag goes through `bin/clipboard-copy`, which auto-selects
`pbcopy` (macOS), `clip.exe` (WSL), `wl-copy`/`xclip`/`xsel` (Linux), or OSC 52
over SSH. One `.tmux.conf` works everywhere — no per-machine edits.

## Manual fallback (no script)

1. `git clone … ~/.config/nvim`
2. `ln -sf ~/.config/nvim/.tmux.conf ~/.tmux.conf`
3. `git clone https://github.com/tmux-plugins/tpm ~/.tmux/plugins/tpm`
4. Start tmux, press `prefix` (`Ctrl-a`) then `I` to install tmux plugins
   (catppuccin and the rest come from the `@plugin` list via TPM).
5. Launch `nvim` — LazyVim bootstraps itself on first run.
