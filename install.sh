#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Bootstrap this exact Neovim + tmux setup on macOS, Linux, or WSL2.
# Idempotent: safe to run again. See docs/portability.md for the Windows path.
#
#   Fresh machine:
#     git clone git@github.com:smarty24/nvim.git ~/.config/nvim
#     ~/.config/nvim/install.sh
# ---------------------------------------------------------------------------
set -euo pipefail

REPO_SSH="git@github.com:smarty24/nvim.git"
REPO_HTTPS="https://github.com/smarty24/nvim.git"
NVIM_DIR="$HOME/.config/nvim"

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[warn]\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31m[err]\033[0m %s\n' "$*" >&2; exit 1; }

OS="$(uname -s)"
IS_WSL=0
grep -qiE '(microsoft|wsl)' /proc/version 2>/dev/null && IS_WSL=1

# --------------------------------------------------------------------------
# 1. System packages
# --------------------------------------------------------------------------
install_pkgs() {
  case "$OS" in
    Darwin)
      command -v brew >/dev/null 2>&1 || die "Install Homebrew first: https://brew.sh"
      if [ -f "$NVIM_DIR/Brewfile" ]; then
        log "Installing packages from Brewfile"
        brew bundle --file="$NVIM_DIR/Brewfile" || warn "Some Brewfile entries failed; continuing."
      else
        log "Installing packages with Homebrew (no Brewfile found)"
        brew install neovim tmux git git-delta lazygit ripgrep fd fzf node jq yq wget || true
        brew install --cask font-hack-nerd-font || true
      fi
      ;;
    Linux)
      if command -v apt-get >/dev/null 2>&1; then
        log "Installing packages with apt"
        sudo apt-get update
        # Core must-haves (abort if these fail).
        sudo apt-get install -y git tmux ripgrep fd-find nodejs npm \
          build-essential curl unzip xclip wl-clipboard fzf jq wget
        # git-delta is absent on older releases; don't let that abort the run.
        sudo apt-get install -y git-delta 2>/dev/null || \
          warn "git-delta not in apt; install via 'cargo install git-delta' or a GitHub release."
        # Debian/Ubuntu ship fd as 'fdfind'; give tools the 'fd' name they expect.
        mkdir -p "$HOME/.local/bin"
        [ -e /usr/bin/fdfind ] && ln -sf /usr/bin/fdfind "$HOME/.local/bin/fd"
        install_nvim_release         # apt's neovim is usually too old for LazyVim
        install_linux_extra_binaries # lazygit, yq — not reliably packaged on apt
      elif command -v dnf >/dev/null 2>&1; then
        log "Installing packages with dnf"
        sudo dnf install -y git tmux ripgrep fd-find nodejs gcc gcc-c++ make \
          curl unzip xclip wl-clipboard neovim git-delta lazygit fzf jq wget
        install_linux_extra_binaries
      elif command -v pacman >/dev/null 2>&1; then
        log "Installing packages with pacman"
        sudo pacman -Sy --needed --noconfirm git tmux ripgrep fd nodejs npm \
          base-devel curl unzip xclip wl-clipboard neovim git-delta lazygit fzf jq wget yq
      else
        die "Unsupported distro. Install deps manually (see docs/portability.md)."
      fi
      warn "Nerd Font: on Linux desktop install one (e.g. Hack Nerd Font) and select it in your terminal; on WSL set it in Windows Terminal."
      ;;
    *) die "Unsupported OS: $OS" ;;
  esac
}

# Neovim latest stable from GitHub (LazyVim needs a recent build).
install_nvim_release() {
  local arch tarball tmp
  case "$(uname -m)" in
    x86_64|amd64) arch=x86_64 ;;
    aarch64|arm64) arch=arm64 ;;
    *) warn "Unknown arch $(uname -m); using distro neovim"; sudo apt-get install -y neovim || true; return ;;
  esac
  tarball="nvim-linux-${arch}.tar.gz"
  tmp="$(mktemp -d)"
  log "Installing latest Neovim ($arch) into ~/.local/nvim"
  curl -fsSL -o "$tmp/nvim.tar.gz" \
    "https://github.com/neovim/neovim/releases/latest/download/${tarball}"
  rm -rf "$HOME/.local/nvim"; mkdir -p "$HOME/.local/nvim" "$HOME/.local/bin"
  tar -xzf "$tmp/nvim.tar.gz" -C "$HOME/.local/nvim" --strip-components=1
  ln -sf "$HOME/.local/nvim/bin/nvim" "$HOME/.local/bin/nvim"
  rm -rf "$tmp"
  case ":$PATH:" in *":$HOME/.local/bin:"*) : ;; *)
    warn "Add ~/.local/bin to your PATH (e.g. in ~/.zshrc or ~/.bashrc)." ;; esac
}

