# Installed to ~/.bashrc.d/prompt.sh by 02.Configure-Fedora.sh.
# Same look as Mac/Terminal/.zshrc and the PowerShell profiles.

# Prompt: user@host|HH:MM:SS|MM/DD/YY /full/path $   ('#' instead of '$' as root)
# Single quotes so $PWD is read each time the prompt is drawn.
PS1='\u@\h|\t|\D{%m/%d/%y} $PWD \$ '

# ls colours to match the Mac's: bold blue directories, bold cyan links, bold green
# executables, and nothing coloured by extension (Fedora's default colours archives,
# images and audio files too, which macOS ls can't do). The terminal's One Half Dark
# palette decides the exact shades.
export LS_COLORS='di=01;34:ln=01;36:so=01;35:pi=40;33:ex=01;32:bd=40;33;01:cd=40;33;01:su=37;41:sg=30;43:tw=30;42:ow=34;42'
