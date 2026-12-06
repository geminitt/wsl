# User-level binaries; mise activates managed runtimes in .zshrc.
export PATH="$HOME/.local/bin:$HOME/.pixi/bin:$PATH"
[[ -d /usr/local/cuda/bin ]] && export PATH="/usr/local/cuda/bin:$PATH"
export EDITOR="nvim"
export VISUAL="nvim"