# lazygit + yq into ~/.local/bin when the package manager didn't provide them.
install_linux_extra_binaries() {
  local lgarch yqarch tag tmp
  case "$(uname -m)" in
    x86_64|amd64)  lgarch=x86_64; yqarch=amd64 ;;
    aarch64|arm64) lgarch=arm64;  yqarch=arm64 ;;
    *) return ;;
  esac
  mkdir -p "$HOME/.local/bin"

  if ! command -v yq >/dev/null 2>&1; then
    log "Installing yq binary"
    curl -fsSL -o "$HOME/.local/bin/yq" \
      "https://github.com/mikefarah/yq/releases/latest/download/yq_linux_${yqarch}" \
      && chmod +x "$HOME/.local/bin/yq" || warn "yq install failed (skip)."
  fi

  if ! command -v lazygit >/dev/null 2>&1; then
    log "Installing lazygit binary"
    tag="$(curl -fsSL https://api.github.com/repos/jesseduffield/lazygit/releases/latest \
           | grep -oE '"tag_name"[^,]*' | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)" || true
    if [ -n "${tag:-}" ]; then
      tmp="$(mktemp -d)"
      curl -fsSL -o "$tmp/lg.tgz" \
        "https://github.com/jesseduffield/lazygit/releases/download/v${tag}/lazygit_${tag}_Linux_${lgarch}.tar.gz" \
        && tar -xzf "$tmp/lg.tgz" -C "$tmp" lazygit \
        && install -m 0755 "$tmp/lazygit" "$HOME/.local/bin/lazygit" \
        || warn "lazygit install failed (skip)."
      rm -rf "$tmp"
    else
      warn "Could not resolve latest lazygit version (skip)."
    fi
  fi
}

# --------------------------------------------------------------------------
# 2. Neovim config (this repo must live at ~/.config/nvim)
# --------------------------------------------------------------------------
setup_nvim_config() {
  if [ -d "$NVIM_DIR/.git" ]; then
    log "nvim config already at $NVIM_DIR"
  elif [ -e "$NVIM_DIR" ]; then
    die "$NVIM_DIR exists but isn't this git repo. Move it aside and re-run."
  else
    log "Cloning nvim config into $NVIM_DIR"
    git clone "$REPO_SSH" "$NVIM_DIR" || git clone "$REPO_HTTPS" "$NVIM_DIR"
  fi
  chmod +x "$NVIM_DIR/bin/clipboard-copy"

  # GitHub Copilot lives in pack/ (gitignored), so fetch it on each machine.
  if [ ! -d "$NVIM_DIR/pack/github/start/copilot.vim" ]; then
    log "Installing copilot.vim into pack/"
    git clone --depth 1 https://github.com/github/copilot.vim \
      "$NVIM_DIR/pack/github/start/copilot.vim" || warn "copilot.vim clone failed (skip)"
  fi
}

# --------------------------------------------------------------------------
# 3. tmux: symlink config, TPM, catppuccin, plugins
# --------------------------------------------------------------------------
setup_tmux() {
  if [ -e "$HOME/.tmux.conf" ] && [ ! -L "$HOME/.tmux.conf" ]; then
    warn "Backing up existing ~/.tmux.conf -> ~/.tmux.conf.bak"
    mv "$HOME/.tmux.conf" "$HOME/.tmux.conf.bak"
  fi
  ln -sf "$NVIM_DIR/.tmux.conf" "$HOME/.tmux.conf"
  log "Linked ~/.tmux.conf -> $NVIM_DIR/.tmux.conf"

  [ -d "$HOME/.tmux/plugins/tpm" ] || \
    git clone https://github.com/tmux-plugins/tpm "$HOME/.tmux/plugins/tpm"

  # catppuccin (and the rest) are installed by TPM from the @plugin list below.
  log "Installing tmux plugins via TPM"
  "$HOME/.tmux/plugins/tpm/bin/install_plugins" >/dev/null 2>&1 || \
    warn "TPM install reported issues; run prefix + I inside tmux to retry."
}

# --------------------------------------------------------------------------
# 4. Neovim plugins (headless)
# --------------------------------------------------------------------------
setup_nvim_plugins() {
  local nvim; nvim="$(command -v nvim || echo "$HOME/.local/bin/nvim")"
  if [ -f "$NVIM_DIR/lazy-lock.json" ]; then
    log "Restoring pinned plugin versions (lazy-lock.json)"
    "$nvim" --headless "+Lazy! restore" +qa 2>/dev/null || \
    "$nvim" --headless "+Lazy! sync" +qa 2>/dev/null || true
  else
    log "Syncing Neovim plugins"
    "$nvim" --headless "+Lazy! sync" +qa 2>/dev/null || true
  fi
}

main() {
  log "Platform: $OS$( [ "$IS_WSL" = 1 ] && echo ' (WSL)')"
  install_pkgs
  setup_nvim_config
  setup_tmux
  setup_nvim_plugins
  log "Done. Open a new shell, then 'tmux' and 'nvim'."
  [ "$IS_WSL" = 1 ] && warn "On WSL, set a Nerd Font in your Windows terminal for icons."
}

main "$@"
