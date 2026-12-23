# Same prompt on every platform: user@host|HH:MM:SS|MM/DD/YY /full/path %
# (Fedora/Terminal/prompt.sh and the PowerShell profiles match it.)
PROMPT="%n@%m|%*|%W %d %# "

# Coloured ls, with the same colours GNU ls uses on Fedora: bold blue directories,
# bold cyan links, bold green executables. The terminal's One Half Dark palette decides
# the exact shades, so they look the same on every platform.
export CLICOLOR=1
export LSCOLORS="ExGxFxdaCxDaDahbadacec"

# Load all alias files
if [ -d "$HOME/.bash_aliases" ]; then
  for file in "$HOME"/.bash_aliases/*.sh; do
    [ -f "$file" ] && source "$file"
  done
fi
bindkey '\e' kill-whole-line